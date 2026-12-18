extends GutTest
## StreetPilot: the demo driver that keeps clear of traffic. These tests stand cars on an empty plane and
## ask the pilot what it would do; nothing here runs the physics.

const SALOON := "res://data/cars/saloon.tres"
const STEP := 1.0 / 60.0
## A street running north (the way -Z), 9 m wide.
const ALONG := Vector3.FORWARD
const HALF_WIDTH := 4.5
## The driver's own lane: right of the middle.
const LANE := 2.25

var pilot: StreetPilot
var traffic: Node3D
var car: Car


func before_each():
	traffic = Node3D.new()
	add_child_autofree(traffic)
	pilot = StreetPilot.new()
	pilot.traffic = traffic
	car = _car(self, Vector3(LANE, 0.0, 0.0), ALONG, 30.0)


# A car at `at`, pointing and moving the way of `heading` at `speed` m/s.
func _car(parent: Node, at: Vector3, heading: Vector3, speed: float) -> Car:
	var made := Car.new()
	made.spec = load(SALOON)
	parent.add_child(made)
	if parent == self:
		autofree(made)
	made.global_transform = Transform3D(Basis.looking_at(heading), at)
	made.linear_velocity = heading * speed
	return made


func _look() -> Dictionary:
	return pilot.look_out(car, Vector3.ZERO, ALONG, HALF_WIDTH, LANE)


# --- looking out ---


func test_an_empty_road_is_driven_on_the_line_asked_for():
	var found := _look()
	assert_almost_eq(found.side, LANE, 0.001)
	assert_eq(found.clear_for, StreetPilot.LOOK_SECONDS)


func test_with_nobody_to_look_out_for_the_road_counts_as_empty():
	_car(traffic, Vector3(LANE, 0.0, -30.0), ALONG, 5.0)
	pilot.traffic = null
	assert_almost_eq(_look().side, LANE, 0.001)


func test_a_slower_car_ahead_in_the_lane_is_passed_on_a_clear_line():
	_car(traffic, Vector3(LANE, 0.0, -40.0), ALONG, 10.0)
	var found := _look()
	assert_lt(found.side, LANE - StreetPilot.CLEAR_SIDE_M + 0.01, "a line clear of the car ahead")
	assert_eq(found.clear_for, StreetPilot.LOOK_SECONDS, "with nothing on it")


func test_a_car_far_up_the_road_is_not_yet_a_reason_to_move():
	# 150 m ahead at 20 m/s closing: seven seconds off.
	_car(traffic, Vector3(LANE, 0.0, -150.0), ALONG, 10.0)
	assert_almost_eq(_look().side, LANE, 0.001)


func test_a_car_pulling_away_is_left_alone():
	_car(traffic, Vector3(LANE, 0.0, -20.0), ALONG, 40.0)
	assert_almost_eq(_look().side, LANE, 0.001)


func test_a_car_behind_is_left_alone():
	_car(traffic, Vector3(LANE, 0.0, 12.0), ALONG, 10.0)
	assert_almost_eq(_look().side, LANE, 0.001)


func test_oncoming_traffic_in_its_own_lane_does_not_move_the_driver():
	_car(traffic, Vector3(-LANE, 0.0, -60.0), -ALONG, 12.0)
	var found := _look()
	assert_almost_eq(found.side, LANE, 0.001)
	assert_eq(found.clear_for, StreetPilot.LOOK_SECONDS)


func test_a_car_ahead_with_one_oncoming_leaves_no_clear_line_and_says_how_long():
	_car(traffic, Vector3(LANE, 0.0, -40.0), ALONG, 10.0)
	_car(traffic, Vector3(-LANE, 0.0, -60.0), -ALONG, 12.0)
	var found := _look()
	# 35 m of room to the car ahead at 20 m/s closing; the oncoming one is nearer in time.
	assert_lt(found.clear_for, 35.0 / 20.0 + 0.01)
	assert_gt(found.clear_for, 0.5)


