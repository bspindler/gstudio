class_name StreetPilot
extends DemoDriver.Pilot
## Drives a car fast through streets that have traffic on them, one step after another:
##
##   crawl   along a path of points at a low speed: out of an alley, round a tight corner;
##   turn    flat out up a road and round a junction with a handbrake turn (HandbrakeTurn);
##   run     flat out down a straight road for a distance;
##   halt    down a straight road to a stop at a mark. The last step: it never ends.
##
## On a turn's way in and on a run the driver looks out for the cars in `traffic`: they move across the
## road to whichever line stays clear longest, and brake when none does. From COMMIT_M before a turn
## they hold the turn's own line and can only brake for what is on it; through the turn they look at
## nothing but the road. On a crawl they give way: they hold back while another car is about to pass close
## in front.

## How far up the road the driver looks for other cars: this many seconds at the speed they close at, and
## never further than this many metres.
const LOOK_SECONDS := 3.0
const LOOK_M := 220.0
## A car this far behind the driver's own middle, or further, is no longer in the way.
const BEHIND_M := 3.0
## Middle to middle, the room along the road two cars take up.
const CAR_LENGTH_M := 5.0
## A car moving across the road is taken to be anywhere it can get to by the time the driver reaches it and
## for this long after: the time it takes to be past.
const PASS_SECONDS := 1.0
## A line is clear of a car whose middle is at least this far to its side.
const CLEAR_SIDE_M := 2.5
## Lines across the road are tried this far apart, and none nearer the kerb than this to the car's side.
const LINE_STEP_M := 1.1
const KERB_ROOM_M := 0.5
## Choosing a line: a second of clear road is worth this many metres of moving across to it, and this many
## metres away from the line the step asks for. A new line has to beat the one held by SWAP_GAIN_S.
const SIDESTEP_COST := 0.03
const AWAY_COST := 0.15
const SWAP_GAIN_S := 0.2
## With less than this much clear road, in seconds, the driver lifts off; with less than BRAKE_UNDER_S they
## brake as hard as the road allows.
const LIFT_UNDER_S := 2.0
const BRAKE_UNDER_S := 1.2
## A car on another level (the elevated road over a street) is not in the way.
const SAME_LEVEL_M := 3.0
## From this far before a turn's turn-in point the driver keeps to the turn's line whatever is on it.
const COMMIT_M := 70.0
## A crawl looks this far along its path, and counts a point as reached from this far.
const CRAWL_LOOK_M := 5.0
## A crawl gives way to a car that is, or within GIVE_WAY_SECONDS will be, this near the stretch of path
## just ahead.
const GIVE_WAY_M := 3.5
const GIVE_WAY_SECONDS := 1.2
## The braking a halt plans on, in m/s^2.
const HALT_DECEL := 6.0
## Cars facing across the driver's road within this far ahead are asked to wait at their line
## (TrafficCar.wave_back), for WAVE_BACK_SECONDS at a time. A car pulling out from a standstill cannot be
## seen coming by its speed, and at 200 km/h this is under four seconds away.
const WAVE_BACK_M := 200.0
const WAVE_BACK_SECONDS := 1.0
## A car counts as across the road when its heading is further than this from the road's, as a cosine.
const ACROSS_COSINE := 0.6
## A car ahead that is not being closed on still counts as in the way when it is nearer than this many
## seconds at the driver's speed, unless it is pulling away faster than PULLING_AWAY_MS.
const FOLLOW_SECONDS := 0.6
const PULLING_AWAY_MS := 2.0
## A car that has been waved back and is at least this far from the middle of the driver's road is taken
## to stop at its line and not come onto the road. Nearer than this it may be past stopping.
const STOPS_SHORT_FROM_M := 9.0
## A car standing this far or more from the middle of a junction is waiting at its line, not in it.
const JUNCTION_MIDDLE_M := 6.0
## On the way to a turn, a car this close to the middle of its junction is in the junction. The driver does
## not drive in while a car that is not going its own way is there.
const JUNCTION_BOX_M := 12.0

enum Kind { CRAWL, TURN, RUN, HALT }


