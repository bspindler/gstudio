class_name HabitMemory
extends RefCounted
## What each district remembers of the player's habits: the escape routes and hiding spots used lately. A feature
## used often enough is watched by patrols on later jobs. SaveGame keeps to_dict() under its "habits" key.

const KINDS: Array[StringName] = [&"escape_route", &"hide_spot"]
## A use counts on the day it happened and for the days after it, WINDOW_DAYS days in all.
const WINDOW_DAYS := 5
## Uses inside the window that make a feature watched.
const WATCH_USES := 2

## District id -> the uses remembered there, oldest record first. Each use is
## {"kind": String, "feature_id": String, "day": int}.
var _uses: Dictionary[String, Array] = {}


## Notes that the player used a feature of the district on the given day. kind is one of KINDS; a use of any other
## kind is not recorded. Uses already too old to count on that day are forgotten.
func record(district: String, kind: StringName, feature_id: String, day: int) -> void:
	if kind not in KINDS:
		push_warning("HabitMemory: unknown habit kind '%s', so the use was not recorded." % kind)
		return
	var kept: Array = []
	for use: Dictionary in _uses.get(district, []):
		if day - use["day"] < WINDOW_DAYS:
			kept.append(use)
	kept.append({"kind": String(kind), "feature_id": feature_id, "day": day})
	_uses[district] = kept


## The ids of the district's features that patrols watch on the given day: those used WATCH_USES or more times in
## the WINDOW_DAYS days ending on that day. Each id is listed once, in order of first use.
func watched(district: String, day: int) -> Array[String]:
	var counts := {}  # [kind, feature_id] -> uses inside the window
	for use: Dictionary in _uses.get(district, []):
		var age: int = day - use["day"]
		if age >= 0 and age < WINDOW_DAYS:
			var key := [use["kind"], use["feature_id"]]
			counts[key] = counts.get(key, 0) + 1

	var out: Array[String] = []
	for key: Array in counts:
		var feature_id: String = key[1]
		if counts[key] >= WATCH_USES and feature_id not in out:
			out.append(feature_id)
	return out


## Every remembered use, as plain data for SaveGame's "habits" key.
func to_dict() -> Dictionary:
	var out := {}
	for district: String in _uses:
		out[district] = _uses[district].duplicate(true)
	return out


## A HabitMemory from saved data. A saved file holds days as floats, so they are turned back into whole numbers.
## Anything that isn't a readable use is left out.
static func from_dict(d: Dictionary) -> HabitMemory:
	var memory := HabitMemory.new()
	for district: Variant in d:
		if not (district is String and d[district] is Array):
			continue
		var uses: Array = []
		for saved: Variant in d[district]:
			var use := _read_use(saved)
			if not use.is_empty():
				uses.append(use)
		if not uses.is_empty():
			memory._uses[district] = uses
	return memory


## saved as a use, or an empty dictionary when it isn't one.
static func _read_use(saved: Variant) -> Dictionary:
	if not saved is Dictionary:
		return {}
	var kind: Variant = saved.get("kind")
	var feature_id: Variant = saved.get("feature_id")
	var day: Variant = saved.get("day")
	if not (kind is String or kind is StringName) or StringName(kind) not in KINDS:
		return {}
	if not feature_id is String:
		return {}
	if not (day is float or day is int) or day != floorf(day) or absf(day) >= 1e15:
		return {}
	return {"kind": String(kind), "feature_id": feature_id, "day": int(day)}
