class_name CrossingTimer
extends RefCounted
## The rail crossing's timetable: its gate closes for CLOSED_SECONDS in every PERIOD seconds of game time.
## It is open at time zero and closes for the last CLOSED_SECONDS of each period.
##
## Everything that needs to know asks this one object: the gate that bars the road (Gate, below), traffic,
## police routing and the map. To route round the closed crossing, pass `usable` to RoadGraph.path:
##     graph.path(from, to, crossing.usable)

const PERIOD := 120.0
const CLOSED_SECONDS := 25.0
## Traffic is held back from this long before the gate closes, so the track is clear when it does.
const WARNING_SECONDS := 4.0

## Game time.
var clock: Clock
## The id, in the road graph, of the edge the gate closes.
var edge: int


func _init(game_clock: Clock, crossing_edge: int) -> void:
	clock = game_clock
	edge = crossing_edge


func is_closed() -> bool:
	return _time_in_period() >= PERIOD - CLOSED_SECONDS


## True while cars should not start across: the gate is closed, or about to close.
func holds_traffic() -> bool:
	return _time_in_period() >= PERIOD - CLOSED_SECONDS - WARNING_SECONDS


## Seconds until the gate next closes, or, while it is closed, until it opens.
func seconds_until_change() -> float:
	var time := _time_in_period()
	if time >= PERIOD - CLOSED_SECONDS:
		return PERIOD - time
	return PERIOD - CLOSED_SECONDS - time


## For RoadGraph.path: false for the crossing's edge while the gate is closed, true for every other edge.
func usable(edge_index: int) -> bool:
	return edge_index != edge or not is_closed()


func _time_in_period() -> float:
	return fposmod(clock.now(), PERIOD)


## The gate itself: a bar across the whole street on each side of the track. While the crossing is closed
## the bars are down and solid to every car.
##
## What you see is what is solid. A bar starts to swing down just early enough to be down as the crossing
## closes, and it is solid only once it is down. It swings up, and stops being solid, the moment the
## crossing opens. A bar does not come down on a car or a person under it: it goes back up and waits until
## they have moved off.
class Gate:
	extends Node3D

	## How far each bar is from the track, along the street. The posts Harbor builds stand here.
	const BAR_SETBACK := 2.6
	## How far outside the edge of the street the posts stand.
	const POST_OUTSET := 0.8
	const BAR_HEIGHT := 1.0
	## The solid part is taller than the bar looks, so nothing drives under or hops over it.
	const BARRIER_SIZE_Y := 1.4
	const BARRIER_THICKNESS := 0.3
	const RAISED_ANGLE := deg_to_rad(80.0)
	## How fast a bar swings, in radians per second.
	const SWING_SPEED := 1.0
	## A bar within this angle of level is down.
	const DOWN_ANGLE := 0.03

	var timer: CrossingTimer
	var _shapes: Array[CollisionShape3D] = []
	var _bodies: Array[StaticBody3D] = []
	var _arms: Array[Node3D] = []


	## Builds the two bars for the crossing `feature` (DistrictGen's features.crossing) of `graph`.
	func setup(crossing_timer: CrossingTimer, graph: RoadGraph, feature: Dictionary) -> void:
		timer = crossing_timer
		name = "CrossingGate"
		var along: Vector3 = (graph.nodes[feature.b] - graph.nodes[feature.a]).normalized()
		var right := along.cross(Vector3.UP)
		var reach: float = graph.edges[feature.edge].width * 0.5 + POST_OUTSET
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.8, 0.12, 0.1)
		# One bar on each side of the track, each hinged at its own post: the west bar's post is on the
		# left of the street, the east bar's on the right.
		for side: float in [-1.0, 1.0]:
			var post: Vector3 = feature.position + along * side * BAR_SETBACK + right * side * reach
			# The bar's own x axis runs from its post across the street.
			var basis := Basis(-right * side, Vector3.UP, along * side)
			var length := reach * 2.0 - 0.4

			var body := StaticBody3D.new()
			body.name = "Bar%d" % _bodies.size()
			body.transform = Transform3D(basis, post + Vector3.UP * (0.3 + BARRIER_SIZE_Y * 0.5))
			var box := BoxShape3D.new()
			box.size = Vector3(length, BARRIER_SIZE_Y, BARRIER_THICKNESS)
			var shape := CollisionShape3D.new()
			shape.shape = box
			shape.position = Vector3(length * 0.5, 0.0, 0.0)
			shape.disabled = true
			body.add_child(shape)
			add_child(body)

			var arm := Node3D.new()
			arm.name = "Arm%d" % _arms.size()
			arm.transform = Transform3D(basis, post + Vector3.UP * BAR_HEIGHT)
			var mesh := BoxMesh.new()
			mesh.size = Vector3(length, 0.12, 0.12)
			mesh.material = paint
			var bar := MeshInstance3D.new()
			bar.mesh = mesh
			bar.position = Vector3(length * 0.5, 0.0, 0.0)
			# The arm swings, so it is left out of the scene the global illumination is worked out from.
			bar.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			arm.add_child(bar)
			add_child(arm)
			arm.rotate_object_local(Vector3.BACK, RAISED_ANGLE)

			_bodies.append(body)
			_shapes.append(shape)
			_arms.append(arm)


	## True when both bars are down and solid.
	func is_down() -> bool:
		for shape in _shapes:
			if shape.disabled:
				return false
		return not _shapes.is_empty()


	func _physics_process(delta: float) -> void:
		if timer == null:
			return
		var closed := timer.is_closed()
		# Start down early, so the bar is level at the moment the crossing closes.
		var lowering := closed or timer.seconds_until_change() <= RAISED_ANGLE / SWING_SPEED
		for i in _shapes.size():
			var shape := _shapes[i]
			var arm := _arms[i]
			var raised := arm.global_basis.x.angle_to(_bodies[i].global_basis.x)
			# A bar that is already solid stays down. One still on its way checks there is nothing under it.
			var target := 0.0 if lowering and (not shape.disabled or _is_clear(i)) else RAISED_ANGLE
			var now_raised := move_toward(raised, target, SWING_SPEED * delta)
			if not is_equal_approx(now_raised, raised):
				arm.rotate_object_local(Vector3.BACK, now_raised - raised)
			shape.disabled = not (closed and now_raised <= DOWN_ANGLE)


	# True when no car or person is where bar `i` comes down.
	func _is_clear(i: int) -> bool:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = _shapes[i].shape
		query.transform = _shapes[i].global_transform
		query.collision_mask = 0xFFFFFFFF
		query.exclude = [_bodies[i].get_rid()]
		for hit in get_world_3d().direct_space_state.intersect_shape(query):
			if not hit.collider is StaticBody3D:
				return false
		return true
