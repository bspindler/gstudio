class_name Dispatcher
extends RefCounted
## Police dispatch for one district: the one place that knows where the player was last seen and decides what
## every unit does about it. Units and cameras call report_sighting() whenever Sight lets them see the player,
## the owning scene calls tick() every physics frame, and units read their orders from assignments().
##
## A response runs idle -> pursuit -> search -> gave_up:
##   pursuit  the player is in sight, or was a moment ago. Units head for the last known position.
##   search   nobody has seen the player for LOST_SIGHT_TIME. A search area round the last known position
##            grows, and units are sent to junctions inside it.
##   gave_up  the lose time ran out with no sighting. Every unit is stood down.
## A sighting in any state puts the response back in pursuit and starts the lose time again.
##
## The response level comes from the district's heat when the response starts, and only climbs after that.
## Features the player has made a habit of get a unit posted on them from the first sighting.

## Emitted with the new state each time state() changes.
signal state_changed(state: StringName)
## Emitted with the new level each time the level rises during a response. A response that starts at a high
## level emits nothing: read level() after state_changed.
signal escalated(level: int)

## Seconds with no sighting before a pursuit becomes a search. Sight is often broken for a moment by a lamp
## post or a passing truck, and that is not yet a search.
const LOST_SIGHT_TIME := 2.0
## Seconds with no sighting before the police give up, at level 1 and from level 2 up. Counted from the last
## sighting, so the LOST_SIGHT_TIME spent in pursuit is part of it.
const LOSE_TIME_L1 := 45.0
const LOSE_TIME_L2 := 75.0
## Seconds between fresh orders for the searching units, so they keep up with the growing area.
const SEARCH_RETASK_TIME := 15.0

## The response ladder. Add levels to it before a response starts.
var escalation: Escalation

var _clock: Clock
var _rng: Rng
var _graph: RoadGraph
var _heat: HeatState
var _habits: HabitMemory
var _district: String
## Feature id -> where a unit watching that feature waits.
var _feature_positions: Dictionary

var _state: StringName = &"idle"
var _level := 0
var _last_known_pos := Vector3.ZERO
var _car_desc: Dictionary = {}
var _since_sighting := 0.0
var _since_retask := 0.0
var _area: SearchArea
## Where this response's watch posts are, in the order HabitMemory lists the watched features.
var _watch_posts: Array[Vector3] = []
## Where the searching units were last sent.
var _search_points: Array[Vector3] = []
var _assignments: Dictionary[int, Vector3] = {}


## `district` is the id HeatState and HabitMemory know the district by. `feature_positions` maps a feature id,
## as recorded in HabitMemory, to the position on the road a unit watches it from; a watched feature with no
## entry gets no unit. With no `ladder`, the response uses the standard two levels.
func _init(
	clock: Clock,
	rng: Rng,
	graph: RoadGraph,
	heat: HeatState,
	habits: HabitMemory,
	district: String,
	feature_positions: Dictionary = {},
	ladder: Escalation = null
) -> void:
	_clock = clock
	_rng = rng
	_graph = graph
	_heat = heat
	_habits = habits
	_district = district
	_feature_positions = feature_positions
	escalation = ladder if ladder != null else Escalation.new()


## A unit or camera sees the player's car at pos. car_desc is whatever the observer could tell about the car.
func report_sighting(pos: Vector3, car_desc: Dictionary) -> void:
	var was := _state
	_last_known_pos = pos
	_car_desc = car_desc
	_since_sighting = 0.0
	_search_points.clear()
	if _area == null:
		_area = SearchArea.new(pos)
	else:
		_area.center = pos
		_area.radius = SearchArea.START_RADIUS_M
	_state = &"pursuit"
	if was == &"idle" or was == &"gave_up":
		_start_response()
	_assign()
	if was != &"pursuit":
		state_changed.emit(_state)
	_raise_level(_heat.level(_district))


