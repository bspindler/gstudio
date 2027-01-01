class_name DockOffice
extends RefCounted
## The dock office: one storey of rooms you can walk into, under a closed block of offices. Harbor builds the walls
## and the furniture, which never change, so that the navigation mesh takes them in. What changes from job to
## job (the safe's room, which door is locked, where the guards walk) is a plan() the job puts in place.
##
## Its own space: the floor's middle is the origin, x runs east and z south. The front faces north, to the
## quay road, and the back faces the water.
##
##   z -11  +-------- front ---------+
##          | freight | hall | clerks |
##     -3   +--  --+--    --+--   --+
##    side      corridor, west to east  |
##      0   +--  --+--   --+--    --+
##          | store   | back | records |
##     11   +--back door-------------+

const CEILING := 3.2
const WALL := 0.3
## Every way through a wall. Wide enough for the navigation mesh to keep a way through the middle of it.
const DOOR_WIDTH := 2.2
const DOOR_HEIGHT := 2.5
const _TOP := BuildingKit.GROUND_FLOOR_M + 2 * BuildingKit.FLOOR_M
const _HALF := Vector2(18.0, 11.0)

## The three ways in, by name: the middle of the doorway, and the way out of it.
const DOORS := {
	&"front": [Vector3(0.0, 0.0, -11.0), Vector3(0.0, 0.0, -1.0)],
	&"side": [Vector3(-18.0, 0.0, -1.5), Vector3(-1.0, 0.0, 0.0)],
	&"back": [Vector3(-11.0, 0.0, 11.0), Vector3(0.0, 0.0, 1.0)],
}

## The ways the office can be laid out for a job: the door that is locked, the room the safe is in, the safe's place
## and the way its door faces, and the beat each guard walks, the first guards first.
const PLANS: Array[Dictionary] = [
	{
		"locked": &"side", "room": "the back office", "safe": Vector3(1.0, 0.0, 10.2), "faces": Vector3(0.0, 0.0, -1.0),
		"beats": [
			[Vector3(0.0, 0.0, -9.0), Vector3(0.0, 0.0, -4.5)],
			[Vector3(-15.0, 0.0, -1.5), Vector3(15.0, 0.0, -1.5)],
			[Vector3(3.5, 0.0, 2.0), Vector3(-2.0, 0.0, 5.5)],
			[Vector3(-21.0, 0.0, 14.0), Vector3(20.0, 0.0, 14.0)],
			[Vector3(-16.0, 0.0, -14.0), Vector3(14.0, 0.0, -14.0)],
			[Vector3(12.0, 0.0, 3.0), Vector3(12.0, 0.0, 8.5)],
		],
	},
	{
		"locked": &"back", "room": "the records room", "safe": Vector3(17.2, 0.0, 8.5), "faces": Vector3(-1.0, 0.0, 0.0),
		"beats": [
			[Vector3(0.0, 0.0, -9.0), Vector3(0.0, 0.0, -4.5)],
			[Vector3(15.0, 0.0, -1.5), Vector3(-15.0, 0.0, -1.5)],
			[Vector3(10.0, 0.0, 2.0), Vector3(12.0, 0.0, 9.0)],
			[Vector3(-21.0, 0.0, -14.0), Vector3(-21.0, 0.0, 14.0)],
			[Vector3(-11.0, 0.0, 2.5), Vector3(-7.0, 0.0, 8.5)],
			[Vector3(-14.0, 0.0, -14.0), Vector3(16.0, 0.0, -14.0)],
		],
	},
	{
		"locked": &"front", "room": "the freight desk", "safe": Vector3(-15.0, 0.0, -10.2), "faces": Vector3(0.0, 0.0, 1.0),
		"beats": [
			[Vector3(-9.0, 0.0, -5.0), Vector3(-9.0, 0.0, -9.0)],
			[Vector3(15.0, 0.0, -1.5), Vector3(-9.0, 0.0, -1.5)],
			[Vector3(-16.0, 0.0, -14.0), Vector3(16.0, 0.0, -14.0)],
			[Vector3(-11.0, 0.0, 3.0), Vector3(-7.0, 0.0, 8.5)],
			[Vector3(20.5, 0.0, 14.0), Vector3(-6.0, 0.0, 14.0)],
			[Vector3(1.0, 0.0, 2.5), Vector3(1.0, 0.0, 8.0)],
		],
	},
]

