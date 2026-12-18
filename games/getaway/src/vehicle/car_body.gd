class_name CarBody
extends RefCounted
## The shape of a car's bodywork, built in code from a few cross-sections.
##
## A style lists the sections of the body from nose to tail. Each section says how high the sill, the belt
## line and the roof are there and how wide the body and the roof are. The skin is stretched between them,
## cut away over the wheels, and glazed where the style says. All of a style's numbers are shares of the
## CarSpec's length, width and height, so the bodywork always fits the car's collision box and its wheels.
##
## The designs are this game's own: a low three-box saloon and a cab-forward panel van.

## The styles. `sections` run from the nose (z = -1) to the tail (z = 1); between two sections the skin is of
## the first one's `skin` kind: "panel" is all paint, "screen" is glass over the top with glazed quarters,
## and "cabin" is the stretch with the side windows. Heights are shares of the car's height, and widths are
## shares of half its width.
const STYLES := {
	&"saloon": {
		"sections": [
			{"z": -1.0, "sill": 0.21, "belt": 0.38, "top": 0.43, "wide": 0.84, "top_wide": 0.74, "crown": 0.01, "skin": "panel"},
			{"z": -0.955, "sill": 0.155, "belt": 0.44, "top": 0.48, "wide": 0.97, "top_wide": 0.86, "crown": 0.015, "skin": "panel"},
			{"z": -0.42, "sill": 0.155, "belt": 0.635, "top": 0.665, "wide": 1.0, "top_wide": 0.88, "crown": 0.02, "skin": "screen"},
			{"z": -0.15, "sill": 0.155, "belt": 0.65, "top": 0.955, "wide": 1.0, "top_wide": 0.74, "crown": 0.045, "skin": "cabin"},
			{"z": 0.6, "sill": 0.155, "belt": 0.66, "top": 0.955, "wide": 1.0, "top_wide": 0.74, "crown": 0.045, "skin": "screen"},
			{"z": 0.82, "sill": 0.155, "belt": 0.67, "top": 0.7, "wide": 1.0, "top_wide": 0.86, "crown": 0.02, "skin": "panel"},
			{"z": 0.955, "sill": 0.155, "belt": 0.65, "top": 0.68, "wide": 0.97, "top_wide": 0.84, "crown": 0.015, "skin": "panel"},
			{"z": 1.0, "sill": 0.21, "belt": 0.6, "top": 0.63, "wide": 0.86, "top_wide": 0.76, "crown": 0.01, "skin": "panel"},
		],
		# What the side of the cabin is made of round the windows: dark trim, or paint.
		"cabin_side": "trim",
		# Each side window: where its middle is along the car, and how far up the cabin side.
		"windows": [{"z": 0.038, "up": 0.5}, {"z": 0.413, "up": 0.5}],
		# Painted pillars between the side windows, by where each is along the car.
		"pillars": [0.226],
		# The lamps, as (across, up) shares and a size in metres (wide, high).
		"head_lamp": {"at": Vector2(0.6, 0.345), "size": Vector2(0.36, 0.11)},
		"tail_lamp": {"at": Vector2(0.58, 0.53), "size": Vector2(0.44, 0.1)},
		"reverse_lamp": {"at": Vector2(0.24, 0.53), "size": Vector2(0.14, 0.06)},
		"bumper_up": 0.25,
	},
	&"van": {
		"sections": [
			{"z": -1.0, "sill": 0.15, "belt": 0.33, "top": 0.36, "wide": 0.9, "top_wide": 0.82, "crown": 0.005, "skin": "panel"},
			{"z": -0.955, "sill": 0.095, "belt": 0.41, "top": 0.44, "wide": 0.98, "top_wide": 0.88, "crown": 0.01, "skin": "panel"},
			{"z": -0.72, "sill": 0.095, "belt": 0.515, "top": 0.535, "wide": 1.0, "top_wide": 0.9, "crown": 0.01, "skin": "screen"},
			{"z": -0.47, "sill": 0.095, "belt": 0.52, "top": 0.975, "wide": 1.0, "top_wide": 0.9, "crown": 0.025, "skin": "cabin"},
			{"z": 0.97, "sill": 0.095, "belt": 0.52, "top": 0.975, "wide": 1.0, "top_wide": 0.9, "crown": 0.025, "skin": "panel"},
			{"z": 1.0, "sill": 0.12, "belt": 0.52, "top": 0.96, "wide": 0.97, "top_wide": 0.87, "crown": 0.02, "skin": "panel"},
		],
		"cabin_side": "paint",
		"windows": [{"z": -0.3, "up": 0.42}],
		"pillars": [],
		"head_lamp": {"at": Vector2(0.64, 0.275), "size": Vector2(0.3, 0.16)},
		"tail_lamp": {"at": Vector2(0.84, 0.42), "size": Vector2(0.12, 0.44)},
		"reverse_lamp": {"at": Vector2(0.84, 0.29), "size": Vector2(0.12, 0.1)},
		"bumper_up": 0.17,
	},
}

