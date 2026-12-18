extends GutTest

const HARBOR := "harbor"
const OLD_TOWN := "old_town"

var _dir: String
var _path: String


func before_each():
	_dir = "user://test_heat_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_dir)
	_path = _dir + "/save.json"


func after_each():
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)


func _heat_after(event: StringName) -> float:
	var heat := HeatState.new()
	heat.add(HARBOR, event)
	return heat.get_heat(HARBOR)


## A HeatState with harbor at the given heat, built from saved data so the value doesn't depend on event amounts.
func _heat_at(value: float) -> HeatState:
	return HeatState.from_dict({HARBOR: value})


# --- HeatState: event amounts ---


func test_new_district_has_no_heat():
	assert_eq(HeatState.new().get_heat(HARBOR), 0.0)


func test_sighted_at_crime_adds_10():
	assert_eq(_heat_after(&"sighted_at_crime"), 10.0)


func test_property_damage_adds_2():
	assert_eq(_heat_after(&"property_damage"), 2.0)


func test_police_crash_adds_6():
	assert_eq(_heat_after(&"police_crash"), 6.0)


func test_shots_fired_adds_8():
	assert_eq(_heat_after(&"shots_fired"), 8.0)


func test_wounded_adds_15():
	assert_eq(_heat_after(&"wounded"), 15.0)


func test_killed_adds_30():
	assert_eq(_heat_after(&"killed"), 30.0)


func test_concussion_used_adds_3():
	assert_eq(_heat_after(&"concussion_used"), 3.0)


func test_events_add_up_within_a_district():
	var heat := HeatState.new()
	heat.add(HARBOR, &"shots_fired")
	heat.add(HARBOR, &"wounded")
	assert_eq(heat.get_heat(HARBOR), 23.0)


func test_districts_are_separate():
	var heat := HeatState.new()
	heat.add(HARBOR, &"killed")
	assert_eq(heat.get_heat(OLD_TOWN), 0.0)


func test_unknown_event_adds_nothing_and_warns():
	var heat := HeatState.new()
	heat.add(HARBOR, &"jaywalking")
	assert_eq(heat.get_heat(HARBOR), 0.0)
	assert_push_warning("jaywalking")


# --- HeatState: clamp, decay, thresholds ---


func test_clamped_to_100():
	var heat := HeatState.new()
	for i in 5:
		heat.add(HARBOR, &"killed")
	assert_eq(heat.get_heat(HARBOR), 100.0)


func test_decay_normal_and_lying_low():
	var heat := _heat_at(60.0)
	heat.on_day_passed(false)
	assert_eq(heat.get_heat(HARBOR), 48.0)
	heat.on_day_passed(true)
	assert_eq(heat.get_heat(HARBOR), 23.0)


func test_decay_stops_at_zero():
	var heat := _heat_at(10.0)
	heat.on_day_passed(false)
	assert_eq(heat.get_heat(HARBOR), 0.0)
	heat.on_day_passed(true)
	assert_eq(heat.get_heat(HARBOR), 0.0)


func test_decay_applies_to_every_district():
	var heat := HeatState.from_dict({HARBOR: 50.0, OLD_TOWN: 20.0})
	heat.on_day_passed(false)
	assert_eq(heat.get_heat(HARBOR), 38.0)
	assert_eq(heat.get_heat(OLD_TOWN), 8.0)


func test_level_threshold_at_50():
	assert_eq(HeatState.new().level(HARBOR), 1)
	assert_eq(_heat_at(49.9).level(HARBOR), 1)
	assert_eq(_heat_at(50.0).level(HARBOR), 2)
	assert_eq(_heat_at(100.0).level(HARBOR), 2)


func test_known_cars_flagged_at_30():
	assert_false(HeatState.new().flags_known_cars(HARBOR))
	assert_false(_heat_at(29.9).flags_known_cars(HARBOR))
	assert_true(_heat_at(30.0).flags_known_cars(HARBOR))
	assert_true(_heat_at(80.0).flags_known_cars(HARBOR))


# --- HabitMemory ---


func test_route_used_once_is_not_watched():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"escape_route", "tunnel_east", 3)
	assert_eq(habits.watched(HARBOR, 3), [])


func test_route_used_twice_in_5_days_is_watched():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"escape_route", "tunnel_east", 1)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 5)
	assert_eq(habits.watched(HARBOR, 5), ["tunnel_east"])


func test_hide_spot_used_twice_is_watched():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"hide_spot", "car_park_b", 2)
	habits.record(HARBOR, &"hide_spot", "car_park_b", 2)
	assert_eq(habits.watched(HARBOR, 2), ["car_park_b"])


func test_watched_lists_each_feature_once_in_order_of_first_use():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"hide_spot", "car_park_b", 0)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 0)
	habits.record(HARBOR, &"escape_route", "rail_yard", 1)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 1)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 2)
	habits.record(HARBOR, &"hide_spot", "car_park_b", 2)
	assert_eq(habits.watched(HARBOR, 2), ["car_park_b", "tunnel_east"])


