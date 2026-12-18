class_name Settings
extends RefCounted
## Player settings that belong to the machine and not to a save: for now, only the quality preset.

const PATH := "user://settings.cfg"
const PRESETS: Array[String] = ["High", "Low"]
const DEFAULT_PRESET := "High"

const _SECTION := "graphics"
const _KEY := "preset"

## The quality preset: "High" or "Low". Assigning anything else leaves it unchanged.
var preset: String = DEFAULT_PRESET:
	set(value):
		if value in PRESETS:
			preset = value


## Reads the settings file. A missing or unreadable file, or one naming an unknown preset, gives the defaults.
static func load_from(path: String = PATH) -> Settings:
	var settings := Settings.new()
	var config := ConfigFile.new()
	if config.load(path) == OK:
		var stored: Variant = config.get_value(_SECTION, _KEY, DEFAULT_PRESET)
		if stored is String:
			settings.preset = stored
	return settings


func save_to(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value(_SECTION, _KEY, preset)
	return config.save(path)
