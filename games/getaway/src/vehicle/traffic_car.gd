class_name TrafficCar
extends Car
## A car of the ambient traffic. It drives itself along the road graph, in the right-hand lane of each road:
## it steers for a point a little way ahead on its lane, keeps HEADWAY_SECONDS behind whatever is in front,
## slows for corners, and stops for red lights and for the closed rail crossing. Hit, or shot near, it panics:
## it swerves away, brakes to a stop, sits for a while and then drives on.
##
## Set `graph`, `clock` and `rng` (and `crossing`, where the graph has one) before calling drive(). With
## `wander` on, the car never runs out of road: near the end of its route it plans a new one to some other
## junction with RoadGraph.path.
##
## Lights: every junction where three or more drivable roads meet has traffic lights. They are a fixed
## timetable on the game clock (light_state), so every car, the signal heads the player sees
## (TrafficSignals) and anything else that asks agree on them. Each road into a junction gets its green
## alone, so traffic that obeys the lights never crosses paths.
##
## People: the rays that look ahead also see pedestrians (Pedestrian.PEOPLE_MASK), so traffic brakes for
## someone in the road. The car's body does not collide with them; a pedestrian that is struck falls over.
##
## Far away: a car the player is nowhere near and cannot see is put on rails with set_far(true). It still
## drives its route at the speed the road, the lights and the car in front allow, but it is moved along its
## line directly: no suspension, no tyres, one ray ahead a few times a second. It is never stopped, so the
## streets the player comes to are as busy as the ones they left. set_far(false) puts it back on its wheels
## at the speed it had.
##
## Lanes: on a road with two lanes each way a car keeps to its own `lane`, except that it takes the inside
## lane to turn left and the outside lane to turn right. Two cars side by side never turn into one lane.

## Emitted when the car takes fright.
signal panicked

## What a signal head shows, in the order of its lamps from the top.
enum Light { RED, AMBER, GREEN }

## Road kinds traffic drives on. It keeps out of alleys and the garage.
const DRIVABLE_KINDS: Array[String] = ["street", "tunnel", "elevated", "crossing"]
## Cruising speeds in m/s: on a two-lane road, on a road with more lanes, and over the rail crossing.
const CRUISE_SPEED := 11.0
const CRUISE_SPEED_WIDE := 14.0
const CRUISE_SPEED_CROSSING := 8.0
## The speed a corner is taken at.
const TURN_SPEED := 5.0
## Two roads that meet at a sharper angle than this (as the cosine of the change of heading) make a corner.
const TURN_COSINE := 0.87
## The time gap kept to whatever is ahead, and the gap left when both have stopped.
const HEADWAY_SECONDS := 2.0
const STOPPED_GAP := 3.0
## Braking the driver plans for, and the hardest it will brake for a light that has just changed. A car
## too close to stop at that rate drives through.
const COMFORT_DECEL := 2.5
const HARD_DECEL := 6.0
## A lane ends, and the stop line is, this far before the middle of a junction.
const JUNCTION_SETBACK := 7.0
## How far ahead on its lane the car steers for: this many metres plus this many seconds of travel.
const LOOKAHEAD_M := 3.5
const LOOKAHEAD_SECONDS := 0.5
## A waypoint counts as passed within this distance.
const WAYPOINT_REACH := 2.5

## How long each road into a junction has its green, and how long everyone is then held while the
## junction clears. The road that just had green shows amber for the first LIGHT_AMBER seconds of that.
const LIGHT_GREEN := 6.0
const LIGHT_CLEARING := 4.0
const LIGHT_AMBER := 2.0

## A car that wants to move and cannot (wedged against something its eyes do not see) backs up after this
## long, for this long, and tries again.
const BLOCKED_BEFORE_BACKING := 3.0
const BACKING_SECONDS := 1.5
## It does not back into anything this close behind.
const BACKING_ROOM := 3.0

## How a pushy driver (see _is_pushy) pulls out to pass: after this long held up, this far to the left, for
## this long, then not again for PULL_OUT_REST. PULL_OUT_SPEED is how fast it moves over, in m/s.
const PULL_OUT_AFTER := 0.4
const PULL_OUT_M := 3.4
const PULL_OUT_SECONDS := 3.0
const PULL_OUT_REST := 2.0
const PULL_OUT_SPEED := 3.0

