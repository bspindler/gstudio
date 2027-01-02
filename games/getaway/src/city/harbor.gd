class_name Harbor
extends Node3D
## The Harbor district as a scene: runs the generator, then builds the ground, roads, buildings and collision
## from the District it returns, and bakes the navigation mesh people on foot walk on. The mesh is baked on
## another thread, so the game does not wait for it: it is there when `navmesh_baked` is emitted, about half a
## second after the district is built. Until then `navigation_region` has no mesh and nobody can be routed.
##
## What is built, under the "District" child:
##   Ground   the road surface, kerb-high pavements, lane paint and water. Solid on the world layer only.
##   Roads    the elevated road and its ramps, the tunnel roof, the narrow alley's piers, the rail crossing.
##   Lots     one child for each lot, named Lot<id>_<kind>, holding that lot's buildings.
##   Streetlights  the lamps and their lights (see streetlights.gd). Not solid.
##   Boundary unseen walls round the district's edge.
## Roads and Lots are solid on the world layer and on Sight's sight-blocker layer, so walls, roofs, the tunnel
## and the elevated deck all hide what is behind them.

## The navigation mesh is in place: people on foot can be routed.
signal navmesh_baked

## The seed of the slice's one district.
const HARBOR_SEED := 51723
## How wide a police cruiser is, in metres. The car physics uses the same figure.
const CRUISER_WIDTH := 2.1
## The clear width of the narrow alley at its mouths: a cruiser does not fit.
const NARROW_ALLEY_WIDTH := 1.9

## Where each hand-placed feature goes, as (c, r) on the generator's grid of blocks and street lines (see
## district_gen.gd). The seed moves the streets; these stay put.
const FEATURE_LOTS := {
	## The block the two-exit parking garage fills. It opens onto the avenue to its west and the street to
	## its south.
	"garage": Vector2i(4, 3),
	## The block the narrow alley cuts east-west. Its east mouth faces the garage across the avenue.
	"narrow_alley": Vector2i(3, 3),
	## The street line the tunnel is on (c) and the block row of the rail yard it runs under (r).
	"tunnel": Vector2i(4, 5),
	## The block whose north street the freight spur crosses. The block itself holds the sidings.
	"crossing": Vector2i(5, 6),
	## The block the hideout is tucked into, far from the docks.
	"hideout": Vector2i(1, 0),
	## The dock office stands on the quay apron (the row south of the last street), beside this block column.
	"dock_office": Vector2i(2, 7),
	## Where a swap car can be left: a bay in the garage, then two blocks that are open car parks.
	"swap_spots": [Vector2i(4, 3), Vector2i(6, 1), Vector2i(0, 6)],
}

## How deep a stop line is painted, along the road.
const STOP_LINE_DEPTH := 0.35
# The gap a stop line leaves to the middle of the road and to the kerb.
const _STOP_LINE_INNER := 0.25
const _STOP_LINE_OUTER := 0.35
# The paint that is left of a stop line, as stretches (from, to) of its length: the rest has worn off.
const _STOP_LINE_WEAR: Array[Vector2] = [Vector2(0.0, 0.34), Vector2(0.37, 0.72), Vector2(0.75, 1.0)]

const KERB_HEIGHT := 0.15
const YARD_HEIGHT := 5.5
const TUNNEL_CLEARANCE := 4.5
const DECK_WIDTH := 11.0
const DECK_THICKNESS := 1.0
## How far from a street crossing a ramp starts to rise, and how far before the next one it reaches the deck.
const RAMP_FOOT_M := 7.0
const RAMP_TOP_M := 6.0

const LAYER_WORLD := 1
## The group the navigation mesh is baked from: every static body people on foot can stand on or walk into.
const NAV_SOURCE_GROUP := &"harbor_navmesh_source"
const NAV_CELL_SIZE := 0.5
const NAV_CELL_HEIGHT := 0.25
## The navigation mesh is baked up to this height. It takes in the elevated deck and leaves out the roofs.
const NAV_CEILING := 9.0

