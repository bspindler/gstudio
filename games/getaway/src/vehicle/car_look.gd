class_name CarLook
extends Node3D
## What a car looks like: its bodywork, wheels, lamps and side windows. Add one as a child of a Car, named
## "Look". It builds everything from the car's spec and a CarBody style, so it always fits the collision box.
##
## The head lamps light the road. The tail lamps brighten while the driver brakes, and a white lamp comes on
## in reverse. The side windows are Breakables (scenes/breakables/car_window.tscn): a bullet or a blast
## breaks one, and so does a hard enough crash on its side of the car.
##
## The car's scene must have Wheels/FL, FR, RL and RR, each with a child named Spin: the tyres and rims are
## put under Spin, and Car moves and turns them.
##
## With `wear_model` the car is the detailed one (CarModel) in place of the built one, if it has been fetched. Its
## lamps, wheels and door windows answer the car in the same way.
##
## With a `street_model` it wears one of the street's detailed cars (StreetModel), if that has been fetched.

const WINDOW_SCENE := "res://scenes/breakables/car_window.tscn"

## A crash that changes the car's speed by this much, in m/s, breaks the windows on the side it came from.
## One from straight ahead or behind has to be twice as hard, and then every window goes.
const WINDOW_BREAK_SPEED_CHANGE := 6.0
## The share of a crash a window feels when it came from the car's other side, or from an end.
const WINDOW_FAR_SIDE_SHARE := 0.5

const HEADLIGHT_ENERGY := 40.0
const HEADLIGHT_RANGE_M := 75.0
const HEADLIGHT_ANGLE_DEG := 30.0
## How far the head lamps are dipped toward the road, in degrees.
const HEADLIGHT_DIP_DEG := 5.0
## How much of the beam shows in the mist. Low, or a car coming the other way whites out the view.
const HEADLIGHT_FOG_ENERGY := 0.2
## A car's head lamps fade out past this distance from the camera, over the length after it.
const HEADLIGHT_FADE_BEGIN_M := 120.0
const HEADLIGHT_FADE_LENGTH_M := 40.0

const HEAD_EMISSION := 8.0
## How brightly the tail lamps glow with the lights on, and with the brake on.
const TAIL_EMISSION := 1.6
const BRAKE_EMISSION := 9.0
## The red light the tail throws on the road behind, the same two ways.
const TAIL_GLOW_ENERGY := 0.5
const BRAKE_GLOW_ENERGY := 2.4
const REVERSE_EMISSION := 6.0
const REVERSE_GLOW_ENERGY := 1.2

const DEFAULT_PAINT := Color(0.5, 0.05, 0.05)

const _HEAD_COLOR := Color(1.0, 0.94, 0.82)
const _TAIL_COLOR := Color(1.0, 0.05, 0.03)
const _LENS_DEPTH_M := 0.05
const _SPOKES := 5
# Where the model's lamps are, on its right-hand side.
const _MODEL_LAMPS := {
	"head_lamp": Vector3(0.62, 0.62, -2.15), "tail_lamp": Vector3(0.4, 0.92, 1.72), "reverse_lamp": Vector3(0.3, 0.34, 2.02),
}

## Which CarBody style to build.
@export var style: StringName = &"saloon"
## The colour of the paint.
@export var paint := DEFAULT_PAINT
## Draw the detailed model, if it has been fetched. Set it before the car enters the tree. Only the player's car
## does: it has as many triangles as a street of built ones.
@export var wear_model := false
## Which StreetModel to wear, or "" for the built body. Set it before the car enters the tree.
@export var street_model: StringName = &""
## Whether the head lamps and tail lamps are lit.
@export var headlights_on := true:
	set(value):
		headlights_on = value
		_show_lights()

## The two head lamps, left then right. They cast no shadow until set_headlight_shadows(true).
var headlights: Array[SpotLight3D] = []
## The red light behind the car, and the white one that comes on in reverse.
var tail_glow: OmniLight3D
var reverse_glow: OmniLight3D

