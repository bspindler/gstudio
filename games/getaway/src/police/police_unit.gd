class_name PoliceUnit
extends TrafficCar
## A police cruiser. It is a Car like any other, with the cruiser's spec and nothing added to its engine: it
## catches the player by driving, or not at all.
##
## What it does depends on what it sees and on its orders from the dispatcher (its entry in assignments()):
##   patrol   no orders: it drives round the district like traffic, lights off, stopping for red lights.
##   respond  ordered to a place: it takes the quickest roads it fits down to the junction nearest that place.
##   search   the same, while the dispatcher is searching: its place is a junction in the search area.
##   pursue   it sees the target: it leaves its route and steers to cut the target off. Beside a target
##            going slower than PIT_MAX_KMH, it turns into the target's rear quarter to spin it.
## Arrived where it was sent, a unit does not park: it goes on round the junctions nearest its orders, taking
## one no other unit is heading for. So a place no road reaches (a rooftop) is circled, not queued for.
## While dispatch shuns the tunnels (early in a level 1 search) no route it plans goes down one.
##
## Seeing: every physics tick it asks Sight whether it sees `target`. It tells the dispatcher when there is a
## reason to: a response is under way, the target is wanted (`target_desc.wanted`), or the target is one of the
## player's known cars (`target_desc.known`) in a district hot enough for HeatState.flags_known_cars.
##
## Set graph, clock and rng (see TrafficCar), then dispatcher, unit_id, sight, heat, district and squad,
## before it enters the tree. It starts driving by itself from the road it stands on.

const SCENE := "res://scenes/police/police_car.tscn"

## A PIT is only tried on a target going slower than this.
const PIT_MAX_KMH := 70.0
## Within this distance a unit sees all round, not only ahead: the crew notices a car beside them.
const ALL_ROUND_SIGHT_M := 25.0
## A target standing still under a roof (a tunnel, the parking garage) is out of the streetlights: a crew makes it
## out only this near. Moving, it is seen as far off as anywhere.
const SHADOW_SIGHT_M := 30.0
## Slower than this, in m/s, it is standing still. A roof counts up to ROOF_REACH_M over it.
const SHADOW_SPEED := 1.0
const ROOF_REACH_M := 12.0
## In a search, with the target out of sight, a car going no faster than the traffic is one of many in the rain: a
## crew knows it for the one they want only this near. In a pursuit, or going faster than this, it stands out.
const BLEND_SIGHT_M := 45.0
const BLEND_KMH := 48.0
## This many units chase at once, the nearest ones. The rest keep to their orders: more cars than this on one
## bumper get in each other's way, and leave nobody to close the roads ahead.
const MAX_CHASERS := 3
## Height of the observer's eyes above the road, and of the point on the target they look for.
const EYE_HEIGHT := 1.2
const TARGET_HEIGHT := 1.0
## A unit that loses sight keeps chasing where the target was heading for this long.
const CHASE_MEMORY := 1.5
## How many of the junctions nearest its orders a unit goes round.
const RING_SIZE := 5
## How many junctions it remembers having just been to.
const VISIT_MEMORY := 3
## Orders that move less than this, or sooner than this after the last plan, do not make a unit plan again.
const REPLAN_M := 20.0
const REPLAN_SECONDS := 1.0
## A road must be this much wider than the car, each side, to be driven down.
const SIDE_ROOM := 0.3
## On patrol, a unit stopped this long by a wall, or by a car that is not facing its way, backs off.
const FACE_OFF_SECONDS := 3.0
const FACE_OFF_COSINE := 0.5