const _SIGN := "CASTELLAN FREIGHT"
const _LAMPS: Array[Vector3] = [
	Vector3(-12.0, 0.0, -7.0), Vector3(0.0, 0.0, -7.0), Vector3(12.0, 0.0, -7.0), Vector3(-9.0, 0.0, -1.5),
	Vector3(9.0, 0.0, -1.5), Vector3(-11.0, 0.0, 5.5), Vector3(1.0, 0.0, 5.5), Vector3(12.0, 0.0, 5.5),
]


## A place in the office's own space, in the world, for the office standing on `plot`.
static func place(plot: Rect2, local: Vector3) -> Vector3:
	var centre := plot.get_center()
	return local + Vector3(centre.x, 0.0, centre.y)


static func plan(layout: int) -> Dictionary:
	return PLANS[posmod(layout, PLANS.size())]


## Adds the building to a batch: the rooms, what stands in them, and the block above.
static func build(batch: BuildingKit.Batch, plot: Rect2, rng: Rng) -> void:
	var at := func(x: float, y: float, z: float) -> Vector3: return place(plot, Vector3(x, y, z))
	batch.add_quad("lino", at.call(-_HALF.x, 0.03, _HALF.y), Vector3(plot.size.x, 0.0, 0.0), Vector3(0.0, 0.0, -plot.size.y))
	var inset := WALL * 0.5
	# The outside walls, with windows either side of the front door that are barred, not glazed: they can be
	# seen and shot through.
	_wall(batch, plot, true, -_HALF.y + inset, -_HALF.x, _HALF.x, [[0.0, DOOR_WIDTH]], [-12.0, -4.0, 4.0, 12.0])
	_wall(batch, plot, true, _HALF.y - inset, -_HALF.x, _HALF.x, [[-11.0, DOOR_WIDTH]], [3.5, 12.0])
	_wall(batch, plot, false, -_HALF.x + inset, -_HALF.y + WALL, _HALF.y - WALL, [[-1.5, DOOR_WIDTH]], [])
	_wall(batch, plot, false, _HALF.x - inset, -_HALF.y + WALL, _HALF.y - WALL, [], [-7.0])
	# The corridor's two walls, and the walls between the rooms on either side of it. Two rooms in a row are joined, so
	# there is always another way round.
	_wall(batch, plot, true, -3.0, -_HALF.x + WALL, _HALF.x - WALL, [[-12.0, DOOR_WIDTH], [0.0, DOOR_WIDTH], [12.0, DOOR_WIDTH]], [])
	_wall(batch, plot, true, 0.0, -_HALF.x + WALL, _HALF.x - WALL, [[-11.0, DOOR_WIDTH], [1.0, DOOR_WIDTH], [12.0, DOOR_WIDTH]], [])
	_wall(batch, plot, false, -6.0, -_HALF.y + WALL, -3.0 - inset, [[-6.5, DOOR_WIDTH]], [])
	_wall(batch, plot, false, 6.0, -_HALF.y + WALL, -3.0 - inset, [], [])
	_wall(batch, plot, false, -4.0, inset, _HALF.y - WALL, [[7.0, DOOR_WIDTH]], [])
	_wall(batch, plot, false, 6.0, inset, _HALF.y - WALL, [], [])

	_furnish(batch, plot)

	# Offices above, closed: their underside is the ceiling.
	var upper := Vector3(plot.size.x, _TOP - CEILING, plot.size.y)
	batch.add_solid("concrete", at.call(0.0, (CEILING + _TOP) * 0.5, 0.0), upper, BuildingKit.FACE_SIDES)
	batch.add_box("ceiling_board", at.call(0.0, (CEILING + _TOP) * 0.5, 0.0), upper, BuildingKit.FACE_BOTTOM)
	BuildingKit.roof(batch, plot, _TOP, rng)
	for storey in 2:
		BuildingKit.window_band(batch, plot, BuildingKit.GROUND_FLOOR_M + storey * BuildingKit.FLOOR_M + 0.9, 1.5, rng)
	for door: StringName in DOORS:
		var out: Vector3 = DOORS[door][1]
		var across := Vector3.UP.cross(out).abs()
		var canopy := place(plot, DOORS[door][0]) + out * 0.7 + Vector3.UP * 3.35
		batch.add_box("awning_1", canopy, across * (DOOR_WIDTH + 1.0) + out.abs() * 1.4 + Vector3.UP * 0.12, BuildingKit.FACE_ALL)


