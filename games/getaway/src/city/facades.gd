class_name Facades
extends RefCounted
## The fronts of the buildings: real walls, windows, doors and shutters in 3 m panels, with fire escapes, air
## conditioners, bins and neon signs, laid over the plain blocks BuildingKit draws.
##
## BuildingKit notes each building that faces a street in Batch.fronts and, while the panels are fetched, draws its
## plain walls DEPTH_M behind the building line to make room for them. dress() then stands a panel in every bay.
## Nothing here is solid: the building's own block is what things run into, and it is where it always was.
##
## A panel is drawn as one of many in a MultiMesh, one for each kind on each stretch of street. Past REACH_M they are
## not drawn, and the plain walls behind them, which have windows too, are what is seen.
##
## Without the downloads there are no fronts: everything here does nothing and the plain blocks are the city.

## How far the plain walls stand behind the panels.
const DEPTH_M := 0.5
## How far away the panels, and the small things on and under them, are still drawn.
const REACH_M := 125.0
const SMALL_REACH_M := 75.0
const SIGN_LIGHT_REACH_M := 60.0
## The panels are made for bays this wide and storeys this high, and are stretched a little to fit.
const PANEL_M := 3.0

## The ground floor's panels stop here, and the band the shop's name goes on fills the rest.
const _FASCIA_FROM_M := 3.4
const _PAVEMENT_M := 0.15
## The longest stretch drawn together.
const _STRETCH_M := 70.0

const _BRICK := "modular_factory_facade"
const _PLASTER := "modular_urban_apartments_facade"
# Each kind of panel: the meshes it is made of, and how many bays wide it is.
const _PANELS := {
	"brick_wall": [_BRICK, ["wall_standard_standard_01"], 1],
	"brick_window_0": [_BRICK, ["wall_window_centered_large_01", "window_centered_large_01"], 1],
	"brick_window_1": [_BRICK, ["wall_window_centered_medium_01", "window_centered_medium_01"], 1],
	"brick_window_2": [_BRICK, ["wall_window_centered_double_02", "window_centered_double_02"], 1],
	"brick_shop": [_BRICK, ["wall_window_tall_large_02", "window_tall_large_02"], 1],
	"brick_door": [_BRICK, ["wall_door_centered_large_01", "door_centered_large_01"], 1],
	"brick_shutter": [_BRICK, ["wall_door_garage_centered_01", "door_garage_centered_01"], 2],
	"brick_crown": [_BRICK, ["crown_standard_standard_01"], 1],
	"plaster_wall": [_PLASTER, ["wall_standard_standard_01"], 1],
	"plaster_window_0": [_PLASTER, ["wall_window_centered_large_01", "window_centered_large_01"], 1],
	"plaster_window_1": [_PLASTER, ["wall_window_centered_double_02", "window_centered_double_02"], 1],
	"plaster_window_2": [_PLASTER, ["wall_window_centered_large_02", "window_centered_large_02"], 1],
	"plaster_door": [_PLASTER, ["wall_door_centered_large_01", "door_centered_large_01"], 1],
	"plaster_crown": [_PLASTER, ["crown_standard_standard_01"], 1],
}
# Bricks and plaster come in one colour each; these turn a street of them into different buildings.
const _TINTS := {
	"brick": [Color(1.0, 1.0, 1.0), Color(0.72, 0.68, 0.68), Color(0.5, 0.5, 0.54), Color(1.05, 0.92, 0.8), Color(0.85, 0.62, 0.55)],
	"plaster": [Color(0.5, 0.72, 0.92), Color(0.78, 1.0, 1.15), Color(0.55, 0.85, 0.85), Color(0.95, 1.05, 0.95), Color(0.42, 0.52, 0.62)],
	"metal": [Color(0.8, 0.85, 0.9), Color(0.55, 0.65, 0.7), Color(0.75, 0.6, 0.5)],
}
const _LIT_HOMES := 0.42
const _LIT_SHOPS := 0.8

