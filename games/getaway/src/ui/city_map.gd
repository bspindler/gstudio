class_name CityMap
extends Control
## The city drawn from above: its streets and their names, every building, the water, and who and what is where.
## One of these is the small map in the corner, which turns so that the way the player faces is up (`turning`).
## Another is the full map, with north up, which can be moved about and looked at closely (zoom_at(), drag()).
## A third lies on the hideout's desk, printed on `paper`.
##
## The ground is drawn once, in metres, and then only moved about. The marks over it are drawn each time
## refresh() is called.

const _NIGHT := {
	"ground": Color(0.062, 0.078, 0.09), "water": Color(0.05, 0.135, 0.18), "shore": Color(0.3, 0.6, 0.68),
	"lot": Color(0.088, 0.108, 0.122), "open": Color(0.115, 0.135, 0.145), "building": Color(0.15, 0.178, 0.198),
	"street": Color(0.4, 0.45, 0.48), "crossing": Color(0.4, 0.45, 0.48), "avenue": Color(0.56, 0.6, 0.61),
	"elevated": Color(0.82, 0.8, 0.7), "alley": Color(0.28, 0.33, 0.35), "tunnel": Color(0.27, 0.32, 0.35),
	"rail": Color(0.3, 0.34, 0.37), "casing": Color(0.03, 0.04, 0.05), "name": Color(0.86, 0.88, 0.87),
	"area": Color(0.94, 0.945, 0.92, 0.5),
}
const _PAPER := {
	"ground": Color(0.87, 0.82, 0.7), "water": Color(0.56, 0.68, 0.7), "shore": Color(0.36, 0.48, 0.52),
	"lot": Color(0.82, 0.765, 0.64), "open": Color(0.85, 0.8, 0.67), "building": Color(0.73, 0.665, 0.535),
	"street": Color(0.97, 0.95, 0.88), "crossing": Color(0.97, 0.95, 0.88), "avenue": Color(0.99, 0.975, 0.92),
	"elevated": Color(0.95, 0.78, 0.38), "alley": Color(0.93, 0.9, 0.8), "tunnel": Color(0.66, 0.6, 0.5),
	"rail": Color(0.5, 0.44, 0.35), "casing": Color(0.52, 0.45, 0.34), "name": Color(0.2, 0.18, 0.17),
	"area": Color(0.35, 0.25, 0.18, 0.55),
}
## The places worth knowing, by their name in District.features: colour and name.
const PLACES := {
	"hideout": [Ui.HOME, "Hideout"],
	"dock_office": [Color(1.0, 0.45, 0.35), "Dock office"],
	"garage": [Color(0.8, 0.84, 0.86), "Parking garage"],
	"tunnel": [Color(0.74, 0.68, 1.0), "Tunnel"],
}
const ROUTE_INK := Color(0.75, 0.12, 0.1, 0.85)
const SECOND_CAR_COLOUR := Color(0.35, 0.8, 0.86)
## Roads narrower than this on the screen are drawn this wide, so an alley still shows on the full map.
const MIN_ROAD_PX := 2.0
const EDGE_MARGIN_PX := 15.0
const MAX_ZOOM := 5.0
## A little of what lies round the district shows at its edges when it all fits.
const _MARGIN_M := 24.0
const _PLACE_SIZE := 19

## Turns with the player and keeps them in the middle. Off, the whole district fits, north up.
var turning := false
## How many metres a turning map shows from side to side.
var span_m := 260.0
## Writes the names of the streets, the areas and the places.
var named := false
## Drawn as a printed street map on paper, for the hideout's desk.
var paper := false
var show_player := true
## Rounds the corners by this much.
var corner := 0
## This much of the right-hand side is under something else, and the city is fitted into the rest.
var inset_right := 0.0
## How close the full map is looked at: 1 fits all of it.
var zoom := 1.0
## The place in the middle of the full map.
var middle_m := Vector2.ZERO
## A way through the streets to draw.
var route := PackedVector3Array()
## Where a second car is waiting, or null.
var swap_at: Variant = null
## Where the player is being sent, or null. The corner map keeps it on its edge when it is off the map.
var goal: Variant = null
## Where the player has chosen to go, or null.
var waypoint: Variant = null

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