func test_a_car_crossing_ahead_blocks_the_lines_it_will_cross():
	# Coming from the left at 10 m/s, 20 m off the road, 45 m ahead: it reaches the road as the driver does.
	_car(traffic, Vector3(-20.0, 0.0, -45.0), Vector3.RIGHT, 10.0)
	var found := _look()
	assert_lt(found.clear_for, StreetPilot.LOOK_SECONDS, "no line across the road is clear of it")


func test_a_car_on_the_road_above_is_not_in_the_way():
	_car(traffic, Vector3(LANE, 7.0, -40.0), ALONG, 10.0)
	assert_almost_eq(_look().side, LANE, 0.001)


func test_a_spare_car_put_away_is_not_in_the_way():
	var spare := _car(traffic, Vector3(LANE, 0.0, -40.0), ALONG, 0.0)
	spare.visible = false
	assert_almost_eq(_look().side, LANE, 0.001)


func test_the_driver_keeps_to_the_kerbs():
	# A wall of slow cars across the whole road: whatever is picked is still on the road.
	for side: float in [-3.4, -1.1, 1.1, 3.4]:
		_car(traffic, Vector3(side, 0.0, -40.0), ALONG, 5.0)
	var room := HALF_WIDTH - car.spec.width * 0.5 - StreetPilot.KERB_ROOM_M
	assert_between(float(_look().side), -room, room)


# --- a run ---


func test_a_run_is_flat_out_on_an_empty_road():
	pilot.run(Vector3.ZERO, ALONG, 500.0, LANE, HALF_WIDTH)
	var command := pilot.drive(car, STEP)
	assert_eq(command.throttle, 1.0)
	assert_eq(command.brake, 0.0)
	assert_almost_eq(command.steer, 0.0, 0.01, "already on its line")


func test_a_run_steers_for_the_clear_line():
	_car(traffic, Vector3(LANE, 0.0, -40.0), ALONG, 10.0)
	pilot.run(Vector3.ZERO, ALONG, 500.0, LANE, HALF_WIDTH)
	var command := pilot.drive(car, STEP)
	assert_lt(command.steer, 0.0, "out to the left to pass")
	assert_eq(command.throttle, 1.0, "and still flat out: the line it is taking is clear")


func test_a_run_brakes_when_no_line_is_clear():
	for side: float in [-3.4, -1.1, 1.1, 3.4]:
		_car(traffic, Vector3(side, 0.0, -25.0), ALONG, 5.0)
	pilot.run(Vector3.ZERO, ALONG, 500.0, LANE, HALF_WIDTH)
	var command := pilot.drive(car, STEP)
	assert_eq(command.brake, 1.0)
	assert_eq(command.throttle, 0.0)


func test_the_next_step_starts_when_a_run_has_gone_its_length():
	pilot.run(Vector3.ZERO, ALONG, 100.0, LANE, HALF_WIDTH)
	pilot.halt(Vector3.ZERO, ALONG, 200.0, LANE, HALF_WIDTH)
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 0)
	car.global_position = Vector3(LANE, 0.0, -101.0)
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 1)


# --- a halt ---


func test_a_halt_brakes_to_stop_at_its_mark_and_holds_there():
	pilot.halt(Vector3.ZERO, ALONG, 60.0, LANE, HALF_WIDTH)
	# 30 m/s with 60 m to go needs 7.5 m/s^2: more than the halt plans on, so it is already braking.
	assert_gt(pilot.drive(car, STEP).brake, 0.0)
	# Slow and far from the mark: it drives up to it.
	car.linear_velocity = ALONG * 3.0
	var creeping := pilot.drive(car, STEP)
	assert_gt(creeping.throttle, 0.0)
	assert_eq(creeping.brake, 0.0)
	# At the mark: held on the brake.
	car.global_position = Vector3(LANE, 0.0, -60.0)
	car.linear_velocity = Vector3.ZERO
	var held := pilot.drive(car, STEP)
	assert_eq(held.brake, 1.0)
	assert_eq(held.throttle, 0.0)
	assert_eq(pilot.step_index(), 0, "a halt is where the drive ends")


