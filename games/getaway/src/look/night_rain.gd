class_name NightRain
extends Node3D
## The night-rain look: the sky and environment, a faint moon, the rain, and the wet on the district's ground.
##
## It reads the quality preset from Settings when it starts; set_preset() changes it. It also keeps the
## streetlights to the preset's limit on shadowed lights, by shadowing only the ones nearest the camera.
##
## Night in the rain is how every game starts. Setting `daylight` turns it into a dry, sunny day and back.

## How bright the night sky photo is drawn. It lights the scene too, so it is kept low.
const SKY_ENERGY := 0.3
## How often the shadows are shared out again among the streetlights, in seconds.
const SHADOW_SHARE_INTERVAL_S := 0.25
## The shadows are not shared out again until the camera has moved this far, in metres.
const SHADOW_SHARE_MIN_MOVE_M := 1.0
## How far a streetlight takes to fade out past LookPresets.light_fade_begin_m, in metres.
const LIGHT_FADE_LENGTH_M := 40.0

# The day: the share of the preset's depth fog that is left, what the moon becomes as the sun, and what the
# environment changes. Every property named here is read from the night first, and put back as it was.
const _DAY_FOG_SHARE := 0.25
# Without the sun's shadows it would shine into the tunnel and the garage, so by day they are always on,
# and reach less far on Low.
const _DAY_LOW_SHADOW_DISTANCE_M := 80.0
const _DAY_SUN := {
	"light_color": Color(1.0, 0.92, 0.78),
	"light_energy": 1.4,
	"light_volumetric_fog_energy": 1.0,
}
const _DAY_ENVIRONMENT := {
	"ambient_light_color": Color(0.72, 0.78, 0.9),
	"ambient_light_sky_contribution": 0.8,
	"ambient_light_energy": 0.8,
	"fog_light_color": Color(0.62, 0.69, 0.78),
	"fog_sky_affect": 0.1,
	"volumetric_fog_density": 0.004,
	"volumetric_fog_emission_energy": 0.0,
	"volumetric_fog_sky_affect": 0.1,
	"glow_intensity": 0.3,
}

## The node whose road, tarmac and concrete are made wet: the Harbor. It is wetted once, when the night
## starts; if the Harbor is built again, call WetSurface.soak() on it again.
@export var wet_root: NodePath

## Emitted when it starts or stops raining.
signal rain_changed(raining: bool)

## Whether it is raining. It rains all night here, so the road is wet: the game gives this to every car as
## its Car.surface_wet, and the cars drive on their wet grip.
var raining := true:
	set(value):
		if raining != value:
			raining = value
			rain_changed.emit(raining)

## Whether it is day: a warm sun in a clear sky, no rain, dry ground and the streetlights off. Nothing saves
## it, so every game starts at night.
var daylight := false:
	set(value):
		if daylight != value:
			daylight = value
			if is_node_ready():
				_show_time_of_day()
			raining = not daylight

## The quality preset in use: "High" or "Low".
var preset := LookPresets.FALLBACK
## The player's render scale, read from Settings when it starts: Settings.RENDER_SCALE_AUTO for the preset's.
var render_scale := Settings.RENDER_SCALE_AUTO

var _since_shadow_share := SHADOW_SHARE_INTERVAL_S
# The streetlights, where each one is, and whether it is shadowed. Lamps do not move, so this is read from
# the scene once and again only when the lamps themselves are replaced (see _find_lamps).
var _lamps: Array[Light3D] = []
var _lamp_positions := PackedVector3Array()
var _lamp_shadowed := PackedByteArray()
# Where the shadows were last shared out from.
var _shared_from := Vector3.INF
# The night as the scene made it, for putting back after a day.
var _night_sky: Material
var _night_environment := {}
var _night_sun := {}
var _night_shadow_distance_m := 0.0
var _preset_fog_density := 0.0
var _day_sky := ProceduralSkyMaterial.new()

@onready var _world: WorldEnvironment = $WorldEnvironment
@onready var _moon: DirectionalLight3D = $Moon
@onready var _rain: GPUParticles3D = $Rain


func _ready() -> void:
	# The day changes these, and every instance of the scene would otherwise share them.
	_world.environment = _world.environment.duplicate()
	_world.environment.sky = _world.environment.sky.duplicate()
	# The scene carries a plain dark sky. The fetched night sky takes its place when it is there; when it
	# is not, AssetLib has warned once and the plain sky stays.
	var panorama := AssetLib.texture("night_sky", "_HDR.exr")
	if panorama != null:
		var sky := PanoramaSkyMaterial.new()
		sky.panorama = panorama
		sky.energy_multiplier = SKY_ENERGY
		_world.environment.sky.sky_material = sky
	_night_sky = _world.environment.sky.sky_material
	for property: String in _DAY_ENVIRONMENT:
		_night_environment[property] = _world.environment.get(property)
	for property: String in _DAY_SUN:
		_night_sun[property] = _moon.get(property)
	_night_shadow_distance_m = _moon.directional_shadow_max_distance
	var settings := Settings.load_from()
	render_scale = settings.render_scale
	set_preset(settings.preset)
	var root := get_node_or_null(wet_root)
	if root != null:
		WetSurface.soak(root)


## Sets how much of the window's size the 3D view is drawn at (see Settings.render_scale), and applies it.
func set_render_scale(scale: float) -> void:
	render_scale = scale
	set_preset(preset)