## A collision that changes the car's speed by this much (m/s) frightens the driver.
const PANIC_CRASH_SPEED_CHANGE := 2.0
const PANIC_SWERVE_SECONDS := 0.6
## How long a frightened driver takes, swerve and all, before driving on.
const PANIC_SECONDS := 6.0

## Height of the rays that look for what is ahead: one down the middle, which is what sees something as
## narrow as a person, and one this far to each side of it.
## A far car gains speed at this rate, and looks ahead for what is in its way once in this many ticks.
const FAR_ACCEL := 2.0
const FAR_LOOK_TICKS := 6
## How quickly a far car turns to face along its line, as a share of the turn left to make, per second.
const FAR_TURN_RATE := 6.0

const _EYE_HEIGHT := 0.7
const _EYE_SPREAD := 0.6
## The car's nose stops this far short of the end of its lane.
const _LINE_MARGIN := 1.5
## A surface this close to level is road, not an obstacle.
const _ROAD_NORMAL_Y := 0.7


# One stretch of road between two junctions, as this car drives it.
class Leg:
	var from: int
	var to: int
	var edge: int
	## Where the car joins its lane after the junction at `from`, and where it leaves it before `to`.
	var entry: Vector3
	var exit: Vector3
	var heading: Vector3
	var cruise: float
	var has_light: bool
	## True when the road after this one turns off at a corner.
	var turns_after := false
	## How many waypoints the route had before this leg added its own.
	var first_point: int


var graph: RoadGraph
var clock: Clock
var rng: Rng
## The rail crossing's timetable. Leave unset on a graph with no crossing.
var crossing: CrossingTimer
## Which lane it keeps to when it is not about to turn, counted from the middle of the road. A road with
## fewer lanes gets its outermost.
var lane := 0
## Plan a new route when the current one runs out. Off, the car stops at the end of its route.
var wander := true

var _legs: Array[Leg] = []
## The line the car follows: for each leg its entry and exit, with a corner point between legs that turn.
var _points := PackedVector3Array()
## For the stretch from _points[i] to _points[i + 1]: the leg it belongs to (a stretch through a junction
## belongs to the leg before it), and whether it is a lane and not a junction.
var _stretch_leg := PackedInt32Array()
var _stretch_is_lane := PackedByteArray()
var _stretch := 0
## The leg at whose end the car has seen a red light (-1 for none), and whether it was by then too close to
## stop and is driving through.
var _red_seen_on_leg := -1
var _running_the_red := false
var _panic_for := INF
var _swerve := 0.0
var _stuck_for := 0.0
var _blocked_for := 0.0
var _backing_left := 0.0
## Whether this car may be put on rails when far away (set_far) and kept as a spare when left behind
## (is_fit_to_reuse). Only the traffic spawner's own cars are; it sets this as it makes them. A car that
## drives some other way, as a police unit does, must stay on its wheels with its own tick.
var spawner_owned := false
var _far := false
var _far_speed := 0.0
# The speed the last look ahead allowed, and how many ticks until the next look.
var _far_gap_speed := INF
var _far_look_in := 0
## True when, on the last tick, something ahead held the car well below the road's speed.
var _held_up := false
## What was nearest in the way when it last looked, or null.
var _ahead: Object
var _held_up_for := 0.0
var _out := 0.0
var _out_until := -INF
# Seconds left of being waved back: see wave_back().
var _waved_back_for := 0.0


func _ready() -> void:
	crashed.connect(_on_crashed)


# ---- the road, as traffic sees it ----


static func is_drivable(road_graph: RoadGraph, edge_index: int) -> bool:
	return road_graph.edges[edge_index].kind in DRIVABLE_KINDS


## How far right of the middle of the road the middle of a lane is.
static func lane_offset(edge: Dictionary, lane_index: int) -> float:
	var lanes_each_way := maxi(floori(edge.lanes / 2.0), 1)
	return float(edge.width) / (2.0 * lanes_each_way) * (mini(lane_index, lanes_each_way - 1) + 0.5)