## The size of the pane in scenes/breakables/car_window.tscn: how long it is along the car, and how high.
const WINDOW_SIZE := Vector2(0.8, 0.4)
## How far the wheel arch stands clear of the tyre.
const ARCH_GAP_M := 0.06
## How wide the painted pillar is at each edge of a screen, and between two side windows.
const PILLAR_M := 0.07

## The skin is cut into rings no further apart than this along the car.
const _RING_STEP_M := 0.04
## The chamfer along the sill.
const _SILL_CHAMFER_M := 0.03
## How far a window's dark surround stands proud of the skin, and the pane proud of that.
const _SURROUND_PROUD_M := 0.004
const _PANE_PROUD_M := 0.012

# The points of a ring, counted from the right sill up over the roof and down to the left sill.
const _RING_POINTS := 11
# Which strip between two ring points is which: these are the first point of each.
const _STRIP_UPPER_RIGHT := 2
const _STRIP_UPPER_LEFT := 7
const _STRIPS_TOP: Array[int] = [4, 5]
const _STRIPS_ROOF: Array[int] = [3, 4, 5, 6]
const _STRIP_FLOOR := 10


## Triangles gathered by material, each smooth-shaded within the group it was added to, and made into one mesh.
class Shell:
	extends RefCounted

	## Triangles in this group are flat-shaded.
	const FLAT := -1

	var _tools: Dictionary[String, SurfaceTool] = {}

	## A triangle of `material` facing the way `outward` points.
	func triangle(material: String, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, group: int = FLAT) -> void:
		var tool := _tool(material)
		tool.set_smooth_group(group)
		# Godot draws the face whose corners run clockwise, which is the far side of the right-hand normal.
		var flip := (b - a).cross(c - a).dot(outward) > 0.0
		tool.add_vertex(a)
		tool.add_vertex(c if flip else b)
		tool.add_vertex(b if flip else c)

	## A four-cornered face, its corners given in order round its edge.
	func quad(material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, group: int = FLAT) -> void:
		triangle(material, a, b, c, outward, group)
		triangle(material, a, c, d, outward, group)

	## A box of `size`, turned by `basis`.
	func box(material: String, centre: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
		var half := size * 0.5
		for axis in 3:
			var u := basis[(axis + 1) % 3] * half[(axis + 1) % 3]
			var v := basis[(axis + 2) % 3] * half[(axis + 2) % 3]
			for side: float in [-1.0, 1.0]:
				var out: Vector3 = basis[axis] * side
				var middle := centre + out * half[axis]
				quad(material, middle - u - v, middle + u - v, middle + u + v, middle - u + v, out)

	## The mesh, one surface for each material used. `materials` gives the Material for each name.
	func mesh(materials: Dictionary) -> ArrayMesh:
		var built := ArrayMesh.new()
		for material in _tools:
			var tool := _tools[material]
			tool.generate_normals()
			tool.commit(built)
			built.surface_set_material(built.get_surface_count() - 1, materials.get(material))
		return built

	func _tool(material: String) -> SurfaceTool:
		if not _tools.has(material):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = tool
		return _tools[material]


## True when there is a style of that name.
static func has_style(style: StringName) -> bool:
	return STYLES.has(style)


## Adds the bodywork of a style to a shell, sized for the spec: the skin in "paint", "glass" and "trim", the
## dark boxes behind the wheels, the bumpers and the door mirrors.
static func add_to(shell: Shell, style: StringName, spec: CarSpec) -> void:
	var look: Dictionary = STYLES[style]
	var half_length := spec.length * 0.5
	var stops := _ring_stops(look, spec)
	var before := _ring(look, spec, stops[0])
	_cap(shell, before, Vector3.FORWARD)
	for i in range(1, stops.size()):
		var after := _ring(look, spec, stops[i])
		var skin: String = _section_at(look, (stops[i - 1] + stops[i]) * 0.5 / half_length).skin
		# The middle of this slice of the body, which every strip faces away from. A low bonnet is all below
		# half the car's height, so the middle is the slice's own.
		var axis := Vector3.ZERO
		for point in before:
			axis += point
		for point in after:
			axis += point
		axis /= before.size() + after.size()
		for strip in _RING_POINTS:
			var next := (strip + 1) % _RING_POINTS
			var outward := (before[strip] + before[next]) * 0.5 - axis
			outward.z = 0.0
			shell.quad(_strip_material(look, skin, strip), before[strip], before[next], after[next], after[strip], outward, _strip_group(strip))
		before = after
	_cap(shell, before, Vector3.BACK)
	_add_window_surrounds(shell, look, spec)
	_add_fittings(shell, look, spec)


## Where a side window of the style goes, in the car's space: `index` counts the style's windows from the
## front, and `side` is -1 for the left of the car or +1 for the right. The pane's long side runs along the
## car and it leans with the cabin side.
static func window_transform(style: StringName, spec: CarSpec, index: int, side: float) -> Transform3D:
	var look: Dictionary = STYLES[style]
	var window: Dictionary = look.windows[index]
	return _on_cabin_side(look, spec, window.z, window.up, side, _SURROUND_PROUD_M + _PANE_PROUD_M)


## How many side windows the style has on each side.
static func window_count(style: StringName) -> int:
	return STYLES[style].windows.size()


## The middle of a lamp's lens, in the car's space. `lamp` is "head_lamp", "tail_lamp" or "reverse_lamp", and
## `side` is -1 for the left or +1 for the right. Head lamps are on the nose, the others on the tail.
static func lamp_position(style: StringName, spec: CarSpec, lamp: String, side: float) -> Vector3:
	var at: Vector2 = STYLES[style][lamp].at
	var end := -1.0 if lamp == "head_lamp" else 1.0
	return Vector3(side * at.x * spec.width * 0.5, at.y * spec.height, end * spec.length * 0.5)


## A lamp's lens, as (wide, high) in metres.
static func lamp_size(style: StringName, lamp: String) -> Vector2:
	return STYLES[style][lamp].size


## How far from the middle of the car each axle is, along it.
static func axle_offset(spec: CarSpec) -> float:
	return spec.length * Car.WHEELBASE_SHARE * 0.5


# The places along the car where the skin has a ring: evenly, at each section, and at the ends of each arch.
static func _ring_stops(look: Dictionary, spec: CarSpec) -> PackedFloat32Array:
	var half_length := spec.length * 0.5
	var stops := PackedFloat32Array()
	var steps := ceili(spec.length / _RING_STEP_M)
	for i in steps + 1:
		stops.append(lerpf(-half_length, half_length, float(i) / steps))
	for section: Dictionary in look.sections:
		stops.append(section.z * half_length)
	var arch := spec.wheel_radius + ARCH_GAP_M
	for axle: float in [-axle_offset(spec), axle_offset(spec)]:
		stops.append(axle - arch)
		stops.append(axle + arch)
	stops.sort()
	var distinct := PackedFloat32Array()
	for stop in stops:
		if distinct.is_empty() or stop - distinct[-1] > 0.001:
			distinct.append(stop)
	return distinct


# The section of the style at `z` (a share of half the length, -1 to 1): every number is drawn in a straight
# line between the two sections either side, and `skin` is the first one's.
static func _section_at(look: Dictionary, z: float) -> Dictionary:
	var sections: Array = look.sections
	var i := 0
	while i < sections.size() - 2 and z >= sections[i + 1].z:
		i += 1
	var from: Dictionary = sections[i]
	var to: Dictionary = sections[i + 1]
	var weight := clampf(inverse_lerp(from.z, to.z, z), 0.0, 1.0)
	var section := {"skin": from.skin}
	for part: String in ["sill", "belt", "top", "wide", "top_wide", "crown"]:
		section[part] = lerpf(from[part], to[part], weight)
	return section


# The skin's outline at `z` metres along the car: _RING_POINTS points from the right sill, up the side, over
# the roof and down to the left sill. Over a wheel the sill rises into the arch.
static func _ring(look: Dictionary, spec: CarSpec, z: float) -> PackedVector3Array:
	var section := _section_at(look, z / (spec.length * 0.5))
	var half_width := spec.width * 0.5
	var wide: float = section.wide * half_width
	var top_wide: float = section.top_wide * half_width
	var belt: float = section.belt * spec.height
	var top: float = section.top * spec.height
	var crown: float = section.crown * spec.height
	var sill := minf(maxf(section.sill * spec.height, _arch_height(spec, z)), belt - _SILL_CHAMFER_M * 2.0)
	var inner := maxf(top_wide - PILLAR_M, top_wide * 0.5)
	var right: Array[Vector3] = [
		Vector3(wide - _SILL_CHAMFER_M * 2.0, sill, z),
		Vector3(wide, sill + _SILL_CHAMFER_M, z),
		Vector3(wide, belt, z),
		Vector3(top_wide, top, z),
		Vector3(inner, top + crown * (1.0 - (inner / top_wide) ** 2), z),
	]
	var ring := PackedVector3Array(right)
	ring.append(Vector3(0.0, top + crown, z))
	for i in range(right.size() - 1, -1, -1):
		ring.append(right[i] * Vector3(-1.0, 1.0, 1.0))
	return ring


# How high the wheel arch is cut at `z` metres along the car: 0 away from the wheels.
static func _arch_height(spec: CarSpec, z: float) -> float:
	var arch := spec.wheel_radius + ARCH_GAP_M
	for axle: float in [-axle_offset(spec), axle_offset(spec)]:
		var off := absf(z - axle)
		if off < arch:
			return spec.wheel_radius + sqrt(arch * arch - off * off)
	return 0.0


static func _strip_material(look: Dictionary, skin: String, strip: int) -> String:
	if strip == _STRIP_FLOOR:
		return "trim"
	var upper_side := strip == _STRIP_UPPER_RIGHT or strip == _STRIP_UPPER_LEFT
	match skin:
		"screen":
			if upper_side or strip in _STRIPS_TOP:
				return "glass"
		"cabin":
			if upper_side:
				return look.cabin_side
	return "paint"


# The roof shades as one curve; every other strip shades smoothly along the car and creases at its edges.
static func _strip_group(strip: int) -> int:
	return _STRIPS_ROOF[0] if strip in _STRIPS_ROOF else strip


# The flat face that closes the nose or the tail.
static func _cap(shell: Shell, ring: PackedVector3Array, outward: Vector3) -> void:
	var middle := Vector3.ZERO
	for point in ring:
		middle += point
	middle /= ring.size()
	for i in ring.size():
		shell.triangle("paint", middle, ring[i], ring[(i + 1) % ring.size()], outward)


# A spot on the side of the cabin: `z` along the car as a share of half its length, `up` the cabin side from
# the belt (0) to the roof's edge (1), and `proud` metres out from the skin. Its x axis runs along the car,
# its y axis up the cabin side, and its z axis through it.
static func _on_cabin_side(look: Dictionary, spec: CarSpec, z: float, up: float, side: float, proud: float) -> Transform3D:
	var ring := _ring(look, spec, z * spec.length * 0.5)
	var belt := ring[_STRIP_UPPER_RIGHT] * Vector3(side, 1.0, 1.0)
	var eave := ring[_STRIP_UPPER_RIGHT + 1] * Vector3(side, 1.0, 1.0)
	var rise := (eave - belt).normalized()
	var out := Vector3(rise.y * side, -rise.x * side, 0.0)
	return Transform3D(Basis(Vector3.BACK, rise, Vector3.BACK.cross(rise)), belt.lerp(eave, up) + out * proud)


# A dark surround behind each side window, which is what shows when the pane is gone, and the painted
# pillars between the windows.
static func _add_window_surrounds(shell: Shell, look: Dictionary, spec: CarSpec) -> void:
	var surround := Vector3(WINDOW_SIZE.x + 0.04, WINDOW_SIZE.y + 0.04, _SURROUND_PROUD_M * 2.0)
	for side: float in [-1.0, 1.0]:
		for window: Dictionary in look.windows:
			var place := _on_cabin_side(look, spec, window.z, window.up, side, 0.0)
			shell.box("trim", place.origin, surround, place.basis)
		for pillar: float in look.pillars:
			var foot := _on_cabin_side(look, spec, pillar, 0.0, side, 0.0)
			var head := _on_cabin_side(look, spec, pillar, 1.0, side, 0.0)
			var size := Vector3(PILLAR_M, foot.origin.distance_to(head.origin), (_SURROUND_PROUD_M + _PANE_PROUD_M) * 2.0)
			shell.box("paint", (foot.origin + head.origin) * 0.5, size, foot.basis)


# The parts that are plain boxes: the dark liner behind each pair of wheels, the bumpers, the grille, the
# plates and the door mirrors.
static func _add_fittings(shell: Shell, look: Dictionary, spec: CarSpec) -> void:
	var half_length := spec.length * 0.5
	var half_width := spec.width * 0.5
	var arch := spec.wheel_radius + ARCH_GAP_M
	var sill: float = look.sections[1].sill * spec.height
	# Between the wheels of an axle, so nothing shows through the gap round a tyre.
	var liner_width := (half_width - Car.TYRE_HALF_WIDTH * 2.0 - 0.03) * 2.0
	var liner_top := spec.wheel_radius + arch
	for axle: float in [-axle_offset(spec), axle_offset(spec)]:
		shell.box("trim", Vector3(0.0, (sill + liner_top) * 0.5, axle), Vector3(liner_width, liner_top - sill, arch * 2.0))

	var bumper_y: float = look.bumper_up * spec.height
	for end: float in [-1.0, 1.0]:
		var face: Dictionary = look.sections[0 if end < 0.0 else -1]
		var face_wide: float = face.wide * half_width
		shell.box("trim", Vector3(0.0, bumper_y, end * (half_length - 0.07)), Vector3(face_wide * 2.0 + 0.1, 0.13, 0.15))
		# A blank plate. Nothing is written on it.
		shell.box("plate", Vector3(0.0, bumper_y, end * (half_length + 0.008)), Vector3(0.44, 0.1, 0.01))
	# The grille, between the head lamps.
	var lamp: Dictionary = look.head_lamp
	var grille_wide: float = (lamp.at.x * half_width - lamp.size.x * 0.5 - 0.04) * 2.0
	shell.box("trim", Vector3(0.0, lamp.at.y * spec.height, -half_length - 0.004), Vector3(grille_wide, lamp.size.y * 0.8, 0.012))

	# A mirror on each door, at the foot of the windscreen pillar.
	for section: Dictionary in look.sections:
		if section.skin != "cabin":
			continue
		var z: float = section.z * half_length + 0.1
		for side: float in [-1.0, 1.0]:
			shell.box("trim", Vector3(side * (half_width + 0.07), section.belt * spec.height + 0.07, z), Vector3(0.17, 0.11, 0.07))
		break
