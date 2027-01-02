class_name DriveTuning
extends RefCounted
## How the player's own car answers them. Give one to Car.tuning; a car without one (the traffic, the police) drives on
## its spec alone, which is what the chases are balanced on.
##
## The player sets the five sliders, each a share of the standard feel from MIN to MAX (Settings keeps them). The
## standard is quicker than a bare spec: the wheel turns in faster and keeps more of its lock at speed, the brakes grip a
## wet road better than its tyres corner on it, and the handbrake comes on over a moment and leaves the tail
## more of its grip.

const MIN := 0.5
const MAX := 1.5
## The sliders, in the order they are shown.
const SLIDERS: Array[StringName] = [&"steering", &"throttle", &"brakes", &"handbrake", &"slide_help"]
## Feels to start from: what each slider is in them.
const FEELS := {
	&"Steady": {&"steering": 0.85, &"throttle": 0.9, &"brakes": 1.1, &"handbrake": 0.7, &"slide_help": 1.4},
	&"Standard": {&"steering": 1.0, &"throttle": 1.0, &"brakes": 1.0, &"handbrake": 1.0, &"slide_help": 1.0},
	&"Loose": {&"steering": 1.2, &"throttle": 1.15, &"brakes": 1.0, &"handbrake": 1.4, &"slide_help": 0.6},
}

const _STEER_RATE := 1.8
const _LOCK_AT_SPEED := 1.22
const _PUSH := 1.15
const _GRIP := 1.1
const _STOPPING := 1.35
const _HANDBRAKE_BITE := 0.6
const _HANDBRAKE_SECONDS := 0.3

## How fast and how far the front wheels turn.
var steering := 1.0:
	set(value):
		steering = clampf(value, MIN, MAX)
## How hard the engine pulls.
var throttle := 1.0:
	set(value):
		throttle = clampf(value, MIN, MAX)
## How hard the brakes stop the car.
var brakes := 1.0:
	set(value):
		brakes = clampf(value, MIN, MAX)
## How readily the handbrake throws the tail out.
var handbrake := 1.0:
	set(value):
		handbrake = clampf(value, MIN, MAX)
## How much the front wheels find their own way back to straight in a slide.
var slide_help := 1.0:
	set(value):
		slide_help = clampf(value, MIN, MAX)


func set_feel(wanted: StringName) -> void:
	for slider: StringName in SLIDERS:
		set(slider, FEELS[wanted][slider])


## The feel the sliders are at, or "" for the player's own.
func feel() -> StringName:
	for known: StringName in FEELS:
		if SLIDERS.all(func(slider: StringName) -> bool: return is_equal_approx(get(slider), FEELS[known][slider])):
			return known
	return &""


# ---- what Car asks: each is 1 for a car without a tuning ----


func steer_rate() -> float:
	return _STEER_RATE * steering


## The speed the steering lock halves at. Turned right down it is a little under the spec's own.
func lock_at_speed() -> float:
	return _LOCK_AT_SPEED * lerpf(0.6, 1.0, steering)


## What the tyres grip a corner with.
func grip() -> float:
	return _GRIP


func push() -> float:
	return _PUSH * throttle


func stopping() -> float:
	return _STOPPING * lerpf(0.4, 1.0, brakes)


## How much of the grip the handbrake takes from a locked tyre, as a share of what it takes on the spec alone.
func handbrake_bite() -> float:
	return _HANDBRAKE_BITE * handbrake


## Seconds the handbrake takes to come fully on.
func handbrake_seconds() -> float:
	return _HANDBRAKE_SECONDS / handbrake


## How much of the self-aligning that power and the handbrake take away is still taken.
func align_cut() -> float:
	return clampf(1.6 - slide_help, 0.0, 1.0)