# A wall along x (`along_x`) or z at `line`, from `from` to `to`, with doorways at `doors` ([middle, width]) and barred
# windows centred on `windows`.
static func _wall(batch: BuildingKit.Batch, plot: Rect2, along_x: bool, line: float, from: float, to: float, doors: Array, windows: Array) -> void:
	var outside := absf(absf(line) - (_HALF.y if along_x else _HALF.x)) < WALL
	var part := func(a: float, b: float, low: float, high: float) -> void:
		if b - a < 0.01:
			return
		var middle := (a + b) * 0.5
		var centre := Vector3(middle, (low + high) * 0.5, line) if along_x else Vector3(line, (low + high) * 0.5, middle)
		var size := Vector3(b - a, high - low, WALL) if along_x else Vector3(WALL, high - low, b - a)
		batch.add_solid("concrete" if outside else "plaster", place(plot, centre), size, BuildingKit.FACE_ALL)
		if outside:
			# The room's side of an outside wall is plastered like the rest.
			var inward := -signf(line) * (WALL * 0.5 + 0.005)
			var skin := Vector3(0.0, 0.0, inward) if along_x else Vector3(inward, 0.0, 0.0)
			batch.add_box("plaster", place(plot, centre) + skin, (Vector3(size.x, size.y, 0.01) if along_x else Vector3(0.01, size.y, size.z)), BuildingKit.FACE_SIDES)
	var openings := []
	for door: Array in doors:
		openings.append([door[0] - door[1] * 0.5, door[0] + door[1] * 0.5, false])
	for window: float in windows:
		openings.append([window - 1.0, window + 1.0, true])
	openings.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var at := from
	for opening: Array in openings:
		part.call(at, opening[0], 0.0, CEILING)
		part.call(opening[0], opening[1], DOOR_HEIGHT, CEILING)
		if opening[2]:
			part.call(opening[0], opening[1], 0.0, 1.05)
			for bar in 6:
				var along: float = opening[0] + 0.2 + bar * 0.32
				var spot := Vector3(along, 1.78, line) if along_x else Vector3(line, 1.78, along)
				batch.add_box("painted_metal", place(plot, spot), Vector3(0.035, 1.46, 0.035), BuildingKit.FACE_SIDES)
		at = opening[1]
	part.call(at, to, 0.0, CEILING)