# What a lot that is level with the road is surfaced with.
const _OPEN_GROUND := {"parking": "tarmac_lines", "garage": "concrete", "freight": "concrete", "quay": "concrete"}

## The seed the district is generated from on _ready.
@export var district_seed := HARBOR_SEED
## Turn off to skip the navigation mesh.
@export var bake_navmesh := true

## The district this scene shows.
var district: DistrictGen.District
## The region holding the baked navigation mesh.
var navigation_region: NavigationRegion3D

var _root: Node3D
# Counts the builds, so a bake that finishes after the district was built again is thrown away.
var _build_count := 0
var _lot_nodes: Dictionary[int, Node3D] = {}


func _ready() -> void:
	navigation_region = get_node_or_null("Navigation")
	if navigation_region == null:
		navigation_region = NavigationRegion3D.new()
		navigation_region.name = "Navigation"
		add_child(navigation_region)
	build(DistrictGen.generate(district_seed))


## Replaces whatever is built with the given district.
func build(new_district: DistrictGen.District) -> void:
	if _root != null:
		remove_child(_root)
		_root.queue_free()
	district = new_district
	_build_count += 1
	# The old district's mesh goes with it.
	if navigation_region != null:
		navigation_region.navigation_mesh = null
	_lot_nodes.clear()
	district.footprints.clear()
	_root = Node3D.new()
	_root.name = "District"
	add_child(_root)

	var sight_layers := (1 << (LAYER_WORLD - 1)) | Sight.SIGHT_BLOCKERS_MASK
	var ground := BuildingKit.Batch.new()
	var roads := BuildingKit.Batch.new()
	_build_ground(ground)
	_build_lane_paint(ground)
	_build_elevated_road(roads)
	_build_tunnel(roads)
	_build_narrow_alley(roads)
	_build_crossing(roads)
	_add_batch(_root, "Ground", ground, 1 << (LAYER_WORLD - 1))
	_add_batch(_root, "Roads", roads, sight_layers)

	var lots := Node3D.new()
	lots.name = "Lots"
	_root.add_child(lots)
	for lot in district.lots:
		var batch := BuildingKit.Batch.new()
		_build_lot(batch, lot)
		_note_footprints(lot, batch.fronts)
		_lot_nodes[lot.id] = _add_batch(lots, "Lot%d_%s" % [lot.id, lot.kind], batch, sight_layers)
		Facades.dress(_lot_nodes[lot.id], batch.fronts, lot.seed)
		if lot.kind == "dock_office":
			DockOffice.dress(_lot_nodes[lot.id], lot.rect)
	_build_boundary()
	_root.add_child(Streetlights.build(district))
	Facades.add_hydrants(_root, Streetlights.plan(district))

	if bake_navmesh:
		_bake_navmesh()


## The node holding one lot's buildings, so a later scene can take the place of the hideout or the dock office.
func lot_node(lot_id: int) -> Node3D:
	return _lot_nodes.get(lot_id)


# ---- ground and roads ----


func _build_ground(batch: BuildingKit.Batch) -> void:
	var size := district.size_m
	var half := size * 0.5
	# One sheet of road surface under everything; pavements and open lots lie on top of it.
	batch.add_quad("wet_asphalt", Vector3(-half, 0.0, district.water_z), Vector3(size, 0.0, 0.0), Vector3(0.0, 0.0, -(district.water_z + half)))
	batch.add_collider(Vector3(0.0, -1.0, 0.0), Vector3(size, 2.0, size))
	batch.add_quad("water", Vector3(-half, -1.2, half), Vector3(size, 0.0, 0.0), Vector3(0.0, 0.0, district.water_z - half))
	batch.add_solid("concrete", Vector3(0.0, -0.25, district.water_z + 0.3), Vector3(size, 2.5, 0.6))
	for lot in district.lots:
		var pad: Rect2 = lot.pad
		var centre := pad.get_center()
		if lot.raised:
			batch.add_solid("concrete", Vector3(centre.x, KERB_HEIGHT * 0.5, centre.y), Vector3(pad.size.x, KERB_HEIGHT, pad.size.y))
		elif _OPEN_GROUND.has(lot.kind):
			batch.add_quad(_OPEN_GROUND[lot.kind], Vector3(pad.position.x, 0.02, pad.end.y), Vector3(pad.size.x, 0.0, 0.0), Vector3(0.0, 0.0, -pad.size.y))


