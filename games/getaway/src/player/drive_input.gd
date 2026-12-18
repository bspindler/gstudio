class_name DriveInput
extends RefCounted
## Turns what the player presses into what a Car is asked to do (Car.set_input). It holds no state and
## reads no input itself, so every rule here can be tested with plain numbers.
##
## - One pedal for brake and reverse: the brake slows a car that rolls forward and backs it up from a stop.
## - A stick's steering follows a curve, for small corrections at speed.
## - Keys can only ask for full lock, which overcorrects a slide. Countersteer from keys is eased to
##   match the size of the slide.

## Below this speed, in m/s either way, the car counts as stopped and the pedals pick the direction.
const STOPPED_SPEED := 1.0
## The power a stick's deflection is raised to. Above 1, the middle of the stick is gentler.
const STICK_CURVE := 1.5
## Slides smaller than this angle, in radians, are left alone, so a quick change of direction stays sharp.
const EASE_FROM_SLIDE := 0.1
## In a slide of this angle or more, countersteer from keys is full lock.
const EASE_FULL_SLIDE := 0.8
## The least share of full lock that eased countersteer gives.
const EASE_FLOOR := 0.2
## Below this forward speed, in m/s, steering is never eased.
const EASE_FROM_SPEED := 5.0


## What a car is asked to do: the four arguments of Car.set_input.
class Command:
	extends RefCounted
	var throttle := 0.0
	var brake := 0.0
	var steer := 0.0
	var handbrake := false

	func apply_to(car: Car) -> void:
		car.set_input(throttle, brake, steer, handbrake)


## The command for a car with this heading and velocity. `accelerate` and `brake` are the two pedals,
## 0..1, and `steer` is -1..1 with positive to the right. `from_keys` says the steering came from keys
## and not from a stick.
static func command(
	accelerate: float, brake: float, steer: float, handbrake: bool, from_keys: bool, basis: Basis, velocity: Vector3
) -> Command:
	var forward_speed := velocity.dot(-basis.z)
	var feet := pedals(accelerate, brake, forward_speed)
	var result := Command.new()
	result.throttle = feet.x
	result.brake = feet.y
	result.handbrake = handbrake
	if from_keys:
		result.steer = ease_countersteer(steer, slide_angle(basis, velocity), forward_speed)
	else:
		result.steer = shape_stick(steer)
	return result


## The car's throttle (x, -1..1, negative for reverse) and brake (y, 0..1) for the two pedals at a
## forward speed in m/s.
static func pedals(accelerate: float, brake: float, forward_speed: float) -> Vector2:
	accelerate = clampf(accelerate, 0.0, 1.0)
	brake = clampf(brake, 0.0, 1.0)
	if forward_speed > STOPPED_SPEED:
		return Vector2(accelerate, brake)
	if forward_speed < -STOPPED_SPEED:
		# Rolling backward the pedals swap jobs: the brake pedal drives and the throttle stops the car.
		return Vector2(-brake, accelerate)
	if accelerate > 0.0 and brake > 0.0:
		return Vector2(0.0, maxf(accelerate, brake))
	return Vector2(accelerate - brake, 0.0)


## A stick's deflection, -1..1, as a share of full lock.
static func shape_stick(steer: float) -> float:
	steer = clampf(steer, -1.0, 1.0)
	return signf(steer) * pow(absf(steer), STICK_CURVE)


## Steering from keys, with countersteer eased. In a slide, steering toward the way the car is travelling
## is cut to the share of full lock that matches the slide's angle, and never below EASE_FLOOR. Steering
## into the turn, and all steering when the car is not sliding, comes back unchanged.
static func ease_countersteer(steer: float, slide: float, forward_speed: float) -> float:
	if forward_speed < EASE_FROM_SPEED or absf(slide) < EASE_FROM_SLIDE:
		return steer
	if steer * slide <= 0.0:
		return steer
	return steer * clampf(absf(slide) / EASE_FULL_SLIDE, EASE_FLOOR, 1.0)


## The angle, in radians, between where a car points and where it travels. Positive when it travels to
## the right of its nose, which is the side to steer toward to catch the slide. Zero when the car is
## reversing or all but still.
static func slide_angle(basis: Basis, velocity: Vector3) -> float:
	var forward_speed := velocity.dot(-basis.z)
	if forward_speed < STOPPED_SPEED:
		return 0.0
	return atan2(velocity.dot(basis.x), forward_speed)
