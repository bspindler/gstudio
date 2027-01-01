class_name Streetlights
extends RefCounted
## The district's lamps: sodium streetlights down both pavements of every street and along the elevated road,
## lamps strung over the alleys, strip lamps under the tunnel roof and the garage ceiling, and floodlight masts on
## the quay and round the rail yard.
##
## plan() says where each lamp goes and build() makes them: one mesh of posts with one body that makes them
## solid, the glowing heads, and an OmniLight3D for each lamp in the GROUP group. A post stops a car, but it
## is too thin to hide anything: its body is on the world layer only, not Sight's sight-blocker layer, and the
## chase camera looks past it. The lights are built without shadows; the look (see
## src/look/night_rain.gd) shadows the nearest ones, up to the quality preset's limit.

## Every lamp's OmniLight3D is in this group.
const GROUP := &"streetlights"

## No lamp post stands this near a junction, measured along the street.
const JUNCTION_CLEARANCE_M := 14.0
## Lamps on one stretch of street are at most this far apart, and alternate between its two pavements.
const SPACING_M := 28.0

## What each kind of lamp is: how high its head is, how far its arm reaches over the road, its colour, and
## the reach and strength of its light.
const KINDS := {
	"street": {"height": 8.5, "arm": 1.8, "color": Color(1.0, 0.62, 0.28), "range": 34.0, "energy": 8.0},
	"deck": {"height": 7.0, "arm": 1.4, "color": Color(1.0, 0.62, 0.28), "range": 30.0, "energy": 7.0},
	"alley": {"height": 0.0, "arm": 0.0, "color": Color(1.0, 0.72, 0.42), "range": 16.0, "energy": 3.0},
	"tunnel": {"height": 0.0, "arm": 0.0, "color": Color(0.78, 0.9, 1.0), "range": 18.0, "energy": 3.0},
	"mast": {"height": 18.0, "arm": 0.0, "color": Color(0.82, 0.9, 1.0), "range": 60.0, "energy": 10.0},
	"garage": {"height": 0.0, "arm": 0.0, "color": Color(0.7, 0.85, 1.0), "range": 12.0, "energy": 1.8},
}

const _POST := 0.22
const _HEAD := Vector3(0.9, 0.14, 0.34)
const _ROOF_LAMP_DROP := 0.25
# Garage lamps stand this far apart along a drive, and none this near the wall it runs to.
const _GARAGE_SPACING_M := 18.0
const _GARAGE_WALL_CLEARANCE_M := 6.0
const _ALLEY_LAMP_HEIGHT_M := 5.0
# No alley lamp hangs this near an end of its alley.
const _ALLEY_END_CLEARANCE_M := 8.0
const _MAST_SPACING_M := 75.0
# Masts stand this far inside the edge of the rail yard: clear of the nearest track.
const _YARD_MAST_INSET_M := 1.2


## Where every lamp goes. Each is { kind, foot: Vector3, lamp: Vector3, along: Vector3 }: `foot` is where its
## post meets the ground (for a tunnel lamp, the point on the roof it hangs from), `lamp` is its head, and
## `along` is the direction of the road it lights. The same district always gives the same list.
static func plan(district: DistrictGen.District) -> Array[Dictionary]:
	var lamps: Array[Dictionary] = []
	var graph := district.graph
	var tunnel_roof: Rect2 = district.features.tunnel.rect
	for edge in graph.edges:
		var from := graph.nodes[edge.a]
		var to := graph.nodes[edge.b]
		if not is_equal_approx(from.y, to.y):
			continue  # a ramp
		var half_width: float = edge.width * 0.5
		match edge.kind:
			"street":
				# The post stands on the pavement, just behind the kerb.
				_along_edge(lamps, "street", from, to, half_width + 0.6)
			"elevated":
				# The post stands on the barrier at the deck's edge.
				_along_edge(lamps, "deck", from, to, Harbor.DECK_WIDTH * 0.5 - 0.2, 1.0)
			"tunnel":
				_under_roof(lamps, from, to, tunnel_roof)
			"alley":
				_over_alley(lamps, from, to)
	for lot in district.lots:
		var rect: Rect2 = lot.rect
		match lot.kind:
			"garage":
				_in_garage(lamps, rect)
			"quay":
				# One row along the landward side of the apron, clear of the container stacks.
				_mast_row(lamps, Vector3(rect.position.x, 0.0, rect.end.y - 24.0), rect.size.x)
			"rail_yard":
				# A row down each long edge of the embankment, outside the tracks.
				for z: float in [rect.position.y + _YARD_MAST_INSET_M, rect.end.y - _YARD_MAST_INSET_M]:
					_mast_row(lamps, Vector3(rect.position.x, Harbor.YARD_HEIGHT, z), rect.size.x)
	return lamps