var _car: Car
var _windows: Array[Breakable] = []
# -1 for a window on the left of the car, +1 on the right, in the order of _windows.
var _window_sides: Array[float] = []
var _tail_lens: StandardMaterial3D
var _reverse_lens: StandardMaterial3D
var _head_lens: StandardMaterial3D
var _braking := false
var _reversing := false
var _one_beam := false
# CarModel's parts when this car wears it, else empty.
var _model := {}
# The street's car when this one wears it, else null.
var _street: StreetModel

# Materials every car shares, by name.
static var _shared := {}
# Paint, by colour: cars of one colour share it.
static var _paints := {}
# The bodywork and wheel meshes, by style and spec: building one takes a few milliseconds, and traffic
# puts a new car in the world every few seconds.
static var _body_meshes := {}
static var _wheel_meshes := {}


func _ready() -> void:
	_car = get_parent() as Car
	if _car == null or _car.spec == null:
		push_warning("CarLook '%s' is not under a Car with a spec, so it drew nothing." % name)
		set_process(false)
		return
	if not CarBody.has_style(style):
		push_warning('CarLook: no body style "%s"; drawing a saloon.' % style)
		style = &"saloon"
	if wear_model and style == &"saloon" and CarModel.available():
		_model = CarModel.parts()
	if _model.is_empty() and StreetModel.available(street_model):
		_build_street_model()
	elif _model.is_empty():
		_build_body()
		_build_wheels()
	else:
		_build_model_body()
		_build_model_wheels()
	_build_lamps()
	_build_windows()
	_car.crashed.connect(_on_crashed)
	_show_lights()


func _process(_delta: float) -> void:
	if _car.is_braking() != _braking or _car.is_reversing() != _reversing:
		_braking = _car.is_braking()
		_reversing = _car.is_reversing()
		_show_lights()


## The side windows, front to back on the left, then the same on the right. A broken one stays in the list.
func windows() -> Array[Breakable]:
	return _windows.duplicate()


## Hands every window the game's debris and heat, so that its pieces are tidied away and breaking it counts.
func setup_windows(context: Breakable.Context) -> void:
	for window in _windows:
		window.setup(context)


## Whether the head lamps cast shadows: only the High preset can afford it (see LookPresets).
func set_headlight_shadows(on: bool) -> void:
	for lamp in headlights:
		lamp.shadow_enabled = on


## Takes the head lamps out of the quality preset's hands: they cast no shadows on any preset. For traffic,
## which has too many lamps to shadow.
func keep_headlights_unshadowed() -> void:
	for lamp in headlights:
		lamp.remove_from_group(LookPresets.HEADLIGHT_GROUP)
		lamp.shadow_enabled = false


## Lights the road with one beam from the middle of the nose in place of two, and keeps it out of the mist.
## Both lenses still glow. For traffic: a dozen cars' lamps near the camera cost a couple of milliseconds a
## frame as pairs, and from outside the car one beam looks the same as two.
func use_one_beam() -> void:
	_one_beam = true
	var beam := headlights[0]
	beam.position.x = 0.0
	beam.light_energy = HEADLIGHT_ENERGY
	beam.light_volumetric_fog_energy = 0.0
	_show_lights()


## Sets how far from the camera the car's lights still shine: they fade out over `fade_m` past `reach_m`,
## and a light that has faded out costs nothing. The lenses glow at any distance.
func set_light_reach(reach_m: float, fade_m: float) -> void:
	for light: Light3D in headlights + [tail_glow, reverse_glow]:
		light.distance_fade_begin = reach_m
		light.distance_fade_length = fade_m


## True while the tail lamps show the brake.
func brake_lights_lit() -> bool:
	return _braking


# ---- building ----


# The built bodywork for this car's style and size, made once.
func _built_body_mesh() -> Mesh:
	var spec := _car.spec
	var key := "%s %s %s %s %s" % [style, spec.length, spec.width, spec.height, spec.wheel_radius]
	if not _body_meshes.has(key):
		var shell := CarBody.Shell.new()
		CarBody.add_to(shell, style, spec)
		_body_meshes[key] = shell.mesh({
			"paint": _paint_material(DEFAULT_PAINT),
			"glass": _material("glass"),
			"trim": _material("trim"),
			"plate": _material("plate"),
		})
	return _body_meshes[key]


func _build_body() -> void:
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _built_body_mesh()
	# A car moves, so it is no part of the still scene the global illumination is worked out from.
	body.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	_put_paint_on(body)
	add_child(body)