## How a unit with orders drives, against traffic's CRUISE_SPEED, TURN_SPEED, COMFORT_DECEL and
## HEADWAY_SECONDS.
const HURRY_CRUISE_SCALE := 1.9
const HURRY_CORNER_SPEED := 7.5
const HURRY_DECEL := 5.0
const HURRY_HEADWAY := 1.2
## In a chase: the gap kept behind a target too fast to PIT, and the gap a unit stops at from a target that
## has stopped.
const FOLLOW_GAP := 10.0
const HOLD_GAP := 9.0
## Below this speed (m/s) a target counts as stopped; a PIT needs it to be moving at least PIT_MIN_SPEED.
const HELD_SPEED := 2.0
const PIT_MIN_SPEED := 4.0
## Chasing, a unit aims where the target will be in up to this many seconds.
const LEAD_SECONDS := 1.2
## A unit lines up for a PIT this far behind the target's middle, and turns in once it is within these
## distances of that spot, sideways and lengthways.
const PIT_STATION_BEHIND := 3.0
const PIT_STATION_SIDE_SLACK := 1.0
const PIT_STATION_LENGTH_SLACK := 2.0
## It takes corners in a chase at this speed (m/s) once the target is this far (radians) off its nose. 14 m/s
## is 50 km/h: what a car of its grip takes a street junction at without sliding, and near the 45 to 55 km/h
## a player brings out of the same junction on the handbrake.
const CHASE_CORNER_SPEED := 14.0
const CHASE_CORNER_BEARING := 0.4
## Further than TRAIL_FROM_GAP behind, a unit follows the way it saw the target go, not a straight line to it,
## so that it goes round the corner the target took and not through the building on it. The trail is a mark
## every TRAIL_STEP metres, TRAIL_MARKS of them at the most; a sighting further than TRAIL_BREAK from the
## last mark starts it again. The unit steers for the trail TRAIL_LOOK_M ahead, or TRAIL_LOOK_SECONDS ahead
## when that is further.
const TRAIL_FROM_GAP := 14.0
const TRAIL_STEP := 3.0
const TRAIL_MARKS := 80
const TRAIL_BREAK := 30.0
const TRAIL_LOOK_M := 14.0
const TRAIL_LOOK_SECONDS := 0.6

const _SIREN_HZ := 22050
const _SIREN_SECONDS := 1.4
const _FLASH_SECONDS := 0.18
# The detailed cruiser's lightbar: where it is, how far out the middle of each half is, and how much bigger than the plain
# one's lamps it is.
const _LIGHTBAR_AT := Vector3(0.0, 1.59, 0.32)
const _LIGHTBAR_LAMP_X := 0.29
const _LIGHTBAR_SCALE := Vector3(1.0, 1.25, 1.45)

static var _siren: AudioStreamWAV

## Who gives this unit its orders, and which unit it is to them.
var dispatcher: Dispatcher
var unit_id := -1
var sight: Sight
var heat: HeatState
## The id HeatState knows this unit's district by.
var district := ""
## Who the police are after: the player's car, or the player on foot. With none, the unit sees nobody.
var target: Node3D
## What an observer can tell about the target. It is passed on with each sighting. Two keys matter here:
## `wanted` (the target was seen doing something) and `known` (it is one of the player's known cars).
var target_desc: Dictionary = {}
## Every unit of the force, this one included, so that each can keep off the junction another is heading for.
## One array shared by all of them.
var squad: Array[PoliceUnit] = []
## The ids of the road edges closed by the police's own roadblocks, as the keys of a dictionary shared by the
## whole force. Call replan() after changing it.
var blocked: Dictionary = {}
## A parked unit stands where it is with its lights on and watches all round: a roadblock's cars.
var parked := false

var _mode: StringName = &"patrol"
var _sees := false
var _seen_at := -INF
var _seen_pos := Vector3.ZERO
var _seen_velocity := Vector3.ZERO
var _pit := false
## Where this unit has seen the target go, oldest first, less what the unit has itself passed.
var _trail := PackedVector3Array()
## The junction the route ends at, when the unit has orders; -1 otherwise.
var _goal := -1
## The junctions nearest the orders that this unit can reach, nearest first.
var _ring: Array[int] = []
var _visited: Array[int] = []
## True once the unit has left its route to chase, until it plans a new one.
var _off_route := false
var _faced_for := 0.0
var _replan_asked := false
## Dispatch's shuns_tunnels(), as the route in hand was planned with it.
var _tunnel_shy := false
var _planned_for: Variant = null
var _planned_at := -INF
var _emergency := false
var _flash_for := 0.0
# The detailed cruiser, or null for the plain one.
var _model: StreetModel
var _braking_shown := false


func _ready() -> void:
	super()
	_wear_model()
	var siren := get_node_or_null("Siren") as AudioStreamPlayer3D
	if siren != null and siren.stream == null:
		siren.stream = _siren_sound()
	_show_emergency()


## One of &"patrol", &"respond", &"pursue", &"search".
func mode() -> StringName:
	return _mode


## Whether the unit had the target in sight on the last physics tick, reported or not.
func sees_target() -> bool:
	return _sees


