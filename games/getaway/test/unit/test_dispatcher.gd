extends GutTest

const HARBOR := "harbor"
const SPACING := 100.0
const HERE := Vector3(0.0, 0.0, 0.0)
const TUNNEL := Vector3(0.0, 0.0, 200.0)
const CAR := {"model": "sedan", "colour": "red"}

var clock: Clock.ManualClock
var graph: RoadGraph
var heat: HeatState
var habits: HabitMemory


func before_each():
	clock = Clock.ManualClock.new()
	graph = _grid()
	heat = HeatState.new()
	habits = HabitMemory.new()


## A 5 x 5 grid of streets 100 m apart, centred on the origin.
func _grid() -> RoadGraph:
	var grid := RoadGraph.new()
	for row in 5:
		for col in 5:
			grid.add_node(Vector3((col - 2) * SPACING, 0.0, (row - 2) * SPACING))
	for row in 5:
		for col in 5:
			var node := row * 5 + col
			if col < 4:
				grid.add_edge(node, node + 1, "street", 2, 9.0)
			if row < 4:
				grid.add_edge(node, node + 5, "street", 2, 9.0)
	return grid


func _dispatcher(escalation: Escalation = null) -> Dispatcher:
	return Dispatcher.new(clock, Rng.new(7), graph, heat, habits, HARBOR, {"tunnel": TUNNEL}, escalation)


## Ticks the dispatcher through `seconds` in quarter-second steps (exact in binary, so the total is exact too).
func _run(dispatcher: Dispatcher, seconds: float) -> void:
	for step in int(seconds / 0.25):
		dispatcher.tick(0.25)


func _heat_to_level_2() -> void:
	heat = HeatState.from_dict({HARBOR: 55.0})


# --- Escalation and SearchArea ---


func test_escalation_ladder_starts_with_two_levels():
	var escalation := Escalation.new()
	assert_eq(escalation.levels, [{"units": 3, "roadblocks": false, "spikes": false}, {"units": 6, "roadblocks": true, "spikes": true}])


func test_escalation_accepts_extra_level():
	var escalation := Escalation.new()
	escalation.add_level({"units": 8, "roadblocks": true, "spikes": true, "helicopter": true})
	assert_eq(escalation.levels.size(), 3)
	assert_eq(escalation.levels[2].units, 8)
	assert_true(escalation.levels[2].helicopter, "a level keeps whatever else it was given")

	var dispatcher := _dispatcher(escalation)
	watch_signals(dispatcher)
	dispatcher.report_sighting(HERE, CAR)
	dispatcher.escalate_to(3)
	assert_eq(dispatcher.level(), 3)
	assert_signal_emitted_with_parameters(dispatcher, "escalated", [3])
	assert_eq(dispatcher.assignments().size(), 8, "the new level's units are all sent out")
	dispatcher.escalate_to(9)
	assert_eq(dispatcher.level(), 3, "there is nothing above the top level")


func test_escalation_level_without_its_fields_gets_safe_defaults():
	var escalation := Escalation.new()
	escalation.add_level({"units": 10})
	assert_eq(escalation.levels[2], {"units": 10, "roadblocks": false, "spikes": false})


func test_search_radius_grows_and_caps():
	var area := SearchArea.new(HERE)
	assert_eq(area.center, HERE)
	assert_eq(area.radius, 60.0)
	area.grow(10.0)
	assert_eq(area.radius, 100.0, "4 m a second")
	area.grow(1000.0)
	assert_eq(area.radius, 400.0, "never wider than 400 m")


func test_search_area_ignores_height():
	var area := SearchArea.new(HERE)
	assert_true(area.contains(Vector3(59.0, 7.0, 0.0)), "the elevated road above the area is in it")
	assert_false(area.contains(Vector3(61.0, 0.0, 0.0)))


# --- Dispatcher: the state machine ---


func test_starts_idle_with_nothing_out():
	var dispatcher := _dispatcher()
	assert_eq(dispatcher.state(), &"idle")
	assert_null(dispatcher.search_area())
	assert_eq(dispatcher.assignments(), {})
	assert_eq(dispatcher.roadblock_edges(), [])
	dispatcher.tick(100.0)
	assert_eq(dispatcher.state(), &"idle", "time passing starts nothing")


