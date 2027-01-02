class_name PlayerController
extends Node3D
## The player in the world: it puts them at the hideout with a car, reads the input map, drives the car
## they are in, gets them in and out of cars, and points the chase camera at whichever they are.
##
## The rules live elsewhere: PlayerState decides entering and leaving, DriveInput turns pedals and
## steering into a car's input, CameraRig is the camera, PlayerFoot is the player's body on foot (`foot`)
## and PlayerArms their gun (`arms`).
##
## The player can get into any car in the group DRIVABLE_GROUP. Add a staged or bought car to it.

## The player's own car was made, at the start or at a restart. Whoever dresses cars for the world (effects,
## breakable windows) hooks it up here.
signal car_spawned(car: Car)
## The player has started on the dead engine of the car beside them: see ENGINE_WORK_S.
signal engine_work_started(car: Car)
## The player wanted a car, and theirs is this many metres off: too far to get into.
signal car_too_far(metres: float)
## The player wanted a car, there is none beside them, and theirs is not in the world: the police have it.
signal car_missing
## They walked off, or were put down, before it ran.
signal engine_work_stopped

const DRIVABLE_GROUP := &"drivable_cars"
## A car whose engine has died is not lost: getting into it takes this long, spent beside it getting it to run.
## It comes back damaged (CarDamage.get_running()).
const ENGINE_WORK_S := 4.0
## How far out of the hideout door the player stands at the start.
const DOOR_STEP := 0.6
const PLAYER_SCENE := "res://scenes/player.tscn"

## The Harbor to start in. It must come before this node in the scene, so that it is built first. With
## no path the player starts where this node is.
@export var harbor_path: NodePath
## The car the player starts with.
@export var car_scene: PackedScene
## Start at the wheel. Otherwise the player starts on foot at the hideout door, beside the car.
@export var start_in_car := true

## False while something else has the player's attention (a hideout panel): no input is read, and the car
## they are in is held on its handbrake.
var controls_enabled := true:
	set(value):
		if controls_enabled and not value and state.mode == PlayerState.Mode.DRIVING and _car_is_there(state.car):
			state.car.set_input(0.0, 0.0, 0.0, true)
		controls_enabled = value

## How the car they drive answers them: the sliders on the pause screen (Settings.driving). Null for the
## car on its spec alone.
var tuning := DriveTuning.new()
var state := PlayerState.new()
var camera_rig: CameraRig
## The car the player started with. It is freed with this node.
var car: Car
## The player's body on foot, and the gun in their hands.
var foot: PlayerFoot
var arms: PlayerArms

## The player's body while on foot, with its origin at their feet: `foot`.
var _figure: Node3D
## True while the steering comes from keys, false from a stick.
var _steer_from_keys := true
var _works_on: Car
## Where the player's own car is kept, and the way it points.
var _home := Transform3D.IDENTITY
var _graph: RoadGraph
var _engine_work_left := 0.0


func _ready() -> void:
	_figure = _build_figure()
	add_child(_figure)
	arms = foot.arms
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	state.mode_changed.connect(_on_mode_changed)
	# After this node's own connection, so the body is told of a change once it has been put in its place.
	foot.attach(state, camera_rig)

	var harbor := get_node_or_null(harbor_path) as Harbor
	if harbor != null and harbor.district != null:
		start(harbor.district)
		return
	if not harbor_path.is_empty():
		push_warning("PlayerController '%s' found no built Harbor at %s, so the player starts where it is." % [name, harbor_path])
	_start_at(global_position, -global_basis.z, global_position, null)


## Puts the player and their car at the district's hideout: the car in the alley at the door, pointing
## up the alley toward the street.
func start(district: DistrictGen.District) -> void:
	var hideout: Dictionary = district.features.get("hideout", {})
	if hideout.is_empty():
		push_warning("The district has no hideout, so the player starts where '%s' is." % name)
		_start_at(global_position, -global_basis.z, global_position, district.graph)
		return
	var heading := Vector3.FORWARD
	var way_out := way_to_open_road(district.graph, hideout.node)
	if way_out >= 0:
		heading = district.graph.nodes[way_out] - hideout.position
	_start_at(hideout.position, heading, hideout.door + hideout.facing * DOOR_STEP, district.graph)


