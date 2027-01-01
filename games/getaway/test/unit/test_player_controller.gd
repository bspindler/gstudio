extends GutTest
## PlayerController: the start at the hideout, and the input map driving a real saloon on a flat plane.

const SALOON := "res://scenes/car_saloon.tscn"
const ACTIONS: Array[StringName] = [
	&"throttle", &"brake", &"steer_left", &"steer_right", &"handbrake", &"enter_exit", &"reset_car", &"look"
]
const LOOK_STICK: Array[StringName] = [&"look_left", &"look_right", &"look_up", &"look_down"]

var _district: DistrictGen.District


func before_all():
	_district = DistrictGen.generate(Harbor.HARBOR_SEED)


func before_each():
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func after_each():
	for action in ACTIONS + LOOK_STICK:
		Input.action_release(action)


## A controller with no Harbor: the player starts in the saloon at `at`, facing -Z.
func _controller(at := Vector3.ZERO) -> PlayerController:
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	controller.position = at
	add_child_autofree(controller)
	return controller


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Presses an action for one frame, as a tap of a key does.
func _tap(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _has_event(action: StringName, kinds: Array) -> bool:
	for event in InputMap.action_get_events(action):
		for kind: Variant in kinds:
			if is_instance_of(event, kind):
				return true
	return false


func test_every_action_has_keyboard_or_mouse_and_gamepad_bindings():
	for action in ACTIONS:
		assert_true(InputMap.has_action(action), "%s is in the input map" % action)
		assert_true(_has_event(action, [InputEventKey, InputEventMouseButton]), "%s has a key or mouse button" % action)
		assert_true(_has_event(action, [InputEventJoypadButton, InputEventJoypadMotion]), "%s has a gamepad binding" % action)


func test_the_right_stick_turns_the_view():
	for action in LOOK_STICK:
		assert_true(InputMap.has_action(action), "%s is in the input map" % action)
		assert_true(_has_event(action, [InputEventJoypadMotion]), "%s is on a stick" % action)


func test_no_key_or_button_is_bound_twice():
	var seen := {}
	for action in ACTIONS + LOOK_STICK:
		for event in InputMap.action_get_events(action):
			var binding := event.as_text()
			assert_false(seen.has(binding), "%s is bound to both %s and %s" % [binding, seen.get(binding), action])
			seen[binding] = action


func test_starts_at_the_hideout_in_the_saloon():
	var controller := _controller()
	watch_signals(controller.state)
	controller.start(_district)
	var hideout: Dictionary = _district.features.hideout
	assert_not_null(controller.car)
	assert_almost_eq(controller.car.global_position, hideout.position, Vector3.ONE * 0.01, "the car is in the alley at the hideout")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "the player starts at the wheel")
	assert_eq(controller.state.car, controller.car)
	assert_eq(controller.camera_rig.target, controller.car, "the camera follows the car")
	assert_true(controller.camera_rig.camera.current)
	# The alley runs north-south, so the car points along z.
	assert_gt(absf(controller.car.global_basis.z.z), 0.99, "the car points along the alley")


func test_start_replaces_the_first_car():
	var controller := _controller()
	var first := controller.car
	controller.start(_district)
	await get_tree().process_frame
	assert_false(is_instance_valid(first), "the car from before start() is gone")
	assert_eq(get_tree().get_nodes_in_group(PlayerController.DRIVABLE_GROUP).size(), 1)


func test_can_start_on_foot_at_the_hideout_door():
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	controller.start_in_car = false
	add_child_autofree(controller)
	controller.start(_district)
	var hideout: Dictionary = _district.features.hideout
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	assert_almost_eq(controller.state.position, hideout.door + hideout.facing * PlayerController.DOOR_STEP, Vector3.ONE * 0.01)
	await _ticks(30)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "the car at the door is within reach")


func test_without_a_harbor_the_player_starts_where_the_controller_is():
	var controller := _controller(Vector3(30.0, 0.0, -40.0))
	assert_almost_eq(controller.car.global_position, Vector3(30.0, 0.0, -40.0), Vector3.ONE * 0.01)
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING)