func test_habits_are_kept_per_district():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"escape_route", "tunnel_east", 1)
	habits.record(OLD_TOWN, &"escape_route", "tunnel_east", 1)
	assert_eq(habits.watched(HARBOR, 1), [])
	assert_eq(habits.watched(OLD_TOWN, 1), [])


func test_old_uses_fall_out_after_5_days():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"escape_route", "tunnel_east", 0)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 2)
	assert_eq(habits.watched(HARBOR, 4), ["tunnel_east"], "day 0 is still one of the last 5 days on day 4")
	assert_eq(habits.watched(HARBOR, 5), [], "on day 5 the day-0 use is too old, leaving one use")
	# A fresh use pairs with the day-2 use, not with the day-0 one.
	habits.record(HARBOR, &"escape_route", "tunnel_east", 6)
	assert_eq(habits.watched(HARBOR, 6), ["tunnel_east"])
	assert_eq(habits.watched(HARBOR, 7), [])


func test_unknown_kind_is_not_recorded_and_warns():
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"favourite_cafe", "beans", 1)
	habits.record(HARBOR, &"favourite_cafe", "beans", 1)
	assert_eq(habits.watched(HARBOR, 1), [])
	assert_eq(habits.to_dict(), {})
	assert_push_warning("favourite_cafe")


# --- Saving ---


func test_round_trip():
	var heat := HeatState.new()
	heat.add(HARBOR, &"killed")
	heat.add(HARBOR, &"shots_fired")
	heat.add(OLD_TOWN, &"property_damage")
	var habits := HabitMemory.new()
	habits.record(HARBOR, &"escape_route", "tunnel_east", 3)
	habits.record(HARBOR, &"escape_route", "tunnel_east", 4)
	habits.record(HARBOR, &"hide_spot", "car_park_b", 4)

	# Through a real save file: JSON turns every nested number into a float.
	var save := SaveGame.new()
	save.data["heat"] = heat.to_dict()
	save.data["habits"] = habits.to_dict()
	assert_eq(save.save_to(_path), OK)
	var loaded := SaveGame.load_from(_path)
	assert_eq(loaded.last_load_notice, "")

	var heat_back := HeatState.from_dict(loaded.data["heat"])
	assert_eq(heat_back.get_heat(HARBOR), 38.0)
	assert_eq(heat_back.get_heat(OLD_TOWN), 2.0)
	assert_eq(heat_back.to_dict(), heat.to_dict())

	var habits_back := HabitMemory.from_dict(loaded.data["habits"])
	assert_eq(habits_back.watched(HARBOR, 4), ["tunnel_east"])
	assert_eq(habits_back.to_dict(), habits.to_dict())
	var day: Variant = habits_back.to_dict()[HARBOR][0]["day"]
	assert_eq(typeof(day), TYPE_INT, "days come back as whole numbers")


func test_to_dict_is_a_copy():
	var heat := _heat_at(40.0)
	heat.to_dict()[HARBOR] = 99.0
	assert_eq(heat.get_heat(HARBOR), 40.0)

	var habits := HabitMemory.new()
	habits.record(HARBOR, &"hide_spot", "car_park_b", 1)
	habits.to_dict()[HARBOR].clear()
	habits.record(HARBOR, &"hide_spot", "car_park_b", 1)
	assert_eq(habits.watched(HARBOR, 1), ["car_park_b"])


func test_heat_from_dict_clamps_and_skips_what_it_cannot_read():
	var heat := HeatState.from_dict({HARBOR: 250.0, OLD_TOWN: -5.0, "docks": "hot", 7: 20.0})
	assert_eq(heat.get_heat(HARBOR), 100.0)
	assert_eq(heat.get_heat(OLD_TOWN), 0.0)
	assert_eq(heat.get_heat("docks"), 0.0)
	assert_eq(heat.to_dict(), {HARBOR: 100.0})


func test_habits_from_dict_skips_what_it_cannot_read():
	var good := {"kind": "escape_route", "feature_id": "tunnel_east", "day": 3.0}
	var habits := HabitMemory.from_dict({
		HARBOR: [
			good,
			"not a use",
			{"kind": "favourite_cafe", "feature_id": "beans", "day": 3.0},
			{"kind": "escape_route", "feature_id": 12, "day": 3.0},
			{"kind": "escape_route", "feature_id": "tunnel_east", "day": "tuesday"},
			{"kind": "escape_route", "feature_id": "tunnel_east", "day": 3.5},
			{"kind": "escape_route", "feature_id": "tunnel_east"},
			good,
		],
		OLD_TOWN: "not a list",
	})
	assert_eq(habits.watched(HARBOR, 3), ["tunnel_east"])
	assert_eq(habits.to_dict(), {
		HARBOR: [
			{"kind": "escape_route", "feature_id": "tunnel_east", "day": 3},
			{"kind": "escape_route", "feature_id": "tunnel_east", "day": 3},
		],
	})
