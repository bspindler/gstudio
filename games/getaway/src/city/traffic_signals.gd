class_name TrafficSignals
extends Node3D
## The traffic lights the player sees: at every junction with lights, a signal head on a pole for each road
## into it. A head stands on the right-hand pavement beside its road's stop line and faces the cars coming
## up that road.
##
## The heads show TrafficCar's timetable (TrafficCar.light_in_cycle) on the game clock, which is the one
## traffic obeys, so what a head shows is always what the cars facing it are doing.
##
## Harbor has over two hundred heads, so they are drawn as three things and not as hundreds of nodes: one
## mesh of every pole and housing, one MultiMesh of every lamp (a lamp's colour is its instance colour),
## and, on the High preset only, a few lights that sit at the heads nearest `glow_focus` and take their
## lit lamps' colours.
##
## The lamps' places and colours are kept in `_lamp_data`, in the MultiMesh's own buffer layout, and handed
## to the MultiMesh whole whenever a lamp changes. That array is what is drawn, and it is what Head reads.

const POLE_HEIGHT := 3.6
## How far behind the stop line, and how far outside the edge of the road, a pole stands. Where the road
## has no pavement (the tunnel, the elevated road) it stands this far inside the edge instead.
const BEHIND_LINE := 0.6
const KERB_OUTSET := 0.8
const EDGE_INSET := 0.3
## Physics ticks between looks at the clock. The lights change on whole seconds; this is quick enough.
const REFRESH_EVERY_TICKS := 6
## The lamp colours, in TrafficCar.Light order: red, amber, green.
const LAMP_COLORS: Array[Color] = [Color(1.0, 0.1, 0.06), Color(1.0, 0.6, 0.05), Color(0.1, 1.0, 0.35)]
const DARK_LAMP := Color(0.04, 0.04, 0.04)
## A lit lamp is drawn this many times brighter than its colour, so it blooms.
const LIT_BRIGHTNESS := 3.0
## How many heads cast light on the road at once, on High. They are the ones nearest `glow_focus`.
const GLOW_LIGHTS := 16

const _HOUSING := Vector3(0.36, 1.02, 0.26)
const _LAMP_SPACING := 0.31
const _LAMP_RADIUS := 0.115
const _LAMPS_PER_HEAD := 3
## Floats for each lamp in a MultiMesh buffer with 3D transforms and colours: twelve of transform (three
## rows of basis and origin), then red, green, blue and alpha.
const _FLOATS_PER_LAMP := 16
const _ORIGIN_AT: Array[int] = [3, 7, 11]
const _COLOR_AT := 12


## One signal head. It is a record, not a node: the head is drawn by its owner's meshes.
class Head:
	extends RefCounted
	## The junction it stands at and the node its road comes from.
	var node: int
	var from_node: int
	## How many roads take turns at the junction, and which turn this head's road has.
	var roads: int
	var turn: int
	## Where its pole meets the ground. Its -z looks back down the road, at the cars coming.
	var transform: Transform3D
	var _owner: TrafficSignals
	var _index: int
	var _showing := -1


	## Which lamp is lit, read from the lamps as they are drawn: a TrafficCar.Light, or -1 unless exactly
	## one of the three is lit and it is lit in its own colour.
	func lit_lamp() -> int:
		var lit := -1
		for i in TrafficSignals._LAMPS_PER_HEAD:
			var colour := _owner._lamp_color(_index * TrafficSignals._LAMPS_PER_HEAD + i)
			if colour.is_equal_approx(TrafficSignals.DARK_LAMP):
				continue
			if lit >= 0 or not colour.is_equal_approx(TrafficSignals.lit_color(i)):
				return -1
			lit = i
		return lit


	## Where lamp `light` (a TrafficCar.Light) is drawn.
	func lamp_position(light: int) -> Vector3:
		var at := (_index * TrafficSignals._LAMPS_PER_HEAD + light) * TrafficSignals._FLOATS_PER_LAMP
		var data := _owner._lamp_data
		var origin := Vector3(data[at + TrafficSignals._ORIGIN_AT[0]], data[at + TrafficSignals._ORIGIN_AT[1]], data[at + TrafficSignals._ORIGIN_AT[2]])
		return _owner._lamps.global_transform * origin


	## The light this head is casting on the road, or null: only the heads nearest the focus have one, and
	## only on High.
	func glow() -> OmniLight3D:
		return _owner._glow_of.get(self)