# --- a crawl ---


func _alley_mouth() -> PackedVector3Array:
	# North up an alley, then round to the right onto a street.
	return PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -10.0), Vector3(4.0, 0.0, -14.0), Vector3(12.0, 0.0, -14.0)])


func test_a_crawl_follows_its_path_at_its_speed():
	car.global_position = Vector3.ZERO
	car.linear_velocity = Vector3.ZERO
	pilot.crawl(_alley_mouth(), 20.0)
	var command := pilot.drive(car, STEP)
	assert_gt(command.throttle, 0.0, "from a standstill it pulls away")
	assert_almost_eq(command.steer, 0.0, 0.01, "straight up the alley")
	# Too fast for a crawl: off the throttle.
	car.linear_velocity = ALONG * 12.0
	assert_eq(pilot.drive(car, STEP).throttle, 0.0)
	# Near the bend it steers round to the right.
	car.global_position = Vector3(0.0, 0.0, -8.0)
	car.linear_velocity = ALONG * 5.0
	assert_gt(pilot.drive(car, STEP).steer, 0.2)


func test_a_crawl_gives_way_to_a_car_about_to_pass_in_front():
	car.global_position = Vector3(0.0, 0.0, -6.0)
	car.linear_velocity = ALONG * 5.0
	pilot.crawl(_alley_mouth(), 20.0)
	# Along the street toward the alley's mouth, a second away.
	_car(traffic, Vector3(-10.0, 0.0, -12.0), Vector3.RIGHT, 11.0)
	var command := pilot.drive(car, STEP)
	assert_eq(command.brake, 1.0)
	assert_eq(command.throttle, 0.0)


func test_a_crawl_does_not_wait_for_a_car_that_is_far_off_or_parked():
	car.global_position = Vector3(0.0, 0.0, -6.0)
	car.linear_velocity = ALONG * 3.0
	pilot.crawl(_alley_mouth(), 20.0)
	_car(traffic, Vector3(-60.0, 0.0, -12.0), Vector3.RIGHT, 11.0)
	_car(traffic, Vector3(3.0, 0.0, -12.5), Vector3.RIGHT, 0.0)
	var command := pilot.drive(car, STEP)
	assert_eq(command.brake, 0.0)
	assert_gt(command.throttle, 0.0)


func test_the_next_step_starts_at_the_end_of_a_crawl():
	pilot.crawl(_alley_mouth(), 20.0)
	pilot.run(Vector3(12.0, 0.0, -14.0), Vector3.RIGHT, 100.0, LANE, HALF_WIDTH)
	car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(5.0, 0.0, -14.0))
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 0)
	car.global_position = Vector3(11.0, 0.0, -14.0)
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 1)


# --- a turn ---


func _right_turn_ahead() -> HandbrakeTurn:
	# North up the street to a junction 300 m on, then right.
	var handbrake := HandbrakeTurn.new(Vector3(0.0, 0.0, -300.0), ALONG, Vector3.RIGHT)
	handbrake.entry_kmh = 70.0
	handbrake.outside = 2.5
	return handbrake


func test_far_from_a_turn_the_driver_moves_over_for_traffic():
	var handbrake := _right_turn_ahead()
	pilot.turn(handbrake, HALF_WIDTH)
	# The turn's own line is 2.5 m out to the left of the middle. A slow car is on it.
	car.global_position = Vector3(-2.5, 0.0, 0.0)
	_car(traffic, Vector3(-2.5, 0.0, -40.0), ALONG, 8.0)
	var command := pilot.drive(car, STEP)
	assert_gt(command.steer, 0.0, "over to the right, clear of it")
	assert_lt(handbrake.outside, 2.5 - StreetPilot.CLEAR_SIDE_M + 0.01)
	assert_eq(handbrake.phase, HandbrakeTurn.Phase.APPROACH)


