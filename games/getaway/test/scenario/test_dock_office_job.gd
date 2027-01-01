extends GutTest
## Chapter one played from the first call to the payout in the real game, with the keys a player has: answer the phone,
## read the map, drive to the docks, walk in, open the safe, drive home. The streets are empty of traffic and the guards
## have nobody to look for: what traffic and guards do is tested on its own, and here it would be luck.

const TICKS := 60

## The player's car, which the getaway driver of the tuning runs can be put at the wheel of.
class Chauffeured:
	extends EscapeBot

	var driven := false

	func _physics_process(delta: float) -> void:
		if driven:
			super(delta)


var game: Game


func before_each():
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = ""
	game.traffic_enabled = false
	var car: Car = load("res://scenes/car_saloon.tscn").instantiate()
	var spec := car.spec
	car.set_script(Chauffeured)
	car.spec = spec
	var packed := PackedScene.new()
	packed.pack(car)
	car.free()
	game.get_node("Player").car_scene = packed
	add_child(game)
	if not game.harbor.is_navmesh_baked():
		await game.harbor.navmesh_baked
	var since := Time.get_ticks_msec()
	while _way_on_foot(Vector3.ZERO, Vector3(100.0, 0.0, -200.0)).size() < 2 and Time.get_ticks_msec() - since < 20000:
		await get_tree().physics_frame


func after_each():
	for action: StringName in [&"throttle", &"interact", &"steer_right"]:
		Input.action_release(action)
	game.free()


func _way_on_foot(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(game.get_world_3d().navigation_map, from, to, true)


func _until(done: Callable, seconds: float) -> bool:
	for tick in roundi(seconds * TICKS):
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func _drive(driver: Chauffeured, from: int, to: int, seconds: float) -> bool:
	var graph := game.harbor.district.graph
	var crossing: int = game.harbor.district.features.crossing.edge
	var alley: int = game.harbor.district.features.narrow_alley.edge
	# Off the way the car is facing, not round in the road.
	var ahead := -1
	for next in graph.neighbours(from):
		if ahead < 0 or graph.nodes[from].direction_to(graph.nodes[next]).dot(-driver.global_basis.z) > graph.nodes[from].direction_to(graph.nodes[ahead]).dot(-driver.global_basis.z):
			ahead = next
	var first := graph.edge_between(from, ahead)
	var route := PackedInt32Array([from])
	route.append_array(graph.path(ahead, to, func(edge: int) -> bool: return edge != crossing and edge != alley and edge != first))
	driver.drive(route)
	driver.hide_at = graph.nodes[to]
	# The player's own hands are off the wheel.
	game.player.controls_enabled = false
	driver.driven = true
	var there := await _until(func() -> bool:
		return driver.global_position.distance_to(graph.nodes[to]) < 11.0 and driver.speed_kmh() < 3.0, seconds)
	driver.driven = false
	driver.set_input(0.0, 1.0, 0.0, true)
	game.player.controls_enabled = true
	return there


# Walks there the way a player does: looking where they are going and holding the forward key.
func _walk(to: Vector3, near: float, seconds: float) -> bool:
	var route := _way_on_foot(game.player.foot.global_position, to)
	var step := 0
	Input.action_press(&"throttle")
	var there := false
	var been := Vector3.INF
	for tick in roundi(seconds * TICKS):
		var at := game.player.foot.global_position
		if Vector2(at.x - to.x, at.z - to.z).length() < near:
			there = true
			break
		if tick % 50 == 0:
			# Up against something, such as their own car: a few steps to one side, as anyone would.
			var stuck := at.distance_to(been) < 0.3
			been = at
			if stuck:
				await _step_aside()
				route = _way_on_foot(game.player.foot.global_position, to)
				step = 0
				continue
		while step < route.size() - 1 and Vector2(at.x - route[step].x, at.z - route[step].z).length() < 0.5:
			step += 1
		var ahead := route[step] - at if step < route.size() else to - at
		game.player.camera_rig.look_yaw = wrapf(atan2(-ahead.x, -ahead.z) - game.player.camera_rig._yaw, -PI, PI)
		await get_tree().physics_frame
	Input.action_release(&"throttle")
	Input.action_release(&"steer_right")
	return there


func _step_aside() -> void:
	Input.action_release(&"throttle")
	Input.action_press(&"steer_right")
	await wait_physics_frames(55)
	Input.action_release(&"steer_right")
	Input.action_press(&"throttle")


func test_chapter_one_from_the_first_call_to_the_payout():
	var district := game.harbor.district
	var features := district.features
	var cash := game.hideout.wallet.cash

	# The call.
	assert_true(await _until(func() -> bool: return game.phone.is_ringing(), 15.0), "the phone rings at home")
	await _press(&"interact")
	assert_true(game.phone.is_talking())
	assert_true(await _until(func() -> bool: return not game.phone.visible, 40.0), "and she says her piece with nobody touching a key")
	assert_true(game.job.story.has_heard("dock_office"))

	# The plan.
	game.hideout.use_station(&"map")
	var panel := game.hideout.panel(&"map")
	panel.button_for(&"start").pressed.emit()
	assert_eq(game.hideout.open_station(), &"", "starting it puts the map away")
	assert_eq(game.job.runner.state(), &"approach")
	assert_eq(game.job.guards.size(), 4)
	for guard in game.job.guards:
		guard.watch(null)

	# The way there.
	var driver := game.player.car as Chauffeured
	driver.graph = district.graph
	driver.clock = game.clock
	driver.rng = Rng.new(5)
	# At the pace of traffic: a quiet job, and a car that gets there in one piece.
	driver.hurry = false
	assert_true(await _drive(driver, features.hideout.node, features.dock_office.node, 240.0), "drove to the docks, and is at %s" % driver.global_position)
	assert_eq(game.job.runner.state(), &"hit")

	# In, and the safe.
	game.player.state.exit_car()
	await wait_physics_frames(5)
	assert_true(await _walk(game.job._safe_at, 0.9, 60.0), "walked to the safe, and is at %s" % game.player.foot.global_position)
	assert_eq(game.job.prompt(), "Hold E   Open the safe")
	Input.action_press(&"interact")
	assert_true(await _until(func() -> bool: return game.job.runner.has_box(), JobDirector.SAFE_S + 1.0))
	Input.action_release(&"interact")

	# Out, and home.
	assert_true(await _walk(driver.global_position, 2.6, 60.0), "walked back to the car")
	assert_true(game.player.state.enter_car(driver))
	assert_false(game.job.runner.is_loud(), "away before anyone has looked in the safe")
	assert_true(await _drive(driver, features.dock_office.node, features.hideout.node, 240.0), "drove home, and is at %s, %s, the police %s" % [driver.global_position, game.player.state.mode, game.police.dispatcher.state()])
	# Found out on the way or not, a car nobody has seen is let go in the end.
	assert_true(await _until(func() -> bool: return not game.job._police_are_after(), 90.0))
	game.player.state.exit_car()
	await wait_physics_frames(5)
	await _walk(game.hideout.global_position, 1.0, 20.0)
	assert_true(await _until(func() -> bool: return game.slip.visible, 5.0), "the money is counted")
	assert_eq(game.hideout.wallet.cash, cash + 6000)
	assert_true(game.hideout.dealer.owns(&"harbor_marksman"))

	# And the call that sets up the next one.
	await _press(&"interact")
	assert_false(game.slip.visible)
	assert_true(await _until(func() -> bool: return game.phone.is_ringing(), 3.0))
	assert_eq(game.phone.call_id(), "dock_office_done")
