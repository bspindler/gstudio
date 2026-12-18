extends GutTest
## Catching a slide from the keyboard, where a key can only ask for full lock.
##
## The driver here is a simple one: after a handbrake entry on a wet road they stay flat on the throttle
## and press the key toward the way the car is sliding whenever it slides more than 6 degrees. With raw
## keys that driver swings the car from one slide into the next and never catches it. With DriveInput
## easing the countersteer, the same key presses bring the car straight.
##
## The entry is at 40 km/h, where full lock is still large. (From 60 km/h the lock is small enough that
## raw keys catch the slide too, and the comparison shows nothing.)
##
## Waits are counted in physics ticks of 1/60 s and run faster than real time, as in test_car_physics.

const SALOON := "res://scenes/car_saloon.tscn"
const TICKS_PER_SECOND := 60
const SPEED_UP := 10
const KMH := 1.0 / 3.6
const DRIVER_REACTS_ABOVE := deg_to_rad(6.0)
const ENTRY_KMH := 40.0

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
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


## The largest slide, in degrees, in the last two of eight seconds, for the driver described above.
func _largest_late_slide(eased: bool, at: Vector3) -> float:
	var car: Car = load(SALOON).instantiate()
	car.position = at
	add_child_autofree(car)
	car.surface_wet = true
	for tick in TICKS_PER_SECOND:
		await get_tree().physics_frame
	car.linear_velocity = -car.global_basis.z * ENTRY_KMH * KMH
	var largest := 0.0
	for tick in 8 * TICKS_PER_SECOND:
		var seconds := float(tick) / TICKS_PER_SECOND
		var slide := DriveInput.slide_angle(car.global_basis, car.linear_velocity)
		if seconds < 0.6:
			# The entry: full right lock and the handbrake.
			car.set_input(1.0, 0.0, 1.0, true)
		else:
			var key := signf(slide) if absf(slide) > DRIVER_REACTS_ABOVE else 0.0
			if eased:
				DriveInput.command(1.0, 0.0, key, false, true, car.global_basis, car.linear_velocity).apply_to(car)
			else:
				car.set_input(1.0, 0.0, key, false)
		if seconds >= 6.0:
			largest = maxf(largest, absf(rad_to_deg(slide)))
		await get_tree().physics_frame
	return largest


func test_eased_countersteer_lets_a_keyboard_driver_catch_a_wet_slide():
	var raw := await _largest_late_slide(false, Vector3.ZERO)
	var eased := await _largest_late_slide(true, Vector3(500.0, 0.0, 0.0))
	gut.p("largest slide 6 to 8 s after a wet handbrake entry: raw keys %.0f deg, eased %.0f deg" % [raw, eased])
	assert_gt(raw, 15.0, "raw keys: full-lock corrections keep the car swinging")
	assert_lt(eased, 3.0, "eased: the same key presses catch the slide")

