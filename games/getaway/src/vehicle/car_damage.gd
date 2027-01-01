class_name CarDamage
extends RefCounted
## How battered one car is, and what that does to the way it drives.
##
## Every value runs from 0 (as new) to 1 (wrecked). Damage only ever rises here; the hideout repairs a car
## by giving it a new CarDamage and charging repair_cost(). It is saved with the car through to_dict().

## An impulse of this many newton-seconds, all on one panel, wrecks it. It is sized for a car of
## REFERENCE_MASS: a speed change of about 107 km/h in one hit, so a 50 km/h crash does about half.
## Car scales its impulses by its mass, so the same crash speed does the same damage to a heavy car.
const WRECK_IMPULSE := 40000.0
const REFERENCE_MASS := 1350.0

## What a wheel takes of the damage done to each of the two panels it sits between.
const WHEEL_SHARE := 0.5

## handling_mult() with every wheel and panel wrecked.
const WORST_HANDLING := 0.5
## How much of the lost handling comes from the wheels. The rest comes from the panels.
const HANDLING_WHEEL_SHARE := 0.75
## top_speed_mult() with every panel wrecked.
const WORST_TOP_SPEED := 0.5
## How much of the lost top speed comes from the front panel, where the engine is. The rest comes from all
## four panels alike, as drag.
const TOP_SPEED_FRONT_SHARE := 0.5

## The engine stops when the front panel is past this, or when the mean of all eight values is past
## STALL_MEAN.
const STALL_FRONT := 0.95
const STALL_MEAN := 0.85

## The share of its grip a flat tyre keeps.
const FLAT_TYRE_GRIP := 0.3

## The most damage any one part of a dead car has left after it was got running again (get_running()).
const PATCHED := 0.6

## Cash to repair a panel or a wheel from wrecked to new. Part damage costs its share.
const REPAIR_PANEL := 4000.0
const REPAIR_WHEEL := 6000.0

const PANEL_KEYS: Array[String] = ["front", "rear", "left", "right"]
const WHEEL_COUNT := 4
## Each wheel's two panels, in the order of `wheels`.
const _WHEEL_PANELS: Array[Array] = [["front", "left"], ["front", "right"], ["rear", "left"], ["rear", "right"]]

var panels := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
## Front left, front right, rear left, rear right: the order of Car's wheels.
var wheels: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Which tyres are flat, in the order of `wheels`.
var flat: Array[bool] = [false, false, false, false]


## Takes a hit of `impulse` newton-seconds. `local_dir` points from the middle of the car toward where the
## hit came from, in the car's own space: -Z is the front and +X the right. It need not be unit length.
## The up or down part of a hit, such as a hard landing or a roll, is spread over all four panels, and so
## is a hit with no direction.
func apply_impact(local_dir: Vector3, impulse: float) -> void:
	if impulse <= 0.0:
		return
	var amount := impulse / WRECK_IMPULSE
	var from := local_dir.normalized() if local_dir.length() > 0.001 else Vector3.UP
	# The squares of a unit vector's parts add up to 1, so a hit's damage is shared out, never multiplied.
	var spread := from.y * from.y / PANEL_KEYS.size()
	var shares := {
		"front": maxf(-from.z, 0.0) ** 2 + spread,
		"rear": maxf(from.z, 0.0) ** 2 + spread,
		"left": maxf(-from.x, 0.0) ** 2 + spread,
		"right": maxf(from.x, 0.0) ** 2 + spread,
	}
	for key in PANEL_KEYS:
		panels[key] = minf(panels[key] + shares[key] * amount, 1.0)
	for i in WHEEL_COUNT:
		var share: float = shares[_WHEEL_PANELS[i][0]] + shares[_WHEEL_PANELS[i][1]]
		wheels[i] = minf(wheels[i] + WHEEL_SHARE * share * amount, 1.0)


## Lets the air out of one tyre, as a spike strip does: the wheel is wrecked and its tyre is flat.
func deflate(wheel: int) -> void:
	if wheel < 0 or wheel >= WHEEL_COUNT:
		return
	wheels[wheel] = 1.0
	flat[wheel] = true


## What one tyre keeps of its grip, on top of handling_mult(): FLAT_TYRE_GRIP when it is flat, else all of it.
func tyre_grip_mult(wheel: int) -> float:
	return FLAT_TYRE_GRIP if flat[wheel] else 1.0


## What is left of the tyres' grip: 1.0 as new, down to 0.5 when everything is wrecked. Bent wheels cost
## the most; bent panels rub and drag.
func handling_mult() -> float:
	var lost := HANDLING_WHEEL_SHARE * _mean(wheels) + (1.0 - HANDLING_WHEEL_SHARE) * _mean(panels.values())
	return lerpf(1.0, WORST_HANDLING, lost)


## What is left of the top speed: 1.0 as new, down to 0.5 when every panel is wrecked. Wheels don't count.
func top_speed_mult() -> float:
	var lost: float = (
		TOP_SPEED_FRONT_SHARE * panels["front"] + (1.0 - TOP_SPEED_FRONT_SHARE) * _mean(panels.values())
	)
	return lerpf(1.0, WORST_TOP_SPEED, lost)


## True when the engine has stopped and won't push the car again until it is repaired.
func stalled() -> bool:
	if panels["front"] > STALL_FRONT:
		return true
	return _mean(panels.values() + wheels) > STALL_MEAN


## Gets a dead car going again, no more than that: every part is brought back to PATCHED, and flat tyres are
## changed. The rest is for the hideout to repair.
func get_running() -> void:
	for key in PANEL_KEYS:
		panels[key] = minf(panels[key], PATCHED)
	for i in WHEEL_COUNT:
		wheels[i] = minf(wheels[i], PATCHED)
		flat[i] = false


## Cash to make the car as new.
func repair_cost() -> int:
	return roundi(_sum(panels.values()) * REPAIR_PANEL + _sum(wheels) * REPAIR_WHEEL)


## The damage as plain data for the save file.
func to_dict() -> Dictionary:
	return {"panels": panels.duplicate(), "wheels": wheels.duplicate(), "flat": flat.duplicate()}


## The damage saved by to_dict(). The save file gives every number back as a float and may have been edited,
## so anything missing or unreadable counts as undamaged, and values are held to 0..1.
static func from_dict(d: Dictionary) -> CarDamage:
	var damage := CarDamage.new()
	var saved_panels: Variant = d.get("panels")
	if saved_panels is Dictionary:
		for key in PANEL_KEYS:
			damage.panels[key] = _level(saved_panels.get(key))
	var saved_wheels: Variant = d.get("wheels")
	if saved_wheels is Array:
		for i in mini(saved_wheels.size(), WHEEL_COUNT):
			damage.wheels[i] = _level(saved_wheels[i])
	var saved_flat: Variant = d.get("flat")
	if saved_flat is Array:
		for i in mini(saved_flat.size(), WHEEL_COUNT):
			damage.flat[i] = saved_flat[i] is bool and saved_flat[i]
	return damage


static func _level(value: Variant) -> float:
	if not (value is float or value is int) or is_nan(value):
		return 0.0
	return clampf(value, 0.0, 1.0)


static func _sum(values: Array) -> float:
	var total := 0.0
	for value: float in values:
		total += value
	return total


static func _mean(values: Array) -> float:
	return _sum(values) / values.size()