## The heads nearest this point are the ones that cast light, on High. Set it to where the player is.
var glow_focus := Vector3.ZERO

var _clock: Clock
var _heads: Array[Head] = []
var _lamps: MultiMeshInstance3D
var _lamp_data := PackedFloat32Array()
var _glows: Array[OmniLight3D] = []
## Head -> the glow light now at it.
var _glow_of := {}
var _glows_placed_at := Vector3.INF
var _ticks_to_refresh := 0


## The colour lamp `light` (a TrafficCar.Light) is drawn in when lit.
static func lit_color(light: int) -> Color:
	var colour := LAMP_COLORS[light]
	return Color(colour.r * LIT_BRIGHTNESS, colour.g * LIT_BRIGHTNESS, colour.b * LIT_BRIGHTNESS)


## Builds a head for every road into every junction of `graph` that has lights. `preset` is Settings.preset;
## only "High" gets the glow lights.
func setup(graph: RoadGraph, game_clock: Clock, preset: String) -> void:
	_clock = game_clock
	name = "TrafficSignals"
	# Nothing here moves between ticks, so none of it needs interpolating.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for node in graph.nodes.size():
		if not TrafficCar.has_light(graph, node):
			continue
		var approaches: Array[int] = []
		for edge_index in graph.edges_at(node):
			if TrafficCar.is_drivable(graph, edge_index):
				approaches.append(edge_index)
		for turn in approaches.size():
			var edge := graph.edges[approaches[turn]]
			var head := Head.new()
			head.node = node
			head.from_node = graph.other_end(approaches[turn], node)
			head.roads = approaches.size()
			head.turn = turn
			head._owner = self
			head._index = _heads.size()
			# The way cars on this road drive, on the flat, and their right.
			var run := graph.nodes[node] - graph.nodes[head.from_node]
			var heading := Vector3(run.x, 0.0, run.z).normalized()
			var right := heading.cross(Vector3.UP)
			var outset: float = edge.width * 0.5 + KERB_OUTSET
			if edge.kind == "tunnel":
				outset = edge.width * 0.5 - EDGE_INSET
			elif edge.kind == "elevated":
				outset = Harbor.DECK_WIDTH * 0.5 - EDGE_INSET
			var foot := graph.nodes[node] - heading * (TrafficCar.JUNCTION_SETBACK + BEHIND_LINE) + right * outset
			head.transform = Transform3D(Basis.looking_at(-heading), foot)
			_heads.append(head)
	_build_poles()
	_build_lamps()
	if preset == "High":
		_build_glows()
	refresh()


func heads() -> Array[Head]:
	return _heads.duplicate()


## Sets every head to what the timetable says now, and moves the glow lights to the heads nearest the focus.
func refresh() -> void:
	if _clock == null:
		return
	var now := _clock.now()
	var changed := false
	for head in _heads:
		var state: int = TrafficCar.light_in_cycle(head.node, head.roads, head.turn, now)
		if state == head._showing:
			continue
		head._showing = state
		changed = true
		for i in _LAMPS_PER_HEAD:
			_set_lamp_color(head._index * _LAMPS_PER_HEAD + i, lit_color(i) if i == state else DARK_LAMP)
	if changed:
		_lamps.multimesh.buffer = _lamp_data
	_place_glows()


func _lamp_color(lamp: int) -> Color:
	var at := lamp * _FLOATS_PER_LAMP + _COLOR_AT
	return Color(_lamp_data[at], _lamp_data[at + 1], _lamp_data[at + 2], _lamp_data[at + 3])


func _set_lamp_color(lamp: int, colour: Color) -> void:
	var at := lamp * _FLOATS_PER_LAMP + _COLOR_AT
	_lamp_data[at] = colour.r
	_lamp_data[at + 1] = colour.g
	_lamp_data[at + 2] = colour.b
	_lamp_data[at + 3] = colour.a


func _physics_process(_delta: float) -> void:
	_ticks_to_refresh -= 1
	if _ticks_to_refresh <= 0:
		_ticks_to_refresh = REFRESH_EVERY_TICKS
		refresh()


# The middle of the housing, in a head's own space.
func _housing_centre() -> Vector3:
	return Vector3(0.0, POLE_HEIGHT - _HOUSING.y * 0.5, -_HOUSING.z * 0.5)


