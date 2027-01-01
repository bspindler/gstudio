class_name Sketch
extends RefCounted
## Drawings of the things the hideout deals in, from the side for a gun and from above for a car. Each is drawn
## from flat shapes onto whatever control asks, scaled to fit the rectangle it is given.
##
## A gun's shapes are in its own units, muzzle to the right, y down. They are a likeness in outline, enough to
## tell one from another and to see what has been fitted to it.

const STEEL := Color(0.27, 0.29, 0.32)
const DARK := Color(0.13, 0.14, 0.16)
const GRIP := Color(0.18, 0.165, 0.16)
const WOOD := Color(0.42, 0.25, 0.14)
const EDGE := Color(0.62, 0.66, 0.7, 0.75)
const HOLLOW := Color(0.035, 0.04, 0.045)
const FITTED := Color(0.95, 0.69, 0.29)

## Each gun: `parts` are [colour, points]; `lines` are drawn over them. `muzzle`, `optic` and `mag` are where
## the workbench's parts go: the mag's is the outline of the piece added.
const _GUNS := {
	&"p9_service": {
		"parts": [
			[GRIP, [8, 28, 38, 28, 27, 78, -7, 78]],
			[DARK, [-8, 78, 28, 78, 28, 83, -9, 83]],
			[DARK, [4, 17, 86, 17, 86, 29, 62, 31, 4, 31]],
			[STEEL, [0, 2, 3, 0, 97, 0, 100, 4, 100, 18, 0, 18]],
			[DARK, [45, 3, 64, 3, 64, 9, 45, 9]],
			[DARK, [3, -4, 10, -4, 10, 0, 3, 0]],
			[DARK, [90, -3, 94, -3, 95, 0, 89, 0]],
		],
		"lines": [[38, 31, 40, 45, 56, 46, 61, 31], [47, 31, 45, 40], [8, 4, 8, 15], [12, 4, 12, 15], [16, 4, 16, 15], [20, 4, 20, 15]],
		"muzzle": Vector2(100, 9), "optic": Vector2(26, 0), "mag": [-9, 83, 28, 83, 24, 103, -14, 103],
	},
	&"vx_smg": {
		"parts": [
			[DARK, [-26, 8, -18, 8, -18, 48, -26, 48]],
			[DARK, [-20, 12, 32, 12, 32, 18, -20, 18]],
			[GRIP, [42, 32, 64, 32, 57, 74, 34, 74]],
			[DARK, [88, 32, 107, 32, 111, 84, 92, 84]],
			[STEEL, [28, 8, 128, 8, 134, 14, 134, 32, 110, 36, 28, 36]],
			[GRIP, [108, 12, 142, 12, 142, 30, 108, 34]],
			[DARK, [142, 17, 162, 17, 162, 25, 142, 25]],
			[DARK, [62, 13, 88, 13, 88, 20, 62, 20]],
			[DARK, [34, 4, 124, 4, 124, 8, 34, 8]],
		],
		"lines": [[64, 36, 66, 50, 82, 50, 86, 36], [73, 36, 71, 46], [114, 16, 114, 30], [121, 16, 121, 30], [128, 16, 128, 29], [135, 16, 135, 29]],
		"muzzle": Vector2(162, 21), "optic": Vector2(76, 4), "mag": [92, 84, 111, 84, 114, 112, 95, 112],
	},
	&"breacher12": {
		"parts": [
			[WOOD, [30, 12, 30, 34, 6, 38, -40, 56, -46, 26, 4, 16]],
			[DARK, [-46, 26, -40, 56, -45, 57, -51, 26]],
			[DARK, [80, 20, 200, 20, 200, 28, 80, 28]],
			[STEEL, [70, 9, 218, 9, 218, 17, 70, 17]],
			[STEEL, [26, 10, 34, 7, 88, 7, 88, 32, 28, 34]],
			[WOOD, [118, 16, 166, 16, 170, 20, 166, 32, 118, 32, 114, 24]],
			[DARK, [48, 12, 72, 12, 72, 20, 48, 20]],
			[DARK, [210, 5, 214, 5, 215, 9, 209, 9]],
		],
		"lines": [[36, 34, 40, 47, 56, 47, 60, 33], [47, 34, 45, 43], [126, 18, 126, 30], [134, 18, 134, 30], [142, 18, 142, 30], [150, 18, 150, 30], [158, 18, 158, 30]],
		"muzzle": Vector2(218, 13), "optic": Vector2(56, 7), "mag": [198, 19, 214, 19, 214, 29, 198, 29],
	},
	&"kr_rifle": {
		"parts": [
			[GRIP, [50, 10, 50, 26, 20, 30, -6, 48, -22, 48, -24, 8, 18, 10]],
			[GRIP, [56, 34, 74, 34, 64, 72, 46, 70]],
			[DARK, [84, 33, 104, 33, 108, 56, 117, 80, 97, 86, 88, 60]],
			[DARK, [172, 13, 212, 13, 212, 19, 172, 19]],
			[DARK, [204, 11, 216, 11, 216, 21, 204, 21]],
			[STEEL, [48, 8, 114, 8, 114, 24, 110, 36, 54, 36, 48, 26]],
			[GRIP, [114, 7, 174, 9, 174, 24, 114, 27]],
			[DARK, [78, 12, 100, 12, 100, 19, 78, 19]],
			[DARK, [50, 4, 170, 4, 170, 8, 50, 8]],
			[DARK, [158, -6, 163, -6, 166, 4, 155, 4]],
		],
		"lines": [[74, 36, 75, 48, 84, 48], [80, 36, 78, 45], [124, 14, 140, 14], [124, 20, 140, 20], [148, 14, 164, 14], [148, 20, 164, 20], [-16, 14, -16, 42]],
		"muzzle": Vector2(216, 16), "optic": Vector2(84, 4), "mag": [97, 86, 117, 80, 128, 102, 108, 110],
	},
	&"harbor_marksman": {
		"parts": [
			[WOOD, [52, 14, 52, 32, 30, 36, 24, 60, 10, 58, 12, 40, -38, 52, -42, 20, 10, 18]],
			[DARK, [-42, 20, -38, 52, -44, 53, -48, 20]],
			[DARK, [88, 30, 110, 30, 110, 52, 90, 52]],
			[STEEL, [120, 14, 256, 14, 256, 20, 120, 20]],
			[DARK, [250, 11, 264, 11, 264, 23, 250, 23]],
			[WOOD, [112, 16, 178, 17, 184, 22, 178, 29, 112, 32]],
			[STEEL, [48, 10, 122, 10, 122, 30, 50, 32]],
			[DARK, [56, -14, 70, -14, 76, -11, 112, -11, 120, -16, 136, -16, 136, 2, 120, 2, 112, -3, 76, -3, 70, 0, 56, 0]],
			[DARK, [78, -3, 84, -3, 84, 10, 78, 10]],
			[DARK, [104, -3, 110, -3, 110, 10, 104, 10]],
		],
		"lines": [[52, 32, 56, 45, 70, 45, 74, 32], [62, 32, 60, 42], [60, 15, 44, 20]],
		"muzzle": Vector2(264, 17), "optic": Vector2(94, -11), "mag": [90, 52, 110, 52, 110, 72, 92, 72],
	},
}