## Gives a built car a new colour.
func repaint(colour: Color) -> void:
	paint = colour
	if _street != null:
		_street.repaint(colour)
		return
	var body := get_node_or_null("Body") as MeshInstance3D
	if body == null:
		return
	if _model.is_empty():
		_put_paint_on(body)
	else:
		_dress_model(body)


func _build_street_model() -> void:
	_street = StreetModel.of(street_model, _car)
	add_child(_street)
	_street.repaint(paint)
	_add_shadow(StreetModel.parts(street_model).height)


func _build_model_body() -> void:
	_make_lenses()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _model.body
	body.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	_dress_model(body)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	_add_shadow(body.mesh.get_aabb().end.y)


# Every lamp near a detailed car draws it again for its shadow, so the built body, which has a hundredth of the
# triangles, casts the shadow in its place, pressed or stretched to the model's height.
func _add_shadow(height: float) -> void:
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = _built_body_mesh()
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.scale.y = height / shadow.mesh.get_aabb().end.y
	add_child(shadow)


# This car's paint and lamps, over the surfaces of the shared model that are paint, glass and lenses.
func _dress_model(body: MeshInstance3D) -> void:
	var materials := {
		"paint": _paint_material(paint),
		"second_paint": _material("carbon"),
		"glass": _material("car_glass"),
		"head": _head_lens,
		"tail": _tail_lens,
	}
	for surface in body.mesh.get_surface_count():
		var material: Material = materials.get(_model.body_roles[surface])
		if material != null:
			body.set_surface_override_material(surface, material)


# A whole wheel under each Spin. The model's wheels are a little bigger and wider apart than the ones the car rolls
# on, so Spin is moved to where the model's axle is: Car turns it and never moves it.
func _build_model_wheels() -> void:
	var radius: float = _model.wheel_radius
	var corners: Array[String] = ["FL", "FR", "RL", "RR"]
	for i in corners.size():
		var spin := get_node_or_null("../Wheels/%s/Spin" % corners[i]) as Node3D
		if spin == null:
			push_warning("CarLook: '%s' has no Wheels/%s/Spin, so that wheel is not drawn." % [_car.name, corners[i]])
			continue
		var hub := spin.get_parent() as Node3D
		var centre: Vector3 = _model.wheel_centres[i]
		spin.position = Vector3(centre.x - hub.position.x, radius - _car.spec.wheel_radius, centre.z - hub.position.z)
		for part: Array in [["Wheel", _model.wheels[i % 2], spin], ["Caliper", _model.calipers[i % 2], hub]]:
			var instance := MeshInstance3D.new()
			instance.name = part[0]
			instance.mesh = part[1]
			instance.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part[2].add_child(instance)
			if part[2] == hub:
				instance.position = spin.position


# The mesh is shared and painted the default colour; this car's colour goes over it.
func _put_paint_on(body: MeshInstance3D) -> void:
	for surface in body.mesh.get_surface_count():
		if body.mesh.surface_get_material(surface) == _paint_material(DEFAULT_PAINT):
			body.set_surface_override_material(surface, _paint_material(paint))


static func _paint_material(colour: Color) -> StandardMaterial3D:
	if not _paints.has(colour):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.metallic = 0.3
		material.roughness = 0.4
		# A clear lacquer over the colour, sharp enough to mirror the street lamps: this is the wet look.
		material.clearcoat_enabled = true
		material.clearcoat = 1.0
		material.clearcoat_roughness = 0.04
		_paints[colour] = material
	return _paints[colour]


