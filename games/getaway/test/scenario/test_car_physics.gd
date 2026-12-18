extends GutTest
## Scenario tests for the raycast-suspension cars, driven on a flat plane.
##
## Every wait is counted in physics ticks of 1/60 s, never in wall-clock time, so a run gives the same
## numbers on a fast or a slow machine. To keep the suite short the ticks are run faster than real time
## (see before_all).

const SALOON := "res://scenes/car_saloon.tscn"
const VAN := "res://scenes/car_van.tscn"
const TICKS_PER_SECOND := 60
const SPEED_UP := 10
const KMH := 1.0 / 3.6

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
	# Godot's physics step is time_scale / physics_ticks_per_second. Raising both by the same factor keeps
	# the step at 1/60 s and runs ten times as many of them per real second.
	_saved_time_scale = Engine.time_scale
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_max_steps = Engine.max_physics_steps_per_frame
	Engine.time_scale = SPEED_UP
	Engine.physics_ticks_per_second = TICKS_PER_SECOND * SPEED_UP
	Engine.max_physics_steps_per_frame = 1


func after_all():
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


func before_each():
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _spawn(scene_path: String, at := Vector3.ZERO, basis := Basis.IDENTITY) -> Car:
	var car: Car = load(scene_path).instantiate()
	car.transform = Transform3D(basis, at)
	add_child_autofree(car)
	return car


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(seconds: float) -> void:
	await _ticks(roundi(seconds * TICKS_PER_SECOND))


## A car at rest on its wheels, facing -Z.
func _settled(scene_path: String, at := Vector3.ZERO) -> Car:
	var car := _spawn(scene_path, at)
	await _seconds(1.0)
	return car


func _set_forward_speed(car: Car, kmh: float) -> void:
	car.linear_velocity = -car.global_basis.z * kmh * KMH


## Seconds from a standing start to 60 km/h at full throttle, or -1 if it takes more than 30 s.
func _zero_to_sixty(scene_path: String, at: Vector3) -> float:
	var car := await _settled(scene_path, at)
	car.set_input(1.0, 0.0, 0.0, false)
	for tick in 30 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		if car.speed_kmh() >= 60.0:
			return float(tick + 1) / TICKS_PER_SECOND
	return -1.0


## Metres travelled from 60 km/h to a stop under full braking, or -1 if it never stops.
func _braking_distance(wet: bool, at: Vector3) -> float:
	var car := await _settled(SALOON, at)
	car.surface_wet = wet
	_set_forward_speed(car, 60.0)
	var start := car.global_position
	car.set_input(0.0, 1.0, 0.0, false)
	for tick in 20 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		if car.speed_kmh() < 1.0:
			return start.distance_to(car.global_position)
	return -1.0


## Degrees of yaw after one second of full right lock from 50 km/h.
func _turn_degrees(handbrake: bool, at: Vector3) -> float:
	var car := await _settled(SALOON, at)
	_set_forward_speed(car, 50.0)
	car.set_input(0.0, 0.0, 1.0, handbrake)
	var turned := 0.0
	for tick in TICKS_PER_SECOND:
		await get_tree().physics_frame
		turned += absf(car.angular_velocity.y) / TICKS_PER_SECOND
	return rad_to_deg(turned)


## A car at rest on a 12 degree ramp, high above the test plane. `yaw` 0 faces it straight up the ramp.
func _on_ramp(yaw: float, handbrake: bool, brake: float) -> Car:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(12.0))
	var ramp := StaticBody3D.new()
	ramp.name = "Ramp"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	ramp.add_child(shape)
	ramp.transform = Transform3D(tilt, Vector3(0.0, 100.0, 0.0))
	add_child_autofree(ramp)
	var car := _spawn(SALOON, ramp.position + tilt.y * 0.55, tilt * Basis(Vector3.UP, yaw))
	car.set_input(0.0, brake, 0.0, handbrake)
	await _seconds(1.0)
	return car


## Metres the car moves in five seconds.
func _moved_in_5s(car: Car) -> float:
	var start := car.global_position
	await _seconds(5.0)
	return start.distance_to(car.global_position)


func _upside_down(at: Vector3) -> Car:
	var car := _spawn(SALOON, at + Vector3.UP * (car_height(SALOON) + 0.2), Basis(Vector3.BACK, PI))
	await _seconds(1.5)
	return car


func car_height(scene_path: String) -> float:
	var car: Car = load(scene_path).instantiate()
	var height := car.spec.height
	car.free()
	return height


func _hold_reset(car: Car, seconds: float) -> void:
	for tick in roundi(seconds * TICKS_PER_SECOND):
		car.request_reset()
		await get_tree().physics_frame


func test_physics_step_is_one_sixtieth_of_a_second():
	assert_almost_eq(get_physics_process_delta_time(), 1.0 / TICKS_PER_SECOND, 0.0001)