static func has_gun(id: StringName) -> bool:
	return _GUNS.has(id)


## Draws a gun to fit `box`. `fitted` is the ids of what is on it. `hollow` draws only the cut-out it would lie in.
## With `room`, the gun is scaled as if everything were fitted, so that it stays put when something is.
static func gun(on: CanvasItem, id: StringName, box: Rect2, fitted: Array = [], hollow := false, room := false) -> void:
	if not _GUNS.has(id):
		return
	var it: Dictionary = _GUNS[id]
	var place := _fit(_gun_bounds(it, room), box)
	var shapes: Array = it.parts.duplicate()
	shapes.append_array(_fittings(it, fitted))
	# The recess in the foam, a little larger all round than what lies in it.
	for shape: Array in shapes:
		for grown in Geometry2D.offset_polygon(place * _points(shape[1]), 6.0, Geometry2D.JOIN_ROUND):
			on.draw_colored_polygon(grown, HOLLOW)
	if hollow:
		return
	var thin := maxf(1.0, place.get_scale().x * 0.55)
	for shape: Array in shapes:
		var points := place * _points(shape[1])
		on.draw_colored_polygon(points, shape[0])
		points.append(points[0])
		on.draw_polyline(points, (shape[0] as Color).darkened(0.55), thin, true)
		_light_top_edges(on, points, thin)
	for line: Array in it.lines:
		on.draw_polyline(place * _points(line), DARK.darkened(0.45), thin * 1.7, true)
	if fitted.has(&"red_dot"):
		on.draw_circle(place * (it.optic + Vector2(7.0, -9.0)), thin * 1.8, Color(1.0, 0.2, 0.15))


# What is fitted stands out in brass until the eye has found it: it is what the player paid for.
static func _fittings(it: Dictionary, fitted: Array) -> Array:
	var shapes := []
	if fitted.has(&"ext_mag"):
		shapes.append([FITTED.darkened(0.45), it.mag])
	if fitted.has(&"suppressor"):
		var m: Vector2 = it.muzzle
		shapes.append([FITTED.darkened(0.45), [m.x - 2, m.y - 7, m.x + 46, m.y - 7, m.x + 48, m.y - 5, m.x + 48, m.y + 5, m.x + 46, m.y + 7, m.x - 2, m.y + 7]])
	if fitted.has(&"red_dot"):
		var o: Vector2 = it.optic
		shapes.append([FITTED.darkened(0.45), [o.x - 12, o.y - 3, o.x - 2, o.y - 3, o.x + 2, o.y - 15, o.x + 12, o.y - 15, o.x + 12, o.y, o.x - 12, o.y]])
	return shapes