## The point in the middle of a lane, `along` metres from node `from` on the way to node `to`.
static func lane_point(road_graph: RoadGraph, from: int, to: int, lane_index: int, along: float) -> Vector3:
	var start := road_graph.nodes[from]
	var heading := start.direction_to(road_graph.nodes[to])
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	var edge := road_graph.edges[road_graph.edge_between(from, to)]
	return start + heading * along + flat.cross(Vector3.UP) * lane_offset(edge, lane_index)


## True for a junction with traffic lights: one where three or more drivable roads meet.
static func has_light(road_graph: RoadGraph, node: int) -> bool:
	var roads := 0
	for edge_index in road_graph.edges_at(node):
		roads += int(is_drivable(road_graph, edge_index))
	return roads >= 3


## What, at game time `now`, the lights at `node` show a car arriving from `from_node`. The roads into the
## junction take turns: each has LIGHT_GREEN seconds of green while all the others are red, then amber, then
## everyone is held on red until LIGHT_CLEARING seconds after the green ended. Junctions are out of step
## with each other. A node with no lights is always green.
static func light_state(road_graph: RoadGraph, node: int, from_node: int, now: float) -> Light:
	var roads := 0
	var turn := -1
	for edge_index in road_graph.edges_at(node):
		if not is_drivable(road_graph, edge_index):
			continue
		if road_graph.other_end(edge_index, node) == from_node:
			turn = roads
		roads += 1
	if roads < 3 or turn < 0:
		return Light.GREEN
	return light_in_cycle(node, roads, turn, now)


## The timetable itself: what the lights at `node`, where `roads` drivable roads meet, show the road that is
## `turn`-th of them (counted from 0 in the order of RoadGraph.edges_at) at game time `now`.
static func light_in_cycle(node: int, roads: int, turn: int, now: float) -> Light:
	var slot := LIGHT_GREEN + LIGHT_CLEARING
	var time := fposmod(now + (node * 7919) % 97, roads * slot)
	if floori(time / slot) != turn:
		return Light.RED
	var into_slot := fmod(time, slot)
	if into_slot < LIGHT_GREEN:
		return Light.GREEN
	return Light.AMBER if into_slot < LIGHT_GREEN + LIGHT_AMBER else Light.RED


## True when a car arriving at `node` from `from_node` must not drive in: its light is red or amber.
static func light_is_red(road_graph: RoadGraph, node: int, from_node: int, now: float) -> bool:
	return light_state(road_graph, node, from_node, now) != Light.GREEN


# ---- driving ----


## Drives the route: node ids, each joined to the next by a drivable road. The car should already be in its
## lane on the first road, facing along it.
func drive(route: PackedInt32Array) -> void:
	_legs.clear()
	_points = PackedVector3Array()
	_stretch_leg = PackedInt32Array()
	_stretch_is_lane = PackedByteArray()
	_stretch = 0
	_red_seen_on_leg = -1
	_add_route(route)


func is_panicking() -> bool:
	return _panic_for < PANIC_SECONDS


## True while the car is on rails (see "Far away" above).
func is_far() -> bool:
	return _far


## Puts the car on rails, or back on its wheels. A panicking car stays on its wheels.
func set_far(far: bool) -> void:
	if far == _far or (far and (is_panicking() or not spawner_owned)):
		return
	_far = far
	if far:
		_far_speed = maxf(linear_velocity.dot(-global_basis.z), 0.0)
		_far_gap_speed = INF
		# Not every car looks ahead on the same tick.
		_far_look_in = get_instance_id() % FAR_LOOK_TICKS
		for wheel in _wheels:
			wheel.sliding = false
			wheel.gripping = false
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		# The car's own tick is the suspension and the tyres: a car on rails has neither.
		set_physics_process_internal(false)
	else:
		freeze = false
		set_physics_process_internal(true)
		linear_velocity = -global_basis.z * _far_speed
		angular_velocity = Vector3.ZERO