## The lamps as a node: "Posts" (their mesh), "PostsBody" (what makes them solid), a "Heads_<kind>" for each
## kind of glowing head, and the lights.
static func build(district: DistrictGen.District) -> Node3D:
	var lamps := plan(district)
	var root := Node3D.new()
	root.name = "Streetlights"

	var posts := BuildingKit.Batch.new()
	var heads: Dictionary[String, Array] = {}
	for lamp in lamps:
		var kind: Dictionary = KINDS[lamp.kind]
		var foot: Vector3 = lamp.foot
		var head: Vector3 = lamp.lamp
		var basis := _basis_facing(head - foot, lamp.along)
		if kind.height > 0.0:
			posts.add_solid("painted_metal", foot + Vector3(0.0, kind.height * 0.5, 0.0), Vector3(_POST, kind.height, _POST), BuildingKit.FACE_SIDES)
			if kind.arm > 0.0:
				var reach := Vector3(head.x - foot.x, 0.0, head.z - foot.z)
				posts.add_box("painted_metal", foot + reach * 0.5 + Vector3(0.0, kind.height + 0.1, 0.0), Vector3(reach.length(), 0.12, 0.12), BuildingKit.FACE_ALL, basis)
		if not heads.has(lamp.kind):
			heads[lamp.kind] = []
		heads[lamp.kind].append(Transform3D(basis, head))

		var light := OmniLight3D.new()
		light.position = head - Vector3(0.0, 0.35, 0.0)
		light.light_color = kind.color
		light.light_energy = kind.energy
		light.omni_range = kind.range
		light.omni_attenuation = 1.4
		light.light_volumetric_fog_energy = 3.0
		light.shadow_bias = 0.08
		# Two shadow pictures for each lamp and not a cube's six: a third of the drawing whenever a car
		# passes under it.
		light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		light.add_to_group(GROUP)
		root.add_child(light)

	var post_mesh := posts.build_mesh()
	if post_mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "Posts"
		instance.mesh = post_mesh
		root.add_child(instance)
	var post_body := posts.build_body(1 << (Harbor.LAYER_WORLD - 1))
	if post_body != null:
		post_body.name = "PostsBody"
		post_body.add_to_group(CameraRig.SEES_PAST_GROUP)
		root.add_child(post_body)
	for kind_name: String in heads:
		root.add_child(_heads(kind_name, heads[kind_name]))
	return root


# Lamps down one level stretch of road, alternating sides, `offset` metres from its middle line. With
# `first_side` every lamp is on that side.
static func _along_edge(lamps: Array[Dictionary], kind: String, from: Vector3, to: Vector3, offset: float, first_side: float = 0.0) -> void:
	var length := from.distance_to(to)
	var usable := length - JUNCTION_CLEARANCE_M * 2.0
	if usable < 0.0:
		return
	var along := (to - from) / length
	var across := Vector3.UP.cross(along)
	var count := int(ceil(usable / SPACING_M)) + 1
	var spec: Dictionary = KINDS[kind]
	for i in count:
		var at := JUNCTION_CLEARANCE_M + (usable * i / (count - 1) if count > 1 else usable * 0.5)
		var side := first_side
		if side == 0.0:
			side = 1.0 if i % 2 == 0 else -1.0
		var foot := from + along * at + across * side * offset
		lamps.append({
			"kind": kind,
			"foot": foot,
			"lamp": foot + Vector3(0.0, spec.height, 0.0) - across * side * spec.arm,
			"along": along,
		})


