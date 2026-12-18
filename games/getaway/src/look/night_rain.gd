class_name NightRain
extends Node3D
## The night-rain look: the sky and environment, a faint moon, the rain, and the wet on the district's ground.
##
## It reads the quality preset from Settings when it starts; set_preset() changes it. It also keeps the
## streetlights to the preset's limit on shadowed lights, by shadowing only the ones nearest the camera.

## How bright the night sky photo is drawn. It lights the scene too, so it is kept low.
const SKY_ENERGY := 0.3
## How often the shadows are shared out again among the streetlights, in seconds.
const SHADOW_SHARE_INTERVAL_S := 0.25
## How far a streetlight takes to fade out past LookPresets.light_fade_begin_m, in metres.
const LIGHT_FADE_LENGTH_M := 40.0

## The node whose road, tarmac and concrete are made wet: the Harbor. It is wetted once, when the night
## starts; if the Harbor is built again, call WetSurface.soak() on it again.
@export var wet_root: NodePath

## The quality preset in use: "High" or "Low".
var preset := LookPresets.FALLBACK

var _since_shadow_share := SHADOW_SHARE_INTERVAL_S

@onready var _world: WorldEnvironment = $WorldEnvironment
@onready var _moon: DirectionalLight3D = $Moon


func _ready() -> void:
	# The scene carries a plain dark sky. The fetched night sky takes its place when it is there; when it
	# is not, AssetLib has warned once and the plain sky stays.
	var panorama := AssetLib.texture("night_sky", "_HDR.exr")
	if panorama != null:
		var sky := PanoramaSkyMaterial.new()
		sky.panorama = panorama
		sky.energy_multiplier = SKY_ENERGY
		_world.environment.sky.sky_material = sky
	set_preset(Settings.load_from().preset)
	var root := get_node_or_null(wet_root)
	if root != null:
		WetSurface.soak(root)


## Switches the whole look to a quality preset. An unknown name gives Low, with a warning.
func set_preset(new_preset: String) -> void:
	LookPresets.apply(_world.environment, get_viewport(), new_preset)
	preset = new_preset if LookPresets.has(new_preset) else LookPresets.FALLBACK
	_moon.shadow_enabled = LookPresets.moon_shadows(preset)
	_since_shadow_share = SHADOW_SHARE_INTERVAL_S


func _process(delta: float) -> void:
	_since_shadow_share += delta
	if _since_shadow_share >= SHADOW_SHARE_INTERVAL_S:
		_since_shadow_share = 0.0
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			share_out_shadows(camera.global_position)


## Shadows the streetlights nearest `from`, up to the preset's limit, and unshadows the rest. Lights far
## enough away fade out altogether.
func share_out_shadows(from: Vector3) -> void:
	var lights := get_tree().get_nodes_in_group(Streetlights.GROUP)
	lights.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	var limit := LookPresets.shadowed_light_limit(preset)
	var fade_begin := LookPresets.light_fade_begin_m(preset)
	for i in lights.size():
		var light: Light3D = lights[i]
		light.shadow_enabled = i < limit
		light.distance_fade_enabled = true
		light.distance_fade_begin = fade_begin
		light.distance_fade_length = LIGHT_FADE_LENGTH_M
