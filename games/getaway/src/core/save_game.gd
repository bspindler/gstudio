class_name SaveGame
extends RefCounted
## The player's progress, and how it is read from and written to disk.
##
## Loading never fails. A file that can't be used gives a new game, an older file is brought up to date, and a value
## of the wrong type is reset to its default. Each of those leaves a sentence in last_load_notice for the player.
##
## The file is JSON, which has one number type. The numbers this class knows about come back with the right type:
## cash, reputation, day and the job_runs counts as int, heat values as float. Any other number, such as one inside
## habits, cars or arsenal, comes back as a float even if it was saved as an int.

## Version of the file format. Raise it when the shape of the data changes, and add the step to _migrate().
const VERSION := 1

const _VERSION_KEY := "version"
const _TMP_SUFFIX := ".tmp"
## An unusable save is copied here before a new game can be saved over it.
const _UNREADABLE_SUFFIX := ".unreadable"

var data: Dictionary = defaults()
## What the player should be told about the last load_from(). Empty when there is nothing to tell.
var last_load_notice := ""


## The data of a new game. Each call returns a fresh copy.
static func defaults() -> Dictionary:
	return {
		"cash": 0,
		"reputation": 0,
		"heat": {},  # district id -> heat, a float from 0 to 100
		"habits": {},
		"cars": [],
		"arsenal": [],
		"earned_weapons": [],
		"job_runs": {},  # job id -> times run, an int
		"day": 0,
	}


## Reads the save at path. A missing file is a first run: defaults and no notice.
static func load_from(path: String) -> SaveGame:
	var save := SaveGame.new()
	if not FileAccess.file_exists(path):
		return save

	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		save.last_load_notice = "The save file could not be read, so a new game was started." + _set_aside(path)
		return save
	var raw: Dictionary = json.data

	var version := _version_of(raw)
	if version < 0:
		save.last_load_notice = "The save file could not be read, so a new game was started." + _set_aside(path)
		return save
	if version > VERSION:
		save.last_load_notice = (
			"The save file is from a newer version of Getaway, so a new game was started." + _set_aside(path)
		)
		return save

	var notices: PackedStringArray = []
	if version < VERSION:
		_migrate(raw, version)
		notices.append("The save file was from an older version of Getaway and has been updated.")
	var reset := save._take(raw)
	if not reset.is_empty():
		notices.append("Part of the save file could not be read and was reset: %s." % ", ".join(reset))
	save.last_load_notice = " ".join(notices)
	return save


## Writes the save to path. The data goes to a temporary file first, which then replaces the old save in one step,
## so a crash part-way through leaves the old save untouched.
func save_to(path: String) -> Error:
	var contents := data.duplicate(true)
	contents[_VERSION_KEY] = VERSION
	var text := JSON.stringify(contents, "\t")

	var tmp_path := path + _TMP_SUFFIX
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(text)
	var write_error := file.get_error()
	file.close()
	if not written or write_error != OK:
		DirAccess.remove_absolute(tmp_path)
		return write_error if write_error != OK else ERR_FILE_CANT_WRITE

	var rename_error := DirAccess.rename_absolute(tmp_path, path)
	if rename_error != OK:
		DirAccess.remove_absolute(tmp_path)
	return rename_error


## The file's format version: 0 when it has none, -1 when the value isn't a whole number of 0 or more.
static func _version_of(raw: Dictionary) -> int:
	if not raw.has(_VERSION_KEY):
		return 0
	var value: Variant = raw[_VERSION_KEY]
	if not _is_whole_number(value) or value < 0:
		return -1
	return VERSION + 1 if value > VERSION else int(value)


## Brings raw, read from a file of an older version, up to VERSION. One step per version.
static func _migrate(raw: Dictionary, from_version: int) -> void:
	if from_version < 1:
		# Version 1 added earned weapons, which are never lost.
		if not raw.has("earned_weapons"):
			raw["earned_weapons"] = []


## Copies the unusable file beside itself so the next save doesn't destroy it. Returns the sentence that says so.
static func _set_aside(path: String) -> String:
	var kept_path := path + _UNREADABLE_SUFFIX
	if DirAccess.copy_absolute(path, kept_path) != OK:
		return ""
	return " The old file was kept as %s." % kept_path.get_file()


## Fills data from raw, a parsed file at the current version. Returns the keys that were missing or held a value
## of the wrong type and so were reset. Keys this class doesn't know are kept as they are.
func _take(raw: Dictionary) -> PackedStringArray:
	var reset: PackedStringArray = []
	data = defaults()
	for key: String in raw:
		if key == _VERSION_KEY:
			continue
		if not data.has(key):
			data[key] = raw[key]
			continue
		var value: Variant = _as_type_of(data[key], raw[key])
		if value == null:
			reset.append(key)
		else:
			data[key] = value
	for key: String in data:
		if not raw.has(key):
			reset.append(key)

	if not _keep_numbers(data["heat"], false):
		reset.append("heat")
	if not _keep_numbers(data["job_runs"], true):
		reset.append("job_runs")
	return reset


## value, as the type of default_value; null when it is some other kind of thing.
static func _as_type_of(default_value: Variant, value: Variant) -> Variant:
	match typeof(default_value):
		TYPE_INT:
			return int(value) if _is_whole_number(value) else null
		TYPE_DICTIONARY:
			return value if value is Dictionary else null
		TYPE_ARRAY:
			return value if value is Array else null
	return value


## Turns every value of numbers into an int (whole) or a float, and drops the entries that can't be.
## Returns false if anything was dropped.
static func _keep_numbers(numbers: Dictionary, whole: bool) -> bool:
	var all_kept := true
	for key: Variant in numbers.keys():
		var value: Variant = numbers[key]
		if whole and _is_whole_number(value):
			numbers[key] = int(value)
		elif not whole and (value is float or value is int):
			numbers[key] = float(value)
		else:
			numbers.erase(key)
			all_kept = false
	return all_kept


static func _is_whole_number(value: Variant) -> bool:
	return (value is float or value is int) and value == floorf(value) and absf(value) < 1e15
