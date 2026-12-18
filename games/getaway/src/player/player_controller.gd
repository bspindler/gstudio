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

const DRIVABLE_GROUP := &"drivable_cars"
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


func _ready() -> void:
	_figure = _build_figure()
	add_child(_figure)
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
	var ways_out := district.graph.neighbours(hideout.node)
	if not ways_out.is_empty():
		heading = district.graph.nodes[ways_out[0]] - hideout.position
	_start_at(hideout.position, heading, hideout.door + hideout.facing * DOOR_STEP, district.graph)


func _process(_delta: float) -> void:
	if state.mode == PlayerState.Mode.DRIVING and not is_instance_valid(state.car):
		# The car went from under the player (despawned, destroyed): they are on foot where it last was.
		state.exit_car()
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
	if car_scene != null:
		car = _spawn_car(car_position, heading, graph)
		if car != null and start_in_car:
			# The start puts the player at the wheel wherever the door is, so reach does not come into it.
			state.position = car.global_position
			state.enter_car(car)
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
	if graph != null and not graph.nodes.is_empty():
		# A stuck car is put back on the nearest junction.
		spawned.reset_target_provider = func() -> Vector3: return graph.nodes[graph.nearest_node(spawned.global_position)]
	add_child(spawned)
	return spawned


func _drive(driven: Car) -> void:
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
			if nearest != null:
				state.enter_car(nearest)


## The drivable car whose bodywork is closest to the player, or null when there is none.
func _nearest_drivable_car() -> Car:
	var nearest: Car = null
	var nearest_distance := INF
	for node in get_tree().get_nodes_in_group(DRIVABLE_GROUP):
		var candidate := node as Car
		if candidate == null or candidate.spec == null:
			continue
		var distance := PlayerState.distance_to_car(candidate, state.position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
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
	foot.ready.connect(func() -> void: arms = foot.arms)
	return foot
