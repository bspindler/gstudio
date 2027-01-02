extends GutTest
## Scenario tests for the player's own tuning (DriveTuning), against the same car without it, on a flat wet road.
##
## Waits are counted in physics ticks of 1/60 s and run faster than real time, as in test_car_physics.

const SALOON := "res://scenes/car_saloon.tscn"
const TICKS_PER_SECOND := 60
const SPEED_UP := 10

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
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000.0, 2.0, 6000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tuned(feel: StringName, kmh: float) -> Car:
	var car: Car = load(SALOON).instantiate()
	car.surface_wet = true
	add_child_autofree(car)
	await _ticks(TICKS_PER_SECOND)
	if feel != &"":
		car.tuning = DriveTuning.new()
		car.tuning.set_feel(feel)
	car.linear_velocity = -car.global_basis.z * kmh / 3.6
	return car


func _stopping_distance(feel: StringName) -> float:
	var car := await _tuned(feel, 100.0)
	var from := car.global_position
	car.set_input(0.0, 1.0, 0.0, false)
	for tick in 10 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		if car.speed_kmh() < 2.0:
			break
	var distance := from.distance_to(car.global_position)
	car.free()
	return distance


## How far the nose has come round a quarter of a second after full lock at 100 km/h.
func _turn_in(feel: StringName) -> float:
	var car := await _tuned(feel, 100.0)
	var ahead := -car.global_basis.z
	car.set_input(0.5, 0.0, 1.0, false)
	await _ticks(15)
	var turned := rad_to_deg(ahead.angle_to(-car.global_basis.z))
	car.free()
	return turned


## The furthest the car slides when the handbrake is pulled for half a second in a turn at 70 km/h.
func _handbrake_slide(feel: StringName) -> float:
	var car := await _tuned(feel, 70.0)
	var furthest := 0.0
	car.set_input(0.0, 0.0, 1.0, true)
	for tick in 150:
		if tick == 30:
			car.set_input(0.5, 0.0, 0.0, false)
		await get_tree().physics_frame
		furthest = maxf(furthest, absf(rad_to_deg(DriveInput.slide_angle(car.global_basis, car.linear_velocity))))
	car.free()
	return furthest


func test_the_players_car_stops_shorter_and_turns_in_faster():
	var bare := await _stopping_distance(&"")
	var standard := await _stopping_distance(&"Standard")
	assert_lt(standard, bare * 0.8, "%.0f m, from %.0f" % [standard, bare])
	var bare_turn := await _turn_in(&"")
	var standard_turn := await _turn_in(&"Standard")
	assert_gt(standard_turn, bare_turn * 1.2, "%.1f deg, from %.1f" % [standard_turn, bare_turn])


func test_the_players_handbrake_slides_the_car_without_spinning_it():
	var bare := await _handbrake_slide(&"")
	var steady := await _handbrake_slide(&"Steady")
	var standard := await _handbrake_slide(&"Standard")
	var loose := await _handbrake_slide(&"Loose")
	gut.p("half a second of handbrake at 70: %.0f deg bare, %.0f steady, %.0f standard, %.0f loose" % [bare, steady, standard, loose])
	assert_between(standard, 20.0, 55.0, "a slide, not a spin")
	assert_gt(bare, standard + 20.0)
	assert_lt(steady, standard)
	assert_gt(loose, standard)


func test_no_feel_spins_the_car_at_200_kmh():
	for feel: StringName in DriveTuning.FEELS:
		var car := await _tuned(feel, 200.0)
		var largest := 0.0
		car.set_input(0.5, 0.0, 1.0, false)
		for tick in 90:
			await get_tree().physics_frame
			largest = maxf(largest, absf(rad_to_deg(DriveInput.slide_angle(car.global_basis, car.linear_velocity))))
		assert_lt(largest, 10.0, "%s: full lock held for 1.5 s" % feel)
		car.free()