func test_near_a_turn_the_driver_holds_the_turns_own_line():
	var handbrake := _right_turn_ahead()
	pilot.turn(handbrake, HALF_WIDTH)
	car.global_position = Vector3(-2.5, 0.0, -300.0 + handbrake.turn_in_for(car) + StreetPilot.COMMIT_M - 5.0)
	car.linear_velocity = ALONG * 25.0
	_car(traffic, Vector3(-2.5, 0.0, car.global_position.z - 30.0), ALONG, 8.0)
	pilot.drive(car, STEP)
	assert_eq(handbrake.outside, 2.5, "committed: the line the turn was given")


func test_a_left_turn_counts_its_line_outward_to_the_right():
	var handbrake := HandbrakeTurn.new(Vector3(0.0, 0.0, -300.0), ALONG, Vector3.LEFT)
	handbrake.outside = 2.5
	pilot.turn(handbrake, HALF_WIDTH)
	# On the turn's own line, 2.5 m right of the middle, with the road empty: it stays there.
	car.global_position = Vector3(2.5, 0.0, 0.0)
	var command := pilot.drive(car, STEP)
	assert_almost_eq(handbrake.outside, 2.5, 0.001)
	assert_almost_eq(command.steer, 0.0, 0.01)


func test_the_next_step_starts_once_out_of_a_turn():
	var handbrake := _right_turn_ahead()
	pilot.turn(handbrake, HALF_WIDTH)
	pilot.run(handbrake.centre, Vector3.RIGHT, 100.0, LANE, HALF_WIDTH)
	handbrake.phase = HandbrakeTurn.Phase.OUT
	car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), handbrake.centre + Vector3(5.0, 0.0, 0.0))
	car.linear_velocity = Vector3.RIGHT * 15.0
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 0)
	car.global_position = handbrake.centre + Vector3(DemoDriver.Pilot.NEXT_AFTER + 1.0, 0.0, 0.0)
	pilot.drive(car, STEP)
	assert_eq(pilot.step_index(), 1)


func test_a_pilot_with_no_steps_asks_for_nothing():
	var command := pilot.drive(car, STEP)
	assert_eq(command.throttle, 0.0)
	assert_eq(command.brake, 0.0)


# --- waving back the cars waiting to cross ---


func _traffic_car(at: Vector3, heading: Vector3, speed: float) -> TrafficCar:
	var made := TrafficSpawner.make_car("res://scenes/car_saloon.tscn")
	traffic.add_child(made)
	made.set_physics_process(false)
	made.global_transform = Transform3D(Basis.looking_at(heading), at)
	made.linear_velocity = heading * speed
	return made


func test_a_car_waiting_to_cross_the_road_ahead_is_waved_back():
	var waiting := _traffic_car(Vector3(-14.0, 0.0, -120.0), Vector3.RIGHT, 0.0)
	var coming := _traffic_car(Vector3(30.0, 0.0, -60.0), Vector3.LEFT, 8.0)
	pilot.run(Vector3.ZERO, ALONG, 500.0, LANE, HALF_WIDTH)
	pilot.drive(car, STEP)
	assert_true(waiting.is_waved_back(), "the one stood at its line")
	assert_true(coming.is_waved_back(), "and the one driving up to the junction")


