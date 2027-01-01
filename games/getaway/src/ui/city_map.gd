class_name CityMap
extends Control
## The district drawn from above: its buildings, its roads with the ways out of sight picked out, and who and
## what is where. One of these is the small map in the corner, which turns so that the way the player faces is
## up (`turning`); another is the full map, with north up and the whole district on it.
##
## The ground is drawn once, in metres, and then only moved about. The marks over it are drawn each time
## refresh() is called.

const GROUND_COLOUR := Color(0.05, 0.06, 0.075)
const WATER_COLOUR := Color(0.05, 0.1, 0.16)
const LOT_COLOUR := Color(0.12, 0.13, 0.15)
const ROAD_COLOURS := {
	"street": Color(0.47, 0.48, 0.5), "crossing": Color(0.47, 0.48, 0.5), "elevated": Color(0.72, 0.66, 0.45),
	"alley": Color(0.3, 0.55, 0.45), "tunnel": Color(0.45, 0.4, 0.75),
}
## The places worth knowing, by their name in District.features: colour and name.
const PLACES := {
	"hideout": [Color(0.3, 0.9, 0.5), "Hideout"],
	"dock_office": [Color(0.95, 0.4, 0.3), "Dock office"],
	"garage": [Color(0.86, 0.86, 0.82), "Parking garage"],
	"tunnel": [Color(0.66, 0.6, 1.0), "Tunnel"],
}
const _PAPER := {
	"ground": Color(0.87, 0.82, 0.7), "water": Color(0.56, 0.68, 0.7), "lot": Color(0.78, 0.72, 0.59),
	"street": Color(0.97, 0.95, 0.88), "crossing": Color(0.97, 0.95, 0.88), "elevated": Color(0.95, 0.78, 0.38),
	"alley": Color(0.36, 0.6, 0.42), "tunnel": Color(0.5, 0.4, 0.68),
}
const ROUTE_COLOUR := Color(0.75, 0.12, 0.1, 0.85)
const PLAYER_COLOUR := Color(1.0, 0.85, 0.35)
const CAR_COLOUR := Color(1.0, 0.85, 0.35, 0.75)
const POLICE_COLOUR := Color(0.35, 0.55, 1.0)
const SEARCH_COLOUR := Color(1.0, 0.35, 0.25)
## Roads narrower than this on the screen are drawn this wide, so an alley still shows on the full map.
const MIN_ROAD_PX := 2.5
const EDGE_MARGIN_PX := 9.0

## Turns with the player and keeps them in the middle. Off, the whole district fits, north up.
var turning := false
## How many metres a turning map shows from side to side.
var span_m := 220.0
## Writes each place's name beside its mark.
var named := false

## Drawn as a printed street map on paper, for the hideout's desk.
var paper := false
var show_player := true
## A way through the streets to ink in.
var route := PackedVector3Array()
## Where a second car is waiting, or null.
var swap_at: Variant = null
## Where the player is being sent, or null. The corner map keeps it on its edge when it is off the map.
var goal: Variant = null

var district: DistrictGen.District
## Where the player is, and the way they face on the ground (x is east, y is south).
var player_at := Vector3.ZERO
var facing := Vector2.UP
## The player's car while they are out of it, or null.
var car_at: Variant = null
## The police the player knows of: where each was last seen.
var police_at: Array[Vector3] = []
## Where the police are looking, or null.
var search: SearchArea

# Not Controls: one whose corner is off the map would not be drawn at all, and the ground's is mid-town.
var _ground: Node2D
var _marks: Node2D


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground = _layer(_draw_ground)
	_marks = _layer(_draw_marks)


func _ready() -> void:
	resized.connect(_on_resized)


func _on_resized() -> void:
	# How wide a narrow road is drawn depends on the size of the map.
	_ground.queue_redraw()
	refresh()


func _layer(draw_it: Callable) -> Node2D:
	var layer := Node2D.new()
	layer.draw.connect(draw_it)
	add_child(layer)
	return layer


func show_district(of: DistrictGen.District) -> void:
	district = of
	_ground.queue_redraw()
	refresh()


## Moves the map to match player_at and the rest. Call it after changing them.
func refresh() -> void:
	if district == null or size.x <= 0.0:
		return
	var turn := -PI * 0.5 - facing.angle() if turning and facing.length() > 0.01 else 0.0
	var centre := Vector2(player_at.x, player_at.z) if turning else Vector2.ZERO
	# A little more of what is ahead than of what is behind.
	var middle := size * (Vector2(0.5, 0.6) if turning else Vector2(0.5, 0.5))
	var zoom := pixels_per_metre()
	_ground.rotation = turn
	_ground.scale = Vector2.ONE * zoom
	_ground.position = middle - centre.rotated(turn) * zoom
	_marks.queue_redraw()


func pixels_per_metre() -> float:
	return size.x / span_m if turning else minf(size.x, size.y) / district.size_m


## Where a place in the world is on this control, in pixels.
func to_px(at: Vector3) -> Vector2:
	return _ground.position + Vector2(at.x, at.z).rotated(_ground.rotation) * _ground.scale.x