## Switches the whole look to a quality preset. An unknown name gives Low, with a warning.
func set_preset(new_preset: String) -> void:
	LookPresets.apply(_world.environment, get_viewport(), new_preset, render_scale)
	preset = new_preset if LookPresets.has(new_preset) else LookPresets.FALLBACK
	_preset_fog_density = _world.environment.fog_density
	_show_sky_and_sun()
	# The lamps take the new preset's fade and shadow limit the next time the shadows are shared out.
	_lamps.clear()
	_since_shadow_share = SHADOW_SHARE_INTERVAL_S


func _process(delta: float) -> void:
	_since_shadow_share += delta
	if _since_shadow_share < SHADOW_SHARE_INTERVAL_S:
		return
	_since_shadow_share = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# Nothing changes while the camera stands still and the lamps are the ones already seen.
	var from := camera.global_position
	if _lamps_are_current() and from.distance_squared_to(_shared_from) < SHADOW_SHARE_MIN_MOVE_M * SHADOW_SHARE_MIN_MOVE_M:
		return
	share_out_shadows(from)


## Shadows the streetlights nearest `from`, up to the preset's limit, and unshadows the rest. Only a light
## whose shadow changes is touched.
func share_out_shadows(from: Vector3) -> void:
	if not _lamps_are_current():
		_find_lamps()
	_shared_from = from
	var count := _lamps.size()
	var limit := mini(LookPresets.shadowed_light_limit(preset), count)
	if limit <= 0:
		return
	var distances := PackedFloat32Array()
	distances.resize(count)
	for i in count:
		distances[i] = _lamp_positions[i].distance_squared_to(from)
	# The distance of the limit-th nearest lamp: every lamp nearer than it is shadowed, and lamps exactly
	# that far away take whatever places are left.
	var ordered := distances.duplicate()
	ordered.sort()
	var cutoff := ordered[limit - 1]
	var places_at_cutoff := limit
	for distance in distances:
		if distance < cutoff:
			places_at_cutoff -= 1
	for i in count:
		var shadowed := distances[i] < cutoff
		if distances[i] == cutoff and places_at_cutoff > 0:
			places_at_cutoff -= 1
			shadowed = true
		if shadowed != (_lamp_shadowed[i] == 1):
			_lamp_shadowed[i] = 1 if shadowed else 0
			_lamps[i].shadow_enabled = shadowed


# True while the lamps read by _find_lamps are still the district's lamps. Building the Harbor again frees
# the old ones and makes new ones.
func _lamps_are_current() -> bool:
	return (
		not _lamps.is_empty()
		and is_instance_valid(_lamps[0])
		and _lamps.size() == get_tree().get_node_count_in_group(Streetlights.GROUP)
	)


# Reads the streetlights from the scene and sets how far away they fade out, which goes by the preset.
func _find_lamps() -> void:
	_lamps.clear()
	_lamp_positions.clear()
	_lamp_shadowed.clear()
	# A district built during the day has its lamps lit: put them out.
	if daylight:
		_switch_streetlights()
	var fade_begin := LookPresets.light_fade_begin_m(preset)
	for node in get_tree().get_nodes_in_group(Streetlights.GROUP):
		var light := node as Light3D
		if light == null:
			continue
		light.distance_fade_enabled = true
		light.distance_fade_begin = fade_begin
		light.distance_fade_length = LIGHT_FADE_LENGTH_M
		_lamps.append(light)
		_lamp_positions.append(light.global_position)
		_lamp_shadowed.append(1 if light.shadow_enabled else 0)


# Puts the whole look into day or night.
func _show_time_of_day() -> void:
	_show_sky_and_sun()
	_rain.visible = not daylight
	_rain.emitting = not daylight
	var root := get_node_or_null(wet_root)
	if root != null:
		if daylight:
			WetSurface.dry(root)
		else:
			WetSurface.soak(root)
	_switch_streetlights()


# The part of the look that a preset also touches.
func _show_sky_and_sun() -> void:
	var env := _world.environment
	env.sky.sky_material = _day_sky if daylight else _night_sky
	var environment: Dictionary = _DAY_ENVIRONMENT if daylight else _night_environment
	for property: String in environment:
		env.set(property, environment[property])
	env.fog_density = _preset_fog_density * (_DAY_FOG_SHARE if daylight else 1.0)
	var sun: Dictionary = _DAY_SUN if daylight else _night_sun
	for property: String in sun:
		_moon.set(property, sun[property])
	_moon.shadow_enabled = daylight or LookPresets.moon_shadows(preset)
	var near_only := daylight and preset == LookPresets.FALLBACK
	_moon.directional_shadow_max_distance = _DAY_LOW_SHADOW_DISTANCE_M if near_only else _night_shadow_distance_m


# Switches every lamp's light, and the glow of the heads beside it.
func _switch_streetlights() -> void:
	var built := {}
	for node in get_tree().get_nodes_in_group(Streetlights.GROUP):
		(node as Node3D).visible = not daylight
		built[node.get_parent()] = true
	for lamps: Node in built:
		for heads in lamps.find_children("Heads_*", "MultiMeshInstance3D", false, false):
			var mesh := (heads as MultiMeshInstance3D).multimesh.mesh as BoxMesh
			var glow := mesh.material as StandardMaterial3D
			glow.emission_enabled = not daylight
			glow.albedo_color = Color(0.35, 0.36, 0.38) if daylight else Color.BLACK
