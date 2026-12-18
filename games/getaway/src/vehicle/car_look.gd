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

const WINDOW_SCENE := "res://scenes/breakables/car_window.tscn"

## A crash that changes the car's speed by this much, in m/s, breaks the windows on the side it came from.
## One from straight ahead or behind has to be twice as hard, and then every window goes.
const WINDOW_BREAK_SPEED_CHANGE := 6.0
## The share of a crash a window feels when it came from the car's other side, or from an end.
const WINDOW_FAR_SIDE_SHARE := 0.5

const HEADLIGHT_ENERGY := 30.0
const HEADLIGHT_RANGE_M := 55.0
const HEADLIGHT_ANGLE_DEG := 36.0
## How far the head lamps are dipped toward the road, in degrees.
const HEADLIGHT_DIP_DEG := 4.0
## A car's head lamps fade out past this distance from the camera, over the length after it.
const HEADLIGHT_FADE_BEGIN_M := 120.0
const HEADLIGHT_FADE_LENGTH_M := 40.0

## How brightly the tail lamps glow with the lights on, and with the brake on.
const TAIL_EMISSION := 1.6
const BRAKE_EMISSION := 9.0
## The red light the tail throws on the road behind, the same two ways.
const TAIL_GLOW_ENERGY := 0.5
const BRAKE_GLOW_ENERGY := 2.4
const REVERSE_EMISSION := 6.0
const REVERSE_GLOW_ENERGY := 1.2

const _HEAD_COLOR := Color(1.0, 0.94, 0.82)
const _TAIL_COLOR := Color(1.0, 0.05, 0.03)
const _LENS_DEPTH_M := 0.05
const _SPOKES := 5

## Which CarBody style to build.
@export var style: StringName = &"saloon"
## The colour of the paint.
@export var paint := Color(0.5, 0.05, 0.05)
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

# Materials every car shares, by name.
static var _shared := {}


func _ready() -> void:
	_car = get_parent() as Car
	if _car == null or _car.spec == null:
		push_warning("CarLook '%s' is not under a Car with a spec, so it drew nothing." % name)
		set_process(false)
		return
	if not CarBody.has_style(style):
		push_warning('CarLook: no body style "%s"; drawing a saloon.' % style)
		style = &"saloon"
	_build_body()
	_build_wheels()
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


## True while the tail lamps show the brake.
func brake_lights_lit() -> bool:
	return _braking


# ---- building ----


func _build_body() -> void:
	var shell := CarBody.Shell.new()
	CarBody.add_to(shell, style, _car.spec)
	var body_paint := StandardMaterial3D.new()
	body_paint.albedo_color = paint
	body_paint.metallic = 0.3
	body_paint.roughness = 0.4
	# A clear lacquer over the colour, sharp enough to mirror the street lamps: this is the wet look.
	body_paint.clearcoat_enabled = true
	body_paint.clearcoat = 1.0
	body_paint.clearcoat_roughness = 0.04
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = shell.mesh({
		"paint": body_paint,
		"glass": _material("glass"),
		"trim": _material("trim"),
		"plate": _material("plate"),
	})
	add_child(body)


# A tyre, a rim and spokes under each wheel's Spin node. The spokes are what shows the wheel turning.
func _build_wheels() -> void:
	var radius := _car.spec.wheel_radius
	var width := Car.TYRE_HALF_WIDTH * 2.0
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
	var spoke_mesh := spokes.mesh({"alloy": _material("alloy")})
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
			instance.basis = on_axle
			spin.add_child(instance)
		var face := MeshInstance3D.new()
		face.name = "Spokes"
		face.mesh = spoke_mesh
		face.position = Vector3(outer * (width * 0.5 + 0.004), 0.0, 0.0)
		spin.add_child(face)


