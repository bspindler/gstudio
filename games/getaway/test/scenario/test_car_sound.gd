extends GutTest
## What a driven car tells its sound: how hard its tyres are sliding, and what the engine is being asked for.
## Driven on a flat plane, in physics ticks run faster than real time, as in test_car_physics.gd.

const SALOON := "res://scenes/car_saloon.tscn"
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
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## A saloon at rest on its wheels, facing -Z.
func _settled() -> Car:
	var car: Car = load(SALOON).instantiate()
	add_child_autofree(car)
	await _ticks(TICKS_PER_SECOND)
	return car


func test_tyres_do_not_slide_at_rest_or_rolling_straight():
	var car := await _settled()
	assert_lt(car.tyre_slide_speed(), 0.2, "parked")
	car.linear_velocity = -car.global_basis.z * 60.0 * KMH
	await _ticks(TICKS_PER_SECOND / 2)
	assert_lt(car.tyre_slide_speed(), 0.5, "rolling straight at 60 km/h")


func test_handbrake_turn_slides_the_tyres():
	var car := await _settled()
	car.linear_velocity = -car.global_basis.z * 60.0 * KMH
	car.set_input(0.0, 0.0, 1.0, true)
	await _ticks(TICKS_PER_SECOND / 2)
	gut.p("slide after half a second of handbrake and full lock from 60 km/h: %.1f m/s" % car.tyre_slide_speed())
	assert_gt(car.tyre_slide_speed(), EngineSound.SLIDE_FULL_MS * 0.5, "locked rear tyres scrub across the road")


func test_tyre_sound_follows_the_road_the_car_is_on():
	var car := await _settled()
	var audio: Audio = add_child_autofree(Audio.new())
	var engine := audio.attach_car(car)
	car.linear_velocity = -car.global_basis.z * 60.0 * KMH
	car.set_input(0.0, 0.0, 1.0, true)
	await _ticks(TICKS_PER_SECOND / 2)
	var screech: AudioStreamPlayer3D = engine.get_node("Tyres")
	var scrub: AudioStreamPlayer3D = engine.get_node("Scrub")
	car.surface_wet = true
	engine.follow(1.0)
	assert_true(scrub.playing, "the slide is heard")
	assert_gt(scrub.volume_db, screech.volume_db, "wet road: scrub over the screech")
	car.surface_wet = false
	engine.follow(1.0)
	assert_gt(screech.volume_db, scrub.volume_db, "dry road: screech over the scrub")


func test_car_in_the_air_does_not_slide():
	var car: Car = load(SALOON).instantiate()
	car.position = Vector3(0.0, 50.0, 0.0)
	add_child_autofree(car)
	car.linear_velocity = Vector3(20.0, 0.0, 0.0)
	await _ticks(5)
	assert_eq(car.tyre_slide_speed(), 0.0)


func test_car_reports_the_throttle_it_was_given():
	var car := await _settled()
	car.set_input(0.7, 0.0, 0.0, false)
	assert_almost_eq(car.throttle(), 0.7, 0.001)
	car.set_input(-3.0, 0.0, 0.0, false)
	assert_eq(car.throttle(), -1.0, "clamped, as the car drives it")


func test_engine_sound_rises_as_the_car_pulls_away():
	var car := await _settled()
	var audio: Audio = add_child_autofree(Audio.new())
	var engine := audio.attach_car(car)
	engine.follow(1.0)
	var at_rest: float = engine.get_node("Rev").pitch_scale
	car.set_input(1.0, 0.0, 0.0, false)
	await _ticks(TICKS_PER_SECOND)
	engine.follow(1.0)
	assert_gt(engine.get_node("Rev").pitch_scale, at_rest)