# A tyre, a rim and spokes under each wheel's Spin node. The spokes are what shows the wheel turning.
func _build_wheels() -> void:
	var radius := _car.spec.wheel_radius
	var width := Car.TYRE_HALF_WIDTH * 2.0
	if not _wheel_meshes.has(radius):
		_wheel_meshes[radius] = _make_wheel_meshes(radius, width)
	var tyre: Mesh = _wheel_meshes[radius][0]
	var rim: Mesh = _wheel_meshes[radius][1]
	var spoke_mesh: Mesh = _wheel_meshes[radius][2]
	# A cylinder stands along Y; an axle runs along X.
	var on_axle := Basis(Vector3.BACK, PI * 0.5)
	for corner: String in ["FL", "FR", "RL", "RR"]:
		var spin := get_node_or_null("../Wheels/%s/Spin" % corner) as Node3D
		if spin == null:
			push_warning("CarLook: '%s' has no Wheels/%s/Spin, so that wheel is not drawn." % [_car.name, corner])
			continue
		var outer := -1.0 if corner.ends_with("L") else 1.0
		for part: Array in [["Tyre", tyre], ["Rim", rim]]:
			var instance := MeshInstance3D.new()
			instance.name = part[0]
			instance.mesh = part[1]
			instance.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			instance.basis = on_axle
			spin.add_child(instance)
		var face := MeshInstance3D.new()
		face.name = "Spokes"
		face.mesh = spoke_mesh
		face.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		face.position = Vector3(outer * (width * 0.5 + 0.004), 0.0, 0.0)
		spin.add_child(face)


# The tyre, the rim and the spokes of a wheel of this radius.
static func _make_wheel_meshes(radius: float, width: float) -> Array[Mesh]:
	var tyre := CylinderMesh.new()
	tyre.top_radius = radius
	tyre.bottom_radius = radius
	tyre.height = width
	tyre.radial_segments = 24
	tyre.material = _material("rubber")
	var rim := CylinderMesh.new()
	rim.top_radius = radius * 0.64
	rim.bottom_radius = radius * 0.64
	rim.height = width + 0.006
	rim.radial_segments = 20
	rim.material = _material("trim")
	var spokes := CarBody.Shell.new()
	for i in _SPOKES:
		var turn := Basis(Vector3.RIGHT, TAU * i / _SPOKES)
		spokes.box("alloy", turn * Vector3(0.0, radius * 0.32, 0.0), Vector3(0.02, radius * 0.6, radius * 0.17), turn)
	spokes.box("alloy", Vector3.ZERO, Vector3(0.03, radius * 0.3, radius * 0.3))
	return [tyre, rim, spokes.mesh({"alloy": _material("alloy")})]


func _make_lenses() -> void:
	if _head_lens != null:
		return
	_head_lens = _lens(_HEAD_COLOR)
	_tail_lens = _lens(_TAIL_COLOR)
	_reverse_lens = _lens(Color.WHITE)


# Where a lamp is on this car: "head_lamp", "tail_lamp" or "reverse_lamp", on the left (-1) or the right (+1).
func _lamp_at(lamp: String, side: float) -> Vector3:
	if _street != null:
		return _street.lamp_at("head" if lamp == "head_lamp" else "tail") * Vector3(side, 1.0, 1.0)
	if _model.is_empty():
		return CarBody.lamp_position(style, _car.spec, lamp, side)
	return _MODEL_LAMPS[lamp] * Vector3(side, 1.0, 1.0)


func _build_lamps() -> void:
	var spec := _car.spec
	_make_lenses()
	for side: float in [-1.0, 1.0]:
		var corner := "L" if side < 0.0 else "R"
		var head := _lamp_at("head_lamp", side)
		# The models have head and tail lenses of their own.
		var built := _model.is_empty() and _street == null
		if built:
			_add_lens("HeadLamp" + corner, head, CarBody.lamp_size(style, "head_lamp"), _head_lens)
		var lamp := SpotLight3D.new()
		lamp.name = "Headlight" + corner
		lamp.position = head + Vector3(0.0, 0.0, -_LENS_DEPTH_M)
		lamp.rotation.x = -deg_to_rad(HEADLIGHT_DIP_DEG)
		lamp.light_color = _HEAD_COLOR
		lamp.light_energy = HEADLIGHT_ENERGY
		lamp.spot_range = HEADLIGHT_RANGE_M
		lamp.spot_angle = HEADLIGHT_ANGLE_DEG
		lamp.spot_attenuation = 0.75
		lamp.spot_angle_attenuation = 0.6
		lamp.light_volumetric_fog_energy = HEADLIGHT_FOG_ENERGY
		lamp.shadow_bias = 0.05
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = HEADLIGHT_FADE_BEGIN_M
		lamp.distance_fade_length = HEADLIGHT_FADE_LENGTH_M
		# Not the rain: see Rain.RENDER_LAYER.
		lamp.light_cull_mask &= ~(1 << (Rain.RENDER_LAYER - 1))
		lamp.add_to_group(LookPresets.HEADLIGHT_GROUP)
		add_child(lamp)
		headlights.append(lamp)
		if built:
			_add_lens("TailLamp" + corner, _lamp_at("tail_lamp", side), CarBody.lamp_size(style, "tail_lamp"), _tail_lens)
		if _street == null:
			_add_lens("ReverseLamp" + corner, _lamp_at("reverse_lamp", side), CarBody.lamp_size(style, "reverse_lamp"), _reverse_lens)
	var behind := Vector3(0.0, 0.35, spec.length * 0.5 + 0.7)
	tail_glow = _glow("TailGlow", behind, _TAIL_COLOR, 6.0)
	reverse_glow = _glow("ReverseGlow", behind, Color.WHITE, 7.0)


