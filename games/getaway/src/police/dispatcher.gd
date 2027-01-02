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
## Emitted with the new level each time the level rises during a response, and once when a response starts
## above level 1 (after its state_changed).
signal escalated(level: int)

## Seconds with no sighting before a pursuit becomes a search. Sight is often broken for a moment by a lamp
## post or a passing truck, and that is not yet a search.
const LOST_SIGHT_TIME := 2.0
## Seconds with no sighting before the police give up, at level 1 and from level 2 up. Counted from the last
## sighting, so the LOST_SIGHT_TIME spent in pursuit is part of it.
const LOSE_TIME_L1 := 45.0
const LOSE_TIME_L2 := 60.0
## Seconds between fresh orders for the searching units, so they keep up with the growing area. The roadblocks
## are moved out to the area's new edge on the same beat.
const SEARCH_RETASK_TIME := 15.0
## At level 1, searching units keep their routes out of the tunnels until this long after the last sighting, so
## that they sweep the open streets first and do not drive straight through the hiding place.
const TUNNEL_SHY_TIME := 30.0

## What car_description() gives once the police know the player is on foot. An observer that sees the player
## out of a car reports this as the description.
const ON_FOOT := {"kind": "on foot"}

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
## The junctions searchers have been sent to since the last sighting, or since they were all last used up.
var _searched: Array[Vector3] = []
var _assignments: Dictionary[int, Vector3] = {}
## The cordon: the roads blocked now, and the circle they are the ways out of. The circle is the search area
## as it stood when the roadblocks were last placed; null when no roadblocks are out.
var _roadblock_edges: Array[int] = []
var _cordon: SearchArea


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
	_searched.clear()
	if _area == null:
		_area = SearchArea.new(pos)
	else:
		_area.center = pos
		_area.radius = SearchArea.START_RADIUS_M
	# Seen outside the cordon: the car got past the roadblocks, so they are lifted. Seen inside it, they stay.
	if _cordon != null and not _cordon.contains(pos):
		_lift_roadblocks()
	_state = &"pursuit"
	var fresh := was == &"idle" or was == &"gave_up"
	if fresh:
		_start_response()
	_assign()
	if was != &"pursuit":
		state_changed.emit(_state)
	if fresh and _level > 1:
		escalated.emit(_level)
	_raise_level(_heat.level(_district))


## The player has left their car at `pos`, by choice or thrown out of a wreck. During a response the police
## are after a person from here on: the description becomes ON_FOOT. In a pursuit they saw it happen, so the
## last known position moves to `pos` and the units head there; the response carries on as it was and the lose
## time is not started again. In a search they did not see it, and only the description changes. Outside a
## response nothing does.
func suspect_on_foot(pos: Vector3) -> void:
	if _state != &"pursuit" and _state != &"search":
		return
	_car_desc = ON_FOOT
	if _state == &"pursuit":
		_last_known_pos = pos
		_area.center = pos
		_assign()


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
		# Roadblocks still out from before this sighting stay while they still ring the new area.
		if _cordon == null or not _cordon_holds_area():
			_place_roadblocks()
		state_changed.emit(_state)

	_area.grow(searched)
	if _since_sighting >= lose_time():
		_stand_down()
		return
	_since_retask += searched
	if _since_retask >= SEARCH_RETASK_TIME:
		_since_retask = 0.0
		_send_searchers()
		_place_roadblocks()


## Calls the response off: everyone is stood down, as when the search runs out. Nothing outside a response.
func stand_down() -> void:
	if _state == &"pursuit" or _state == &"search":
		_stand_down()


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


## Seconds until this response gives up if nobody sees the player again. 0 outside a response.
func seconds_to_lose() -> float:
	if _state != &"pursuit" and _state != &"search":
		return 0.0
	return maxf(lose_time() - _since_sighting, 0.0)


## Whether units on their way somewhere should keep out of the tunnels for now: a level 1 search, early on.
## It is about the routes they plan only. A unit that sees its target follows it anywhere.
func shuns_tunnels() -> bool:
	return _state == &"search" and _level <= 1 and _since_sighting < TUNNEL_SHY_TIME


## The area the police are looking in: 60 m round the last known position during a pursuit, growing during a
## search. Null while idle and after giving up.
func search_area() -> SearchArea:
	return _area


## The ids of the road edges that have a roadblock, at a level that has roadblocks: the ways out of the
## search area as it stood when they were placed. The set holds still between placements. Roadblocks cordon a
## search, not a chase: they go out when a search starts, move out to the grown area every
## SEARCH_RETASK_TIME, stay through a new sighting inside them, and are lifted when the car is seen outside
## them or the police give up.
func roadblock_edges() -> Array[int]:
	return _roadblock_edges.duplicate()


## The roadblock edges that also get a spike strip: all of them at a level that has spikes, else none.
func spike_edges() -> Array[int]:
	if not escalation.at(_level).spikes:
		return []
	return _roadblock_edges.duplicate()


## Unit id -> the position that unit should head for. Unit ids run from 0 up to the level's unit count.
## Empty while idle and after giving up. The dictionary is the caller's own copy.
func assignments() -> Dictionary:
	return _assignments.duplicate()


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
		_place_roadblocks()
	else:
		_assign()
	escalated.emit(_level)


func _stand_down() -> void:
	_area = null
	_lift_roadblocks()
	_assignments.clear()
	_search_points.clear()
	_searched.clear()
	_state = &"gave_up"
	state_changed.emit(_state)


## How many of this level's units stand on watch posts. One unit is always left to chase or search.
func _post_count() -> int:
	var units: int = escalation.at(_level).units
	return mini(_watch_posts.size(), maxi(units - 1, 0))


## Puts the roadblocks on the ways out of the search area as it is now, if this level has roadblocks.
func _place_roadblocks() -> void:
	if not escalation.at(_level).roadblocks:
		_lift_roadblocks()
		return
	_roadblock_edges = _graph.exits_from(_area.center, _area.radius)
	_cordon = SearchArea.new(_area.center)
	_cordon.radius = _area.radius


func _lift_roadblocks() -> void:
	_roadblock_edges = []
	_cordon = null


## Whether the whole search area is still inside the circle the roadblocks ring.
func _cordon_holds_area() -> bool:
	var apart := Vector2(_area.center.x - _cordon.center.x, _area.center.z - _cordon.center.z).length()
	return apart + _area.radius <= _cordon.radius


## Picks a junction inside the search area for each searching unit, a different one each while there are
## enough, and gives the orders out. Junctions nobody has been sent to yet come first, so the search sweeps
## outward as the area grows; once all of them have been used it starts over. With no junction in the area,
## they go to its centre.
func _send_searchers() -> void:
	var inside: Array[Vector3] = []
	for node in _graph.nodes:
		if _area.contains(node):
			inside.append(node)
	if inside.is_empty():
		inside.append(_area.center)
	var units: int = escalation.at(_level).units
	var left := inside.filter(func(point: Vector3) -> bool: return not _searched.has(point))
	_search_points.clear()
	for searcher in maxi(units - _post_count(), 0):
		if left.is_empty():
			# All used: start over, still keeping this round's units apart while there are junctions for it.
			_searched.clear()
			left = inside.filter(func(point: Vector3) -> bool: return not _search_points.has(point))
			if left.is_empty():
				left = inside.duplicate()
			else:
				_searched.append_array(_search_points)
		var point: Vector3 = _rng.pick(left)
		left.erase(point)
		_search_points.append(point)
		_searched.append(point)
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