## Moves the response on by dt seconds.
func tick(dt: float) -> void:
	if dt <= 0.0 or _state == &"idle" or _state == &"gave_up":
		return
	_since_sighting += dt
	_raise_level(_heat.level(_district))

	var searched := dt
	if _state == &"pursuit":
		if _since_sighting < LOST_SIGHT_TIME:
			return
		# Only the part of this tick after sight was lost counts as searching.
		searched = _since_sighting - LOST_SIGHT_TIME
		_state = &"search"
		_since_retask = 0.0
		_send_searchers()
		state_changed.emit(_state)

	_area.grow(searched)
	if _since_sighting >= lose_time():
		_stand_down()
		return
	_since_retask += searched
	if _since_retask >= SEARCH_RETASK_TIME:
		_since_retask = 0.0
		_send_searchers()


## One of &"idle", &"pursuit", &"search", &"gave_up".
func state() -> StringName:
	return _state


## The response level, counted from 1, or 0 when there has been no response yet. It keeps its last value
## after the police give up.
func level() -> int:
	return _level


## Raises the response to `to_level`, or to the top of the ladder if that is lower. Never lowers it, and does
## nothing outside a response.
func escalate_to(to_level: int) -> void:
	if _state == &"pursuit" or _state == &"search":
		_raise_level(to_level)


## Where the player was last seen. Meaningless while idle.
func last_known_pos() -> Vector3:
	return _last_known_pos


## The description given with the last sighting.
func car_description() -> Dictionary:
	return _car_desc


## Seconds with no sighting after which this response gives up.
func lose_time() -> float:
	return LOSE_TIME_L1 if _level <= 1 else LOSE_TIME_L2


## The area the police are looking in: 60 m round the last known position during a pursuit, growing during a
## search. Null while idle and after giving up.
func search_area() -> SearchArea:
	return _area


## The ids of the road edges that get a roadblock: every way out of the search area, at a level that has
## roadblocks. They follow the area as it moves and grows.
func roadblock_edges() -> Array[int]:
	if _area == null or not escalation.at(_level).roadblocks:
		return []
	return _graph.exits_from(_area.center, _area.radius)


## Unit id -> the position that unit should head for. Unit ids run from 0 up to the level's unit count.
## Empty while idle and after giving up.
func assignments() -> Dictionary:
	return _assignments


func _start_response() -> void:
	_level = clampi(_heat.level(_district), 1, escalation.top_level())
	_watch_posts.clear()
	for feature_id in _habits.watched(_district, _clock.day()):
		if _feature_positions.has(feature_id):
			_watch_posts.append(_feature_positions[feature_id])


func _raise_level(to_level: int) -> void:
	var target := mini(to_level, escalation.top_level())
	if target <= _level:
		return
	_level = target
	if _state == &"search":
		_send_searchers()
	else:
		_assign()
	escalated.emit(_level)


func _stand_down() -> void:
	_area = null
	_assignments.clear()
	_search_points.clear()
	_state = &"gave_up"
	state_changed.emit(_state)


## How many of this level's units stand on watch posts. One unit is always left to chase or search.
func _post_count() -> int:
	var units: int = escalation.at(_level).units
	return clampi(_watch_posts.size(), 0, units - 1)


## Picks a junction inside the search area for each searching unit, a different one each while there are
## enough, and gives the orders out. With no junction in the area, they go to its centre.
func _send_searchers() -> void:
	var inside: Array[Vector3] = []
	for node in _graph.nodes:
		if _area.contains(node):
			inside.append(node)
	if inside.is_empty():
		inside.append(_area.center)
	var units: int = escalation.at(_level).units
	var left := inside.duplicate()
	_search_points.clear()
	for searcher in units - _post_count():
		if left.is_empty():
			left = inside.duplicate()
		var point: Vector3 = _rng.pick(left)
		left.erase(point)
		_search_points.append(point)
	_assign()


## Works the orders out again: the first units stand on the watch posts, and the rest head for the last known
## position in a pursuit or for their search points in a search.
func _assign() -> void:
	_assignments.clear()
	var units: int = escalation.at(_level).units
	var posts := _post_count()
	for unit in units:
		if unit < posts:
			_assignments[unit] = _watch_posts[unit]
		elif _state == &"search" and unit - posts < _search_points.size():
			_assignments[unit] = _search_points[unit - posts]
		else:
			_assignments[unit] = _last_known_pos
