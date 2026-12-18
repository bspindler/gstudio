class_name Rng
extends RefCounted
## Seeded randomness. Game logic draws from an injected Rng and never from the global generator, so the same seed
## always gives the same sequence of results.

var _generator := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_generator.seed = seed_value


## A float from 0.0 to 1.0, both included.
func randf() -> float:
	return _generator.randf()


## A whole number from a to b, both included.
func randi_range(a: int, b: int) -> int:
	return _generator.randi_range(a, b)


## One element of arr, each equally likely. Null when arr is empty.
func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[_generator.randi_range(0, arr.size() - 1)]