# A dashed centre line along every street, clear of the junctions at each end.
func _build_lane_paint(batch: BuildingKit.Batch) -> void:
	var graph := district.graph
	for edge in graph.edges:
		var from := graph.nodes[edge.a]
		var to := graph.nodes[edge.b]
		if edge.kind in ["alley", "garage"] or not is_equal_approx(from.y, to.y):
			continue
		var along := (to - from).normalized()
		var across := Vector3.UP.cross(along) * 0.15
		var length := from.distance_to(to)
		var at := 8.0
		while at + 3.0 < length - 8.0:
			batch.add_quad("lane_paint", from + along * at - across * 0.5 + Vector3(0.0, 0.03, 0.0), along * 3.0, across)
			at += 9.0
	_build_stop_lines(batch)


# A worn line across the incoming side of every road into a junction with lights, where traffic's lane ends.
# Paint only. The junction end of each ramp is level this far out, so every line lies flat at its node's height.
func _build_stop_lines(batch: BuildingKit.Batch) -> void:
	var graph := district.graph
	for node in graph.nodes.size():
		if not TrafficCar.has_light(graph, node):
			continue
		for edge_index in graph.edges_at(node):
			if not TrafficCar.is_drivable(graph, edge_index):
				continue
			var run := graph.nodes[node] - graph.nodes[graph.other_end(edge_index, node)]
			var heading := Vector3(run.x, 0.0, run.z).normalized()
			var right := heading.cross(Vector3.UP)
			var setback := minf(TrafficCar.JUNCTION_SETBACK, graph.edge_length(edge_index) * 0.45)
			var lane_end := graph.nodes[node] - heading * setback + Vector3(0.0, 0.03, 0.0)
			var width: float = graph.edges[edge_index].width * 0.5 - _STOP_LINE_INNER - _STOP_LINE_OUTER
			for stretch in _STOP_LINE_WEAR:
				batch.add_quad("lane_paint", lane_end + right * (_STOP_LINE_INNER + width * stretch.x), right * width * (stretch.y - stretch.x), heading * STOP_LINE_DEPTH)


func _build_elevated_road(batch: BuildingKit.Batch) -> void:
	var graph := district.graph
	for edge in graph.edges:
		if edge.kind != "elevated":
			continue
		var from := graph.nodes[edge.a]
		var to := graph.nodes[edge.b]
		if is_equal_approx(from.y, to.y):
			_build_deck(batch, from, to)
			_build_deck_supports(batch, from, to)
			continue
		# A ramp: it rises between the street crossing at its foot and the deck, and is level for the last
		# few metres so cross traffic passes under it.
		var low := from if from.y < to.y else to
		var high := to if from.y < to.y else from
		var run := Vector3(high.x - low.x, 0.0, high.z - low.z).normalized()
		var foot := low + run * RAMP_FOOT_M
		var top := high - run * RAMP_TOP_M
		batch.add_ramp("wet_asphalt", "concrete", foot, top, DECK_WIDTH)
		_build_barriers(batch, foot, top)
		_build_deck(batch, top, high)