# Where words already are, this drawing: a name that would land on another goes somewhere else along its street.
var _written: Array[Rect2] = []
var _sheet: _Sheet
# Kept for as long as it is drawn.
var _ground_mesh: ArrayMesh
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
	if corner > 0:
		clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW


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
	var centre := Vector2(player_at.x, player_at.z) if turning else middle_m
	# A little more of what is ahead than of what is behind.
	var middle := size * Vector2(0.5, 0.66) if turning else _room() * 0.5
	var scale_px := pixels_per_metre()
	_ground.rotation = turn
	_ground.scale = Vector2.ONE * scale_px
	_ground.position = middle - centre.rotated(turn) * scale_px
	_marks.queue_redraw()


# The part of the map nothing else is over.
func _room() -> Vector2:
	return Vector2(size.x - inset_right, size.y)


func pixels_per_metre() -> float:
	if turning:
		return size.x / span_m
	return minf(_room().x, _room().y) / (district.size_m + _MARGIN_M * 2.0) * zoom


## Where a place in the world is on this control, in pixels.
func to_px(at: Vector3) -> Vector2:
	return _ground.position + Vector2(at.x, at.z).rotated(_ground.rotation) * _ground.scale.x


## The place on the ground under a point of this control.
func to_world(px: Vector2) -> Vector3:
	var at := ((px - _ground.position) / _ground.scale.x).rotated(-_ground.rotation)
	return Vector3(at.x, 0.0, at.y)


## The same, moved to the nearest point just inside the edge when it is off the map.
func to_px_on_map(at: Vector3) -> Vector2:
	var margin := Vector2.ONE * EDGE_MARGIN_PX
	return to_px(at).clamp(margin, size - margin)


## Looks `times` closer, keeping what is under `px` where it is.
func zoom_at(px: Vector2, times: float) -> void:
	var held := to_world(px)
	zoom = clampf(zoom * times, 1.0, MAX_ZOOM)
	_keep_city_in_view()
	refresh()
	var slid := to_world(px)
	middle_m += Vector2(held.x - slid.x, held.z - slid.z)
	_keep_city_in_view()
	_ground.queue_redraw()
	refresh()


## Moves the map by this many pixels, as if it were pushed.
func drag(by_px: Vector2) -> void:
	middle_m -= by_px / pixels_per_metre()
	_keep_city_in_view()
	refresh()


func _keep_city_in_view() -> void:
	if district != null:
		var reach := Vector2.ONE * district.size_m * 0.5 * (1.0 - 1.0 / zoom)
		middle_m = middle_m.clamp(-reach, reach)


func _colours() -> Dictionary:
	return _PAPER if paper else _NIGHT


func _draw() -> void:
	draw_style_box(Ui.box(_colours().ground, corner), Rect2(Vector2.ZERO, size))


# Over the map, so that it shows on the streets: the folds the paper was carried in.
func _draw_folds() -> void:
	for i in range(1, 4):
		var x := size.x * i / 4.0
		_marks.draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.3, 0.25, 0.15, 0.22), 2.0)
		_marks.draw_line(Vector2(x + 2.0, 0.0), Vector2(x + 2.0, size.y), Color(1.0, 1.0, 1.0, 0.25), 2.0)
	_marks.draw_line(Vector2(0.0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Color(0.3, 0.25, 0.15, 0.22), 2.0)


# Flat shapes gathered into one mesh. There are thousands on the ground, and drawn one by one, every frame, they
# would cost the game most of a millisecond.
class _Sheet:
	var _points := PackedVector2Array()
	var _colours := PackedColorArray()

	func _four(a: Vector2, b: Vector2, c: Vector2, d: Vector2, colour: Color) -> void:
		for at: Vector2 in [a, b, c, a, c, d]:
			_points.append(at)
			_colours.append(colour)

	func rect(of: Rect2, colour: Color) -> void:
		_four(of.position, Vector2(of.end.x, of.position.y), of.end, Vector2(of.position.x, of.end.y), colour)

	func line(from: Vector2, to: Vector2, colour: Color, width: float) -> void:
		var side := (to - from).normalized().orthogonal() * width * 0.5
		_four(from + side, to + side, to - side, from - side, colour)

	func dot(at: Vector2, radius: float, colour: Color) -> void:
		for i in 12:
			_points.append_array([at, at + Vector2.from_angle(TAU * i / 12.0) * radius, at + Vector2.from_angle(TAU * (i + 1) / 12.0) * radius])
			_colours.append_array([colour, colour, colour])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_COLOR] = _colours
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
		return made