func _build_lamps() -> void:
	var spec := _car.spec
	_head_lens = _lens(_HEAD_COLOR)
	_tail_lens = _lens(_TAIL_COLOR)
	_reverse_lens = _lens(Color.WHITE)
	for side: float in [-1.0, 1.0]:
		var corner := "L" if side < 0.0 else "R"
		var head := CarBody.lamp_position(style, spec, "head_lamp", side)
		_add_lens("HeadLamp" + corner, head, CarBody.lamp_size(style, "head_lamp"), _head_lens)
		var lamp := SpotLight3D.new()
		lamp.name = "Headlight" + corner
		lamp.position = head + Vector3(0.0, 0.0, -_LENS_DEPTH_M)
		lamp.rotation.x = -deg_to_rad(HEADLIGHT_DIP_DEG)
		lamp.light_color = _HEAD_COLOR
		lamp.light_energy = HEADLIGHT_ENERGY
		lamp.spot_range = HEADLIGHT_RANGE_M
		lamp.spot_angle = HEADLIGHT_ANGLE_DEG
		lamp.spot_attenuation = 0.8
		lamp.spot_angle_attenuation = 0.6
		lamp.light_volumetric_fog_energy = 0.5
		lamp.shadow_bias = 0.05
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = HEADLIGHT_FADE_BEGIN_M
		lamp.distance_fade_length = HEADLIGHT_FADE_LENGTH_M
		# Not the rain: see Rain.RENDER_LAYER.
		lamp.light_cull_mask &= ~(1 << (Rain.RENDER_LAYER - 1))
		lamp.add_to_group(LookPresets.HEADLIGHT_GROUP)
		add_child(lamp)
		headlights.append(lamp)
		_add_lens("TailLamp" + corner, CarBody.lamp_position(style, spec, "tail_lamp", side), CarBody.lamp_size(style, "tail_lamp"), _tail_lens)
		_add_lens("ReverseLamp" + corner, CarBody.lamp_position(style, spec, "reverse_lamp", side), CarBody.lamp_size(style, "reverse_lamp"), _reverse_lens)
	var behind := Vector3(0.0, 0.35, spec.length * 0.5 + 0.7)
	tail_glow = _glow("TailGlow", behind, _TAIL_COLOR, 6.0)
	reverse_glow = _glow("ReverseGlow", behind, Color.WHITE, 7.0)


func _build_windows() -> void:
	var scene: PackedScene = load(WINDOW_SCENE)
	var holder := Node3D.new()
	holder.name = "Windows"
	add_child(holder)
	for side: float in [-1.0, 1.0]:
		for i in CarBody.window_count(style):
			var window: Breakable = scene.instantiate()
			window.name = "Window%s%d" % ["L" if side < 0.0 else "R", i + 1]
			window.transform = CarBody.window_transform(style, _car.spec, i, side)
			holder.add_child(window)
			_windows.append(window)
			_window_sides.append(side)


func _add_lens(lens_name: String, at: Vector3, size: Vector2, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, _LENS_DEPTH_M)
	box.material = material
	var lens := MeshInstance3D.new()
	lens.name = lens_name
	lens.mesh = box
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
			# Dark and mirror-smooth: at night a car's glass shows the street, not the inside.
			material.albedo_color = Color(0.05, 0.06, 0.07)
			material.metallic = 0.85
			material.roughness = 0.12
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
	_head_lens.emission_energy_multiplier = 8.0 if headlights_on else 0.0
	for lamp in headlights:
		lamp.visible = headlights_on
	var braking := _braking
	_tail_lens.emission_energy_multiplier = BRAKE_EMISSION if braking else (TAIL_EMISSION if headlights_on else 0.0)
	tail_glow.light_energy = BRAKE_GLOW_ENERGY if braking else TAIL_GLOW_ENERGY
	tail_glow.visible = braking or headlights_on
	_reverse_lens.emission_energy_multiplier = REVERSE_EMISSION if _reversing else 0.0
	reverse_glow.light_energy = REVERSE_GLOW_ENERGY
	reverse_glow.visible = _reversing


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