func test_cars_on_the_drivers_own_road_behind_it_or_far_off_are_not_waved_back():
	var ahead := _traffic_car(Vector3(LANE, 0.0, -50.0), ALONG, 10.0)
	var oncoming := _traffic_car(Vector3(-LANE, 0.0, -80.0), -ALONG, 10.0)
	var behind := _traffic_car(Vector3(-14.0, 0.0, 20.0), Vector3.RIGHT, 0.0)
	var far_off := _traffic_car(Vector3(-14.0, 0.0, -(StreetPilot.WAVE_BACK_M + 20.0)), Vector3.RIGHT, 0.0)
	var above := _traffic_car(Vector3(-14.0, 7.0, -60.0), Vector3.RIGHT, 0.0)
	pilot.run(Vector3.ZERO, ALONG, 500.0, LANE, HALF_WIDTH)
	pilot.drive(car, STEP)
	assert_false(ahead.is_waved_back(), "going the same way")
	assert_false(oncoming.is_waved_back(), "coming the other way")
	assert_false(behind.is_waved_back(), "at a junction already passed")
	assert_false(far_off.is_waved_back(), "too far up the road to matter yet")
	assert_false(above.is_waved_back(), "on the road above")


func test_cars_across_the_road_out_of_a_turn_are_waved_back_once_the_turn_has_begun():
	var turn := HandbrakeTurn.new(Vector3(0.0, 0.0, -100.0), ALONG, Vector3.LEFT)
	pilot.turn(turn, HALF_WIDTH)
	# West of the junction, on the road out, waiting to come onto it from the south.
	var waiting := _traffic_car(Vector3(-60.0, 0.0, -86.0), ALONG, 0.0)
	pilot.drive(car, STEP)
	assert_false(waiting.is_waved_back(), "on the way in it faces the same way as the driver")
	turn.phase = HandbrakeTurn.Phase.OUT
	car.global_position = Vector3(-10.0, 0.0, -100.0)
	pilot.drive(car, STEP)
	assert_true(waiting.is_waved_back(), "on the way out it is across the driver's road")


# --- a car standing across the road is as wide as it is long ---


func test_a_car_stood_across_the_road_takes_up_its_length_of_it():
	# Its middle is 3 m left of the driver's line: clear of a car pointing down the road, not of one across it.
	var beside := _car(traffic, Vector3(LANE - 3.0, 0.0, -60.0), ALONG, 0.0)
	var found := _look()
	assert_almost_eq(found.side, LANE, 0.001, "a car pointing down the road, 3 m to one side, is passed as it is")
	assert_eq(found.clear_for, StreetPilot.LOOK_SECONDS)
	beside.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), beside.global_position)
	assert_lt(_look().clear_for, StreetPilot.LOOK_SECONDS, "across the road its nose reaches the driver's line")


# --- holding the junction a turn is made at ---


func test_on_the_way_to_a_turn_the_traffic_coming_to_its_junction_is_waved_back_oncoming_too():
	var turn := HandbrakeTurn.new(Vector3(0.0, 0.0, -100.0), ALONG, Vector3.LEFT)
	pilot.turn(turn, HALF_WIDTH)
	# Coming the other way, stood at its line on the far side of the junction: the turn cuts across its lane.
	var oncoming := _traffic_car(Vector3(-LANE, 0.0, -112.0), -ALONG, 0.0)
	# Gone through the junction already and driving away from it, toward the driver.
	var leaving := _traffic_car(Vector3(-LANE, 0.0, -60.0), -ALONG, 10.0)
	# Going the driver's own way, ahead of it: the driver brakes for that one itself.
	var same_way := _traffic_car(Vector3(LANE, 0.0, -50.0), ALONG, 10.0)
	# Waiting to cross the driver's road at a junction before the one the turn is at.
	var before := _traffic_car(Vector3(-14.0, 0.0, -40.0), Vector3.RIGHT, 0.0)
	pilot.drive(car, STEP)
	assert_true(before.is_waved_back(), "a car waiting to cross the road on the way there waits too")
	assert_true(oncoming.is_waved_back(), "the oncoming car at the junction waits")
	assert_false(leaving.is_waved_back(), "one that has left the junction is let go on")
	assert_false(same_way.is_waved_back(), "and so is one going the driver's way")