func _build_windows() -> void:
	var scene: PackedScene = load(WINDOW_SCENE)
	var holder := Node3D.new()
	holder.name = "Windows"
	add_child(holder)
	if not _model.is_empty():
		_build_model_windows(scene, holder)
		return
	if _street != null:
		_build_street_windows(scene, holder)
		return
	for side: float in [-1.0, 1.0]:
		for i in CarBody.window_count(style):
			var window: Breakable = scene.instantiate()
			window.name = "Window%s%d" % ["L" if side < 0.0 else "R", i + 1]
			window.transform = CarBody.window_transform(style, _car.spec, i, side)
			holder.add_child(window)
			_windows.append(window)
			_window_sides.append(side)


# The same breakable pane in each door, wearing the model's own glass.
func _build_model_windows(scene: PackedScene, holder: Node3D) -> void:
	for i in 2:
		var glass: Mesh = _model.door_glass[i]
		var window: Breakable = scene.instantiate()
		window.name = "Window%s1" % ("L" if i == 0 else "R")
		window.position = _model.door_glass_at[i]
		# The pane breaks along its own X and Y; a door's glass runs along the car.
		window.rotation.y = PI * 0.5
		var pane: MeshInstance3D = window.get_node("Whole/MeshInstance3D")
		pane.mesh = glass
		pane.material_override = _material("car_glass")
		pane.rotation.y = -PI * 0.5
		var shape := BoxShape3D.new()
		shape.size = Vector3(glass.get_aabb().size.z * 0.85, glass.get_aabb().size.y, 0.02)
		(window.get_node("Whole/CollisionShape3D") as CollisionShape3D).shape = shape
		holder.add_child(window)
		_windows.append(window)
		_window_sides.append(-1.0 if i == 0 else 1.0)


# The glass is in the model's picture, so the breakable pane over it is not drawn, and the model shows a hole once it goes.
func _build_street_windows(scene: PackedScene, holder: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		for i in _street.window_count():
			var window: Breakable = scene.instantiate()
			window.name = "Window%s%d" % ["L" if side < 0.0 else "R", i + 1]
			window.position = _street.window_at(i, side)
			window.rotation.y = PI * 0.5
			(window.get_node("Whole/MeshInstance3D") as MeshInstance3D).visible = false
			var shape := BoxShape3D.new()
			shape.size = Vector3(_street.window_size(i).x, _street.window_size(i).y, 0.02)
			(window.get_node("Whole/CollisionShape3D") as CollisionShape3D).shape = shape
			window.broken.connect(_show_broken_windows)
			holder.add_child(window)
			_windows.append(window)
			_window_sides.append(side)


func _show_broken_windows() -> void:
	var gone := Vector4.ZERO
	var each_side := _street.window_count()
	for i in _windows.size():
		if _windows[i].is_broken():
			gone[(0 if _window_sides[i] < 0.0 else 2) + i % each_side] = 1.0
	_street.show_broken(gone)


func _add_lens(lens_name: String, at: Vector3, size: Vector2, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, _LENS_DEPTH_M)
	box.material = material
	var lens := MeshInstance3D.new()
	lens.name = lens_name
	lens.mesh = box
	lens.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	lens.position = at
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lens)