# A level stretch of deck, with the road surface on top and a barrier down each side.
func _build_deck(batch: BuildingKit.Batch, from: Vector3, to: Vector3) -> void:
	var basis := _basis_along(to - from)
	var centre := (from + to) * 0.5 - Vector3(0.0, DECK_THICKNESS * 0.5, 0.0)
	var size := Vector3(DECK_WIDTH, DECK_THICKNESS, from.distance_to(to))
	batch.add_box("concrete", centre, size, BuildingKit.FACE_SIDES | BuildingKit.FACE_BOTTOM, basis)
	batch.add_box("wet_asphalt", centre, size, BuildingKit.FACE_TOP, basis)
	batch.add_collider(centre, size, basis)
	_build_barriers(batch, from, to)


func _build_barriers(batch: BuildingKit.Batch, from: Vector3, to: Vector3) -> void:
	var basis := _basis_along(to - from)
	var middle := (from + to) * 0.5 + basis.y * 0.5
	for side: float in [-1.0, 1.0]:
		batch.add_solid("concrete", middle + basis.x * side * (DECK_WIDTH * 0.5 - 0.2), Vector3(0.4, 1.0, from.distance_to(to)), BuildingKit.FACE_SIDES | BuildingKit.FACE_TOP, basis)


# Pairs of pillars under a stretch of deck, one on each pavement of the street below, joined by a beam.
# None stands near a junction or an alley mouth.
func _build_deck_supports(batch: BuildingKit.Batch, from: Vector3, to: Vector3) -> void:
	var graph := district.graph
	var basis := _basis_along(to - from)
	var underside := from.y - DECK_THICKNESS
	var length := from.distance_to(to)
	var spans := maxi(int(length / 22.0), 1)
	for i in range(1, spans):
		var at := from + basis.z * (length * i / spans)
		var clear := true
		for node in graph.nodes:
			if node.y < 1.0 and Vector2(node.x - at.x, node.z - at.z).length() < 8.0:
				clear = false
				break
		if not clear:
			continue
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(at.x, underside * 0.5, at.z) + basis.x * side * (DECK_WIDTH * 0.5 - 0.45)
			batch.add_solid("concrete", foot, Vector3(0.9, underside, 0.9), BuildingKit.FACE_SIDES, basis)
		batch.add_box("concrete", Vector3(at.x, underside - 0.4, at.z), Vector3(DECK_WIDTH, 0.8, 0.9), BuildingKit.FACE_ALL, basis)


# The tunnel is the avenue between the two halves of the yard embankment, with a roof across.
func _build_tunnel(batch: BuildingKit.Batch) -> void:
	var rect: Rect2 = district.features.tunnel.rect
	var centre := rect.get_center()
	# The roof is let into the embankment on both sides and sits a hair under its top, so no light gets
	# through the joins and the two tops do not flicker against each other.
	var thickness := YARD_HEIGHT - TUNNEL_CLEARANCE - 0.02
	batch.add_solid("concrete", Vector3(centre.x, TUNNEL_CLEARANCE + thickness * 0.5, centre.y), Vector3(rect.size.x + 1.0, thickness, rect.size.y), BuildingKit.FACE_ALL)


# Brick piers at each mouth of the narrow alley close it down to NARROW_ALLEY_WIDTH.
func _build_narrow_alley(batch: BuildingKit.Batch) -> void:
	var rect: Rect2 = district.features.narrow_alley.rect
	var centre := rect.get_center()
	var pier := Vector3(DistrictGen.SIDEWALK, 3.0, (rect.size.y - NARROW_ALLEY_WIDTH) * 0.5)
	for x: float in [rect.position.x + pier.x * 0.5, rect.end.x - pier.x * 0.5]:
		for side: float in [-1.0, 1.0]:
			var z := centre.y + side * (NARROW_ALLEY_WIDTH * 0.5 + pier.z * 0.5)
			batch.add_solid("brick", Vector3(x, pier.y * 0.5, z), pier)