# What the shops are called, each with the colour of its neon.
const _SIGNS := [
	["NOODLES", Color(1.0, 0.25, 0.3)], ["PAWN", Color(1.0, 0.75, 0.2)], ["HOTEL", Color(0.3, 0.75, 1.0)],
	["LAUNDRY", Color(0.35, 0.9, 1.0)], ["BAR", Color(1.0, 0.2, 0.65)], ["24 HR", Color(0.4, 1.0, 0.55)],
	["DINER", Color(1.0, 0.45, 0.2)], ["KEYS CUT", Color(1.0, 0.85, 0.35)], ["TATTOO", Color(0.75, 0.35, 1.0)],
	["BILLIARDS", Color(0.3, 1.0, 0.7)], ["RADIO REPAIR", Color(0.4, 0.65, 1.0)], ["FISH", Color(0.25, 0.85, 1.0)],
]
const _SHOP_WIDE_M := 11.0
const _SIGN_GLOW := 3.5

# A model's meshes by name, with its glass made into rooms: asset id -> {name -> [Mesh, Transform3D]}.
static var _meshes := {}
static var _room_material: ShaderMaterial
static var _neons := {}
static var _available := -1


## True when everything the fronts are made of has been fetched and imported.
static func available() -> bool:
	if _available < 0:
		_available = 1
		for id: String in [_BRICK, _PLASTER, "modular_fire_escape", "exterior_aircon_unit", "metal_trash_can", "utility_box_01", "fire_hydrant", "trashbag"]:
			if not AssetLib.has(id) or AssetLib.scene(id) == null:
				_available = 0
				break
	return _available == 1


## Stands the fronts of `fronts` (see BuildingKit.Batch) under `parent`. The same seed gives the same fronts.
static func dress(parent: Node3D, fronts: Array[Dictionary], seed_value: int) -> void:
	if fronts.is_empty() or not available():
		return
	var work := _Work.new()
	work.rng = Rng.new(seed_value ^ 0x5EED)
	for front in fronts:
		var look := _pick_look(front, work.rng)
		for side: int in front.sides:
			_dress_side(work, front, side, look)
	var root := Node3D.new()
	root.name = "Fronts"
	parent.add_child(root)
	work.build(root)


## Hydrants at the foot of some of the lamp posts, where the post and not the hydrant takes the knock.
static func add_hydrants(parent: Node3D, lamps: Array[Dictionary]) -> void:
	if not available():
		return
	var work := _Work.new()
	var n := 0
	for lamp in lamps:
		if lamp.kind != "street":
			continue
		n += 1
		if n % 4 != 0:
			continue
		var out := (lamp.lamp - lamp.foot) as Vector3
		out.y = 0.0
		var at := Transform3D(Basis.looking_at(-out.normalized(), Vector3.UP), (lamp.foot as Vector3) + (lamp.along as Vector3).normalized() * 0.4 + Vector3(0.0, _PAVEMENT_M, 0.0))
		work.stretch = "%d %d" % [roundi(at.origin.x / 90.0), roundi(at.origin.z / 90.0)]
		for part: String in ["fire_hydrant", "fire_hydrant_cap_01", "fire_hydrant_cap_02", "fire_hydrant_cap_03", "fire_hydrant_chain"]:
			work.add("fire_hydrant", part, at, Color.WHITE, Color.BLACK, true)
	var root := Node3D.new()
	root.name = "Hydrants"
	parent.add_child(root)
	work.build(root)


# ---- laying out a front ----


# What makes one building look like itself on all its sides.
static func _pick_look(front: Dictionary, rng: Rng) -> Dictionary:
	var family := "plaster" if front.walls == "concrete" else "brick"
	var skin := "metal" if front.walls in ["corrugated_metal", "painted_metal"] else family
	return {
		"family": family,
		"skin": skin,
		"tint": rng.pick(_TINTS[skin]),
		"window": "%s_window_%d" % [family, rng.randi_range(0, 2)],
		"fire_escape": family == "brick" and front.floors >= 3 and front.shop and rng.randf() < 0.55,
		"fascia": "awning_%d" % rng.randi_range(0, 2) if front.shop else "dry_concrete",
	}