## The neighbour of `node` to set off toward: the one with the most roads leading on from it, and of two
## alike the nearer. A dead end has none, so it is only chosen when there is nothing else. -1 when the node
## has no neighbours.
static func way_to_open_road(graph: RoadGraph, node: int) -> int:
	var best := -1
	var best_roads := -1
	var best_distance := INF
	for neighbour in graph.neighbours(node):
		var roads := graph.neighbours(neighbour).size() - 1
		var distance := graph.nodes[node].distance_to(graph.nodes[neighbour])
		if roads > best_roads or (roads == best_roads and distance < best_distance):
			best = neighbour
			best_roads = roads
			best_distance = distance
	return best


func _process(delta: float) -> void:
	_work_on_engine(delta)
	if state.mode == PlayerState.Mode.DRIVING and not _car_is_there(state.car):
		# The car went from under the player (despawned, destroyed, taken out of the world): they are on
		# foot where it last was.
		state.exit_car()
	if controls_enabled:
		if Input.is_action_just_pressed(&"enter_exit"):
			_enter_or_exit()
		if state.mode == PlayerState.Mode.DRIVING:
			_drive(state.car)
	state.location()


func _input(event: InputEvent) -> void:
	if not (event.is_action(&"steer_left") or event.is_action(&"steer_right")):
		return
	if event is InputEventKey:
		_steer_from_keys = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_steer_from_keys = false


func _start_at(car_position: Vector3, heading: Vector3, on_foot: Vector3, graph: RoadGraph) -> void:
	if state.mode == PlayerState.Mode.DRIVING:
		state.exit_car()
	if is_instance_valid(car):
		car.queue_free()
		car = null
	state.position = on_foot
	heading.y = 0.0
	_home = Transform3D(Basis.looking_at(heading.normalized() if heading.length() > 0.1 else Vector3.FORWARD, Vector3.UP), car_position)
	_graph = graph
	if car_scene != null:
		car = _spawn_car(car_position, heading, graph)
		if car != null and start_in_car:
			# The start puts the player at the wheel wherever the door is, so reach does not come into it.
			state.position = car.global_position
			state.enter_car(car)
	_show_mode()
	camera_rig.snap()


## The player's own car is taken out of the world: the police have it. They are left on foot.
func take_car_away() -> void:
	if state.mode == PlayerState.Mode.DRIVING and state.car == car:
		state.exit_car()
	if is_instance_valid(car):
		car.queue_free()
	car = null


## Puts the player's own car back where it is kept, or the first clear place behind it. It is a new node, and
## car_spawned says so.
func bring_car_home() -> void:
	take_car_away()
	if car_scene == null:
		return
	var room := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.2, 5.2)
	room.shape = box
	var at := _home
	for step in 5:
		at = _home.translated_local(Vector3(0.0, 0.0, 6.5 * step))
		room.transform = at.translated_local(Vector3.UP)
		if get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty():
			break
	car = _spawn_car(at.origin, -at.basis.z, _graph)


## Stands the player at a place, out of any car.
func stand_at(place: Vector3) -> void:
	if state.mode == PlayerState.Mode.DRIVING:
		state.exit_car()
	state.position = place
	if state.mode == PlayerState.Mode.DOWN:
		state.get_up(place)
	_show_mode()
	camera_rig.snap()


func _spawn_car(at: Vector3, heading: Vector3, graph: RoadGraph) -> Car:
	var spawned := car_scene.instantiate() as Car
	if spawned == null:
		push_error("PlayerController '%s': car_scene is not a Car." % name)
		return null
	heading.y = 0.0
	if heading.length() < 0.1:
		heading = Vector3.FORWARD
	# Not carried along if this node is ever moved.
	spawned.top_level = true
	spawned.transform = Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), at)
	spawned.add_to_group(DRIVABLE_GROUP)
	var look := spawned.get_node_or_null("Look") as CarLook
	if look != null:
		look.wear_model = true
	if graph != null and not graph.nodes.is_empty():
		# A stuck car is put back on the nearest junction.
		spawned.reset_target_provider = func() -> Vector3: return graph.nodes[graph.nearest_node(spawned.global_position)]
	add_child(spawned)
	car_spawned.emit(spawned)
	return spawned