# Lamps strung across an alley between its walls, over its middle line. An alley is too narrow for posts.
static func _over_alley(lamps: Array[Dictionary], from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	var usable := length - _ALLEY_END_CLEARANCE_M * 2.0
	if usable < 0.0:
		return
	var along := (to - from) / length
	var count := int(ceil(usable / SPACING_M)) + 1
	for i in count:
		var at := _ALLEY_END_CLEARANCE_M + (usable * i / (count - 1) if count > 1 else usable * 0.5)
		var hang := from + along * at + Vector3(0.0, _ALLEY_LAMP_HEIGHT_M, 0.0)
		lamps.append({"kind": "alley", "foot": hang, "lamp": hang, "along": along})


# Strip lamps hung under the tunnel roof, down the middle of the road.
static func _under_roof(lamps: Array[Dictionary], from: Vector3, to: Vector3, roof: Rect2) -> void:
	var length := from.distance_to(to)
	var along := (to - from) / length
	var count := int(length / 16.0)
	for i in count:
		var at := from + along * (length * (i + 0.5) / count)
		if not roof.grow(-2.0).has_point(Vector2(at.x, at.z)):
			continue
		var hang := Vector3(at.x, Harbor.TUNNEL_CLEARANCE, at.z)
		lamps.append({"kind": "tunnel", "foot": hang, "lamp": hang - Vector3(0.0, _ROOF_LAMP_DROP, 0.0), "along": along})


# Strip lamps under the garage ceiling, along the two drives through its middle. The drives cross half a
# spacing from the nearest lamps, and there are dark bays from each lamp to the next.
static func _in_garage(lamps: Array[Dictionary], plot: Rect2) -> void:
	var centre := plot.get_center()
	for along: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var half := (plot.size.x if along.x > 0.0 else plot.size.y) * 0.5
		var out := _GARAGE_SPACING_M * 0.5
		while out <= half - _GARAGE_WALL_CLEARANCE_M:
			for side: float in [-1.0, 1.0]:
				var hang := Vector3(centre.x, BuildingKit.GARAGE_CLEARANCE, centre.y) + along * out * side
				lamps.append({"kind": "garage", "foot": hang, "lamp": hang - Vector3(0.0, _ROOF_LAMP_DROP, 0.0), "along": along})
			out += _GARAGE_SPACING_M


# Floodlight masts in a row running east from `start` for `length` metres.
static func _mast_row(lamps: Array[Dictionary], start: Vector3, length: float) -> void:
	var count := maxi(int(length / _MAST_SPACING_M), 1)
	var spec: Dictionary = KINDS.mast
	for i in count:
		var foot := start + Vector3(length * (i + 0.5) / count, 0.0, 0.0)
		lamps.append({"kind": "mast", "foot": foot, "lamp": foot + Vector3(0.0, spec.height, 0.0), "along": Vector3.RIGHT})


# The glowing heads of one kind of lamp. They cast no shadow: each has its light just beneath it.
static func _heads(kind_name: String, transforms: Array) -> MultiMeshInstance3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = KINDS[kind_name].color
	glow.emission_energy_multiplier = 9.0
	var head := BoxMesh.new()
	head.size = _HEAD * (3.0 if kind_name == "mast" else 1.0)
	head.material = glow
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = head
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Heads_%s" % kind_name
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# A level basis whose x axis runs along the lamp's arm (or across the road, for a lamp with no arm).
static func _basis_facing(arm: Vector3, along: Vector3) -> Basis:
	var x := Vector3(arm.x, 0.0, arm.z)
	if x.length() < 0.01:
		x = Vector3.UP.cross(along)
	x = x.normalized()
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))