## True while the unit is turning in on the target to spin it.
func is_attempting_pit() -> bool:
	return _pit


## The junction the unit is heading for under its orders, or -1 when it has none or is chasing.
func goal_node() -> int:
	return _goal


## The junctions of the route the unit is following, in order.
func route_nodes() -> PackedInt32Array:
	var route := PackedInt32Array()
	for leg in _legs:
		if route.is_empty():
			route.append(leg.from)
		route.append(leg.to)
	return route


## Whether the unit can take a road: it is wide enough, not closed by a roadblock, and not behind the closed
## crossing gate.
func can_drive(edge_index: int) -> bool:
	if blocked.has(edge_index):
		return false
	if graph.edges[edge_index].width < spec.width + 2.0 * SIDE_ROOM:
		return false
	return crossing == null or crossing.usable(edge_index)


# Whether a route may be planned down a road: one the unit can drive, and not a tunnel it is keeping out of.
func _can_route(edge_index: int) -> bool:
	return can_drive(edge_index) and not (_tunnel_shy and graph.edges[edge_index].kind == "tunnel")


## Makes the unit plan its route again on the next tick: call it when a road has been closed or opened.
func replan() -> void:
	_replan_asked = true


## Police drivers do not take fright.
func panic(_threat: Vector3) -> void:
	pass


func _physics_process(delta: float) -> void:
	_look()
	if parked:
		_mode = &"respond"
		_goal = -1
		_set_emergency(true)
		set_input(0.0, 1.0, 0.0, true)
		return
	var order: Variant = dispatcher.assignments().get(unit_id) if dispatcher != null else null
	if _is_chasing():
		_mode = &"pursue"
		_set_emergency(true)
		_pursue(delta)
		return
	_pit = false
	if order == null:
		_mode = &"patrol"
	else:
		_mode = &"search" if dispatcher.state() == &"search" else &"respond"
	_set_emergency(order != null)
	var shy := dispatcher != null and dispatcher.shuns_tunnels()
	if shy != _tunnel_shy:
		_tunnel_shy = shy
		# The route in hand is thrown away, and with it the junctions planned ahead but never reached.
		_visited.clear()
		_replan_asked = true
	_keep_route(order)
	_follow_route(delta)


func _process(delta: float) -> void:
	if _model != null and is_braking() != _braking_shown:
		_show_model_lamps()
	if not _emergency:
		return
	_flash_for += delta
	if _flash_for >= 2.0 * _FLASH_SECONDS:
		_flash_for = 0.0
	_show_emergency()


# ---- seeing ----


func _look() -> void:
	_sees = false
	if sight == null or not is_instance_valid(target):
		return
	var eye := to_global(Vector3(0.0, EYE_HEIGHT, 0.0))
	var at := target.global_position + Vector3.UP * TARGET_HEIGHT
	var fov := 360.0 if parked or eye.distance_to(at) < ALL_ROUND_SIGHT_M else Sight.PATROL_CAR_FOV_DEG
	_sees = sight.can_see(eye, -global_basis.z, fov, Sight.PATROL_CAR_RANGE_M, at)
	if _sees and eye.distance_to(at) > SHADOW_SIGHT_M:
		_sees = not _blends_in(eye.distance_to(at)) and not _is_in_shadow(at)
	if not _sees or not _is_worth_reporting():
		return
	_seen_at = clock.now()
	_seen_pos = target.global_position
	_seen_velocity = _velocity_of(target)
	_mark_trail(_seen_pos)
	dispatcher.report_sighting(_seen_pos, target_desc)


# Whether the target is a car that passes for traffic from `distance` metres off.
func _blends_in(distance: float) -> bool:
	return (
		distance > BLEND_SIGHT_M and target is Car and dispatcher != null and dispatcher.state() == &"search"
		and _velocity_of(target).length() * 3.6 <= BLEND_KMH
	)


# Whether the target stands still at `at` with a roof over it.
func _is_in_shadow(at: Vector3) -> bool:
	if _velocity_of(target).length() > SHADOW_SPEED:
		return false
	var up := PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * ROOF_REACH_M, Sight.SIGHT_BLOCKERS_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(up).is_empty()


func _mark_trail(at: Vector3) -> void:
	if not _trail.is_empty():
		var from_last := _flat(at - _trail[-1]).length()
		if from_last < TRAIL_STEP:
			return
		if from_last > TRAIL_BREAK:
			_trail.clear()
	_trail.append(at)
	if _trail.size() > TRAIL_MARKS:
		_trail.remove_at(0)