func _glow(glow_name: String, at: Vector3, color: Color, reach: float) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.name = glow_name
	glow.position = at
	glow.light_color = color
	glow.omni_range = reach
	glow.omni_attenuation = 1.6
	# It lights the road and the wall behind, not the mist: with no shadow it would glow through the car.
	glow.light_volumetric_fog_energy = 0.0
	# No mirror image of it either: the wet road and the lacquer mirror the lens itself.
	glow.light_specular = 0.0
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = HEADLIGHT_FADE_BEGIN_M
	glow.distance_fade_length = HEADLIGHT_FADE_LENGTH_M
	add_child(glow)
	return glow


# A lens of this car's own: its glow changes with the brake and the gear, so it is not shared.
static func _lens(color: Color) -> StandardMaterial3D:
	var lens := StandardMaterial3D.new()
	lens.albedo_color = color * 0.2
	lens.roughness = 0.15
	lens.emission_enabled = true
	lens.emission = color
	lens.emission_energy_multiplier = 0.0
	return lens


static func _material(id: String) -> StandardMaterial3D:
	if _shared.has(id):
		return _shared[id]
	var material := StandardMaterial3D.new()
	match id:
		"glass":
			# Dark and mirror-smooth: at night a car's glass shows the street, not the inside. A metal reflects
			# in proportion to its albedo, so too dark a tint reflects nothing and reads as a hole.
			material.albedo_color = Color(0.22, 0.25, 0.3)
			material.metallic = 0.85
			material.roughness = 0.12
		"car_glass":
			# The model's glass: tinted, with the seats just showing through it.
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = Color(0.05, 0.06, 0.07, 0.72)
			material.metallic = 0.6
			material.roughness = 0.05
		"carbon":
			material.albedo_color = Color(0.02, 0.02, 0.022)
			material.metallic = 0.4
			material.roughness = 0.35
			material.clearcoat_enabled = true
			material.clearcoat = 1.0
			material.clearcoat_roughness = 0.08
		"trim":
			material.albedo_color = Color(0.025, 0.025, 0.028)
			material.roughness = 0.7
		"rubber":
			material.albedo_color = Color(0.03, 0.03, 0.035)
			material.roughness = 0.9
		"alloy":
			material.albedo_color = Color(0.62, 0.64, 0.67)
			material.metallic = 1.0
			material.roughness = 0.28
		"plate":
			material.albedo_color = Color(0.45, 0.45, 0.42)
			material.roughness = 0.5
	_shared[id] = material
	return material


# ---- lights and crashes ----


func _show_lights() -> void:
	if _tail_lens == null:
		return
	_head_lens.emission_energy_multiplier = HEAD_EMISSION if headlights_on else 0.0
	for i in headlights.size():
		headlights[i].visible = headlights_on and (i == 0 or not _one_beam)
	var braking := _braking
	_tail_lens.emission_energy_multiplier = BRAKE_EMISSION if braking else (TAIL_EMISSION if headlights_on else 0.0)
	tail_glow.light_energy = BRAKE_GLOW_ENERGY if braking else TAIL_GLOW_ENERGY
	tail_glow.visible = braking or headlights_on
	_reverse_lens.emission_energy_multiplier = REVERSE_EMISSION if _reversing else 0.0
	reverse_glow.light_energy = REVERSE_GLOW_ENERGY
	reverse_glow.visible = _reversing
	if _street != null:
		_street.show_lamps(_head_lens.emission_energy_multiplier, _tail_lens.emission_energy_multiplier, _reversing)


# A hard crash breaks the windows on the side it came from, and a harder one breaks them all.
func _on_crashed(impulse: float, _other: Node) -> void:
	var speed_change := impulse / _car.spec.mass
	var from := _car.last_crash_from.normalized() if _car.last_crash_from.length() > 0.001 else Vector3.ZERO
	var push := -(_car.global_basis * from)
	for i in _windows.size():
		var window := _windows[i]
		if window.is_broken():
			continue
		var facing := maxf(from.x * _window_sides[i], 0.0)
		if speed_change * lerpf(WINDOW_FAR_SIDE_SHARE, 1.0, facing) < WINDOW_BREAK_SPEED_CHANGE:
			continue
		# Not now: this runs inside the physics tick, and the pieces are new bodies.
		window.hit.call_deferred(impulse / Breakable.IMPULSE_PER_AMOUNT, window.global_position, push)