## Frightens the driver: the car swerves away from `threat`, brakes to a stop and sits out PANIC_SECONDS.
func panic(threat: Vector3) -> void:
	if is_panicking():
		return
	set_far(false)
	_panic_for = 0.0
	var side := to_local(threat).x
	# Steer away from the side the threat is on. Dead ahead or behind, either way will do.
	_swerve = -signf(side) if absf(side) > 0.5 else (1.0 if rng == null or rng.randf() < 0.5 else -1.0)
	panicked.emit()


## True when the car is as good as new: never frightened, undamaged, on its wheels, every window whole. Such
## a car can be put away and brought out again as another car (see reset_for_reuse).
func is_fit_to_reuse() -> bool:
	if not spawner_owned or _panic_for != INF or global_basis.y.y < Car.OFF_WHEELS_UP_DOT:
		return false
	for panel: String in damage.panels:
		if damage.panels[panel] > 0.0:
			return false
	for wheel_damage in damage.wheels:
		if wheel_damage > 0.0:
			return false
	var look := get_node_or_null("Look") as CarLook
	if look != null:
		for window in look.windows():
			if window.is_broken():
				return false
	return true


## Forgets the drive so far, for a car about to be brought out again somewhere else: it is on its wheels,
## standing, with no route. Move it with teleport() and give it a route with drive().
func reset_for_reuse() -> void:
	set_far(false)
	set_input(0.0, 0.0, 0.0, false)
	_legs.clear()
	_points = PackedVector3Array()
	_stretch_leg = PackedInt32Array()
	_stretch_is_lane = PackedByteArray()
	_stretch = 0
	_red_seen_on_leg = -1
	_running_the_red = false
	_stuck_for = 0.0
	_blocked_for = 0.0
	_backing_left = 0.0
	_far_speed = 0.0
	_recent_crashes.clear()


## Seconds the car has wanted to move and got nowhere, backing up and trying again included. A car stuck
## for long is wedged or boxed in.
func seconds_stuck() -> float:
	return _stuck_for


## Asks the car to wait before it comes out of its lane: for `seconds` from now it stops at the end of the
## lane as it would for a red light. A car already too close to stop drives through, as at a red. A demo's
## driver waves back the cars waiting to cross the road it is coming down.
func wave_back(seconds: float) -> void:
	_waved_back_for = maxf(_waved_back_for, seconds)


func is_waved_back() -> bool:
	return _waved_back_for > 0.0


func _physics_process(delta: float) -> void:
	_waved_back_for = maxf(_waved_back_for - delta, 0.0)
	if _far:
		_follow_line(delta)
		return
	if is_panicking():
		_panic_for += delta
		if _panic_for < PANIC_SWERVE_SECONDS:
			set_input(0.0, 0.5, _swerve, false)
		else:
			set_input(0.0, 1.0, 0.0, true)
		return
	_follow_route(delta)


# One tick of driving the route: steer for a point ahead on the line, at the speed the road and whatever is
# in the way allow.
func _follow_route(delta: float) -> void:
	if _points.size() < 2:
		set_input(0.0, 1.0, 0.0, false)
		return
	_pass_waypoints()
	if wander and _legs.size() - _stretch_leg[_stretch] <= 2:
		_plan_ahead()

	var speed := linear_velocity.dot(-global_basis.z)
	var target := _point_ahead(LOOKAHEAD_M + LOOKAHEAD_SECONDS * maxf(speed, 0.0))
	var road_speed := _speed_for_the_road(speed)
	target += _pull_out(delta)
	var ahead_speed := _speed_for_what_is_ahead(target, speed)
	_held_up = road_speed > 6.0 and ahead_speed < minf(road_speed, 12.0) * 0.7
	var wanted := minf(road_speed, ahead_speed)
	_drive_at(target, wanted, road_speed if _is_pushy() or _faces_off(delta) else wanted, speed, delta)


# Steers for `target` and holds the speed `wanted`. `eager` is the speed the driver is trying for: a car
# that tries to move and gets nowhere has been wedged, and backs up first.
func _drive_at(target: Vector3, wanted: float, eager: float, speed: float, delta: float) -> void:
	var steer := _steer_for(target, speed)
	if _is_backing_up(eager, speed, delta):
		set_input(-0.5, 0.0, -steer, false)
		return
	if wanted < 0.3 and speed < 0.5:
		set_input(0.0, 0.6, steer, false)
	elif speed < wanted:
		set_input(clampf((wanted - speed) * 0.6, 0.0, _most_throttle()), 0.0, steer, false)
	else:
		# Lift off for a small excess; brake for more.
		set_input(0.0, clampf((speed - wanted - 0.4) * 0.35, 0.0, 1.0), steer, false)