## One step of the drive. Make them with the pilot's crawl(), turn(), run() and halt().
class Step:
	extends RefCounted
	var kind: Kind
	## crawl: the path, and the speed along it.
	var points := PackedVector3Array()
	var kmh := 0.0
	## turn: the junction and how it is taken. `line` is its own distance outside the road's middle.
	var handbrake: HandbrakeTurn
	var line := 0.0
	## run and halt: a point on the middle of the road, the way along it, how far to go (for a halt, where
	## to stop), how far right of the middle to drive when nothing is in the way, and half the road's width.
	var from := Vector3.ZERO
	var along := Vector3.FORWARD
	var length := 0.0
	var side := 0.0
	var half_width := 4.5


## The other cars on the road: every Car under this node. Left null, the driver looks out for nobody.
var traffic: Node
var steps: Array[Step] = []

var _on := 0
var _side := 0.0
var _side_set := false
var _clear_for := LOOK_SECONDS


## Adds a crawl along `points` at `kmh`.
func crawl(points: PackedVector3Array, kmh: float) -> StreetPilot:
	var step := Step.new()
	step.kind = Kind.CRAWL
	step.points = points
	step.kmh = kmh
	steps.append(step)
	return self


## Adds a handbrake turn. `half_width` is half the width of the road into it.
func turn(handbrake: HandbrakeTurn, half_width: float) -> StreetPilot:
	var step := Step.new()
	step.kind = Kind.TURN
	step.handbrake = handbrake
	step.line = handbrake.outside
	step.half_width = half_width
	steps.append(step)
	return self


## Adds a run of `length` metres from `from` the way of `along`, `side` metres right of the road's middle.
func run(from: Vector3, along: Vector3, length: float, side: float, half_width: float) -> StreetPilot:
	steps.append(_line_step(Kind.RUN, from, along, length, side, half_width))
	return self


## Adds a stop `length` metres from `from` the way of `along`, `side` metres right of the road's middle.
func halt(from: Vector3, along: Vector3, length: float, side: float, half_width: float) -> StreetPilot:
	steps.append(_line_step(Kind.HALT, from, along, length, side, half_width))
	return self


## The step the driver is on, counted from 0.
func step_index() -> int:
	return _on


func drive(car: Car, delta: float) -> DriveInput.Command:
	if steps.is_empty():
		return DriveInput.Command.new()
	var step := steps[_on]
	var command: DriveInput.Command
	var done := false
	match step.kind:
		Kind.CRAWL:
			command = _crawl(car, step)
			done = _crawl_left(car, step) < CRAWL_LOOK_M * 0.5
		Kind.TURN:
			if step.handbrake.phase == HandbrakeTurn.Phase.APPROACH:
				_wave_back(car, step.handbrake.way_in)
				_hold_the_junction(car, step.handbrake)
			else:
				_wave_back(car, step.handbrake.way_out)
			command = _turn(car, step, delta)
			done = step.handbrake.phase == HandbrakeTurn.Phase.OUT and step.handbrake.gone_out(car) >= NEXT_AFTER
		Kind.RUN:
			_wave_back(car, step.along)
			command = _run(car, step)
			done = (car.global_position - step.from).dot(step.along) >= step.length
		_:
			_wave_back(car, step.along)
			command = _halt(car, step)
	if done and _on + 1 < steps.size():
		_on += 1
		_side_set = false
	return command


## Where across a road to drive, and how long that line stays clear. `origin` is a point on the middle of
## the road and `along` the way down it; `wanted` is the line to take when nothing is in the way, in metres
## right of the middle. Returns { side, clear_for }: the line, and the seconds until a car is on it
## (LOOK_SECONDS when none is in sight).
func look_out(car: Car, origin: Vector3, along: Vector3, half_width: float, wanted: float) -> Dictionary:
	var ahead := _cars_ahead(car, origin, along, LOOK_M)
	var my_side := (car.global_position - origin).dot(along.cross(Vector3.UP))
	var room := maxf(half_width - car.spec.width * 0.5 - KERB_ROOM_M, 0.0)
	var held := clampf(_side, -room, room)
	var lines := PackedFloat32Array([clampf(wanted, -room, room)])
	var line := -room
	while line <= room:
		lines.append(line)
		line += LINE_STEP_M
	var best := lines[0]
	var best_score := -INF
	var best_clear := 0.0
	for candidate in lines:
		var clear := _clear_on(ahead, candidate)
		var score := clear - SIDESTEP_COST * absf(candidate - my_side) - AWAY_COST * absf(candidate - wanted)
		if score > best_score:
			best = candidate
			best_score = score
			best_clear = clear
	if _side_set:
		# The line already held is kept unless another is clearly better.
		var held_clear := _clear_on(ahead, held)
		var held_score := held_clear - SIDESTEP_COST * absf(held - my_side) - AWAY_COST * absf(held - wanted)
		if held_score >= best_score - SWAP_GAIN_S:
			return {"side": held, "clear_for": held_clear}
	return {"side": best, "clear_for": best_clear}