# ---- the ground, in metres ----


func _draw_ground() -> void:
	if district == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var colours := _colours()
	_sheet = _Sheet.new()
	_draw_water(colours)
	for lot in district.lots:
		_sheet.rect(lot.pad, colours.lot)
		if lot.kind in DistrictGen.OPEN_LOT_KINDS:
			_sheet.rect(lot.rect, colours.open)
		if lot.kind == "rail_yard" or lot.kind == "freight":
			_draw_tracks(lot.rect, colours.rail)
	for plot in district.footprints:
		# Neighbours a shade apart, so that a row reads as the buildings it is made of.
		var shade := 0.05 * (fposmod(plot.position.x * 0.37 + plot.position.y * 0.61, 1.0) - 0.5)
		var tone: Color = colours.building
		_sheet.rect(plot.grow(-0.35), tone.lightened(shade) if shade > 0.0 else tone.darkened(-shade))
	# The high road goes on top, as it crosses.
	for kinds: Array in [["alley"], ["tunnel"], ["street", "crossing"], ["elevated"]]:
		for pass_index in 2:
			for edge in district.graph.edges:
				if edge.kind in kinds:
					_draw_road(edge, colours, pass_index == 0)
	_ground_mesh = _sheet.mesh()
	_ground.draw_mesh(_ground_mesh, null)


# Each road twice: its dark edges first, all of them, and then its surface, so that junctions join up.
func _draw_road(edge: Dictionary, colours: Dictionary, casing: bool) -> void:
	var a: Vector3 = district.graph.nodes[edge.a]
	var b: Vector3 = district.graph.nodes[edge.b]
	var from := Vector2(a.x, a.z)
	var to := Vector2(b.x, b.z)
	var per_px := 1.0 / pixels_per_metre()
	var wide := maxf(edge.width, MIN_ROAD_PX * per_px)
	var colour: Color = colours["avenue" if edge.lanes > 2 and edge.kind == "street" else edge.kind]
	if casing:
		if edge.kind != "elevated" and not paper:
			return
		wide += (3.0 if edge.kind == "elevated" else 1.6) * per_px
		colour = colours.casing
	elif edge.kind == "tunnel":
		# Under the yard: only where it runs, in dashes.
		var along := from.distance_to(to)
		var at := 0.0
		while at < along:
			_sheet.line(from.move_toward(to, at), from.move_toward(to, minf(at + 7.0, along)), colours.avenue, wide * 0.55)
			at += 12.0
		return
	_sheet.line(from, to, colour, wide)
	# Rounds off the corner where two roads meet.
	_sheet.dot(from, wide * 0.5, colour)
	_sheet.dot(to, wide * 0.5, colour)


func _draw_water(colours: Dictionary) -> void:
	var half := district.size_m * 0.5
	if district.water_z >= half * 2.0:
		return
	_sheet.rect(Rect2(-half * 6.0, district.water_z, half * 12.0, half * 6.0), colours.water)
	# Lines along the shore, fainter as the water gets deeper, as on a chart.
	for i in 5:
		var z := district.water_z + 5.0 * i + 1.5 * i * i
		_sheet.line(Vector2(-half * 6.0, z), Vector2(half * 6.0, z), Color(colours.shore, 0.5 / (1.0 + i * 1.2)), 1.3)