func test_the_reset_target_is_the_nearest_junction():
	var controller := _controller()
	controller.start(_district)
	var graph := _district.graph
	controller.car.global_position = graph.nodes[5] + Vector3(3.0, 0.0, 2.0)
	assert_eq(controller.car.reset_target_provider.call(), graph.nodes[graph.nearest_node(controller.car.global_position)])
	assert_eq(controller.car.reset_target_provider.call(), graph.nodes[5])


func test_throttle_drives_the_car_forward():
	var controller := _controller()
	await _ticks(30)
	Input.action_press(&"throttle")
	await _ticks(120)
	assert_lt(controller.car.global_position.z, -3.0, "two seconds of throttle moves a car that faces -Z")
	assert_gt(controller.car.speed_kmh(), 15.0)


func test_brake_reverses_the_car_from_a_stop():
	var controller := _controller()
	await _ticks(30)
	Input.action_press(&"brake")
	await _ticks(120)
	assert_gt(controller.car.global_position.z, 1.0, "two seconds of brake from a stop backs the car up")


func test_steering_turns_the_car():
	var controller := _controller()
	await _ticks(30)
	Input.action_press(&"throttle")
	Input.action_press(&"steer_right")
	await _ticks(180)
	assert_gt(controller.car.global_position.x, 2.0, "steer_right turns toward +X")


func test_reset_held_puts_a_flipped_car_back_on_its_wheels():
	var controller := _controller()
	await _ticks(30)
	# On its roof.
	controller.car.teleport(Transform3D(Basis(Vector3.FORWARD, PI), Vector3(0.0, 1.5, 0.0)))
	await _ticks(60)
	assert_lt(controller.car.global_basis.y.y, 0.0, "the car is upside down")
	Input.action_press(&"reset_car")
	await _ticks(roundi((Car.RESET_HOLD_SECONDS + 1.0) * 60))
	assert_gt(controller.car.global_basis.y.y, 0.9, "holding reset rights it")


func test_enter_exit_gets_out_and_back_in():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	var figure: Node3D = controller.get_node("Figure")
	assert_true(figure.visible, "the player's body shows on foot")
	assert_almost_eq(figure.global_position, controller.state.position, Vector3.ONE * 0.01)
	assert_eq(controller.camera_rig.target, figure, "the camera follows the player")
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING)
	assert_false(figure.visible)
	assert_eq(controller.camera_rig.target, controller.car)


func test_holding_enter_exit_does_not_flip_back_and_forth():
	var controller := _controller()
	await _ticks(30)
	Input.action_press(&"enter_exit")
	await _ticks(20)
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "one press is one change")


func test_input_does_not_drive_a_car_the_player_has_left():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	Input.action_press(&"throttle")
	await _ticks(120)
	assert_lt(controller.car.speed_kmh(), 1.0)


func test_only_drivable_cars_can_be_entered():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	controller.car.remove_from_group(PlayerController.DRIVABLE_GROUP)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "a car outside the group is not the player's to take")


func test_a_car_freed_under_the_player_leaves_them_on_foot():
	var controller := _controller(Vector3(20.0, 0.0, 0.0))
	await _ticks(30)
	controller.car.free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	assert_almost_eq(controller.state.position.x, 20.0, 0.1, "where the car last was")
	assert_eq(controller.camera_rig.target, controller.get_node("Figure"))


func test_a_harbor_path_that_leads_nowhere_still_starts_the_player():
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	controller.harbor_path = NodePath("../NoSuchHarbor")
	add_child_autofree(controller)
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "the game still starts, with a warning")


