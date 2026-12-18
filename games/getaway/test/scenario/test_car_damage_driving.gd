extends GutTest
## Scenario tests for what crashes do to a car, and what the damage does to the way it drives.
##
## Like test_car_physics.gd, every wait is counted in physics ticks of 1/60 s and the ticks are run faster
## than real time.

const SALOON := "res://scenes/car_saloon.tscn"
const VAN := "res://scenes/car_van.tscn"
const TICKS_PER_SECOND := 60
const SPEED_UP := 10
const KMH := 1.0 / 3.6

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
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
	_add_box("TestPlane", Vector3(4000.0, 2.0, 4000.0), Vector3(0.0, -1.0, 0.0))


func _add_box(box_name: String, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _seconds(seconds: float) -> void:
	for i in roundi(seconds * TICKS_PER_SECOND):
		await get_tree().physics_frame


## A car at rest on its wheels at `at`, facing -Z unless turned by `yaw`.
func _settled(scene_path: String, at := Vector3.ZERO, yaw := 0.0) -> Car:
	var car: Car = load(scene_path).instantiate()
	car.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	add_child_autofree(car)
	await _seconds(1.0)
	return car


## A car that has just hit a wall at `kmh`. `yaw` turns the car, so 0 hits nose first, PI tail first, and
## a quarter turn left (PI / 2) puts its right side to the wall. The car always moves toward -Z, from
## `gap` metres short of the wall's middle. The wall is gone afterwards, so a test can crash a second car.
func _crashed_into_wall(scene_path: String, kmh: float, yaw := 0.0, gap := 12.0) -> Car:
	var car := await _settled(scene_path, Vector3.ZERO, yaw)
	var wall := _add_box("Wall", Vector3(10.0, 4.0, 1.0), Vector3(0.0, 2.0, -gap))
	car.linear_velocity = Vector3.FORWARD * kmh * KMH
	await _seconds(1.5)
	wall.free()
	return car


## A wrecked front is left out so the engine still runs.
func _with_wrecked_wheels(car: Car) -> void:
	car.damage.wheels.fill(1.0)


## Metres travelled from 60 km/h to a stop under full braking, or -1 if it never stops.
func _braking_distance(car: Car) -> float:
	car.linear_velocity = -car.global_basis.z * 60.0 * KMH
	var start := car.global_position
	car.set_input(0.0, 1.0, 0.0, false)
	for tick in 20 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		if car.speed_kmh() < 1.0:
			return start.distance_to(car.global_position)
	return -1.0


## Speed in km/h after ten seconds of full throttle from 150 km/h.
func _speed_after_10s_flat_out(car: Car) -> float:
	car.linear_velocity = -car.global_basis.z * 150.0 * KMH
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(10.0)
	return car.speed_kmh()


# --- Crashes damage the car ---


func test_new_car_has_no_damage():
	var car := await _settled(SALOON)
	assert_eq(car.damage.repair_cost(), 0)


func test_driving_and_braking_do_no_damage():
	var car := await _settled(SALOON)
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(2.0)
	car.set_input(0.0, 1.0, 0.0, false)
	await _seconds(2.0)
	assert_eq(car.damage.repair_cost(), 0)


func test_head_on_crash_damages_the_front():
	var car := await _crashed_into_wall(SALOON, 50.0)
	gut.p("front after a 50 km/h head-on: %.3f" % car.damage.panels["front"])
	assert_between(car.damage.panels["front"], 0.3, 0.7, "a 50 km/h head-on does about half")
	assert_lt(car.damage.panels["rear"], 0.02)
	assert_lt(car.damage.panels["left"], 0.05)
	assert_lt(car.damage.panels["right"], 0.05)
	assert_gt(car.damage.wheels[0], 0.0, "the front wheels are hit too")
	assert_lt(car.damage.handling_mult(), 1.0)
	assert_gt(car.damage.repair_cost(), 0)


func test_reversing_into_a_wall_damages_the_rear():
	var car := await _crashed_into_wall(SALOON, 50.0, PI)
	assert_gt(car.damage.panels["rear"], 0.3)
	assert_lt(car.damage.panels["front"], 0.02)


func test_sliding_sideways_into_a_wall_damages_that_side():
	# Started close to the wall, because a car sliding sideways is stopped by its tyres within a few metres.
	var car := await _crashed_into_wall(SALOON, 40.0, PI / 2.0, 3.0)
	gut.p("right after a 40 km/h side slide: %.3f" % car.damage.panels["right"])
	assert_gt(car.damage.panels["right"], 0.15)
	assert_lt(car.damage.panels["left"], 0.02)
	assert_gt(car.damage.panels["right"], car.damage.panels["front"] * 4.0)


func test_a_faster_crash_does_more_damage():
	var slow := await _crashed_into_wall(SALOON, 25.0)
	var slow_front: float = slow.damage.panels["front"]
	slow.free()
	var fast := await _crashed_into_wall(SALOON, 50.0)
	assert_gt(fast.damage.panels["front"], slow_front * 1.5)


func test_the_same_crash_speed_damages_a_heavy_car_about_as_much():
	var saloon := await _crashed_into_wall(SALOON, 40.0)
	var saloon_front: float = saloon.damage.panels["front"]
	saloon.free()
	var van := await _crashed_into_wall(VAN, 40.0)
	var van_front: float = van.damage.panels["front"]
	gut.p("front after 40 km/h: saloon %.3f, van %.3f" % [saloon_front, van_front])
	assert_between(van_front, saloon_front * 0.8, saloon_front * 1.2)


# --- Damage changes the driving ---


func test_wheel_damage_lengthens_braking():
	var fresh := await _settled(SALOON, Vector3(-20.0, 0.0, 0.0))
	var worn := await _settled(SALOON, Vector3(20.0, 0.0, 0.0))
	_with_wrecked_wheels(worn)
	var fresh_stop := await _braking_distance(fresh)
	var worn_stop := await _braking_distance(worn)
	assert_gt(fresh_stop, 0.0)
	assert_gt(worn_stop, fresh_stop * 1.2, "wrecked wheels grip less")


func test_front_damage_lowers_top_speed():
	var fresh := await _settled(SALOON, Vector3(-20.0, 0.0, 0.0))
	var bent := await _settled(SALOON, Vector3(20.0, 0.0, 0.0))
	bent.damage.panels["front"] = 0.9
	assert_false(bent.damage.stalled())
	# Both start at 150 km/h: under the saloon's top speed, over what a bent front leaves of it.
	var limit: float = bent.spec.top_speed_kmh * bent.damage.top_speed_mult()
	assert_lt(limit, 150.0)
	var bent_speed := await _speed_after_10s_flat_out(bent)
	assert_lt(bent_speed, 150.0, "the bent car is held back")
	assert_gt(bent_speed, limit - 5.0, "but it still drives at what is left of its top speed")
	var fresh_speed := await _speed_after_10s_flat_out(fresh)
	assert_gt(fresh_speed, 150.0, "the fresh car keeps gaining speed")


func test_stalled_car_does_not_drive():
	var car := await _settled(SALOON)
	car.damage.panels["front"] = 1.0
	assert_true(car.damage.stalled())
	var start := car.global_position
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(3.0)
	car.set_input(-1.0, 0.0, 0.0, false)
	await _seconds(3.0)
	assert_lt(start.distance_to(car.global_position), 0.2)


func test_stalled_car_still_rolls_and_brakes():
	var car := await _settled(SALOON)
	car.damage.panels["front"] = 1.0
	car.linear_velocity = -car.global_basis.z * 60.0 * KMH
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(1.0)
	assert_between(car.speed_kmh(), 30.0, 60.0, "it coasts and slows")
	assert_gt(await _braking_distance(car), 0.0, "the brakes still stop it")


func test_a_crash_hard_enough_stalls_the_car():
	var car := await _crashed_into_wall(SALOON, 130.0)
	assert_true(car.damage.stalled())


# --- Loading and repairing ---


func test_saved_damage_put_on_a_car_changes_its_driving():
	var car := await _settled(SALOON)
	var saved := CarDamage.new()
	saved.panels["front"] = 1.0
	car.damage = CarDamage.from_dict(saved.to_dict())
	var start := car.global_position
	car.set_input(1.0, 0.0, 0.0, false)
	await _seconds(2.0)
	assert_lt(start.distance_to(car.global_position), 0.2, "the loaded damage stalls it")

	car.damage = CarDamage.new()
	await _seconds(2.0)
	assert_gt(start.distance_to(car.global_position), 3.0, "repaired, it drives again")