func _draw_tracks(rect: Rect2, colour: Color) -> void:
	var tracks := maxi(int(rect.size.y / 9.0), 1)
	for i in tracks:
		var z := rect.position.y + rect.size.y * (i + 0.5) / tracks
		_sheet.line(Vector2(rect.position.x, z), Vector2(rect.end.x, z), colour, 1.1)
		# The sleepers.
		var x := rect.position.x + 1.2
		while x < rect.end.x:
			_sheet.rect(Rect2(x, z - 1.6, 1.1, 3.2), Color(colour, 0.6))
			x += 3.4


# ---- the marks, in pixels ----


func _draw_marks() -> void:
	if district == null:
		return
	if paper:
		_draw_folds()
	_draw_route()
	if named:
		_written.clear()
		for place: String in PLACES:
			if district.features.has(place):
				_written.append(_name_rect(to_px(district.features[place].position), PLACES[place][1]))
		_draw_area_names()
		_draw_street_names()
	if search != null:
		var around := to_px(search.center)
		var wide := search.radius * pixels_per_metre()
		_marks.draw_circle(around, wide, Color(Ui.ALARM, 0.15))
		_marks.draw_arc(around, wide, 0.0, TAU, 72, Color(Ui.ALARM, 0.85), 2.0, true)
	for place: String in PLACES:
		if not district.features.has(place):
			continue
		var at: Vector3 = district.features[place].position
		# The corner map always says which way home is; the rest show only when they are on it.
		var spot := to_px_on_map(at) if place == "hideout" else to_px(at)
		_draw_place(spot, place, PLACES[place][0])
		if named:
			_name_place(spot, PLACES[place][1])
	if swap_at != null:
		_draw_car_mark(to_px_on_map(swap_at), SECOND_CAR_COLOUR, "Second car")
	if car_at != null:
		_draw_car_mark(to_px_on_map(car_at), Ui.SIGN, "Your car")
	if goal != null:
		_draw_pin(_pin_px(goal), Ui.LAMP)
	if waypoint != null:
		_draw_pin(_pin_px(waypoint), Ui.SIGN)
	for at in police_at:
		_marks.draw_circle(to_px(at), 7.5, Color.BLACK, true, -1.0, true)
		_marks.draw_circle(to_px(at), 6.0, Ui.POLICE, true, -1.0, true)
		_marks.draw_circle(to_px(at), 2.0, Color.WHITE, true, -1.0, true)
	if show_player:
		_draw_player()


func _draw_route() -> void:
	if route.size() < 2:
		return
	var drawn := PackedVector2Array()
	for at in route:
		drawn.append(to_px(at))
	if paper:
		_marks.draw_polyline(drawn, ROUTE_INK, 5.0, true)
		return
	for stroke: Array in [[9.0, Color(0.0, 0.0, 0.0, 0.55)], [5.0, Ui.LAMP]]:
		_marks.draw_polyline(drawn, stroke[1], stroke[0], true)
		if stroke[1].a == 1.0:
			for corner_at in drawn:
				_marks.draw_circle(corner_at, stroke[0] * 0.5, stroke[1], true, -1.0, true)


# A pin stands up from its point, so at the top edge it needs more room.
func _pin_px(at: Vector3) -> Vector2:
	return to_px_on_map(at).max(Vector2(EDGE_MARGIN_PX, 30.0))