func test_sighting_starts_pursuit_with_last_known_pos():
	var dispatcher := _dispatcher()
	watch_signals(dispatcher)
	dispatcher.report_sighting(Vector3(100.0, 0.0, 0.0), CAR)
	assert_eq(dispatcher.state(), &"pursuit")
	assert_signal_emitted_with_parameters(dispatcher, "state_changed", [&"pursuit"])
	assert_eq(dispatcher.last_known_pos(), Vector3(100.0, 0.0, 0.0))
	assert_eq(dispatcher.car_description(), CAR)
	assert_eq(dispatcher.search_area().center, Vector3(100.0, 0.0, 0.0))
	assert_eq(dispatcher.search_area().radius, 60.0)
	assert_eq(dispatcher.assignments().size(), 3, "level 1 sends three units")
	for unit: int in dispatcher.assignments():
		assert_eq(dispatcher.assignments()[unit], Vector3(100.0, 0.0, 0.0), "every unit heads for the last known position")


func test_pursuit_follows_each_new_sighting():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	dispatcher.tick(0.5)
	dispatcher.report_sighting(Vector3(100.0, 0.0, 100.0), CAR)
	assert_eq(dispatcher.last_known_pos(), Vector3(100.0, 0.0, 100.0))
	assert_eq(dispatcher.search_area().center, Vector3(100.0, 0.0, 100.0))
	assert_eq(dispatcher.assignments()[0], Vector3(100.0, 0.0, 100.0))


func test_no_sighting_moves_to_search():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	watch_signals(dispatcher)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME - 0.25)
	assert_eq(dispatcher.state(), &"pursuit", "a moment out of sight is still a pursuit")
	assert_eq(dispatcher.search_area().radius, 60.0, "the area does not grow during a pursuit")
	dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"search")
	assert_signal_emitted_with_parameters(dispatcher, "state_changed", [&"search"])
	assert_eq(dispatcher.last_known_pos(), HERE)


func test_search_area_grows_while_searching():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	assert_eq(dispatcher.search_area().radius, 60.0)
	_run(dispatcher, 10.0)
	assert_eq(dispatcher.search_area().radius, 100.0)
	assert_eq(dispatcher.search_area().center, HERE)


func test_search_units_are_sent_to_junctions_inside_the_area():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 40.0)
	assert_eq(dispatcher.state(), &"search")
	var area := dispatcher.search_area()
	assert_gt(area.radius, 150.0, "wide enough to hold several junctions")
	var targets := dispatcher.assignments().values()
	assert_eq(targets.size(), 3)
	for target: Vector3 in targets:
		assert_true(area.contains(target), "%s is inside the search area" % target)
		assert_has(Array(graph.nodes), target, "units search at junctions")
	assert_eq(targets.count(targets[0]), 1, "units are spread over different junctions")


func test_search_does_not_repeat_a_junction_while_others_are_left():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	var sent := dispatcher.assignments().values()
	assert_eq(sent, [HERE, HERE, HERE], "only one junction in the first area")
	# The area grows to 120 m and then 180 m, each time with enough unvisited junctions for all three.
	for retask in 2:
		_run(dispatcher, Dispatcher.SEARCH_RETASK_TIME)
		for target: Vector3 in dispatcher.assignments().values():
			assert_does_not_have(sent, target, "retask %d" % (retask + 1))
			sent.append(target)


func test_search_starts_over_once_every_junction_is_used():
	var escalation := Escalation.new()
	escalation.levels[0].units = 6
	var dispatcher := _dispatcher(escalation)
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME + Dispatcher.SEARCH_RETASK_TIME)
	# Five junctions in the area, four of them unvisited, and six units.
	var targets := dispatcher.assignments().values()
	for node: Vector3 in graph.nodes:
		if dispatcher.search_area().contains(node):
			assert_has(targets, node, "every junction gets a unit, the used one included")
	assert_eq(targets.count(HERE), 1)