# Whether seeing the target is something to tell the dispatcher: it is, once a response is under way, and
# before that only for a target that is wanted, or a known car in a district hot enough.
func _is_worth_reporting() -> bool:
	if dispatcher == null:
		return false
	# They changed cars with nobody looking: this is just another car, until it is seen doing something.
	if target_desc.get("clean", false) and not target_desc.get("wanted", false):
		return false
	# A robbery nobody saw: they are looking for anyone in a hurry, and a car that drives like the rest is not.
	if target_desc.get("unseen", false) and not target_desc.get("wanted", false):
		if _velocity_of(target).length() * 3.6 <= BLEND_KMH:
			return false
		target_desc.erase("unseen")
	var state := dispatcher.state()
	if state == &"pursuit" or state == &"search":
		return true
	if target_desc.get("wanted", false):
		return true
	return target_desc.get("known", false) and heat != null and heat.flags_known_cars(district)


func _is_chasing() -> bool:
	if dispatcher == null or not is_instance_valid(target) or clock.now() - _seen_at > CHASE_MEMORY:
		return false
	var state := dispatcher.state()
	return (state == &"pursuit" or state == &"search") and _is_among_the_nearest()


# Whether fewer than MAX_CHASERS of the units now chasing are nearer the target than this one.
func _is_among_the_nearest() -> bool:
	var mine := global_position.distance_squared_to(target.global_position)
	var nearer := 0
	for unit in squad:
		if unit != self and is_instance_valid(unit) and unit.mode() == &"pursue" and unit.global_position.distance_squared_to(target.global_position) < mine:
			nearer += 1
	return nearer < MAX_CHASERS


func _velocity_of(body: Node3D) -> Vector3:
	for property: String in ["linear_velocity", "velocity"]:
		var value: Variant = body.get(property)
		if value is Vector3:
			return value
	return Vector3.ZERO


# ---- the chase ----


func _pursue(delta: float) -> void:
	_goal = -1
	_off_route = true
	var speed := linear_velocity.dot(-global_basis.z)
	# Out of sight for a moment, the target is taken to have gone on the way it was going.
	var their_velocity := _velocity_of(target) if _sees else _seen_velocity
	var their_pos := target.global_position if _sees else _seen_pos + _seen_velocity * (clock.now() - _seen_at)
	var their_speed := their_velocity.length()
	var gap := _flat(their_pos - global_position).length()
	var aim := their_pos + their_velocity * clampf(gap / maxf(speed, 10.0), 0.0, LEAD_SECONDS)
	var wanted := INF
	_pit = false
	if their_speed < PIT_MIN_SPEED or not _sees:
		# Stopped, or nearly: drive up to it and hold it there.
		wanted = their_speed + sqrt(2.0 * HURRY_DECEL * maxf(gap - HOLD_GAP, 0.0))
		if their_speed < HELD_SPEED and gap < HOLD_GAP:
			wanted = 0.0
	elif their_speed * 3.6 >= PIT_MAX_KMH or not target is Car:
		# Too fast to touch: sit behind it, closing no faster than the unit can brake off again in the gap
		# there is, so that it is not carried into the target when the target slows for a corner.
		var spare := gap - FOLLOW_GAP
		wanted = their_speed + minf(spare * 0.8, sqrt(2.0 * HURRY_DECEL * maxf(spare, 0.0)))
		if gap > TRAIL_FROM_GAP:
			var trail := _along_the_trail(speed)
			if not trail.is_empty():
				aim = trail.aim
				wanted = minf(wanted, trail.speed)
	else:
		# Slow enough to spin. Line up beside its rear quarter, on the side this unit is already on, and
		# from there turn in.
		var their_basis := target.global_basis
		var from_them := their_basis.inverse() * (global_position - their_pos)
		var side := signf(from_them.x) if absf(from_them.x) > 0.3 else -1.0
		var beside := ((target as Car).spec.width + spec.width) * 0.5 + 0.4
		var side_off := from_them.x - side * beside
		var behind := from_them.z - PIT_STATION_BEHIND
		if absf(side_off) < PIT_STATION_SIDE_SLACK and absf(behind) < PIT_STATION_LENGTH_SLACK:
			_pit = true
			aim = their_pos + their_basis.z * ((target as Car).spec.length * 0.3) - their_basis.z * 2.0
		else:
			var station := their_pos + their_basis.x * side * beside + their_basis.z * PIT_STATION_BEHIND
			aim = station - their_basis.z * (8.0 + 0.4 * maxf(speed, 0.0))
			wanted = their_speed + clampf(behind * 0.8, -3.0, 12.0)
	wanted = minf(wanted, spec.top_speed_kmh / 3.6)
	var eager := wanted
	_held_up = false
	if not _pit:
		var bearing := absf(atan2(to_local(aim).x, -to_local(aim).z))
		if bearing > CHASE_CORNER_BEARING:
			wanted = minf(wanted, CHASE_CORNER_SPEED)
		# Round whatever is in the way, as on a route.
		aim += _pull_out(delta)
		var ahead_speed := _speed_for_what_is_ahead(aim, speed)
		_held_up = eager > 6.0 and ahead_speed < minf(eager, 12.0) * 0.7
		wanted = minf(wanted, ahead_speed)
	_drive_at(aim, wanted, eager, speed, delta)


