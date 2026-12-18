class_name HeatState
extends RefCounted
## How hot each district is for the player, from 0 to 100. Heat rises with what the player is seen doing, falls as
## in-game days pass, and sets how hard the police respond. It carries over between jobs: SaveGame keeps to_dict()
## under its "heat" key.

const MAX_HEAT := 100.0
## Heat added by each event.
const EVENT_HEAT := {
	&"sighted_at_crime": 10.0,
	&"property_damage": 2.0,
	&"police_crash": 6.0,
	&"shots_fired": 8.0,
	&"wounded": 15.0,
	&"killed": 30.0,
	&"concussion_used": 3.0,
}
## Heat lost in every district per in-game day.
const DECAY_PER_DAY := 12.0
## Heat lost per in-game day spent lying low.
const DECAY_PER_DAY_LYING_LOW := 25.0
## From this heat up, the response starts at level 2.
const LEVEL_2_HEAT := 50.0
## From this heat up, police recognise the player's known cars on sight.
const KNOWN_CARS_HEAT := 30.0

## District id -> heat. A district with no heat has no entry.
var _heat: Dictionary[String, float] = {}


## The district's heat, from 0 to 100. A district never heard of has none.
func get_heat(district: String) -> float:
	return _heat.get(district, 0.0)


## Raises the district's heat by the amount for event, one of the EVENT_HEAT keys. An unknown event adds nothing.
func add(district: String, event: StringName) -> void:
	if not EVENT_HEAT.has(event):
		push_warning("HeatState: unknown heat event '%s', so no heat was added." % event)
		return
	_set_heat(district, get_heat(district) + EVENT_HEAT[event])


## One in-game day has passed: every district cools, faster when the player spent the day lying low.
func on_day_passed(lying_low: bool) -> void:
	var decay := DECAY_PER_DAY_LYING_LOW if lying_low else DECAY_PER_DAY
	for district: String in _heat.keys():
		_set_heat(district, _heat[district] - decay)


## The escalation level a police response in the district starts at: 1, or 2 once heat reaches LEVEL_2_HEAT.
func level(district: String) -> int:
	return 2 if get_heat(district) >= LEVEL_2_HEAT else 1


## True when police in the district recognise the player's known cars on sight.
func flags_known_cars(district: String) -> bool:
	return get_heat(district) >= KNOWN_CARS_HEAT


## The heat of every district that has any, as plain data for SaveGame's "heat" key.
func to_dict() -> Dictionary:
	var out := {}
	for district: String in _heat:
		out[district] = _heat[district]
	return out


## A HeatState from saved data. Values are clamped to 0..100, and entries that aren't a district id with a number
## are left out.
static func from_dict(d: Dictionary) -> HeatState:
	var state := HeatState.new()
	for district: Variant in d:
		var value: Variant = d[district]
		if district is String and (value is float or value is int):
			state._set_heat(district, float(value))
	return state


func _set_heat(district: String, value: float) -> void:
	var clamped := clampf(value, 0.0, MAX_HEAT)
	if clamped > 0.0:
		_heat[district] = clamped
	else:
		_heat.erase(district)