# A far car's tick: moves it along its line at the speed the road and what is ahead allow.
func _follow_line(delta: float) -> void:
	if _points.size() < 2:
		return
	_pass_waypoints(true)
	if wander and _legs.size() - _stretch_leg[_stretch] <= 2:
		_plan_ahead()
	_far_look_in -= 1
	if _far_look_in <= 0:
		_far_look_in = FAR_LOOK_TICKS
		var target := _point_ahead(LOOKAHEAD_M + LOOKAHEAD_SECONDS * _far_speed)
		_far_gap_speed = _speed_for_what_is_ahead(target, _far_speed, [0.0])
	var road_speed := _speed_for_the_road(_far_speed)
	var wanted := minf(road_speed, _far_gap_speed)
	_far_speed = move_toward(_far_speed, wanted, (FAR_ACCEL if wanted > _far_speed else HARD_DECEL) * delta)
	# Stuck is wanting to move and getting nowhere. Waiting at a red light or behind another car is neither,
	# which is how _is_backing_up counts it for a car on its wheels.
	if _far_speed > 2.0:
		_stuck_for = 0.0
	elif wanted > 1.0:
		_stuck_for += delta

	var here := _point_ahead(_far_speed * delta)
	var facing := _point_ahead(_far_speed * delta + LOOKAHEAD_M) - here
	var turned := global_basis
	if facing.length() > 0.1:
		turned = turned.slerp(Basis.looking_at(facing.normalized()), minf(FAR_TURN_RATE * delta, 1.0)).orthonormalized()
	global_transform = Transform3D(turned, here)


# How far off its line, as a vector, the car is pulled out to pass what holds it up. A pushy driver, held
# up for PULL_OUT_AFTER seconds, pulls PULL_OUT_M to the left for PULL_OUT_SECONDS, then waits PULL_OUT_REST
# before it may again.
func _pull_out(delta: float) -> Vector3:
	var now := clock.now() if clock != null else 0.0
	_held_up_for = _held_up_for + delta if _held_up and _is_pushy() else 0.0
	if _held_up_for > PULL_OUT_AFTER and now > _out_until + PULL_OUT_REST:
		_out_until = now + PULL_OUT_SECONDS
	_out = move_toward(_out, PULL_OUT_M if now < _out_until else 0.0, PULL_OUT_SPEED * delta)
	return -_flat(global_basis.x).normalized() * _out


# ---- how this driver drives: a subclass in more of a hurry than traffic overrides these ----


# The most throttle the driver uses.
func _most_throttle() -> float:
	return 0.7


# What the driver makes of a road's cruising speed, as a multiple of it.
func _cruise_scale() -> float:
	return 1.0


# The speed a corner is taken at.
func _corner_speed() -> float:
	return TURN_SPEED


# The braking the driver plans for.
func _planned_decel() -> float:
	return COMFORT_DECEL


# The time gap the driver keeps to whatever is ahead.
func _headway() -> float:
	return HEADWAY_SECONDS


# Whether the driver stops for red lights. Everyone stops for the closed crossing: its gate is solid.
func _obeys_lights() -> bool:
	return true


# Whether the driver will not wait behind what holds it up: it pulls out to the left of its line to pass,
# and backs away from what it has stopped against. Traffic waits in its lane.
func _is_pushy() -> bool:
	return false


# Whether the driver and the one in front are each waiting for the other, so that this one must back away.
func _faces_off(_delta: float) -> bool:
	return false


# What the eyes that look ahead do not count as in the way.
func _unseen_ahead() -> Array[RID]:
	return [get_rid()]


# Where the middle of this driver's lane is on the road from `from` to `to`, `along` metres down it.
func _lane_point(from: int, to: int, lane_index: int, along: float) -> Vector3:
	return lane_point(graph, from, to, lane_index, along)