# The freight spur: a track from a portal in the yard embankment, across the street, into the sidings, where
# it ends at a buffer. Two posts mark the crossing; the gate itself belongs to the crossing timer.
func _build_crossing(batch: BuildingKit.Batch) -> void:
	var graph := district.graph
	var crossing: Dictionary = district.features.crossing
	var from: Vector3 = crossing.track[0]
	var to: Vector3 = crossing.track[1]
	BuildingKit.track(batch, from, to)
	batch.add_quad("void", from + Vector3(-2.5, 0.0, 0.03), Vector3(5.0, 0.0, 0.0), Vector3(0.0, 4.2, 0.0))
	batch.add_solid("concrete", to + Vector3(0.0, 0.6, 0.6), Vector3(3.0, 1.2, 1.2))
	var rng := Rng.new(district.seed_value)
	BuildingKit.boxcar(batch, to + Vector3(0.0, 0.0, -9.0), Vector3(0.0, 0.0, 1.0), rng)
	var street_half: float = graph.edges[crossing.edge].width * 0.5
	var middle: Vector3 = crossing.position
	for corner: Vector3 in [Vector3(-2.6, 0.0, -1.0), Vector3(2.6, 0.0, 1.0)]:
		var foot := middle + Vector3(corner.x, 0.0, corner.z * (street_half + 0.8))
		batch.add_solid("painted_metal", foot + Vector3(0.0, 1.8, 0.0), Vector3(0.25, 3.6, 0.25))


# Unseen walls keep everything inside the district, and out of the water.
func _build_boundary() -> void:
	var size := district.size_m
	var half := size * 0.5
	var batch := BuildingKit.Batch.new()
	var height := 80.0
	batch.add_collider(Vector3(-half - 1.0, height * 0.5, 0.0), Vector3(2.0, height, size))
	batch.add_collider(Vector3(half + 1.0, height * 0.5, 0.0), Vector3(2.0, height, size))
	batch.add_collider(Vector3(0.0, height * 0.5, -half - 1.0), Vector3(size, height, 2.0))
	batch.add_collider(Vector3(0.0, height * 0.5, district.water_z + 1.6), Vector3(size, height, 2.0))
	var body := batch.build_body(1 << (LAYER_WORLD - 1))
	body.name = "Boundary"
	_root.add_child(body)


# ---- lots ----


func _build_lot(batch: BuildingKit.Batch, lot: Dictionary) -> void:
	var graph := district.graph
	var features := district.features
	var rng := Rng.new(lot.seed)
	match lot.kind:
		"shops_flats", "warehouse", "backdrop":
			BuildingKit.fill_lot(batch, lot.rect, lot.kind, rng)
		"garage":
			var doors: Array[Vector3] = []
			for exit_node: int in features.garage.exits:
				doors.append(graph.nodes[exit_node])
			BuildingKit.garage(batch, lot.rect, doors)
		"hideout":
			BuildingKit.landmark(batch, lot.rect, "brick", features.hideout.door, features.hideout.facing, 5.0, rng)
		"dock_office":
			DockOffice.build(batch, lot.rect, rng)
		"rail_yard":
			_build_yard(batch, lot.rect, rng)
		"quay":
			_build_quay(batch, lot.rect, rng)


func _note_footprints(lot: Dictionary, fronts: Array) -> void:
	if lot.kind in ["garage", "hideout", "dock_office"]:
		district.footprints.append(lot.rect)
	for front: Dictionary in fronts:
		if not district.footprints.has(front.plot):
			district.footprints.append(front.plot)