# True for a car that is still in the world. One taken out of the tree (impounded, pooled) has no place. The
# car is untyped because a freed one cannot be passed as a Car.
static func _car_is_there(candidate: Variant) -> bool:
	return is_instance_valid(candidate) and candidate.is_inside_tree()


## Leaves the player's own tuning out of it, for a drive that has to go the same for everyone: a filmed demo.
func drive_on_spec() -> void:
	tuning = null
	if _car_is_there(car):
		car.tuning = null


func _drive(driven: Car) -> void:
	driven.tuning = tuning
	DriveInput.command(
		Input.get_action_strength(&"throttle"),
		Input.get_action_strength(&"brake"),
		Input.get_axis(&"steer_left", &"steer_right"),
		Input.is_action_pressed(&"handbrake"),
		_steer_from_keys,
		driven.global_basis,
		driven.linear_velocity
	).apply_to(driven)
	if Input.is_action_pressed(&"reset_car"):
		# The car counts the hold itself, and resets after 3 s of going nowhere.
		driven.request_reset()


func _enter_or_exit() -> void:
	match state.mode:
		PlayerState.Mode.DRIVING:
			state.exit_car()
		PlayerState.Mode.ON_FOOT:
			var nearest := _nearest_drivable_car()
			if nearest != null and not state.enter_car(nearest) and _works_on == null and _can_work_on(nearest):
				_works_on = nearest
				_engine_work_left = ENGINE_WORK_S
				engine_work_started.emit(nearest)
			elif state.mode == PlayerState.Mode.ON_FOOT and _works_on == null:
				if not _car_is_there(car):
					car_missing.emit()
					return
				var metres := PlayerState.distance_to_car(car, state.position)
				if metres > PlayerState.ENTER_RANGE:
					car_too_far.emit(metres)


func _can_work_on(wreck: Car) -> bool:
	return (
		state.mode == PlayerState.Mode.ON_FOOT and controls_enabled and PlayerState.is_wreck(wreck)
		and PlayerState.distance_to_car(wreck, state.position) <= PlayerState.ENTER_RANGE
	)


# Counts down the work on a dead engine, and gets the player in once it runs.
func _work_on_engine(delta: float) -> void:
	if _engine_work_left <= 0.0:
		return
	if not _car_is_there(_works_on) or not _can_work_on(_works_on):
		_engine_work_left = 0.0
		_works_on = null
		engine_work_stopped.emit()
		return
	_engine_work_left -= delta
	if _engine_work_left > 0.0:
		return
	var mended := _works_on
	_works_on = null
	mended.damage.get_running()
	# So that the car can die, and say so, again.
	mended.check_destroyed()
	state.enter_car(mended)


## The drivable car whose bodywork is closest to the player, or null when there is none. A wreck is passed
## over for any car that still runs, however near the wreck is.
func _nearest_drivable_car() -> Car:
	var nearest: Car = null
	var nearest_distance := INF
	var nearest_runs := false
	for node in get_tree().get_nodes_in_group(DRIVABLE_GROUP):
		var candidate := node as Car
		if candidate == null or candidate.spec == null:
			continue
		var runs := not PlayerState.is_wreck(candidate)
		var distance := PlayerState.distance_to_car(candidate, state.position)
		if (runs and not nearest_runs) or (runs == nearest_runs and distance < nearest_distance):
			nearest_distance = distance
			nearest = candidate
			nearest_runs = runs
	return nearest


func _on_mode_changed(_mode: PlayerState.Mode) -> void:
	_show_mode()


## Shows the player's body when they are out of a car, and points the camera at them or at their car.
func _show_mode() -> void:
	var driving := state.mode == PlayerState.Mode.DRIVING
	_figure.visible = not driving
	_figure.global_position = state.position
	_figure.reset_physics_interpolation()
	camera_rig.target = state.car if driving else _figure


func _build_figure() -> Node3D:
	foot = load(PLAYER_SCENE).instantiate()
	foot.name = "Figure"
	return foot