static func _gun_bounds(it: Dictionary, room: bool) -> Rect2:
	var bounds := Rect2(it.muzzle, Vector2.ZERO)
	for shape: Array in it.parts + (_fittings(it, [&"ext_mag", &"suppressor", &"red_dot"]) if room else []):
		for point in _points(shape[1]):
			bounds = bounds.expand(point)
	return bounds


## Where a part goes on a gun drawn in `box` with room for it.
static func mount(id: StringName, part: StringName, box: Rect2) -> Vector2:
	var it: Dictionary = _GUNS.get(id, _GUNS[&"p9_service"])
	var at: Vector2 = it.muzzle + Vector2(14.0, 0.0)
	if part == &"red_dot":
		at = it.optic + Vector2(4.0, -8.0)
	elif part == &"ext_mag":
		at = _centre(_points(it.mag))
	return _fit(_gun_bounds(it, true), box) * at


## A throwable, or `part` for a salvaged part.
static func item(on: CanvasItem, kind: StringName, box: Rect2) -> void:
	var c := box.get_center()
	var s := minf(box.size.x, box.size.y) * 0.5
	match kind:
		&"frag":
			on.draw_circle(c + Vector2(0.0, s * 0.18), s * 0.62, Color(0.23, 0.3, 0.18))
			for i in 3:
				on.draw_line(c + Vector2(-s * 0.55, s * (0.0 + 0.2 * i)), c + Vector2(s * 0.55, s * (0.0 + 0.2 * i)), Color(0.12, 0.16, 0.1), 2.0)
				on.draw_line(c + Vector2(s * (-0.28 + 0.28 * i), -s * 0.3), c + Vector2(s * (-0.28 + 0.28 * i), s * 0.66), Color(0.12, 0.16, 0.1), 2.0)
			_pin(on, c + Vector2(0.0, -s * 0.5), s)
		&"part":
			var teeth := PackedVector2Array()
			for i in 40:
				var out := s * (0.82 if i % 4 < 2 else 0.62)
				teeth.append(c + Vector2.from_angle(TAU * i / 40.0) * out)
			on.draw_colored_polygon(teeth, Color(0.55, 0.57, 0.6))
			on.draw_circle(c, s * 0.42, Color(0.36, 0.38, 0.41))
			on.draw_circle(c, s * 0.2, HOLLOW)
		_:
			var band: Color = {&"flash": Color(0.9, 0.9, 0.84), &"smoke": Color(0.55, 0.62, 0.68), &"concussion": Color(0.9, 0.55, 0.15)}.get(kind, Color.GRAY)
			var can := Rect2(c + Vector2(-s * 0.36, -s * 0.38), Vector2(s * 0.72, s * 1.22))
			on.draw_rect(can, Color(0.24, 0.27, 0.28))
			on.draw_rect(Rect2(can.position, Vector2(can.size.x * 0.22, can.size.y)), Color(0.4, 0.44, 0.46))
			on.draw_rect(Rect2(can.position + Vector2(0.0, can.size.y * 0.3), Vector2(can.size.x, can.size.y * 0.24)), band)
			if kind == &"flash":
				for i in 3:
					on.draw_circle(can.position + Vector2(can.size.x * (0.25 + 0.25 * i), can.size.y * 0.78), s * 0.07, HOLLOW)
			_pin(on, c + Vector2(0.0, -s * 0.5), s)


static func _pin(on: CanvasItem, at: Vector2, s: float) -> void:
	on.draw_rect(Rect2(at - Vector2(s * 0.16, s * 0.14), Vector2(s * 0.32, s * 0.3)), Color(0.5, 0.5, 0.47))
	on.draw_line(at + Vector2(s * 0.1, -s * 0.1), at + Vector2(s * 0.5, s * 0.42), Color(0.5, 0.5, 0.47), s * 0.12)
	on.draw_arc(at + Vector2(-s * 0.36, -s * 0.02), s * 0.2, 0.0, TAU, 20, Color(0.75, 0.72, 0.6), 2.0, true)