func _draw_street_names() -> void:
	var font_size := 13 if zoom < 1.6 else 16
	# The street under the high road is hidden by it.
	var high: Array = district.streets.filter(func(one: Dictionary) -> bool: return one.kind == "elevated")
	for street in district.streets:
		if street.kind != "elevated" and high.any(func(one: Dictionary) -> bool: return one.from == street.from):
			continue
		var from := to_px(Vector3(street.from.x, 0.0, street.from.y))
		var to := to_px(Vector3(street.to.x, 0.0, street.to.y))
		var across := absf(to.x - from.x) > absf(to.y - from.y)
		var wide := Ui.NARROW.get_string_size(street.name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var room := Vector2(wide, font_size) if across else Vector2(font_size, wide)
		# Once along a street, and again for each screenful when it is looked at closely.
		var times := clampi(int(zoom * 1.4), 1, 5)
		for k in times:
			for share: float in [0.31, 0.56, 0.19, 0.69, 0.44, 0.81]:
				var at := from.lerp(to, (k + share) / times)
				var taken := Rect2(at - room * 0.5, room).grow(3.0)
				if not Rect2(Vector2.ZERO, size).encloses(taken) or not _has_road(at, street.kind):
					continue
				if _written.any(func(other: Rect2) -> bool: return other.intersects(taken)):
					continue
				_written.append(taken)
				_marks.draw_set_transform(at, 0.0 if across else -PI * 0.5)
				_write(Ui.NARROW, Vector2(-wide * 0.5, font_size * 0.36), street.name, font_size, _colours().name, 5)
				break
	_marks.draw_set_transform(Vector2.ZERO)


# Whether a road of this kind runs through a point of the map. A street that the yard cuts has a name only where it is.
func _has_road(px: Vector2, kind: String) -> bool:
	var at := to_world(px)
	for i in district.graph.edges.size():
		var edge := district.graph.edges[i]
		if edge.kind == "tunnel" or (edge.kind == "elevated") != (kind == "elevated"):
			continue
		var on := district.graph.on_edge(i, Vector3(at.x, district.graph.nodes[edge.a].y, at.z))
		if Vector2(on.x - at.x, on.z - at.z).length() < 1.0:
			return true
	return false


func _draw_area_names() -> void:
	var half := district.size_m * 0.5
	var font_size := 30 if zoom < 1.6 else 44
	for area in district.areas:
		var on_land: Rect2 = area.rect.intersection(Rect2(-half, -half, half * 2.0, district.water_z + half))
		var wide := Ui.HEAVY.get_string_size(area.name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		for share: Vector2 in [Vector2(0.63, 0.5), Vector2(0.37, 0.5), Vector2(0.37, 0.25), Vector2(0.63, 0.75)]:
			var middle := on_land.position + on_land.size * share
			var at := to_px(Vector3(middle.x, 0.0, middle.y))
			var taken := Rect2(at - Vector2(wide, font_size) * 0.5, Vector2(wide, font_size))
			if _written.any(func(other: Rect2) -> bool: return other.intersects(taken)):
				continue
			_written.append(taken)
			_write(Ui.HEAVY, at + Vector2(-wide * 0.5, font_size * 0.36), area.name, font_size, _colours().area, 6)
			break


func _write(font: Font, at: Vector2, words: String, font_size: int, colour: Color, edge: int) -> void:
	_marks.draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, edge, Color(_colours().ground, colour.a))
	_marks.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


# Where a place's name goes: on whichever side of its mark there is room for it. The mark is in it too.
func _name_rect(spot: Vector2, text: String) -> Rect2:
	var wide := Ui.NARROW.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _PLACE_SIZE).x
	var left := -14.0 if spot.x + wide + 24.0 < _room().x else -18.0 - wide
	return Rect2(spot + Vector2(left, -14.0), Vector2(wide + 32.0, 28.0))


func _name_place(spot: Vector2, text: String) -> void:
	var taken := _name_rect(spot, text)
	var left := spot.x + 18.0 if taken.position.x > spot.x - 15.0 else taken.position.x
	var at := Vector2(left, spot.y + _PLACE_SIZE * 0.36)
	_marks.draw_string_outline(Ui.NARROW, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _PLACE_SIZE, 8, _PAPER.ground if paper else Color(0.02, 0.03, 0.04))
	_marks.draw_string(Ui.NARROW, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _PLACE_SIZE, _PAPER.name if paper else Color.WHITE)


func _draw_place(at: Vector2, place: String, colour: Color) -> void:
	draw_place(_marks, at, place, colour)