# Where to steer to follow the trail from here, and the most speed the corners on it allow:
# { aim: Vector3, speed: float }. Empty when there is no trail ahead to follow.
func _along_the_trail(speed: float) -> Dictionary:
	# Let go of the marks this unit has passed: everything before the one nearest it.
	var nearest := 0
	for i in _trail.size():
		if _flat(_trail[i] - global_position).length_squared() < _flat(_trail[nearest] - global_position).length_squared():
			nearest = i
	if nearest > 0:
		_trail = _trail.slice(nearest)
	if _trail.size() < 3:
		return {}
	var look := maxf(TRAIL_LOOK_M, speed * TRAIL_LOOK_SECONDS)
	# The way the trail runs where the unit is. (Not the way the unit points: it may be turning onto it.)
	var heading := _flat(_trail[1] - _trail[0])
	var found := {"aim": _trail[-1], "speed": INF}
	var aimed := false
	var gone := _flat(_trail[0] - global_position).length()
	for i in range(1, _trail.size()):
		var step := _flat(_trail[i] - _trail[i - 1])
		gone += step.length()
		if not aimed and gone >= look:
			found.aim = _trail[i]
			aimed = true
		if found.speed == INF and heading.angle_to(step) > CHASE_CORNER_BEARING:
			# The trail turns here: be down to corner speed by then.
			found.speed = _speed_to_reach(CHASE_CORNER_SPEED, gone - step.length())
		if aimed and found.speed < INF:
			break
	return found


# ---- orders and routes ----


# Makes sure the route in hand still serves the orders, and plans a new one when it does not.
func _keep_route(order: Variant) -> void:
	var lost := _off_route or _points.size() < 2
	if order == null:
		_goal = -1
		_ring.clear()
		_planned_for = null
		if lost:
			var road := _my_road()
			if not road.is_empty():
				drive(road)
				_off_route = false
		return
	var at: Vector3 = order
	var moved: bool = _planned_for == null or _flat(at - _planned_for).length() > REPLAN_M
	if lost or _replan_asked or (moved and clock.now() - _planned_at >= REPLAN_SECONDS):
		_plan_for(at, lost or _replan_asked)


# Plans for orders to go to `at`. Unless `afresh`, a route that already ends at one of the junctions round
# `at` is kept.
func _plan_for(at: Vector3, afresh: bool) -> void:
	_planned_for = at
	_planned_at = clock.now()
	_replan_asked = false
	var road := _my_road()
	if road.is_empty():
		return
	_ring = _ring_round(at, road[1])
	if not afresh and _ring.has(_goal) and not _is_taken(_goal):
		return
	_goal = _pick_goal(-1)
	if _goal < 0:
		_goal = road[1]
	var here := graph.edge_between(road[0], road[1])
	# Not back the way it is facing, unless there is no other way.
	var path := graph.path(road[1], _goal, func(edge_index: int) -> bool: return edge_index != here and _can_route(edge_index))
	if path.is_empty():
		path = graph.path(road[1], _goal, _can_route)
	if path.is_empty():
		path = PackedInt32Array([road[1]])
	path.insert(0, road[0])
	drive(path)
	_off_route = false