func test_committed_to_a_turn_the_driver_brakes_for_a_car_still_in_the_junction():
	var handbrake := _right_turn_ahead()
	pilot.turn(handbrake, HALF_WIDTH)
	car.global_position = Vector3(-2.5, 0.0, -300.0 + 35.0)
	car.linear_velocity = ALONG * 19.0
	var clear := pilot.drive(car, STEP)
	assert_eq(clear.brake, handbrake.drive(car, STEP).brake, "with the junction empty it drives the turn as the turn asks")
	# A car crossing the junction slowly, off the driver's own line: 23 m ahead of the driver's nose.
	_traffic_car(Vector3(4.0, 0.0, -300.0), Vector3.LEFT, 3.0)
	var held := pilot.drive(car, STEP)
	assert_eq(held.throttle, 0.0)
	assert_eq(held.brake, 1.0, "it does not drive into a junction another car is in")


func test_a_car_close_ahead_at_the_drivers_own_speed_is_not_sat_behind():
	# 14 m ahead, going just as fast: nothing closes, but one touch of its brakes and they meet.
	_car(traffic, Vector3(LANE, 0.0, -14.0), ALONG, 30.0)
	var found := _look()
	assert_lt(found.side, LANE - StreetPilot.CLEAR_SIDE_M + 0.01, "the driver takes a line clear of it")
	# With no line clear of it, the driver drops back.
	_car(traffic, Vector3(-LANE, 0.0, -14.0), ALONG, 30.0)
	assert_lt(_look().clear_for, StreetPilot.BRAKE_UNDER_S)


func test_a_car_waiting_at_its_line_beside_the_junction_does_not_hold_the_driver_up():
	var handbrake := _right_turn_ahead()
	pilot.turn(handbrake, HALF_WIDTH)
	car.global_position = Vector3(-2.5, 0.0, -300.0 + 35.0)
	car.linear_velocity = ALONG * 19.0
	var clear := pilot.drive(car, STEP)
	# Stood at its line 10 m from the middle of the junction, as the driver asked it to.
	_traffic_car(Vector3(10.0, 0.0, -300.0 - LANE), Vector3.LEFT, 0.0)
	var held := pilot.drive(car, STEP)
	assert_eq(held.brake, clear.brake, "the driver comes on as if the junction were empty")
	assert_eq(held.throttle, clear.throttle)


func test_closing_fast_on_a_car_the_brakes_go_on_while_it_is_still_far_off():
	# The whole street is blocked 70 m ahead by two cars doing 5 m/s; the driver is doing 35.
	car.linear_velocity = ALONG * 35.0
	_car(traffic, Vector3(LANE, 0.0, -70.0), ALONG, 5.0)
	_car(traffic, Vector3(-LANE, 0.0, -70.0), ALONG, 5.0)
	# 65 m of room closing at 30 m/s is over two seconds off, but it takes 75 m to brake that speed away.
	assert_lt(_look().clear_for, StreetPilot.BRAKE_UNDER_S, "already time to brake")
	car.linear_velocity = ALONG * 12.0
	assert_gt(_look().clear_for, StreetPilot.LIFT_UNDER_S, "at a walking pace of closing there is no hurry")


func test_a_car_that_has_been_waved_back_is_taken_to_stop_short_of_the_road():
	# Coming from the left at 10 m/s, 20 m off the road, 45 m ahead: as it goes, it reaches the road as the
	# driver does.
	var coming := _traffic_car(Vector3(-20.0, 0.0, -45.0), Vector3.RIGHT, 10.0)
	assert_lt(_look().clear_for, StreetPilot.LOOK_SECONDS, "left to itself it is in the way")
	coming.wave_back(1.0)
	assert_eq(_look().clear_for, StreetPilot.LOOK_SECONDS, "told to wait, it will stop at its line")
	# One that was too close to stop when it was told comes on all the same.
	coming.global_position = Vector3(-7.0, 0.0, -45.0)
	assert_lt(_look().clear_for, StreetPilot.LOOK_SECONDS, "one nearly on the road is still looked out for")