static func _dress_side(work: _Work, front: Dictionary, side: int, look: Dictionary) -> void:
	var rng := work.rng
	var out := BuildingKit._side_normal(side)
	var along := Vector3.UP.cross(out)
	var length := BuildingKit._side_length(front.plot, side)
	var middle := BuildingKit._side_middle(front.plot, side)
	var bays := maxi(roundi(length / PANEL_M), 1)
	var bay := length / bays
	var wide := Basis(along * (bay / PANEL_M), Vector3.UP, out)
	# A panel's own corner is its bottom right, as seen from the street.
	var corner := func(i: int, y: float) -> Vector3: return middle + along * ((i + 1) * bay - length * 0.5) + Vector3(0.0, y, 0.0)
	var stretch_of := func(i: int) -> void: work.stretch = "%d %d" % [side, int(((i + 0.5) * bay + (middle.dot(along) - length * 0.5)) / _STRETCH_M + 100.0)]

	if not front.upper_only:
		var tall := wide * Basis.from_scale(Vector3(1.0, (_FASCIA_FROM_M - _PAVEMENT_M) / PANEL_M, 1.0))
		var lit_shop := 0.9 if rng.randf() < _LIT_SHOPS else 0.0
		var tone := rng.randf()
		var door_at := rng.randi_range(0, bays - 1)
		var i := 0
		while i < bays:
			var kind := "%s_wall" % look.family
			if i == door_at:
				kind = "%s_door" % look.family
			elif front.shop:
				kind = "brick_shop"
			elif look.family == "brick" and i + 1 < bays and i + 1 != door_at and rng.randf() < 0.3:
				kind = "brick_shutter"
			elif rng.randf() < 0.45:
				kind = look.window
			var span: int = _PANELS[kind][2]
			stretch_of.call(i)
			var room := Color(lit_shop, tone, rng.randf(), 1.0) if front.shop else _home(rng)
			work.add_panel(kind, Transform3D(tall, corner.call(i + span - 1, _PAVEMENT_M)), look, room)
			if kind.ends_with("wall") or (front.shop and i != door_at and rng.randf() < 0.12):
				_litter(work, corner.call(i, _PAVEMENT_M) - along * bay * 0.5, along, out)
			i += span
		stretch_of.call(floori(bays * 0.5))
		var band := Vector3(0.0, (_FASCIA_FROM_M + BuildingKit.GROUND_FLOOR_M) * 0.5, 0.0)
		work.batch.add_box(look.fascia, middle + band + out * (0.1 - DEPTH_M * 0.5), Vector3(length, BuildingKit.GROUND_FLOOR_M - _FASCIA_FROM_M, DEPTH_M + 0.2), BuildingKit.FACE_ALL, Basis(along, Vector3.UP, out))
		if front.shop:
			# A wide front is more than one shop, each with its own name.
			var shops := maxi(roundi(length / _SHOP_WIDE_M), 1)
			for shop in shops:
				if rng.randf() < 0.75:
					var centre := middle + along * length * ((shop + 0.5) / shops - 0.5)
					stretch_of.call(floori((shop + 0.5) / shops * bays))
					_sign(work, rng.pick(_SIGNS), centre, along, out, length / shops, rng.randf() < 0.45 and front.floors >= 2)

	var escape := rng.randi_range(1, maxi(bays - 2, 1)) if look.fire_escape and bays >= 4 else -1
	for storey in front.floors:
		var y: float = BuildingKit.GROUND_FLOOR_M + storey * BuildingKit.FLOOR_M
		var tall := wide * Basis.from_scale(Vector3(1.0, BuildingKit.FLOOR_M / PANEL_M, 1.0))
		for i in bays:
			stretch_of.call(i)
			# A bay with no window every so often, the same one all the way up, as a stairwell would be.
			var blank: bool = storey < front.first_windows or (bays > 4 and i % 5 == 3 and i != escape)
			var kind: String = "%s_wall" % look.family if blank else look.window
			work.add_panel(kind, Transform3D(tall, corner.call(i, y)), look, _home(rng))
			if not blank and i != escape and absi(i - escape) > 1 and rng.randf() < 0.1:
				var unit := "exterior_aircon_unit_rusted" if rng.randf() < 0.4 else "exterior_aircon_unit"
				work.add("exterior_aircon_unit", unit, Transform3D(Basis(along, Vector3.UP, out), corner.call(i, y + 0.34) - along * bay * 0.5 + out * 0.24), Color.WHITE, Color.BLACK, true)
	for i in bays:
		stretch_of.call(i)
		var top: float = front.height + (0.05 if look.family == "plaster" else 0.5)
		work.add_panel("%s_crown" % look.family, Transform3D(wide, corner.call(i, top)), look, Color.BLACK)
	if escape >= 0:
		stretch_of.call(escape)
		_fire_escape(work, corner.call(escape, 0.0) - along * bay * 0.5, Basis(along, Vector3.UP, out), front.floors)