# One half of the rail yard: an embankment with tracks along the top and a few wagons standing on them.
func _build_yard(batch: BuildingKit.Batch, rect: Rect2, rng: Rng) -> void:
	var centre := rect.get_center()
	batch.add_solid("concrete", Vector3(centre.x, YARD_HEIGHT * 0.5, centre.y), Vector3(rect.size.x, YARD_HEIGHT, rect.size.y), BuildingKit.FACE_SIDES)
	batch.add_quad("ballast", Vector3(rect.position.x, YARD_HEIGHT, rect.end.y), Vector3(rect.size.x, 0.0, 0.0), Vector3(0.0, 0.0, -rect.size.y))
	var tracks := int(rect.size.y / 9.0)
	for i in tracks:
		var z := rect.position.y + rect.size.y * (i + 0.5) / tracks
		var from := Vector3(rect.position.x + 2.0, YARD_HEIGHT, z)
		BuildingKit.track(batch, from, Vector3(rect.end.x - 2.0, YARD_HEIGHT, z))
		# About half the tracks hold a rake of wagons, coupled end to end.
		if rng.randf() < 0.5:
			continue
		var wagons := rng.randi_range(2, 6)
		var at := 10.0 + rng.randf() * maxf(rect.size.x - 24.0 - wagons * 14.5, 0.0)
		for wagon in wagons:
			if at > rect.size.x - 12.0:
				break
			BuildingKit.boxcar(batch, from + Vector3(at, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), rng)
			at += 14.5


# The quay apron: container stacks in two rows along the water's edge, and cranes over them. The north half
# of the apron, where the dock office stands, is left open.
func _build_quay(batch: BuildingKit.Batch, rect: Rect2, rng: Rng) -> void:
	for row_z: float in [rect.end.y - 8.0, rect.end.y - 14.0]:
		var x := rect.position.x + 12.0
		while x < rect.end.x - 12.0:
			if rng.randf() < 0.6:
				BuildingKit.container_stack(batch, Vector3(x, 0.0, row_z), rng.randi_range(1, 3), rng)
			x += BuildingKit.CONTAINER_SIZE.x + 1.3
	for i in 3:
		BuildingKit.crane(batch, Vector3(lerpf(rect.position.x, rect.end.x, (i + 0.5) / 3.0), 0.0, rect.end.y - 11.0))


# ---- helpers ----


# A basis whose z axis runs along `direction` and whose y axis is as near to up as that allows.
func _basis_along(direction: Vector3) -> Basis:
	var z := direction.normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Basis(x, z.cross(x), z)


# Bakes a batch into a node holding its mesh and its static body, and returns the node.
func _add_batch(parent: Node, node_name: String, batch: BuildingKit.Batch, collision_layer: int) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	parent.add_child(node)
	var mesh := batch.build_mesh()
	if mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "Mesh"
		instance.mesh = mesh
		node.add_child(instance)
	var body := batch.build_body(collision_layer)
	if body != null:
		body.name = "Body"
		body.add_to_group(NAV_SOURCE_GROUP)
		node.add_child(body)
	return node


# People on foot can walk anywhere on the ground that is not inside a building: streets, pavements, alleys,
# the garage, the tunnel and the elevated road.
func _bake_navmesh() -> void:
	var half := district.size_m * 0.5
	var mesh := NavigationMesh.new()
	mesh.cell_size = NAV_CELL_SIZE
	mesh.cell_height = NAV_CELL_HEIGHT
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.25
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	mesh.geometry_source_group_name = NAV_SOURCE_GROUP
	mesh.filter_baking_aabb = AABB(Vector3(-half, -1.0, -half), Vector3(district.size_m, NAV_CEILING + 1.0, district.water_z + half))
	# Reading the colliders has to happen here, on the main thread, and is quick. Turning them into a mesh
	# is the slow part (about 0.6 s), and is done on a thread of the navigation server's.
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, source, _on_navmesh_baked.bind(mesh, _build_count))


func _on_navmesh_baked(mesh: NavigationMesh, build_id: int) -> void:
	if build_id != _build_count or not is_inside_tree():
		return
	navigation_region.navigation_mesh = mesh
	navmesh_baked.emit()


## True once the navigation mesh for the district now built is in place.
func is_navmesh_baked() -> bool:
	return navigation_region != null and navigation_region.navigation_mesh != null
