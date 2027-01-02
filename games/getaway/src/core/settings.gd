class_name Settings
extends RefCounted
## Player settings that belong to the machine and not to a save: the quality preset, the render scale and how
## the car handles.

const PATH := "user://settings.cfg"
const PRESETS: Array[String] = ["High", "Low"]
const DEFAULT_PRESET := "High"

## The render scale that means "whatever the preset uses".
const RENDER_SCALE_AUTO := 0.0
## The smallest and largest render scale that can be asked for.
const RENDER_SCALE_MIN := 0.5
const RENDER_SCALE_MAX := 1.0

const _SECTION := "graphics"
const _KEY := "preset"
const _SCALE_KEY := "render_scale"
const _DRIVING := "driving"

## The quality preset: "High" or "Low". Assigning anything else leaves it unchanged.
var preset: String = DEFAULT_PRESET:
	set(value):
		if value in PRESETS:
			preset = value


## How much of the window's size the 3D view is drawn at before it is scaled up to fit: 1 draws every
## pixel, 0.75 draws three quarters as many each way. RENDER_SCALE_AUTO leaves it to the preset. Anything
## else is kept between RENDER_SCALE_MIN and RENDER_SCALE_MAX.
var render_scale := RENDER_SCALE_AUTO:
	set(value):
		render_scale = RENDER_SCALE_AUTO if value <= 0.0 else clampf(value, RENDER_SCALE_MIN, RENDER_SCALE_MAX)


## How the player's car answers them.
var driving := DriveTuning.new()


## Reads the settings file. A missing or unreadable file, or one naming an unknown preset, gives the defaults.
static func load_from(path: String = PATH) -> Settings:
	var settings := Settings.new()
	var config := ConfigFile.new()
	if config.load(path) == OK:
		var stored: Variant = config.get_value(_SECTION, _KEY, DEFAULT_PRESET)
		if stored is String:
			settings.preset = stored
		var scale: Variant = config.get_value(_SECTION, _SCALE_KEY, RENDER_SCALE_AUTO)
		if scale is float or scale is int:
			settings.render_scale = scale
		for slider: StringName in DriveTuning.SLIDERS:
			var share: Variant = config.get_value(_DRIVING, slider, 1.0)
			if share is float or share is int:
				settings.driving.set(slider, float(share))
	return settings


func save_to(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value(_SECTION, _KEY, preset)
	config.set_value(_SECTION, _SCALE_KEY, render_scale)
	for slider: StringName in DriveTuning.SLIDERS:
		config.set_value(_DRIVING, slider, driving.get(slider))
	return config.save(path)