# A home's window: most are dark, and no two lit ones are alike.
static func _home(rng: Rng) -> Color:
	var lit := lerpf(0.25, 0.85, rng.randf()) if rng.randf() < _LIT_HOMES else 0.0
	var tone := 0.1 * rng.randf() if rng.randf() < 0.75 else 0.9
	return Color(lit, tone, rng.randf(), 0.0)


# A platform with its railing at every floor, stairs between them, and a ladder drawn up at the bottom.
static func _fire_escape(work: _Work, foot: Vector3, facing: Basis, floors: int) -> void:
	# The kit's storeys are 4 m and its parts are placed about a point this far off the wall.
	var squash := Basis.from_scale(Vector3(1.0, BuildingKit.FLOOR_M / 4.0, 1.0))
	var iron := "modular_fire_escape"
	for storey in floors:
		var y := BuildingKit.GROUND_FLOOR_M + storey * BuildingKit.FLOOR_M + 0.1
		work.add(iron, iron + "_platform_middle", Transform3D(facing, foot + facing * Vector3(-0.08, y, 0.86)), Color.WHITE, Color.BLACK, true)
		work.add(iron, iron + "_railing_middle", Transform3D(facing, foot + facing * Vector3(0.0, y + 0.68, 1.11)), Color.WHITE, Color.BLACK, true)
		if storey + 1 < floors:
			work.add(iron, iron + "_stairs", Transform3D(facing * squash, foot + facing * Vector3(0.05, y + 2.4 * 0.8, 1.16)), Color.WHITE, Color.BLACK, true)
	work.add(iron, iron + "_ladder_bottom", Transform3D(facing * Basis.from_scale(Vector3(1.0, 0.55, 1.0)), foot + facing * Vector3(1.9, BuildingKit.GROUND_FLOOR_M + 0.2, 1.36)), Color.WHITE, Color.BLACK, true)


# Bins, bags or a utility box against the foot of the wall.
static func _litter(work: _Work, at: Vector3, along: Vector3, out: Vector3) -> void:
	var rng := work.rng
	var roll := rng.randf()
	if roll > 0.5:
		return
	var turned := func(offset: float, away: float, turn: float) -> Transform3D: return Transform3D(Basis(along, Vector3.UP, out) * Basis(Vector3.UP, turn), at + along * offset + out * away)
	if roll < 0.12:
		work.add("utility_box_01", "utility_box_01_box", turned.call(0.0, 0.25, 0.0), Color.WHITE, Color.BLACK, true)
		return
	for i in rng.randi_range(1, 3):
		var turn := rng.randf() * TAU
		if rng.randf() < 0.45:
			work.add("metal_trash_can", "metal_trash_can_rust" if rng.randf() < 0.5 else "metal_trash_can", turned.call(i * 0.7 - 0.7, 0.36, turn), Color.WHITE, Color.BLACK, true)
		else:
			work.add("trashbag", "trashbag", turned.call(i * 0.6 - 0.6, 0.34, turn), Color.WHITE, Color.BLACK, true)


