class_name EscapeBot
extends TrafficCar
## The getaway driver of the escape tuning runs (bot_escapes.gd): a traffic car that drives its route in a
## hurry, takes one-lane alleys down the middle and slowly, and, given a place to hide, stops there.
## With `hurry` off it drives exactly like traffic: that is the "blend in" escape.

## Drive fast, through red lights. Off: drive like traffic.
var hurry := true
## Where to stop and wait, or null to keep driving.
var hide_at: Variant = null

const HIDE_WITHIN_M := 6.0
const ALLEY_SPEED := 5.0
const TIGHT_TURN_SPEED := 2.5
## Through a junction it looks this share as far ahead as traffic does. At its speed, traffic's look ahead would
## cut a left turn across the lane coming the other way, into the cars waiting at the lights there.
const JUNCTION_LOOK := 0.55
## Blocked this long, it backs out. A getaway driver does not sit there.
const BACKS_OUT_AFTER := 0.8


## True once the bot has stopped at its hiding place.
func is_hiding() -> bool:
	return hide_at != null and _flat(global_position - hide_at).length() < HIDE_WITHIN_M


func panic(_threat: Vector3) -> void:
	pass


func _physics_process(delta: float) -> void:
	if is_hiding():
		set_input(0.0, 1.0, 0.0, true)
		return
	_follow_route(delta)


func _point_ahead(distance: float) -> Vector3:
	return super(distance if _stretch_is_lane[_stretch] else distance * JUNCTION_LOOK)


func _is_backing_up(wanted: float, speed: float, delta: float) -> bool:
	if hurry and _blocked_for > BACKS_OUT_AFTER:
		_blocked_for = 0.0
		# Whatever is behind: it shoves a car in the way sooner than wait for the police.
		_backing_left = BACKING_SECONDS
	return super(wanted, speed, delta)


# Backing out, it tries the wheel one way, then straight, then the other, as anyone wedged against a car does.
func _drive_at(target: Vector3, wanted: float, eager: float, speed: float, delta: float) -> void:
	super(target, wanted, eager, speed, delta)
	if hurry and _backing_left > 0.0:
		var way := signf(_steer_for(target, speed))
		set_input(-1.0, 0.0, way * [-1.0, 0.0, 1.0][int(_stuck_for / BACKING_SECONDS) % 3], false)


# It only passes on the straight: pulled out of its line in a junction it would end against the far corner.
func _pull_out(delta: float) -> Vector3:
	var out := super(delta)
	var turning := not _stretch_is_lane[_stretch] and _legs[_stretch_leg[_stretch]].turns_after
	return Vector3.ZERO if turning else out


func _speed_for_the_road(speed: float) -> float:
	var allowed := super(speed)
	var leg_index := _stretch_leg[_stretch]
	var leg := _legs[leg_index]
	if _is_tight(leg):
		allowed = minf(allowed, ALLEY_SPEED)
	if leg_index + 1 < _legs.size() and _is_tight(_legs[leg_index + 1]):
		# The turn into an alley or the garage is taken at a crawl, to line up with it.
		var to_exit := _flat(leg.exit - global_position).dot(leg.heading)
		allowed = minf(allowed, _speed_to_reach(TIGHT_TURN_SPEED, to_exit) if _stretch_is_lane[_stretch] else TIGHT_TURN_SPEED)
	if hide_at != null:
		allowed = minf(allowed, _speed_to_reach(0.0, _flat(global_position - hide_at).length() - 2.0))
	return allowed


# An alley, or a drive inside the garage.
func _is_tight(leg: Leg) -> bool:
	var edge := graph.edges[leg.edge]
	return edge.lanes < 2 or edge.kind == "garage"


func _most_throttle() -> float:
	return 1.0 if hurry else super()


func _cruise_scale() -> float:
	return 1.8 if hurry else super()


func _corner_speed() -> float:
	return 8.0 if hurry else super()


func _planned_decel() -> float:
	return 6.0 if hurry else super()


func _headway() -> float:
	return 1.2 if hurry else super()


func _obeys_lights() -> bool:
	return not hurry


func _is_pushy() -> bool:
	return hurry


func _lane_point(from: int, to: int, lane_index: int, along: float) -> Vector3:
	if graph.edges[graph.edge_between(from, to)].lanes < 2:
		return graph.nodes[from] + graph.nodes[from].direction_to(graph.nodes[to]) * along
	return super(from, to, lane_index, along)