# Keeps count of how long the car has been stuck, and says whether it should be reversing out of it.
func _is_backing_up(wanted: float, speed: float, delta: float) -> bool:
	if speed > 2.0:
		_stuck_for = 0.0
		_blocked_for = 0.0
	elif wanted > 1.0:
		_stuck_for += delta
		if absf(speed) < 0.3:
			_blocked_for += delta
	if _backing_left > 0.0:
		_backing_left -= delta
		return true
	if _blocked_for < BLOCKED_BEFORE_BACKING:
		return false
	_blocked_for = 0.0
	var eye := to_global(Vector3(0.0, _EYE_HEIGHT, 0.0))
	var behind := eye + global_basis.z * (spec.length * 0.5 + BACKING_ROOM)
	var query := PhysicsRayQueryParameters3D.create(eye, behind, collision_mask | Pedestrian.PEOPLE_MASK, [get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		_backing_left = BACKING_SECONDS
	return _backing_left > 0.0


func _on_crashed(impulse: float, other: Node) -> void:
	if impulse < spec.mass * PANIC_CRASH_SPEED_CHANGE:
		return
	var other_body := other as Node3D
	panic(other_body.global_position if other_body != null else global_position - global_basis.z)


# ---- the route ----


# Adds the roads joining each node of `route` to the next.
func _add_route(route: PackedInt32Array) -> void:
	for i in route.size() - 1:
		_add_leg(route[i], route[i + 1], route[i + 2] if i + 2 < route.size() else -1)


# Adds the road from `from` to `to`. `after` is the node the route goes to next, or -1 when that is not
# known yet: it decides which lane the car takes on a road with more than one.
func _add_leg(from: int, to: int, after: int) -> void:
	var edge_index := graph.edge_between(from, to)
	if edge_index < 0:
		push_warning("TrafficCar '%s': no road joins nodes %d and %d, so the route stops there." % [name, from, to])
		return
	var edge := graph.edges[edge_index]
	var leg := Leg.new()
	leg.from = from
	leg.to = to
	leg.edge = edge_index
	leg.first_point = _points.size()
	var road := _flat(graph.nodes[to] - graph.nodes[from]).normalized()
	var leg_lane := lane
	if after >= 0:
		var onward := _flat(graph.nodes[after] - graph.nodes[to]).normalized()
		if road.dot(onward) < TURN_COSINE:
			# cross().y is positive for a turn to the left: inside lane. To the right: the outermost.
			leg_lane = 0 if road.cross(onward).y > 0.0 else 99
	var length := graph.edge_length(edge_index)
	var setback := minf(JUNCTION_SETBACK, length * 0.45)
	leg.entry = _lane_point(from, to, leg_lane, setback)
	leg.exit = _lane_point(from, to, leg_lane, length - setback)
	leg.heading = _flat(leg.exit - leg.entry).normalized()
	leg.cruise = CRUISE_SPEED_CROSSING if edge.kind == "crossing" else (CRUISE_SPEED_WIDE if edge.lanes > 2 else CRUISE_SPEED)
	leg.has_light = has_light(graph, to)

	var index := _legs.size()
	if index == 0:
		_points.append(leg.entry)
	else:
		var before := _legs[index - 1]
		before.turns_after = before.heading.dot(leg.heading) < TURN_COSINE
		if before.turns_after:
			var corner: Variant = _corner(before, leg)
			if corner != null:
				_add_point(corner, index - 1, false)
		_add_point(leg.entry, index - 1, false)
	_add_point(leg.exit, index, true)
	_legs.append(leg)


# Takes the last road off the route again. Only for a road the car has not reached.
func _drop_last_leg() -> void:
	var leg: Leg = _legs.pop_back()
	_points.resize(leg.first_point)
	_stretch_leg.resize(leg.first_point - 1)
	_stretch_is_lane.resize(leg.first_point - 1)


func _add_point(point: Vector3, leg_index: int, is_lane: bool) -> void:
	_points.append(point)
	_stretch_leg.append(leg_index)
	_stretch_is_lane.append(int(is_lane))


# Where the lane of one leg, carried on, meets the lane of the next: the point a car turning from one into
# the other drives round. Null when the two do not meet ahead (a U-turn).
func _corner(before: Leg, after: Leg) -> Variant:
	var from := Vector2(before.exit.x, before.exit.z)
	var from_heading := Vector2(before.heading.x, before.heading.z)
	var to := Vector2(after.entry.x, after.entry.z)
	var to_heading := Vector2(after.heading.x, after.heading.z)
	var meet: Variant = Geometry2D.line_intersects_line(from, from_heading, to, to_heading)
	if meet == null:
		return null
	var point: Vector2 = meet
	# Only a point ahead of the old lane and behind the new one is a corner to drive round.
	if (point - from).dot(from_heading) < 0.0 or (to - point).dot(to_heading) < 0.0:
		return null
	if point.distance_to(from) > 3.0 * JUNCTION_SETBACK:
		return null
	return Vector3(point.x, lerpf(before.exit.y, after.entry.y, 0.5), point.y)


# Adds road to the end of the route: the way to some other junction, not back the way the car came unless
# the road is a dead end.
func _plan_ahead() -> void:
	if _legs.is_empty() or graph == null or rng == null:
		return
	var last: Leg = _legs[-1]
	var onward := func(edge_index: int) -> bool: return edge_index != last.edge and is_drivable(graph, edge_index)
	var route := PackedInt32Array()
	# A few tries: a junction picked at random may be the one the car is at, or out of reach.
	for attempt in 3:
		route = graph.path(last.to, rng.randi_range(0, graph.nodes.size() - 1), onward)
		if route.size() >= 2:
			break
	if route.size() < 2:
		# No luck: take any road on from here, and only at a dead end go back.
		route = PackedInt32Array([last.to, last.from])
		for edge_index in graph.edges_at(last.to):
			if onward.call(edge_index):
				route[1] = graph.other_end(edge_index, last.to)
				break
	_extend_route(route)


# Adds `route` to the end of the route. It starts at the node the route so far ends at.
func _extend_route(route: PackedInt32Array) -> void:
	var last: Leg = _legs[-1]
	if _stretch_is_lane[_stretch] and _stretch_leg[_stretch] < _legs.size() - 1:
		# The car is in its lane on an earlier road, so lay the last road again now that the turn after it
		# is known: it may want the other lane.
		_drop_last_leg()
		route.insert(0, last.from)
	_add_route(route)


# `on_the_line` is for a car on rails, which is exactly on its line and so passes every waypoint.
func _pass_waypoints(on_the_line := false) -> void:
	var at := global_position
	while _stretch < _points.size() - 2:
		var to := _points[_stretch + 1]
		var passed := _along(at, _points[_stretch], to) >= 1.0
		# Through a junction, coming close to a waypoint is enough: the car rounds corners, and does not
		# drive through them. A lane's end must be crossed, since a car waiting at the line is close to it.
		if not passed and (on_the_line or _stretch_is_lane[_stretch] or _flat(to - at).length() > WAYPOINT_REACH):
			break
		_stretch += 1


# How far `at` is along the stretch from `from` to `to`, as a share of it: 0 at the start, 1 at the end.
func _along(at: Vector3, from: Vector3, to: Vector3) -> float:
	var run := _flat(to - from)
	var length_squared := run.length_squared()
	return _flat(at - from).dot(run) / length_squared if length_squared > 0.0001 else 1.0


func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


# The point `distance` metres on from the car along the line it follows.
func _point_ahead(distance: float) -> Vector3:
	var from := _points[_stretch]
	var to := _points[_stretch + 1]
	var point := from.lerp(to, clampf(_along(global_position, from, to), 0.0, 1.0))
	var index := _stretch + 1
	while index < _points.size():
		var step := _flat(_points[index] - point).length()
		if step >= distance:
			return point.lerp(_points[index], distance / step)
		distance -= step
		point = _points[index]
		index += 1
	return point


# ---- speed and steering ----


# The steering input that takes the car through `target`, a point ahead on its line.
func _steer_for(target: Vector3, speed: float) -> float:
	var local := to_local(target)
	local.y = 0.0
	if local.z > -0.5:
		# Beside or behind: turn hard toward it.
		return signf(local.x)
	# The arc through the target from here has curvature 2x / d^2; the front wheels turn to match it.
	var curvature := 2.0 * local.x / local.length_squared()
	var wheel_angle := atan(spec.length * WHEELBASE_SHARE * curvature)
	return clampf(wheel_angle / steer_lock(absf(speed)), -1.0, 1.0)


# The fastest speed from which the car slows to `end_speed` within `distance` at a comfortable rate.
func _speed_to_reach(end_speed: float, distance: float) -> float:
	return sqrt(end_speed * end_speed + 2.0 * _planned_decel() * maxf(distance, 0.0))


# The speed the road allows: its cruising speed, less for a corner, a red light or the route's end ahead.
func _speed_for_the_road(speed: float) -> float:
	var leg_index := _stretch_leg[_stretch]
	var leg := _legs[leg_index]
	if not _stretch_is_lane[_stretch]:
		# Through a junction: at corner speed when turning, else at the slower of the two roads' speeds.
		var after: Leg = _legs[leg_index + 1]
		return _corner_speed() if leg.turns_after else minf(leg.cruise, after.cruise) * _cruise_scale()
	var to_exit := _flat(leg.exit - global_position).dot(leg.heading)
	var wanted := leg.cruise * _cruise_scale()
	if leg_index + 1 >= _legs.size():
		# The route ends at this lane's end.
		return minf(wanted, _speed_to_reach(0.0, to_exit - 0.5))
	if leg.turns_after:
		wanted = minf(wanted, _speed_to_reach(_corner_speed(), to_exit))
	var to_line := to_exit - spec.length * 0.5 - _LINE_MARGIN
	if _must_stop_at_line(leg_index, to_line, speed):
		wanted = minf(wanted, _speed_to_reach(0.0, to_line))
	return wanted


# Whether the car must stop at the end of this lane: for a red light, for the closed crossing ahead, or
# because it has been waved back.
func _must_stop_at_line(leg_index: int, to_line: float, speed: float) -> bool:
	var leg := _legs[leg_index]
	var next: Leg = _legs[leg_index + 1]
	var red := _obeys_lights() and leg.has_light and clock != null and light_is_red(graph, leg.to, leg.from, clock.now())
	if crossing != null and next.edge == crossing.edge and crossing.holds_traffic():
		red = true
	if _waved_back_for > 0.0:
		red = true
	if not red:
		_red_seen_on_leg = -1
		return false
	if _red_seen_on_leg != leg_index:
		# The moment the car first sees this red, it decides once: stop, or, too close for that, drive through.
		_red_seen_on_leg = leg_index
		_running_the_red = speed * speed / (2.0 * HARD_DECEL) > maxf(to_line, 0.0)
	return not _running_the_red


# The speed that keeps HEADWAY_SECONDS behind whatever is in the way between the car and `target`. `eyes` is
# where the rays that look start from, as metres right of the car's middle.
func _speed_for_what_is_ahead(target: Vector3, speed: float, eyes: Array = [-_EYE_SPREAD, 0.0, _EYE_SPREAD]) -> float:
	var look := to_local(target)
	look.y = 0.0
	if look.length() < 0.1 or look.z > 0.0:
		look = Vector3.FORWARD
	# Look the way the car is steering, tilted with the car so the rays follow a ramp.
	var direction := (global_basis * look.normalized()).normalized()
	var reach := spec.length * 0.5 + STOPPED_GAP + _headway() * maxf(speed, 0.0) + 4.0
	var space := get_world_3d().direct_space_state
	var gap := INF
	_ahead = null
	var unseen := _unseen_ahead()
	for side: float in eyes:
		var eye := to_global(Vector3(side, _EYE_HEIGHT, 0.0))
		var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * reach, collision_mask | Pedestrian.PEOPLE_MASK, unseen)
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.normal.y < _ROAD_NORMAL_Y:
			var apart := eye.distance_to(hit.position) - spec.length * 0.5
			if apart < gap:
				gap = apart
				_ahead = hit.collider
	if gap == INF:
		return INF
	return maxf(gap - STOPPED_GAP, 0.0) / _headway()