func test_searched_junctions_are_forgotten_on_a_sighting_and_on_giving_up():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 20.0)
	assert_false(dispatcher._searched.is_empty())
	dispatcher.report_sighting(HERE, CAR)
	assert_true(dispatcher._searched.is_empty(), "a pursuit starts the next search afresh")
	_run(dispatcher, Dispatcher.LOSE_TIME_L1)
	assert_eq(dispatcher.state(), &"gave_up")
	assert_true(dispatcher._searched.is_empty())


func test_same_seed_gives_same_search():
	var first := _dispatcher()
	var second := _dispatcher()
	for dispatcher: Dispatcher in [first, second]:
		dispatcher.report_sighting(HERE, CAR)
		_run(dispatcher, 40.0)
	assert_eq(first.assignments(), second.assignments())


func test_gives_up_after_45s_at_level1():
	assert_eq(Dispatcher.LOSE_TIME_L1, 45.0)
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	watch_signals(dispatcher)
	_run(dispatcher, 44.75)
	assert_eq(dispatcher.state(), &"search")
	dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"gave_up")
	assert_signal_emitted_with_parameters(dispatcher, "state_changed", [&"gave_up"])
	assert_eq(dispatcher.assignments(), {}, "every unit is stood down")
	assert_null(dispatcher.search_area())
	assert_eq(dispatcher.roadblock_edges(), [])


func test_gives_up_after_75s_at_level2():
	assert_eq(Dispatcher.LOSE_TIME_L2, 60.0)
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 59.75)
	assert_eq(dispatcher.state(), &"search")
	dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"gave_up")


func test_one_long_tick_gives_up_too():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	dispatcher.tick(60.0)
	assert_eq(dispatcher.state(), &"gave_up")


func test_new_sighting_resets_timer():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 40.0)
	assert_eq(dispatcher.state(), &"search")
	dispatcher.report_sighting(Vector3(100.0, 0.0, 0.0), CAR)
	assert_eq(dispatcher.state(), &"pursuit", "seen again: the chase is back on")
	assert_eq(dispatcher.search_area().radius, 60.0, "the search starts over round the new position")
	assert_eq(dispatcher.search_area().center, Vector3(100.0, 0.0, 0.0))
	for unit: int in dispatcher.assignments():
		assert_eq(dispatcher.assignments()[unit], Vector3(100.0, 0.0, 0.0), "the searching units are called back to the chase")
	_run(dispatcher, 44.75)
	assert_eq(dispatcher.state(), &"search", "45 s is counted from the last sighting, not the first")
	dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"gave_up")


func test_sighting_after_giving_up_starts_a_new_response():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	dispatcher.tick(60.0)
	dispatcher.report_sighting(Vector3(100.0, 0.0, 0.0), CAR)
	assert_eq(dispatcher.state(), &"pursuit")
	assert_eq(dispatcher.assignments().size(), 3)


# --- Dispatcher: escalation and roadblocks ---


func test_level1_has_no_roadblocks():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 20.0)
	assert_eq(dispatcher.level(), 1)
	assert_eq(dispatcher.roadblock_edges(), [])
	assert_eq(dispatcher.spike_edges(), [])


func test_response_starting_at_level2_says_so():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	watch_signals(dispatcher)
	dispatcher.report_sighting(HERE, CAR)
	assert_eq(dispatcher.level(), 2)
	assert_signal_emitted_with_parameters(dispatcher, "escalated", [2])
	assert_eq(dispatcher.assignments().size(), 6, "level 2 sends six units")
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 10.0)
	assert_signal_emit_count(dispatcher, "escalated", 1, "once, not on every sighting or tick")


func test_response_starting_at_level1_does_not_escalate():
	var dispatcher := _dispatcher()
	watch_signals(dispatcher)
	dispatcher.report_sighting(HERE, CAR)
	assert_signal_not_emitted(dispatcher, "escalated")


func test_level2_pursuit_has_no_roadblocks_before_a_search():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	for step in 20:
		dispatcher.report_sighting(Vector3(step * 10.0, 0.0, 0.0), CAR)
		dispatcher.tick(0.25)
		assert_eq(dispatcher.roadblock_edges(), [], "roadblocks cordon a search, not a live chase")


