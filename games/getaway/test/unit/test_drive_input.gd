extends GutTest
## DriveInput: what the player's pedals, wheel and keys ask of a car.


func test_pedals_drive_and_brake_while_rolling_forward():
	var pedals := DriveInput.pedals(0.8, 0.3, 20.0)
	assert_eq(pedals, Vector2(0.8, 0.3), "throttle is throttle and brake is brake")


func test_brake_reverses_when_stopped():
	var pedals := DriveInput.pedals(0.0, 1.0, 0.0)
	assert_eq(pedals, Vector2(-1.0, 0.0), "from a stop the brake pedal drives backwards")


func test_brake_slows_the_car_before_it_reverses():
	var pedals := DriveInput.pedals(0.0, 1.0, DriveInput.STOPPED_SPEED + 0.5)
	assert_eq(pedals, Vector2(0.0, 1.0), "still rolling forward: the brake brakes")


func test_brake_keeps_reversing_while_rolling_backward():
	var pedals := DriveInput.pedals(0.0, 0.6, -5.0)
	assert_eq(pedals, Vector2(-0.6, 0.0))


func test_throttle_brakes_a_car_that_is_rolling_backward():
	var pedals := DriveInput.pedals(1.0, 0.0, -5.0)
	assert_eq(pedals, Vector2(0.0, 1.0), "the throttle stops a reversing car before it drives it forward")


func test_throttle_pulls_away_from_a_stop():
	assert_eq(DriveInput.pedals(1.0, 0.0, 0.0), Vector2(1.0, 0.0))
	assert_eq(DriveInput.pedals(1.0, 0.0, -DriveInput.STOPPED_SPEED + 0.2), Vector2(1.0, 0.0))


func test_both_pedals_at_a_stop_hold_the_car():
	var pedals := DriveInput.pedals(1.0, 1.0, 0.0)
	assert_eq(pedals, Vector2(0.0, 1.0), "left-foot braking at a stop goes nowhere")


func test_no_pedals_is_no_input():
	for speed in [-10.0, 0.0, 10.0]:
		assert_eq(DriveInput.pedals(0.0, 0.0, speed), Vector2.ZERO)


func test_stick_curve_is_gentle_near_the_middle_and_full_at_the_edge():
	assert_eq(DriveInput.shape_stick(0.0), 0.0)
	assert_almost_eq(DriveInput.shape_stick(1.0), 1.0, 0.0001)
	assert_almost_eq(DriveInput.shape_stick(-1.0), -1.0, 0.0001)
	assert_lt(DriveInput.shape_stick(0.5), 0.5, "half stick is less than half lock")
	assert_gt(DriveInput.shape_stick(0.5), 0.25)
	assert_almost_eq(DriveInput.shape_stick(-0.5), -DriveInput.shape_stick(0.5), 0.0001, "the same both ways")


func test_countersteer_is_eased_in_a_slide():
	# Sliding with the nose 15 degrees to the left of the way the car travels; the key steers right, into it.
	var eased := DriveInput.ease_countersteer(1.0, deg_to_rad(15.0), 20.0)
	assert_lt(eased, 1.0, "a key gives less than full lock against a small slide")
	assert_almost_eq(eased, 15.0 / rad_to_deg(DriveInput.EASE_FULL_SLIDE), 0.01, "in step with the slide")
	var mirrored := DriveInput.ease_countersteer(-1.0, deg_to_rad(-15.0), 20.0)
	assert_almost_eq(mirrored, -eased, 0.0001, "the same the other way")


func test_countersteer_is_full_in_a_big_slide():
	assert_eq(DriveInput.ease_countersteer(1.0, DriveInput.EASE_FULL_SLIDE + 0.1, 20.0), 1.0)


func test_countersteer_never_drops_below_the_floor():
	var eased := DriveInput.ease_countersteer(1.0, DriveInput.EASE_FROM_SLIDE + 0.001, 20.0)
	assert_almost_eq(eased, DriveInput.EASE_FLOOR, 0.01)


func test_steering_into_the_turn_is_left_alone():
	# Nose to the left of travel, steering left: holding the slide, not correcting it.
	assert_eq(DriveInput.ease_countersteer(-1.0, deg_to_rad(20.0), 20.0), -1.0)


func test_steering_is_left_alone_when_the_car_is_not_sliding():
	assert_eq(DriveInput.ease_countersteer(1.0, DriveInput.EASE_FROM_SLIDE - 0.01, 20.0), 1.0, "a small wobble is not a slide")
	assert_eq(DriveInput.ease_countersteer(1.0, deg_to_rad(20.0), DriveInput.EASE_FROM_SPEED - 0.5), 1.0, "too slow to slide")
	assert_eq(DriveInput.ease_countersteer(0.0, deg_to_rad(20.0), 20.0), 0.0)


func test_slide_angle_reads_which_way_the_car_travels():
	var basis := Basis.IDENTITY  # facing -Z
	assert_almost_eq(DriveInput.slide_angle(basis, Vector3(0.0, 0.0, -20.0)), 0.0, 0.0001, "straight ahead")
	# Travelling forward and to the car's right: the nose points left of the way it is going.
	assert_almost_eq(DriveInput.slide_angle(basis, Vector3(20.0, 0.0, -20.0)), PI * 0.25, 0.0001)
	assert_almost_eq(DriveInput.slide_angle(basis, Vector3(-20.0, 0.0, -20.0)), -PI * 0.25, 0.0001)
	assert_eq(DriveInput.slide_angle(basis, Vector3(0.0, 0.0, 10.0)), 0.0, "reversing is not a slide")
	assert_eq(DriveInput.slide_angle(basis, Vector3.ZERO), 0.0, "nor is standing still")


func test_command_from_keys_reverses_and_eases():
	var basis := Basis.IDENTITY
	var stopped := DriveInput.command(0.0, 1.0, 0.0, true, true, basis, Vector3.ZERO)
	assert_eq(stopped.throttle, -1.0)
	assert_eq(stopped.brake, 0.0)
	assert_true(stopped.handbrake)
	# 20 m/s with the nose 15 degrees left of travel, the right key down.
	var velocity := Vector3(sin(deg_to_rad(15.0)), 0.0, -cos(deg_to_rad(15.0))) * 20.0
	var sliding := DriveInput.command(1.0, 0.0, 1.0, false, true, basis, velocity)
	assert_eq(sliding.throttle, 1.0)
	assert_lt(sliding.steer, 0.6, "keys: the countersteer is eased")
	var on_stick := DriveInput.command(1.0, 0.0, 1.0, false, false, basis, velocity)
	assert_eq(on_stick.steer, 1.0, "a stick is trusted: full lock is full lock")


func test_command_from_a_stick_uses_the_curve():
	var command := DriveInput.command(0.0, 0.0, 0.5, false, false, Basis.IDENTITY, Vector3(0.0, 0.0, -10.0))
	assert_eq(command.steer, DriveInput.shape_stick(0.5))
	var keys := DriveInput.command(0.0, 0.0, 0.5, false, true, Basis.IDENTITY, Vector3(0.0, 0.0, -10.0))
	assert_eq(keys.steer, 0.5, "no curve for keys")