func test_main_scene_starts_the_player_at_the_hideout_in_the_saloon():
	var main: Game = load("res://scenes/main.tscn").instantiate()
	# The navigation mesh takes most of the build time and nothing here walks on it.
	main.get_node("Harbor").bake_navmesh = false
	# No save file is touched, and the street is left empty for the drive.
	main.save_path = ""
	main.traffic_enabled = false
	main.police_enabled = false
	add_child_autofree(main)
	var harbor: Harbor = main.get_node("Harbor")
	var player: PlayerController = main.get_node("Player")
	assert_eq(player.state.mode, PlayerState.Mode.DRIVING)
	assert_almost_eq(player.car.global_position, harbor.district.features.hideout.position, Vector3.ONE * 0.01)
	assert_eq(player.car.scene_file_path, SALOON)
	assert_eq(get_viewport().get_camera_3d(), player.camera_rig.camera, "the chase camera is the view")
	await _ticks(120)
	assert_almost_eq(player.car.global_position.y, 0.0, 0.1, "the car is standing on the alley, not falling through it")
	assert_gt(player.car.global_basis.y.y, 0.99)
	Input.action_press(&"throttle")
	# Not for long: the alley is short, and the saloon is at its end within three seconds.
	await _ticks(100)
	assert_gt(player.car.speed_kmh(), 20.0, "and it drives off up the alley")
	assert_gt(player.car.global_position.distance_to(harbor.district.features.hideout.position), 8.0)


func test_reset_is_on_backspace_and_leaves_r_free_for_reload():
	var keys: Array = []
	for event in InputMap.action_get_events(&"reset_car"):
		if event is InputEventKey:
			keys.append(event.physical_keycode)
	assert_eq(keys, [KEY_BACKSPACE])


# --- follow-ups from the first review ---


func _parked(at: Vector3) -> Car:
	var car: Car = load(SALOON).instantiate()
	car.position = at
	car.add_to_group(PlayerController.DRIVABLE_GROUP)
	add_child_autofree(car)
	return car


func test_a_wreck_is_passed_over_for_a_car_that_runs():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	var own := controller.car
	# The player's own car, beside them, is wrecked; another stands a little further off, still in reach.
	own.damage.panels["front"] = 1.0
	assert_true(PlayerState.is_wreck(own))
	var other := _parked(controller.state.position + Vector3(-2.2, 0.0, 0.0))
	await _ticks(30)
	assert_lt(
		PlayerState.distance_to_car(own, controller.state.position),
		PlayerState.distance_to_car(other, controller.state.position),
		"the wreck is the nearer of the two"
	)
	assert_lt(PlayerState.distance_to_car(other, controller.state.position), PlayerState.ENTER_RANGE)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "the wreck does not stand in the way")
	assert_eq(controller.state.car, other)
	assert_eq(controller.camera_rig.target, other)


func test_of_two_cars_that_run_the_nearer_is_taken():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	_parked(controller.state.position + Vector3(-2.4, 0.0, 0.0))
	await _ticks(30)
	await _tap(&"enter_exit")
	assert_eq(controller.state.car, controller.car, "their own car, at the door they got out of")


func test_with_only_a_wreck_in_reach_the_player_stays_on_foot():
	var controller := _controller()
	await _ticks(30)
	await _tap(&"enter_exit")
	controller.car.damage.panels["front"] = 1.0
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)


## A road graph shaped like the hideout's alley: node 0 between a dead end (1) and a junction (2) with two
## more roads off it. `dead_end_m` and `junction_m` are how far each is from node 0.
func _alley(dead_end_m: float, junction_m: float) -> RoadGraph:
	var graph := RoadGraph.new()
	graph.add_node(Vector3.ZERO)
	graph.add_node(Vector3(0.0, 0.0, dead_end_m))
	graph.add_node(Vector3(0.0, 0.0, -junction_m))
	graph.add_node(Vector3(50.0, 0.0, -junction_m))
	graph.add_node(Vector3(-50.0, 0.0, -junction_m))
	graph.add_edge(0, 1, "alley", 1, 4.0)
	graph.add_edge(0, 2, "alley", 1, 4.0)
	graph.add_edge(2, 3, "street", 2, 8.0)
	graph.add_edge(2, 4, "street", 2, 8.0)
	return graph


func test_the_way_to_open_road_is_never_the_dead_end():
	assert_eq(PlayerController.way_to_open_road(_alley(10.0, 80.0), 0), 2, "the junction, though the dead end is nearer")
	assert_eq(PlayerController.way_to_open_road(_alley(80.0, 10.0), 0), 2)