# A shop's name in neon: along the band over the windows, or down a board that stands out over the pavement.
static func _sign(work: _Work, which: Array, middle: Vector3, along: Vector3, out: Vector3, length: float, blade: bool) -> void:
	var words: String = which[0]
	var colour: Color = which[1]
	if not blade:
		work.signs.append({"text": words, "colour": colour, "at": Transform3D(Basis(along, Vector3.UP, out), middle + out * 0.24 + Vector3(0.0, 3.7, 0.0)), "high": 0.42, "light": middle + out * 1.2 + Vector3(0.0, 3.3, 0.0), "lit": true})
		return
	var letters := words.replace(" ", "")
	var high := letters.length() * 0.62 + 0.3
	var at := middle + along * (length * 0.5 - 1.2) + out * 0.75 + Vector3(0.0, 4.5 + high * 0.5, 0.0)
	work.batch.add_box("void", at, Vector3(0.16, high, 0.9), BuildingKit.FACE_ALL, Basis(along, Vector3.UP, out))
	for face: float in [-1.0, 1.0]:
		# Each face is read from its own end of the street.
		var basis := Basis(-out * face, Vector3.UP, along * face)
		work.signs.append({"text": "\n".join(letters.split("")), "colour": colour, "at": Transform3D(basis, at + along * face * 0.09), "high": 0.56, "light": at + out * 0.4, "lit": face > 0.0})


# ---- drawing ----


## What has been laid out so far, gathered by stretch of street and mesh.
class _Work:
	var rng: Rng
	## Which stretch of street what is added next belongs to.
	var stretch := ""
	## Bands and sign boards.
	var batch := BuildingKit.Batch.new()
	## Each {text, colour, at, high, light, lit}: `high` is a letter's height, and `lit` whether it throws light.
	var signs: Array[Dictionary] = []
	# "<stretch>|<asset>|<mesh>|<skin>" -> {mesh, small, places, colours, rooms}.
	var _groups := {}

	func add_panel(kind: String, place: Transform3D, look: Dictionary, room: Color) -> void:
		var panel: Array = Facades._PANELS[kind]
		for mesh_name: String in panel[1]:
			var is_wall := mesh_name.begins_with("wall") or mesh_name.begins_with("crown")
			var skin := "metal" if look.skin == "metal" and mesh_name.begins_with("wall") else ""
			add(panel[0], mesh_name, place, look.tint if is_wall else Color.WHITE, room, false, skin)

	func add(asset: String, mesh_name: String, place: Transform3D, colour: Color, room: Color, small: bool, skin := "") -> void:
		var key := "%s|%s|%s|%s" % [stretch, asset, mesh_name, skin]
		var group: Dictionary = _groups.get_or_add(key, {})
		if group.is_empty():
			group.mesh = Facades._mesh(asset, mesh_name + skin)
			group.small = small
			group.places = [] as Array[Transform3D]
			group.colours = PackedColorArray()
			group.rooms = PackedColorArray()
		group.places.append(place)
		group.colours.append(colour)
		group.rooms.append(room)

	func build(root: Node3D) -> void:
		for key: String in _groups:
			var group: Dictionary = _groups[key]
			var places: Array[Transform3D] = group.places
			# Drawn about the middle of the stretch, so that how far away it is means something.
			var middle := Vector3.ZERO
			for place in places:
				middle += place.origin / places.size()
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.use_custom_data = true
			many.mesh = group.mesh
			many.instance_count = places.size()
			# All at once: a call for each panel's place, colour and room takes three times as long.
			var numbers := PackedFloat32Array()
			numbers.resize(places.size() * 20)
			var n := 0
			for i in places.size():
				var b := places[i].basis
				var o := places[i].origin - middle
				var c: Color = group.colours[i]
				var room: Color = group.rooms[i]
				for number: float in [b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, c.r, c.g, c.b, c.a, room.r, room.g, room.b, room.a]:
					numbers[n] = number
					n += 1
			many.buffer = numbers
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = many
			instance.position = middle
			_settle(instance, Facades.SMALL_REACH_M if group.small else Facades.REACH_M)
			root.add_child(instance)
		var mesh := batch.build_mesh()
		if mesh != null:
			var bands := MeshInstance3D.new()
			bands.name = "Bands"
			bands.mesh = mesh
			_settle(bands, 0.0)
			root.add_child(bands)
		for made in signs:
			_add_sign(root, made)

	# The plain walls behind cast the shadows and take part in the global illumination, so these need not.
	func _settle(instance: GeometryInstance3D, reach: float) -> void:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		instance.visibility_range_end = reach

	func _add_sign(root: Node3D, made: Dictionary) -> void:
		var colour: Color = made.colour
		var letters := TextMesh.new()
		letters.text = made.text
		letters.font_size = 64
		# The font's capitals are about 0.7 of its size.
		letters.pixel_size = made.high / (64.0 * 0.72)
		letters.depth = 0.05
		# Brings the letters of a name that runs down a board to 0.62 m apart.
		letters.line_spacing = -36.0
		letters.curve_step = 2.0
		letters.material = Facades._neon(colour)
		var instance := MeshInstance3D.new()
		instance.name = "Sign"
		instance.mesh = letters
		instance.transform = made.at
		_settle(instance, Facades.REACH_M)
		root.add_child(instance)
		if not made.lit:
			return
		var light := OmniLight3D.new()
		light.position = made.light
		light.light_color = colour
		light.light_energy = 2.2
		light.omni_range = 9.0
		light.omni_attenuation = 1.3
		light.light_volumetric_fog_energy = 1.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = Facades.SIGN_LIGHT_REACH_M
		light.distance_fade_length = 15.0
		root.add_child(light)