# Each car up to `reach_m` up the road that the driver is closing on, as a Vector3: the seconds until the
# driver reaches it, and the leftmost and the rightmost it can be by the time they are past.
func _cars_ahead(car: Car, origin: Vector3, along: Vector3, reach_m: float) -> Array[Vector3]:
	var right := along.cross(Vector3.UP)
	var my_along := (car.global_position - origin).dot(along)
	var my_speed := maxf(car.linear_velocity.dot(along), 1.0)
	var ahead: Array[Vector3] = []
	for other in _others(car):
		if absf(other.global_position.y - car.global_position.y) > SAME_LEVEL_M:
			continue
		var at := other.global_position - origin
		var gap := at.dot(along) - my_along
		if gap < -BEHIND_M or gap > reach_m:
			continue
		var closing := my_speed - other.linear_velocity.dot(along)
		var room := maxf(gap - CAR_LENGTH_M, 0.0)
		var reach := LOOK_SECONDS
		if closing > 0.5:
			reach = room / closing
		elif gap > 0.0 and closing > -PULLING_AWAY_MS and room < FOLLOW_SECONDS * my_speed:
			# Nothing closes, but it is too near to sit behind: one touch of its brakes and they meet.
			reach = room / my_speed
		if reach >= LOOK_SECONDS:
			continue
		var now_side := at.dot(right)
		var then_side := now_side + other.linear_velocity.dot(right) * (reach + PASS_SECONDS)
		var waved := other as TrafficCar
		if waved != null and waved.is_waved_back() and absf(now_side) > STOPS_SHORT_FROM_M:
			# It has been asked to wait at its line, and is far enough back to do it.
			then_side = now_side
		# A car pointing across the road takes up its length of it, not its width.
		var heading := -other.global_basis.z
		var reaches := absf(heading.dot(right)) * (other.spec.length - other.spec.width) * 0.5
		# How long the line counts as clear: the time to reach the car, less what it takes to brake the
		# closing speed off beyond what BRAKE_UNDER_S already allows. Closing at 100 km/h, the brakes have
		# to go on a good deal sooner.
		var clear := maxf(reach - maxf(closing / (2.0 * HALT_DECEL) - BRAKE_UNDER_S * 0.5, 0.0), 0.0)
		ahead.append(Vector3(clear, minf(now_side, then_side) - reaches, maxf(now_side, then_side) + reaches))
	return ahead


# How long the line `side` metres right of the road's middle stays clear of the cars in `ahead`, in seconds.
func _clear_on(ahead: Array[Vector3], side: float) -> float:
	var clear := LOOK_SECONDS
	for other in ahead:
		if side > other.y - CLEAR_SIDE_M and side < other.z + CLEAR_SIDE_M:
			clear = minf(clear, other.x)
	return clear


# Asks the traffic facing across the road ahead, `along` being the way down it, to wait at its line.
func _wave_back(car: Car, along: Vector3) -> void:
	for other in _others(car):
		var waiting := other as TrafficCar
		if waiting == null or absf(waiting.global_position.y - car.global_position.y) > SAME_LEVEL_M:
			continue
		var gap := (waiting.global_position - car.global_position).dot(along)
		if gap <= 0.0 or gap > WAVE_BACK_M:
			continue
		if absf(waiting.global_basis.z.dot(along)) < ACROSS_COSINE:
			waiting.wave_back(WAVE_BACK_SECONDS)