func test_level2_places_roadblocks_on_exits_from_search_area():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	assert_eq(dispatcher.state(), &"search")
	var blocked := dispatcher.roadblock_edges()
	assert_eq(blocked.size(), 4, "the four streets out of the junction the car was seen at")
	assert_eq(blocked, graph.exits_from(HERE, 60.0))
	assert_eq(dispatcher.spike_edges(), blocked, "level 2 lays spikes at every roadblock")


func test_roadblocks_hold_still_between_placements():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	var blocked := dispatcher.roadblock_edges()
	# 14.75 s of searching: the area grows from 60 m to 119 m, past the next junctions' streets.
	for step in 59:
		dispatcher.tick(0.25)
		assert_eq(dispatcher.roadblock_edges(), blocked, "unchanged at %.2f s" % ((step + 1) * 0.25))
	assert_ne(graph.exits_from(HERE, 60.0), graph.exits_from(HERE, 110.0), "the area's own exits did change meanwhile")


func test_roadblocks_move_out_to_the_grown_area_every_retask():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	var first := dispatcher.roadblock_edges()
	_run(dispatcher, Dispatcher.SEARCH_RETASK_TIME)
	var second := dispatcher.roadblock_edges()
	assert_eq(dispatcher.search_area().radius, 120.0)
	assert_eq(second, graph.exits_from(HERE, 120.0))
	assert_ne(second, first)
	_run(dispatcher, Dispatcher.SEARCH_RETASK_TIME - 0.25)
	assert_eq(dispatcher.roadblock_edges(), second, "and hold there until the next one")
	dispatcher.tick(0.25)
	assert_eq(dispatcher.roadblock_edges(), graph.exits_from(HERE, 180.0))


func test_roadblocks_stay_through_sightings_inside_them():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME + Dispatcher.SEARCH_RETASK_TIME)
	var blocked := dispatcher.roadblock_edges()
	assert_false(blocked.is_empty())
	# Seen again, driving east inside the 120 m ring of roadblocks.
	for step in 40:
		dispatcher.report_sighting(Vector3(step * 2.0, 0.0, 0.0), CAR)
		dispatcher.tick(0.25)
		assert_eq(dispatcher.state(), &"pursuit")
		assert_eq(dispatcher.roadblock_edges(), blocked, "unchanged with the car at x = %d" % (step * 2))
	# Lost again 20 m from the middle: the 60 m area is still inside the ring, so nothing moves yet.
	dispatcher.report_sighting(Vector3(20.0, 0.0, 0.0), CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME + 5.0)
	assert_eq(dispatcher.state(), &"search")
	assert_eq(dispatcher.roadblock_edges(), blocked)


func test_roadblocks_are_replaced_when_a_new_search_reaches_past_them():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME + Dispatcher.SEARCH_RETASK_TIME)
	var blocked := dispatcher.roadblock_edges()
	# Seen and lost again near the edge of the 120 m ring: the new 60 m area sticks out of it.
	var near_edge := Vector3(100.0, 0.0, 0.0)
	dispatcher.report_sighting(near_edge, CAR)
	assert_eq(dispatcher.roadblock_edges(), blocked, "still inside the ring when seen")
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	assert_eq(dispatcher.roadblock_edges(), graph.exits_from(near_edge, 60.0))


func test_roadblocks_are_lifted_when_the_car_is_seen_outside_them():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME + 5.0)
	assert_false(dispatcher.roadblock_edges().is_empty())
	dispatcher.report_sighting(Vector3(200.0, 0.0, 0.0), CAR)
	assert_eq(dispatcher.roadblock_edges(), [], "it got past them")
	assert_eq(dispatcher.spike_edges(), [])


func test_escalating_during_a_search_puts_roadblocks_out_at_once():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, 10.0)
	assert_eq(dispatcher.roadblock_edges(), [])
	dispatcher.escalate_to(2)
	var area := dispatcher.search_area()
	assert_eq(dispatcher.roadblock_edges(), graph.exits_from(area.center, area.radius))
	assert_false(dispatcher.roadblock_edges().is_empty())