# Every pole and housing, as one mesh.
func _build_poles() -> void:
	if _heads.is_empty():
		return
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.09, 0.1, 0.1)
	metal.roughness = 0.6
	metal.metallic = 0.5
	var pole := BoxMesh.new()
	pole.size = Vector3(0.14, POLE_HEIGHT, 0.14)
	var housing := BoxMesh.new()
	housing.size = _HOUSING
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for head in _heads:
		surface.append_from(pole, 0, head.transform * Transform3D(Basis.IDENTITY, Vector3(0.0, POLE_HEIGHT * 0.5, 0.0)))
		surface.append_from(housing, 0, head.transform * Transform3D(Basis.IDENTITY, _housing_centre()))
	surface.set_material(metal)
	var poles := MeshInstance3D.new()
	poles.name = "Poles"
	poles.mesh = surface.commit()
	# One mesh the size of the district is inside every shadowed light's reach, and would be drawn into
	# every shadow map: 2.5 ms a frame, measured, for the shadows of poles a hand's width across.
	poles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(poles)


# Every lamp, as one MultiMesh: three to a head, red on top. A lamp is drawn in its instance colour, unlit
# by the scene, so a lit one shows at night as bright as it is.
func _build_lamps() -> void:
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.vertex_color_use_as_albedo = true
	var lamp := SphereMesh.new()
	lamp.radius = _LAMP_RADIUS
	lamp.height = _LAMP_RADIUS * 2.0
	lamp.radial_segments = 12
	lamp.rings = 6
	lamp.material = glass
	var all := MultiMesh.new()
	all.transform_format = MultiMesh.TRANSFORM_3D
	all.use_colors = true
	all.mesh = lamp
	all.instance_count = _heads.size() * _LAMPS_PER_HEAD
	_lamp_data.resize(all.instance_count * _FLOATS_PER_LAMP)
	for head in _heads:
		for i in _LAMPS_PER_HEAD:
			var lamp_at := _housing_centre() + Vector3(0.0, (1 - i) * _LAMP_SPACING, -_HOUSING.z * 0.5)
			var placed := head.transform * Transform3D(Basis.IDENTITY, lamp_at)
			var index := head._index * _LAMPS_PER_HEAD + i
			var at := index * _FLOATS_PER_LAMP
			for row in 3:
				_lamp_data[at + row * 4] = placed.basis.x[row]
				_lamp_data[at + row * 4 + 1] = placed.basis.y[row]
				_lamp_data[at + row * 4 + 2] = placed.basis.z[row]
				_lamp_data[at + _ORIGIN_AT[row]] = placed.origin[row]
			_set_lamp_color(index, DARK_LAMP)
	all.buffer = _lamp_data
	_lamps = MultiMeshInstance3D.new()
	_lamps.name = "Lamps"
	_lamps.multimesh = all
	_lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The lamps change colour all the time, so they are no part of the still scene the global illumination
	# is worked out from.
	_lamps.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	add_child(_lamps)


func _build_glows() -> void:
	for i in mini(GLOW_LIGHTS, _heads.size()):
		var glow := OmniLight3D.new()
		glow.name = "Glow%d" % i
		glow.light_energy = 1.5
		glow.omni_range = 7.0
		glow.shadow_enabled = false
		add_child(glow)
		_glows.append(glow)


# Puts the glow lights at the heads nearest the focus, each in its head's lit colour. The choice of heads
# is only made again when the focus has moved a few metres.
func _place_glows() -> void:
	if _glows.is_empty():
		return
	if _glows_placed_at.distance_to(glow_focus) > 5.0:
		_glows_placed_at = glow_focus
		var nearest := _heads.duplicate()
		nearest.sort_custom(func(a: Head, b: Head) -> bool:
			return a.transform.origin.distance_squared_to(glow_focus) < b.transform.origin.distance_squared_to(glow_focus))
		_glow_of.clear()
		for i in _glows.size():
			_glow_of[nearest[i]] = _glows[i]
	for head: Head in _glow_of:
		var glow: OmniLight3D = _glow_of[head]
		var lamp := _housing_centre() + Vector3(0.0, (1 - head._showing) * _LAMP_SPACING, -_HOUSING.z * 0.5 - 0.3)
		glow.position = head.transform * lamp
		glow.light_color = LAMP_COLORS[head._showing]
