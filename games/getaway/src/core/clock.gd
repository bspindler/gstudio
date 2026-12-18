class_name Clock
extends RefCounted
## Game time, in game seconds. Game logic reads time from an injected Clock and never from the engine, so a test can
## move time by hand and get the same result on every run. The scene that owns the clock calls advance() each frame.

## Length of one in-game day, in game seconds.
const DAY_SECONDS := 1200.0

var _now := 0.0


func _init(start: float = 0.0) -> void:
	_now = maxf(start, 0.0)


## Game seconds since the clock's zero.
func now() -> float:
	return _now


## Moves time forward by dt game seconds. Time never runs backwards: a negative dt is ignored.
func advance(dt: float) -> void:
	if dt > 0.0:
		_now += dt


## Whole in-game days passed, counted from 0. Steps up every DAY_SECONDS.
func day() -> int:
	return int(_now / DAY_SECONDS)


## A clock for tests: as well as advancing, it can be set straight to any time.
class ManualClock:
	extends Clock

	func set_now(time: float) -> void:
		_now = maxf(time, 0.0)