func test_the_way_to_open_road_of_two_alike_is_the_nearer():
	var graph := RoadGraph.new()
	graph.add_node(Vector3.ZERO)
	graph.add_node(Vector3(0.0, 0.0, 60.0))
	graph.add_node(Vector3(0.0, 0.0, -20.0))
	for end in [1, 2]:
		for side: float in [-1.0, 1.0]:
			var far := graph.add_node(graph.nodes[end] + Vector3(40.0 * side, 0.0, 0.0))
			graph.add_edge(end, far, "street", 2, 8.0)
	graph.add_edge(0, 1, "alley", 1, 4.0)
	graph.add_edge(0, 2, "alley", 1, 4.0)
	assert_eq(PlayerController.way_to_open_road(graph, 0), 2)


func test_the_way_to_open_road_from_a_lone_node_is_nowhere():
	var graph := RoadGraph.new()
	graph.add_node(Vector3.ZERO)
	assert_eq(PlayerController.way_to_open_road(graph, 0), -1)
	graph.add_node(Vector3(0.0, 0.0, 9.0))
	graph.add_edge(0, 1, "alley", 1, 4.0)
	assert_eq(PlayerController.way_to_open_road(graph, 0), 1, "a dead end is better than nothing")


func test_the_player_starts_pointing_at_open_road():
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	add_child_autofree(controller)
	var graph := _alley(10.0, 80.0)
	var district := DistrictGen.District.new()
	district.graph = graph
	district.features["hideout"] = {
		"lot": 0, "node": 0, "position": Vector3.ZERO, "door": Vector3(-2.0, 0.0, 0.0), "facing": Vector3.RIGHT,
	}
	controller.car.free()
	controller.start(district)
	assert_almost_eq(-controller.car.global_basis.z, Vector3.FORWARD, Vector3.ONE * 0.001, "toward the junction")

	# The same alley the other way up: the junction is now behind where the car used to point.
	var flipped := RoadGraph.new()
	for node in graph.nodes:
		flipped.add_node(Vector3(node.x, 0.0, -node.z))
	for edge in graph.edges:
		flipped.add_edge(edge.a, edge.b, edge.kind, edge.lanes, edge.width)
	district.graph = flipped
	controller.car.free()
	controller.start(district)
	assert_almost_eq(-controller.car.global_basis.z, Vector3.BACK, Vector3.ONE * 0.001, "and it turns with the road")


func test_in_the_harbor_the_start_points_at_a_junction_not_a_dead_end():
	var hideout: Dictionary = _district.features.hideout
	var graph := _district.graph
	var way := PlayerController.way_to_open_road(graph, hideout.node)
	assert_gt(way, -1)
	assert_gt(graph.neighbours(way).size(), 1, "the road goes on from there")
	for other in graph.neighbours(hideout.node):
		assert_lte(graph.neighbours(other).size(), graph.neighbours(way).size(), "no neighbour leads to more roads")
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	add_child_autofree(controller)
	controller.car.free()
	controller.start(_district)
	var heading := -controller.car.global_basis.z
	assert_gt(heading.dot((graph.nodes[way] - hideout.position).normalized()), 0.999)


func test_a_car_taken_out_of_the_tree_leaves_the_player_on_foot():
	var controller := _controller(Vector3(20.0, 0.0, 0.0))
	await _ticks(30)
	var car := controller.car
	Input.action_press(&"throttle")
	car.get_parent().remove_child(car)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "no car, no driving, and no error")
	assert_almost_eq(controller.state.position.x, 20.0, 0.1, "where the car last was")
	assert_eq(controller.camera_rig.target, controller.get_node("Figure"))
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "a car that is not in the world cannot be got into")
	Input.action_release(&"throttle")
	controller.add_child(car)
	await _ticks(5)
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "back in the world, it is theirs to take again")


func test_controls_can_be_held_while_a_panel_has_the_player():
	var controller := _controller()
	await _ticks(30)
	controller.controls_enabled = false
	Input.action_press(&"throttle")
	await _ticks(90)
	assert_lt(controller.car.speed_kmh(), 1.0, "the car stays put on its handbrake")
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING, "and the player stays in it")
	controller.controls_enabled = true
	await _ticks(90)
	assert_gt(controller.car.speed_kmh(), 5.0)


func test_a_new_car_is_announced():
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	watch_signals(controller)
	add_child_autofree(controller)
	assert_signal_emitted_with_parameters(controller, "car_spawned", [controller.car])