## A saloon from above, nose up, each side coloured by how badly `damage` has it.
static func car(on: CanvasItem, box: Rect2, damage: CarDamage) -> void:
	var place := _fit(Rect2(-54, -112, 108, 224), box)
	for i in CarDamage.WHEEL_COUNT:
		var at := Vector2(-47.0 if i % 2 == 0 else 33.0, -80.0 if i < 2 else 46.0)
		var tyre := [at.x, at.y, at.x + 14, at.y, at.x + 14, at.y + 34, at.x, at.y + 34]
		on.draw_colored_polygon(place * _points(tyre), Color(0.85, 0.2, 0.13) if damage.flat[i] else Color(0.06, 0.06, 0.07))
	var panels := {
		"front": [-40, -96, -30, -108, 30, -108, 40, -96, 41, -48, 30, -42, -30, -42, -41, -48],
		"rear": [-30, 62, 30, 62, 41, 66, 39, 98, 30, 106, -30, 106, -39, 98, -41, 66],
		"left": [-41, -47, -30, -41, -30, 61, -41, 65],
		"right": [41, -47, 30, -41, 30, 61, 41, 65],
	}
	for key: String in panels:
		var points := place * _points(panels[key])
		on.draw_colored_polygon(points, damage_colour(damage.panels[key]))
		points.append(points[0])
		on.draw_polyline(points, Color(0.04, 0.04, 0.05), 2.0, true)
		if damage.panels[key] > 0.15:
			_dents(on, place * _centre(_points(panels[key])), place.get_scale().x * 20.0 * damage.panels[key])
	# The glass all round, the roof over it, and the shut lines of the bonnet, the boot and the doors.
	on.draw_colored_polygon(place * _points([-32, -44, 32, -44, 30, 62, -30, 62]), Color(0.07, 0.09, 0.12))
	on.draw_colored_polygon(place * _points([-30, -42, 30, -42, 24, -18, -24, -18]), Color(0.17, 0.23, 0.3))
	on.draw_colored_polygon(place * _points([-22, 42, 22, 42, 28, 60, -28, 60]), Color(0.15, 0.2, 0.26))
	on.draw_colored_polygon(place * _points([-24, -14, -20, -17, 20, -17, 24, -14, 23, 36, 19, 40, -19, 40, -23, 36]), Color(0.34, 0.38, 0.43))
	on.draw_colored_polygon(place * _points([-20, -41, -8, -41, -14, -19, -22, -19]), Color(0.6, 0.72, 0.82, 0.22))
	var seam := Color(0.0, 0.0, 0.0, 0.45)
	for side: float in [-1.0, 1.0]:
		on.draw_line(place * Vector2(18.0 * side, -102.0), place * Vector2(22.0 * side, -50.0), seam, 2.0, true)
		on.draw_line(place * Vector2(30.0 * side, 8.0), place * Vector2(41.0 * side, 8.0), seam, 2.0, true)
		on.draw_colored_polygon(place * _points([40 * side, -36, 51 * side, -33, 51 * side, -26, 40 * side, -28]), Color(0.2, 0.24, 0.29))
	for side: float in [-1.0, 1.0]:
		on.draw_colored_polygon(place * _points([20 * side, -106, 30 * side, -106, 37 * side, -97, 22 * side, -99]), Color(1.0, 0.95, 0.75))
		on.draw_colored_polygon(place * _points([16 * side, 104, 30 * side, 104, 37 * side, 97, 16 * side, 99]), Color(0.85, 0.1, 0.07))


## From clean steel blue through amber to red.
static func damage_colour(share: float) -> Color:
	var clean := Color(0.34, 0.42, 0.5)
	var worn := Color(0.85, 0.58, 0.18)
	return clean.lerp(worn, share * 2.0) if share < 0.5 else worn.lerp(Color(0.78, 0.16, 0.11), share * 2.0 - 1.0)


static func _dents(on: CanvasItem, at: Vector2, size: float) -> void:
	for i in 5:
		var way := Vector2.from_angle(TAU * i / 5.0 + 0.4)
		on.draw_polyline(PackedVector2Array([at, at + way * size * 0.5 + way.orthogonal() * size * 0.16, at + way * size]), Color(0.05, 0.04, 0.04, 0.8), 2.0, true)


static func _light_top_edges(on: CanvasItem, points: PackedVector2Array, thin: float) -> void:
	for i in points.size() - 1:
		var along := points[i + 1] - points[i]
		# The lamp is overhead: an edge that runs left to right across the top of a shape catches it.
		if along.x > absf(along.y) * 2.0 and Geometry2D.is_polygon_clockwise(points) != (along.x < 0.0):
			on.draw_line(points[i] + Vector2(1.0, 1.0), points[i + 1] + Vector2(-1.0, 1.0), EDGE, thin, true)


static func _points(flat: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		points.append(Vector2(flat[i], flat[i + 1]))
	return points


static func _centre(points: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for point in points:
		sum += point
	return sum / points.size()


static func _fit(what: Rect2, box: Rect2) -> Transform2D:
	var zoom := minf(box.size.x / what.size.x, box.size.y / what.size.y)
	return Transform2D(0.0, Vector2.ONE * zoom, 0.0, box.get_center() - what.get_center() * zoom)