func test_level_with_roadblocks_but_no_spikes_lays_no_spikes():
	var escalation := Escalation.new()
	escalation.levels[1].spikes = false
	_heat_to_level_2()
	var dispatcher := _dispatcher(escalation)
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	assert_false(dispatcher.roadblock_edges().is_empty())
	assert_eq(dispatcher.spike_edges(), [])


func test_queries_hand_out_copies():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	_run(dispatcher, Dispatcher.LOST_SIGHT_TIME)
	dispatcher.assignments().clear()
	dispatcher.roadblock_edges().clear()
	dispatcher.spike_edges().clear()
	assert_eq(dispatcher.assignments().size(), 6)
	assert_eq(dispatcher.roadblock_edges().size(), 4)
	assert_eq(dispatcher.spike_edges().size(), 4)


func test_level_with_no_units_sends_nobody():
	var escalation := Escalation.new()
	escalation.add_level({"roadblocks": true})
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	var dispatcher := _dispatcher(escalation)
	dispatcher.report_sighting(HERE, CAR)
	dispatcher.escalate_to(3)
	assert_eq(dispatcher.assignments(), {})
	_run(dispatcher, 20.0)
	assert_eq(dispatcher.state(), &"search")
	assert_eq(dispatcher.assignments(), {})


func test_heat_rising_during_a_response_escalates_it():
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	watch_signals(dispatcher)
	dispatcher.tick(0.25)
	assert_signal_not_emitted(dispatcher, "escalated")
	heat.add(HARBOR, &"killed")
	heat.add(HARBOR, &"killed")
	dispatcher.tick(0.25)
	assert_signal_emitted_with_parameters(dispatcher, "escalated", [2])
	assert_eq(dispatcher.level(), 2)
	assert_eq(dispatcher.assignments().size(), 6)


func test_level_never_drops_during_a_response():
	_heat_to_level_2()
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	heat.on_day_passed(true)
	dispatcher.tick(0.25)
	assert_eq(heat.level(HARBOR), 1)
	assert_eq(dispatcher.level(), 2)


# --- Dispatcher: watched habits ---


func test_watched_tunnel_gets_a_unit():
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	assert_eq(dispatcher.state(), &"pursuit", "the unit is posted before any search starts")
	var targets := dispatcher.assignments().values()
	assert_eq(targets.count(TUNNEL), 1, "one unit waits at the tunnel")
	assert_eq(targets.count(HERE), 2, "the rest chase")

	_run(dispatcher, 30.0)
	assert_eq(dispatcher.state(), &"search")
	assert_eq(dispatcher.assignments().values().count(TUNNEL), 1, "and it stays there through the search")


func test_unwatched_tunnel_gets_no_unit():
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	assert_does_not_have(dispatcher.assignments().values(), TUNNEL)


func test_habit_too_old_to_count_gets_no_unit():
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	habits.record(HARBOR, &"escape_route", "tunnel", 0)
	clock.set_now(Clock.DAY_SECONDS * HabitMemory.WINDOW_DAYS)
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	assert_does_not_have(dispatcher.assignments().values(), TUNNEL)


func test_watched_feature_with_no_known_position_is_skipped():
	habits.record(HARBOR, &"hide_spot", "somewhere_unmapped", 0)
	habits.record(HARBOR, &"hide_spot", "somewhere_unmapped", 0)
	var dispatcher := _dispatcher()
	dispatcher.report_sighting(HERE, CAR)
	assert_eq(dispatcher.assignments().values().count(HERE), 3)


func test_watch_posts_always_leave_a_unit_to_chase():
	var positions := {}
	for index in 5:
		var id := "spot_%d" % index
		positions[id] = Vector3(200.0, 0.0, index * 10.0)
		habits.record(HARBOR, &"hide_spot", id, 0)
		habits.record(HARBOR, &"hide_spot", id, 0)
	var dispatcher := Dispatcher.new(clock, Rng.new(7), graph, heat, habits, HARBOR, positions)
	dispatcher.report_sighting(HERE, CAR)
	assert_eq(dispatcher.assignments().size(), 3)
	assert_eq(dispatcher.assignments().values().count(HERE), 1)