# On the way to a turn: asks every car driving up to its junction to wait at its line, but for those going
# the driver's own way. The turn swings wide and comes out across the other lanes, so oncoming cars count.
func _hold_the_junction(car: Car, handbrake: HandbrakeTurn) -> void:
	for other in _others(car):
		var waiting := other as TrafficCar
		if waiting == null or absf(waiting.global_position.y - car.global_position.y) > SAME_LEVEL_M:
			continue
		var heading := -waiting.global_basis.z
		var to_junction := handbrake.centre - waiting.global_position
		to_junction.y = 0.0
		if to_junction.length() > WAVE_BACK_M or to_junction.dot(heading) <= 0.0:
			continue
		if heading.dot(handbrake.way_in) < ACROSS_COSINE:
			waiting.wave_back(WAVE_BACK_SECONDS)


# Seconds until the driver reaches the junction of the turn ahead if a car not going its way is in it,
# LOOK_SECONDS if none is.
func _junction_clear_for(car: Car, handbrake: HandbrakeTurn, to_centre: float) -> float:
	for other in _others(car):
		if absf(other.global_position.y - car.global_position.y) > SAME_LEVEL_M:
			continue
		var from_centre := other.global_position - handbrake.centre
		from_centre.y = 0.0
		if from_centre.length() > JUNCTION_BOX_M or (-other.global_basis.z).dot(handbrake.way_in) >= ACROSS_COSINE:
			continue
		if from_centre.length() > JUNCTION_MIDDLE_M and other.linear_velocity.length() < 1.0:
			continue
		var speed := maxf(car.linear_velocity.dot(handbrake.way_in), 1.0)
		return maxf(to_centre - JUNCTION_BOX_M - CAR_LENGTH_M * 0.5, 0.0) / speed
	return LOOK_SECONDS


func _line_step(kind: Kind, from: Vector3, along: Vector3, length: float, side: float, half_width: float) -> Step:
	var step := Step.new()
	step.kind = kind
	step.from = from
	step.along = along.normalized()
	step.length = length
	step.side = side
	step.half_width = half_width
	return step


func _others(car: Car) -> Array[Car]:
	var others: Array[Car] = []
	if not is_instance_valid(traffic):
		return others
	for node in traffic.get_children():
		var other := node as Car
		# A spare car put away under the ground is hidden.
		if other != null and other != car and other.visible:
			others.append(other)
	return others


# Picks the line for now and remembers it; returns the seconds it stays clear.
func _pick_side(car: Car, origin: Vector3, along: Vector3, half_width: float, wanted: float) -> void:
	var found := look_out(car, origin, along, half_width, wanted)
	_side = found.side
	_side_set = true
	_clear_for = found.clear_for


# Lifts off or brakes when the road ahead is not clear for long.
func _mind_the_traffic(command: DriveInput.Command) -> void:
	if _clear_for < BRAKE_UNDER_S:
		command.throttle = 0.0
		command.brake = 1.0
	elif _clear_for < LIFT_UNDER_S:
		command.throttle = 0.0


func _crawl(car: Car, step: Step) -> DriveInput.Command:
	var command := DriveInput.Command.new()
	command.steer = HandbrakeTurn.steer_at(car, _point_ahead(car, step.points, CRAWL_LOOK_M))
	var speed := car.linear_velocity.length()
	var wanted := step.kmh / 3.6
	command.throttle = clampf((wanted - speed) * 0.5, 0.0, 1.0)
	command.brake = clampf((speed - wanted - 1.0) * 0.3, 0.0, 1.0)
	if _must_give_way(car, step):
		command.throttle = 0.0
		command.brake = 1.0
	return command


# Whether another car is passing, or about to pass, close in front of the car on its path.
func _must_give_way(car: Car, step: Step) -> bool:
	var front := car.spec.length * 0.5
	for other in _others(car):
		if other.linear_velocity.length() < 1.0:
			# A car standing there is not going to pass; waiting for it would be waiting for ever.
			continue
		for ahead: float in [front + 1.0, front + 3.5]:
			var spot := _point_ahead(car, step.points, ahead)
			for wait: float in [0.0, GIVE_WAY_SECONDS * 0.5, GIVE_WAY_SECONDS]:
				var there := other.global_position + other.linear_velocity * wait
				if Vector2(there.x - spot.x, there.z - spot.z).length() < GIVE_WAY_M:
					return true
	return false