func test_specs_carry_the_starting_values():
	var saloon: CarSpec = load("res://data/cars/saloon.tres")
	var van: CarSpec = load("res://data/cars/van.tres")
	assert_eq(saloon.mass, 1350.0)
	assert_eq(saloon.width, 1.85)
	assert_eq(saloon.grip_dry, 1.0)
	assert_eq(saloon.grip_wet, 0.7)
	assert_eq(van.mass, 2600.0)
	assert_eq(van.width, 2.05)
	assert_almost_eq(van.engine_force, saloon.engine_force * 0.8, 0.001)


func test_car_settles_near_rest_height():
	for scene_path in [SALOON, VAN]:
		var car := _spawn(scene_path, Vector3(0.0, 0.3, 0.0))
		await _seconds(2.0)
		assert_lt(car.linear_velocity.length(), 0.02, scene_path + " is still")
		assert_lt(car.angular_velocity.length(), 0.02, scene_path + " is not rocking")
		assert_almost_eq(car.ride_height(), car.spec.suspension_rest, 0.05, scene_path + " ride height")
		assert_gt(car.global_basis.y.dot(Vector3.UP), 0.999, scene_path + " sits level")
		car.free()


func test_wheel_visuals_sit_on_the_road_and_turn_with_the_steering():
	var car := await _settled(SALOON)
	var front: Node3D = car.get_node("Wheels/FL")
	var rear: Node3D = car.get_node("Wheels/RL")
	assert_almost_eq(front.position.y, car.spec.wheel_radius, 0.02, "the tyre rests on the road")
	car.set_input(0.0, 0.0, 1.0, false)
	await _seconds(0.5)
	assert_lt(front.rotation.y, deg_to_rad(-20.0), "front wheels turn right")
	assert_eq(rear.rotation.y, 0.0, "rear wheels do not steer")


func test_parked_car_does_not_creep():
	var car := await _settled(SALOON)
	var start := car.global_position
	await _seconds(5.0)
	assert_lt(start.distance_to(car.global_position), 0.02)


func test_handbrake_holds_the_car_on_a_ramp():
	var car := await _on_ramp(0.0, true, 0.0)
	assert_lt(await _moved_in_5s(car), 0.02)


func test_brake_holds_the_car_on_a_ramp():
	var car := await _on_ramp(PI, false, 1.0)
	assert_lt(await _moved_in_5s(car), 0.02)


func test_car_parked_across_a_ramp_does_not_slide_sideways():
	var car := await _on_ramp(PI / 2.0, false, 0.0)
	assert_lt(await _moved_in_5s(car), 0.02)


func test_car_with_no_brakes_rolls_down_a_ramp():
	var car := await _on_ramp(0.0, false, 0.0)
	assert_gt(await _moved_in_5s(car), 5.0)


func test_full_throttle_straight_stays_straight():
	for scene_path in [SALOON, VAN]:
		var car := await _settled(scene_path)
		car.set_input(1.0, 0.0, 0.0, false)
		var ticks := 0
		while car.global_position.z > -100.0 and ticks < 30 * TICKS_PER_SECOND:
			await get_tree().physics_frame
			ticks += 1
		assert_lte(car.global_position.z, -100.0, scene_path + " covers 100 m within 30 s")
		assert_lt(absf(car.global_position.x), 0.5, scene_path + " lateral drift")
		car.free()


func test_wet_stops_longer_than_dry():
	var dry := await _braking_distance(false, Vector3.ZERO)
	var wet := await _braking_distance(true, Vector3(20.0, 0.0, 0.0))
	gut.p("braking from 60 km/h: dry %.1f m, wet %.1f m" % [dry, wet])
	assert_between(dry, 10.0, 25.0, "a dry stop from 60 km/h is about a road car's")
	assert_gt(wet, dry * 1.2, "the wet stop is clearly longer")


func test_van_accelerates_slower_than_saloon():
	var saloon := await _zero_to_sixty(SALOON, Vector3.ZERO)
	var van := await _zero_to_sixty(VAN, Vector3(20.0, 0.0, 0.0))
	gut.p("0-60 km/h: saloon %.2f s, van %.2f s" % [saloon, van])
	assert_gt(saloon, 0.0, "the saloon reaches 60 km/h")
	assert_gt(van, 0.0, "the van reaches 60 km/h")
	assert_gt(van, saloon * 1.3, "the van is clearly slower")


func test_negative_throttle_reverses():
	var car := await _settled(SALOON)
	car.set_input(-1.0, 0.0, 0.0, false)
	await _seconds(2.0)
	assert_gt(car.global_position.z, 1.0, "the car has backed up along +Z")