## A place's sign: a round badge with a picture of it, centred at `at`. The map's key draws the same ones.
static func draw_place(on: CanvasItem, at: Vector2, place: String, colour: Color) -> void:
	on.draw_circle(at, 13.0, Color(0.02, 0.03, 0.04), true, -1.0, true)
	on.draw_circle(at, 11.5, colour, true, -1.0, true)
	var ink := Ui.SLATE
	match place:
		"hideout":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-7.0, -0.5), at + Vector2(0.0, -7.0), at + Vector2(7.0, -0.5)]), ink)
			on.draw_rect(Rect2(at + Vector2(-5.0, -1.0), Vector2(10.0, 7.0)), ink)
			on.draw_rect(Rect2(at + Vector2(-1.7, 1.5), Vector2(3.4, 4.5)), colour)
		"dock_office":
			on.draw_rect(Rect2(at + Vector2(-6.0, -4.5), Vector2(12.0, 9.5)), ink)
			on.draw_circle(at + Vector2(0.0, 0.3), 2.7, colour, true, -1.0, true)
			on.draw_line(at, at + Vector2(0.0, 2.0), ink, 1.4)
		"tunnel":
			on.draw_circle(at, 6.0, ink, true, -1.0, true)
			on.draw_rect(Rect2(at + Vector2(-6.0, 0.0), Vector2(12.0, 5.5)), ink)
			on.draw_rect(Rect2(at + Vector2(-0.8, 1.5), Vector2(1.6, 4.0)), colour)
		_:
			on.draw_string(Ui.HEAVY, at + Vector2(-4.2, 6.0), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)


func _draw_car_mark(at: Vector2, colour: Color, text: String) -> void:
	draw_car_mark(_marks, at, colour)
	if named:
		_name_place(at, text)


static func draw_car_mark(on: CanvasItem, at: Vector2, colour: Color) -> void:
	for shape: Array in [[2.0, Color(0.02, 0.03, 0.04)], [0.0, colour]]:
		var grown: float = shape[0]
		on.draw_style_box(Ui.box(shape[1], 4), Rect2(at - Vector2(5.5 + grown, 9.0 + grown), Vector2(11.0 + grown * 2.0, 18.0 + grown * 2.0)))
	on.draw_rect(Rect2(at + Vector2(-3.8, -4.5), Vector2(7.6, 3.2)), Ui.SLATE)
	on.draw_rect(Rect2(at + Vector2(-3.6, 4.0), Vector2(7.2, 2.2)), Ui.SLATE)


func _draw_pin(at: Vector2, colour: Color) -> void:
	draw_pin(_marks, at, colour)


## Where to go: a pin whose point is at `at`.
static func draw_pin(on: CanvasItem, at: Vector2, colour: Color) -> void:
	for shape: Array in [[2.0, Color(0.02, 0.03, 0.04)], [0.0, colour]]:
		var r: float = 8.5 + shape[0]
		var head := at + Vector2(0.0, -16.0)
		on.draw_circle(head, r, shape[1], true, -1.0, true)
		on.draw_colored_polygon(PackedVector2Array([head + Vector2(-r * 0.86, r * 0.5), head + Vector2(r * 0.86, r * 0.5), at + Vector2(0.0, shape[0] * 1.4)]), shape[1])
	on.draw_circle(at + Vector2(0.0, -16.0), 3.4, Ui.SLATE, true, -1.0, true)


# An arrowhead at the player, pointing the way they face.
func _draw_player() -> void:
	var ahead := facing.normalized().rotated(_ground.rotation) if facing.length() > 0.01 else Vector2.UP
	draw_player(_marks, to_px(player_at), ahead)


static func draw_player(on: CanvasItem, at: Vector2, ahead: Vector2) -> void:
	var side := ahead.orthogonal()
	for shape: Array in [[16.0, Color(0.02, 0.03, 0.04)], [12.5, Color.WHITE]]:
		var r: float = shape[0]
		on.draw_colored_polygon(
			PackedVector2Array([at + ahead * r, at - ahead * r * 0.75 + side * r * 0.75, at - ahead * r * 0.35, at - ahead * r * 0.75 - side * r * 0.75]),
			shape[1]
		)