# How far the car is from the end of the path, in metres.
func _crawl_left(car: Car, step: Step) -> float:
	var last := step.points[-1]
	var into := (last - step.points[-2]).normalized() if step.points.size() > 1 else -car.global_basis.z
	return (last - car.global_position).dot(into)


# The point on the path `ahead` metres on from the point of it nearest the car.
func _point_ahead(car: Car, points: PackedVector3Array, ahead: float) -> Vector3:
	var best := 0
	var best_along := 0.0
	var best_distance := INF
	for i in points.size() - 1:
		var leg := points[i + 1] - points[i]
		var along := clampf((car.global_position - points[i]).dot(leg.normalized()), 0.0, leg.length())
		var distance := (points[i] + leg.normalized() * along).distance_to(car.global_position)
		if distance < best_distance:
			best = i
			best_along = along
			best_distance = distance
	var left := ahead
	var i := best
	var along := best_along
	while i < points.size() - 1:
		var leg := points[i + 1] - points[i]
		if along + left <= leg.length():
			return points[i] + leg.normalized() * (along + left)
		left -= leg.length() - along
		along = 0.0
		i += 1
	# Past the end: straight on.
	var last_leg := (points[-1] - points[-2]).normalized()
	return points[-1] + last_leg * left


func _turn(car: Car, step: Step, delta: float) -> DriveInput.Command:
	var handbrake := step.handbrake
	var on_the_way_in := handbrake.phase == HandbrakeTurn.Phase.APPROACH
	if on_the_way_in:
		var to_centre := -(car.global_position - handbrake.centre).dot(handbrake.way_in)
		# The turn counts its line outward, away from the side it turns to.
		var outward := -signf(handbrake.way_out.dot(handbrake.way_in.cross(Vector3.UP)))
		if to_centre - handbrake.turn_in_for(car) > COMMIT_M:
			_pick_side(car, handbrake.centre, handbrake.way_in, step.half_width, step.line * outward)
			handbrake.outside = _side * outward
		else:
			# Committed to the turn's own line. What is on it this side of the junction can still be braked for.
			handbrake.outside = step.line
			var ahead := _cars_ahead(car, handbrake.centre, handbrake.way_in, to_centre + BEHIND_M)
			_clear_for = minf(_clear_on(ahead, step.line * outward), _junction_clear_for(car, handbrake, to_centre))
	var command := handbrake.drive(car, delta)
	if on_the_way_in:
		_mind_the_traffic(command)
	return command


func _run(car: Car, step: Step) -> DriveInput.Command:
	_pick_side(car, step.from, step.along, step.half_width, step.side)
	var command := DriveInput.Command.new()
	command.throttle = 1.0
	command.steer = _steer_down(car, step, _side)
	_mind_the_traffic(command)
	return command


func _halt(car: Car, step: Step) -> DriveInput.Command:
	var command := DriveInput.Command.new()
	var left := step.length - (car.global_position - step.from).dot(step.along)
	var speed := car.linear_velocity.dot(step.along)
	command.steer = _steer_down(car, step, step.side)
	if left <= 0.3:
		command.brake = 1.0
		command.steer = 0.0
		return command
	# The speed from which HALT_DECEL stops the car at the mark.
	var wanted := sqrt(2.0 * HALT_DECEL * left)
	command.throttle = clampf((wanted - speed) * 0.3, 0.0, 0.5)
	command.brake = clampf((speed - wanted) * 0.5, 0.0, 1.0)
	return command


# The steering that takes the car down the step's road, `side` metres right of its middle.
func _steer_down(car: Car, step: Step, side: float) -> float:
	var along := (car.global_position - step.from).dot(step.along)
	var ahead := maxf(HandbrakeTurn.LOOK_AHEAD, car.linear_velocity.length() * HandbrakeTurn.LOOK_AHEAD_SECONDS)
	var right := step.along.cross(Vector3.UP)
	return HandbrakeTurn.steer_at(car, step.from + step.along * (along + ahead) + right * side)