static func _furnish(batch: BuildingKit.Batch, plot: Rect2) -> void:
	var desk := func(x: float, z: float, long_x := true) -> void:
		batch.add_solid("painted_metal", place(plot, Vector3(x, 0.45, z)), Vector3(2.0, 0.9, 0.9) if long_x else Vector3(0.9, 0.9, 2.0))
		batch.add_box("void", place(plot, Vector3(x, 1.12, z)), Vector3(0.5, 0.36, 0.06) if long_x else Vector3(0.06, 0.36, 0.5), BuildingKit.FACE_ALL)
	var cabinets := func(x: float, z: float, long_x := true) -> void:
		batch.add_solid("corrugated_metal", place(plot, Vector3(x, 0.95, z)), Vector3(2.4, 1.9, 0.6) if long_x else Vector3(0.6, 1.9, 2.4))
	# The hall: a counter across the way in.
	batch.add_solid("painted_metal", place(plot, Vector3(-3.0, 0.55, -6.8)), Vector3(2.6, 1.1, 0.7))
	batch.add_solid("painted_metal", place(plot, Vector3(3.2, 0.55, -6.8)), Vector3(3.0, 1.1, 0.7))
	# The freight desk.
	desk.call(-12.0, -6.5)
	cabinets.call(-7.6, -3.6)
	cabinets.call(-17.3, -5.2, false)
	# The clerks' room.
	desk.call(9.5, -8.0)
	desk.call(14.0, -8.0)
	desk.call(14.0, -5.0)
	cabinets.call(17.3, -5.0, false)
	# The corridor: somewhere to stand out of sight.
	batch.add_solid("container_1", place(plot, Vector3(5.0, 0.6, -0.6)), Vector3(1.2, 1.2, 0.8))
	batch.add_solid("container_0", place(plot, Vector3(-5.5, 0.6, -2.4)), Vector3(1.2, 1.2, 0.8))
	# The store: crates.
	for crate: Array in [[-15.5, 2.2, 1.4], [-15.5, 8.8, 1.8], [-13.6, 5.8, 1.1], [-6.0, 2.4, 1.3], [-7.6, 5.4, 1.2]]:
		batch.add_solid("container_%d" % (int(crate[1]) % 3), place(plot, Vector3(crate[0], crate[2] * 0.5, crate[1])), Vector3.ONE * crate[2])
	# The back office.
	desk.call(1.0, 5.6)
	cabinets.call(5.4, 2.4, false)
	# Records: a row of cabinets down the middle.
	cabinets.call(9.0, 5.5)
	cabinets.call(14.6, 5.5)


## The lights and the sign, which are nodes and not part of the mesh. They have no colliders.
static func dress(into: Node3D, plot: Rect2) -> void:
	for local in _LAMPS:
		var lamp := OmniLight3D.new()
		lamp.position = place(plot, local + Vector3.UP * (CEILING - 0.5))
		lamp.light_color = Color(1.0, 0.86, 0.66)
		lamp.light_energy = 2.4
		lamp.omni_range = 8.0
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 70.0
		lamp.distance_fade_length = 20.0
		into.add_child(lamp)
		into.add_child(_tube(place(plot, local + Vector3.UP * (CEILING - 0.05)), Vector3(1.3, 0.06, 0.16), Color(1.0, 0.9, 0.72)))
	for door: StringName in DOORS:
		var out: Vector3 = DOORS[door][1]
		into.add_child(_tube(place(plot, DOORS[door][0]) + out * 0.5 + Vector3.UP * 3.24, Vector3(0.3, 0.1, 0.3), Color(1.0, 0.62, 0.22)))
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = _SIGN
	sign.font_size = 160
	sign.pixel_size = 0.0075
	sign.modulate = Color(0.95, 0.93, 0.85)
	sign.outline_size = 0
	sign.position = place(plot, Vector3(0.0, 4.25, -_HALF.y - 0.06))
	sign.rotation.y = PI
	into.add_child(sign)


## The lamps Castellan puts up once the office has been robbed: the yard in front of it and behind is lit.
static func floodlight(into: Node3D, plot: Rect2) -> void:
	for side: float in [-1.0, 1.0]:
		for x: float in [-10.0, 10.0]:
			var lamp := SpotLight3D.new()
			lamp.position = place(plot, Vector3(x, 7.0, side * (_HALF.y + 0.4)))
			lamp.rotation = Vector3(-1.05, 0.0 if side < 0.0 else PI, 0.0)
			lamp.light_color = Color(0.85, 0.93, 1.0)
			lamp.light_energy = 5.0
			lamp.spot_range = 22.0
			lamp.spot_angle = 48.0
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 120.0
			into.add_child(lamp)
			into.add_child(_tube(lamp.position, Vector3(0.5, 0.3, 0.2), Color(0.85, 0.93, 1.0)))


static func _tube(at: Vector3, size: Vector3, colour: Color) -> MeshInstance3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = colour
	glow.emission_enabled = true
	glow.emission = colour
	glow.emission_energy_multiplier = 2.5
	var box := BoxMesh.new()
	box.size = size
	box.material = glow
	var tube := MeshInstance3D.new()
	tube.mesh = box
	tube.position = at
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return tube