func test_steering_right_turns_right():
	var car := await _settled(SALOON)
	_set_forward_speed(car, 30.0)
	car.set_input(0.3, 0.0, 1.0, false)
	await _seconds(1.0)
	assert_gt(car.global_position.x, 0.5, "+steer heads toward +X when facing -Z")


func test_handbrake_turn_rotates_more_than_plain_turn():
	var plain := await _turn_degrees(false, Vector3.ZERO)
	var handbrake := await _turn_degrees(true, Vector3(40.0, 0.0, 0.0))
	gut.p("1 s of full lock from 50 km/h: plain %.0f deg, handbrake %.0f deg" % [plain, handbrake])
	assert_gt(plain, 10.0, "a plain turn still turns")
	assert_gt(handbrake, plain * 1.25, "the handbrake swings the tail round")


func test_hard_turn_keeps_the_saloon_on_its_wheels():
	var car := await _settled(SALOON)
	_set_forward_speed(car, 90.0)
	car.set_input(0.5, 0.0, 1.0, false)
	var least_upright := 1.0
	for tick in 3 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		least_upright = minf(least_upright, car.global_basis.y.dot(Vector3.UP))
	assert_gt(least_upright, cos(deg_to_rad(12.0)), "body roll stays under 12 degrees")


func test_flipped_car_resets_after_3s_held():
	var road_node := Vector3(12.0, 0.0, -8.0)
	var car := await _upside_down(Vector3.ZERO)
	car.reset_target_provider = func() -> Vector3: return road_node
	assert_lt(car.global_basis.y.dot(Vector3.UP), -0.9, "the car starts on its roof")

	await _hold_reset(car, 2.9)
	assert_lt(car.global_basis.y.dot(Vector3.UP), -0.9, "still on its roof before 3 s")

	await _hold_reset(car, 0.2)
	await _seconds(2.0)
	assert_gt(car.global_basis.y.dot(Vector3.UP), 0.99, "upright after 3 s held")
	var offset := car.global_position - road_node
	assert_lt(Vector2(offset.x, offset.z).length(), 0.3, "on the road node")
	assert_almost_eq(car.global_position.y, road_node.y, 0.1, "resting on the road")
	assert_lt(car.linear_velocity.length(), 0.05, "at rest")


func test_reset_without_a_provider_rights_the_car_in_place():
	var car := await _upside_down(Vector3(30.0, 0.0, 0.0))
	await _hold_reset(car, 3.1)
	await _seconds(2.5)
	assert_gt(car.global_basis.y.dot(Vector3.UP), 0.99, "upright")
	var offset := car.global_position - Vector3(30.0, 0.0, 0.0)
	assert_lt(Vector2(offset.x, offset.z).length(), 1.0, "where it was")


func test_releasing_reset_starts_the_3s_again():
	var car := await _upside_down(Vector3.ZERO)
	await _hold_reset(car, 2.0)
	await _seconds(0.5)
	await _hold_reset(car, 2.0)
	assert_lt(car.global_basis.y.dot(Vector3.UP), -0.9, "two short holds do not add up")


func test_reset_is_ignored_while_the_car_is_making_progress():
	var car := await _settled(SALOON)
	car.reset_target_provider = func() -> Vector3: return Vector3(500.0, 0.0, 500.0)
	car.set_input(0.6, 0.0, 0.0, false)
	await _seconds(1.5)
	await _hold_reset(car, 4.0)
	assert_lt(absf(car.global_position.x), 5.0, "a driving car is not moved to the road node")


func test_stuck_upright_car_can_reset():
	var road_node := Vector3(-15.0, 0.0, 6.0)
	var car := await _settled(SALOON)
	car.reset_target_provider = func() -> Vector3: return road_node
	await _hold_reset(car, 3.1)
	await _seconds(1.0)
	assert_lt(car.global_position.distance_to(road_node), 0.3, "a car going nowhere may reset too")


func test_hitting_a_wall_reports_a_crash():
	var wall := StaticBody3D.new()
	wall.name = "Wall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 4.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 2.0, -12.0)
	add_child_autofree(wall)

	var car := await _settled(SALOON)
	watch_signals(car)
	_set_forward_speed(car, 40.0)
	await _seconds(1.5)
	assert_signal_emitted(car, "crashed")
	var args: Array = get_signal_parameters(car, "crashed", 0)
	assert_gt(args[0], car.spec.mass * 2.0, "the impulse is that of a real hit")
	assert_eq(args[1], wall, "the wall is named as the thing hit")
	assert_lt(car.speed_kmh(), 15.0, "the wall stopped the car")


func test_resting_and_driving_on_the_ground_is_not_a_crash():
	var car := await _settled(SALOON)
	watch_signals(car)
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(2.0)
	car.set_input(0.0, 1.0, 0.0, false)
	await _seconds(2.0)
	assert_signal_not_emitted(car, "crashed")