## The same, moved to the nearest point just inside the edge when it is off the map.
func to_px_on_map(at: Vector3) -> Vector2:
	var margin := Vector2.ONE * EDGE_MARGIN_PX
	return to_px(at).clamp(margin, size - margin)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _PAPER.ground if paper else GROUND_COLOUR)


func _road_colour(kind: String) -> Color:
	var colours: Dictionary = _PAPER if paper else ROAD_COLOURS
	return colours.get(kind, colours["street"])


# Over the map, so that it shows on the streets: the folds the paper was carried in.
func _draw_folds() -> void:
	for i in range(1, 4):
		var x := size.x * i / 4.0
		_marks.draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.3, 0.25, 0.15, 0.22), 2.0)
		_marks.draw_line(Vector2(x + 2.0, 0.0), Vector2(x + 2.0, size.y), Color(1.0, 1.0, 1.0, 0.25), 2.0)
	_marks.draw_line(Vector2(0.0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Color(0.3, 0.25, 0.15, 0.22), 2.0)


func _draw_ground() -> void:
	if district == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var half := district.size_m * 0.5
	if district.water_z < half:
		_ground.draw_rect(Rect2(-half * 2.0, district.water_z, half * 4.0, half * 2.0), _PAPER.water if paper else WATER_COLOUR)
	for lot in district.lots:
		_ground.draw_rect(lot.rect, _PAPER.lot if paper else LOT_COLOUR)
	# Streets last but one and the high road on top, as they cross.
	for kinds: Array in [["alley"], ["street", "crossing"], ["tunnel"], ["elevated"]]:
		for edge in district.graph.edges:
			if not edge.kind in kinds:
				continue
			var a: Vector3 = district.graph.nodes[edge.a]
			var b: Vector3 = district.graph.nodes[edge.b]
			var from := Vector2(a.x, a.z)
			var to := Vector2(b.x, b.z)
			var wide := maxf(edge.width, MIN_ROAD_PX / pixels_per_metre())
			_ground.draw_line(from, to, _road_colour(edge.kind), wide)
			# Rounds off the corner where two roads meet.
			_ground.draw_circle(from, wide * 0.5, _road_colour(edge.kind))


func _draw_marks() -> void:
	if district == null:
		return
	if paper:
		_draw_folds()
	if route.size() > 1:
		var inked := PackedVector2Array()
		for at in route:
			inked.append(to_px(at))
		_marks.draw_polyline(inked, ROUTE_COLOUR, 5.0, true)
	if search != null:
		var around := to_px(search.center)
		var wide := search.radius * pixels_per_metre()
		_marks.draw_circle(around, wide, Color(SEARCH_COLOUR, 0.16))
		_marks.draw_arc(around, wide, 0.0, TAU, 64, Color(SEARCH_COLOUR, 0.8), 2.0)
	for place: String in PLACES:
		if not district.features.has(place):
			continue
		var at: Vector3 = district.features[place].position
		# The corner map always says which way home is; the rest show only when they are on it.
		var spot := to_px_on_map(at) if place == "hideout" else to_px(at)
		_dot(spot, PLACES[place][0])
		if named:
			_name_place(spot, PLACES[place][1], Color(0.12, 0.11, 0.11) if paper else PLACES[place][0])
	if swap_at != null:
		var spot := to_px_on_map(swap_at)
		_marks.draw_rect(Rect2(spot - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), Color(0.12, 0.11, 0.11))
		_marks.draw_rect(Rect2(spot - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color(0.3, 0.72, 0.78))
		if named:
			_name_place(spot, "Second car", Color(0.12, 0.11, 0.11) if paper else Color(0.3, 0.72, 0.78))
	if goal != null:
		_marks.draw_arc(to_px_on_map(goal), 11.0, 0.0, TAU, 24, PLAYER_COLOUR, 2.5, true)
	if car_at != null:
		var spot := to_px_on_map(car_at)
		_marks.draw_rect(Rect2(spot - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color.BLACK)
		_marks.draw_rect(Rect2(spot - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), CAR_COLOUR)
	for at in police_at:
		_dot(to_px(at), POLICE_COLOUR)
	if show_player:
		_draw_player()


func _name_place(spot: Vector2, text: String, colour: Color) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	# On whichever side of the mark there is room for it.
	var at := spot + Vector2(12.0 if spot.x + wide + 16.0 < size.x else -12.0 - wide, 6.0)
	_marks.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 8, _PAPER.ground if paper else Color.BLACK)
	_marks.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, colour)


func _dot(at: Vector2, colour: Color) -> void:
	_marks.draw_circle(at, 7.0, Color.BLACK)
	_marks.draw_circle(at, 5.5, colour)


# An arrowhead at the player, pointing the way they face.
func _draw_player() -> void:
	var at := to_px(player_at)
	var ahead := facing.normalized().rotated(_ground.rotation) if facing.length() > 0.01 else Vector2.UP
	var side := ahead.orthogonal()
	for shape: Array in [[13.0, Color.BLACK], [10.0, PLAYER_COLOUR]]:
		var r: float = shape[0]
		_marks.draw_colored_polygon(
			PackedVector2Array([at + ahead * r, at - ahead * r * 0.7 + side * r * 0.7, at - ahead * r * 0.3, at - ahead * r * 0.7 - side * r * 0.7]),
			shape[1]
		)