# The route is running out. On patrol, any road will do. With orders, the junction at the route's end is as
# good as looked at: go on to the next of the junctions round the orders.
func _plan_ahead() -> void:
	if _ring.is_empty() or _legs.is_empty():
		super()
		return
	var last: Leg = _legs[-1]
	_visited.erase(last.to)
	_visited.append(last.to)
	if _visited.size() > VISIT_MEMORY:
		_visited.pop_front()
	var onward := func(edge_index: int) -> bool: return edge_index != last.edge and _can_route(edge_index)
	var next := _pick_goal(last.to)
	var route := PackedInt32Array()
	if next >= 0:
		route = graph.path(last.to, next, onward)
		if route.size() < 2:
			route = graph.path(last.to, next, _can_route)
	if route.size() < 2:
		# Nowhere else to look: take any road on from here, and only at a dead end go back.
		route = PackedInt32Array([last.to, last.from])
		for edge_index in graph.edges_at(last.to):
			if onward.call(edge_index):
				route[1] = graph.other_end(edge_index, last.to)
				break
	_goal = route[-1]
	_extend_route(route)


# The road the unit is on, as the junction behind it and the one ahead: the nearest road it can drive,
# taken in the direction it is facing. Empty when there is none.
func _my_road() -> PackedInt32Array:
	var at := global_position
	var nearest := -1
	var nearest_distance := INF
	for edge_index in graph.edges.size():
		if not can_drive(edge_index):
			continue
		var edge := graph.edges[edge_index]
		var distance := Geometry3D.get_closest_point_to_segment(at, graph.nodes[edge.a], graph.nodes[edge.b]).distance_squared_to(at)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = edge_index
	if nearest < 0:
		return PackedInt32Array()
	var road := graph.edges[nearest]
	if (graph.nodes[road.b] - graph.nodes[road.a]).dot(-global_basis.z) >= 0.0:
		return PackedInt32Array([road.a, road.b])
	return PackedInt32Array([road.b, road.a])


# The RING_SIZE junctions nearest `at` that can be driven to from `from_node`, nearest first.
func _ring_round(at: Vector3, from_node: int) -> Array[int]:
	var reached := {from_node: true}
	var frontier: Array[int] = [from_node]
	while not frontier.is_empty():
		var node: int = frontier.pop_back()
		for edge_index in graph.edges_at(node):
			var next := graph.other_end(edge_index, node)
			if not reached.has(next) and _can_route(edge_index):
				reached[next] = true
				frontier.append(next)
	var nodes: Array[int] = []
	nodes.assign(reached.keys())
	var flat_at := Vector2(at.x, at.z)
	var distance := func(node: int) -> float: return Vector2(graph.nodes[node].x, graph.nodes[node].z).distance_squared_to(flat_at)
	# Ties go to the lower id, so the order is the same on every run.
	nodes.sort_custom(func(a: int, b: int) -> bool:
		var da: float = distance.call(a)
		var db: float = distance.call(b)
		return da < db or (da == db and a < b))
	return nodes.slice(0, RING_SIZE)


# The junction of the ring to go to next: the nearest to the orders that no other unit is heading for and
# this unit has not just been to. Never `not_node`. -1 when the ring has no other junction.
func _pick_goal(not_node: int) -> int:
	var best := -1
	var best_rank := INF
	for i in _ring.size():
		var node := _ring[i]
		if node == not_node:
			continue
		var rank := float(i)
		if _is_taken(node):
			rank += 1000.0
		# The more lately visited, the further down the list.
		rank += 10.0 * (_visited.find(node) + 1)
		if rank < best_rank:
			best_rank = rank
			best = node
	return best


func _is_taken(node: int) -> bool:
	for other in squad:
		if other != self and is_instance_valid(other) and other.goal_node() == node:
			return true
	return false


# ---- how a unit drives ----


func _in_a_hurry() -> bool:
	return _mode != &"patrol"


func _most_throttle() -> float:
	return 1.0 if _in_a_hurry() else super()


func _cruise_scale() -> float:
	return HURRY_CRUISE_SCALE if _in_a_hurry() else super()


func _corner_speed() -> float:
	return HURRY_CORNER_SPEED if _in_a_hurry() else super()


func _planned_decel() -> float:
	return HURRY_DECEL if _in_a_hurry() else super()


func _headway() -> float:
	return HURRY_HEADWAY if _in_a_hurry() else super()