# One mesh of a model, ready to be drawn many at a time. A name ending in "metal" is a wall in corrugated steel.
static func _mesh(asset: String, mesh_name: String) -> Mesh:
	var known: Dictionary = _meshes.get_or_add(asset, {})
	if known.is_empty():
		var model: Node3D = AssetLib.scene(asset).instantiate()
		for node in model.find_children("*", "MeshInstance3D", true, false):
			known[String(node.name)] = _prepared((node as MeshInstance3D).mesh, "")
		model.free()
	if not known.has(mesh_name) and mesh_name.ends_with("metal"):
		known[mesh_name] = _prepared(known[mesh_name.trim_suffix("metal")], "metal")
	if not known.has(mesh_name):
		push_error('Facades: model "%s" has no mesh "%s".' % [asset, mesh_name])
		known[mesh_name] = QuadMesh.new()
	return known[mesh_name]


static func _prepared(from: Mesh, skin: String) -> Mesh:
	var mesh: Mesh = from.duplicate()
	for surface in mesh.get_surface_count():
		var material := from.surface_get_material(surface) as StandardMaterial3D
		if material == null:
			continue
		if material.resource_name.ends_with("glass"):
			mesh.surface_set_material(surface, _room())
			continue
		if skin == "metal":
			material = (BuildingKit.material("corrugated_metal") as StandardMaterial3D).duplicate()
			material.uv1_triplanar = true
			material.uv1_world_triplanar = true
			material.uv1_scale = Vector3.ONE / 3.0
		else:
			material = material.duplicate()
		material.vertex_color_use_as_albedo = true
		mesh.surface_set_material(surface, material)
	return mesh


# The glowing tube of one colour. Every sign of that colour shares it.
static func _neon(colour: Color) -> StandardMaterial3D:
	if not _neons.has(colour):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = _SIGN_GLOW
		_neons[colour] = material
	return _neons[colour]


static func _room() -> ShaderMaterial:
	if _room_material == null:
		_room_material = ShaderMaterial.new()
		_room_material.shader = preload("res://src/city/window_room.gdshader")
	return _room_material