func _obeys_lights() -> bool:
	return not _in_a_hurry()


func _unseen_ahead() -> Array[RID]:
	var unseen := super()
	if _mode == &"pursue" and is_instance_valid(target) and target is CollisionObject3D:
		unseen.append((target as CollisionObject3D).get_rid())
	return unseen


# A one-lane road is driven down its middle.
func _lane_point(from: int, to: int, lane_index: int, along: float) -> Vector3:
	if graph.edges[graph.edge_between(from, to)].lanes < 2:
		return graph.nodes[from] + graph.nodes[from].direction_to(graph.nodes[to]) * along
	return super(from, to, lane_index, along)


# With orders, a unit passes what holds it up.
func _is_pushy() -> bool:
	return _in_a_hurry()


# A search called off can leave a unit turned in the road, its nose at a wall or at a car in its lane. On patrol it
# would wait for that to move, for good. A car ahead that faces the same way is a queue, and worth waiting for.
func _faces_off(delta: float) -> bool:
	if linear_velocity.length() > 2.0:
		_faced_for = 0.0
		return false
	if _backing_left > 0.0:
		return true
	var car := _ahead as Car
	var is_queue := car != null and car.global_basis.z.dot(global_basis.z) >= FACE_OFF_COSINE
	_faced_for = _faced_for + delta if is_instance_valid(_ahead) and not _ahead is Pedestrian and not is_queue else 0.0
	return _faced_for > FACE_OFF_SECONDS


# ---- lights and siren ----


func _set_emergency(on: bool) -> void:
	if on == _emergency:
		return
	_emergency = on
	_flash_for = 0.0
	_show_emergency()


# The detailed cruiser over the plain one, which still casts the shadow, if it has been fetched. Its lightbar is where the
# plain one's lamps are put, a little bigger than it, so that they light it up.
func _wear_model() -> void:
	if not StreetModel.available(&"police") or not has_node("Blockout"):
		return
	for plain in find_children("*", "MeshInstance3D", true, false):
		if $Blockout.is_ancestor_of(plain):
			(plain as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif $Wheels.is_ancestor_of(plain):
			(plain as MeshInstance3D).visible = false
	for wheel in $Wheels.get_children():
		if not wheel.has_node("Spin"):
			var spin := Node3D.new()
			spin.name = "Spin"
			wheel.add_child(spin)
	_model = StreetModel.of(&"police", self)
	add_child(_model)
	_find_spins()
	$Lightbar.position = _LIGHTBAR_AT
	for lamp: Node3D in [$Lightbar/Red, $Lightbar/Blue]:
		lamp.position.x = signf(lamp.position.x) * _LIGHTBAR_LAMP_X
		lamp.scale = _LIGHTBAR_SCALE
	_show_model_lamps()


func _show_model_lamps() -> void:
	_braking_shown = is_braking()
	_model.show_lamps(CarLook.HEAD_EMISSION, CarLook.BRAKE_EMISSION if _braking_shown else CarLook.TAIL_EMISSION, is_reversing())


# The lightbar's two lamps flash in turn while the unit is on a call, and the siren sounds.
func _show_emergency() -> void:
	var first := _flash_for < _FLASH_SECONDS
	for lamp_name: String in ["Lightbar/Red", "Lightbar/Blue"]:
		var lamp := get_node_or_null(lamp_name) as Node3D
		if lamp != null:
			lamp.visible = _emergency and first
		first = not first
	var siren := get_node_or_null("Siren") as AudioStreamPlayer3D
	if siren != null and siren.playing != _emergency:
		siren.playing = _emergency


# A placeholder siren made here, so no sound file is needed: a tone that sweeps up and down, as one loop.
static func _siren_sound() -> AudioStreamWAV:
	if _siren != null:
		return _siren
	var count := int(_SIREN_HZ * _SIREN_SECONDS)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var sweep := 0.5 - 0.5 * cos(TAU * i / count)
		phase += TAU * lerpf(650.0, 1250.0, sweep) / _SIREN_HZ
		data.encode_s16(i * 2, int(sin(phase) * 9000.0))
	_siren = AudioStreamWAV.new()
	_siren.format = AudioStreamWAV.FORMAT_16_BITS
	_siren.mix_rate = _SIREN_HZ
	_siren.stereo = false
	_siren.data = data
	_siren.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_siren.loop_end = count
	return _siren
