extends GutTest
## The pause screen, the two maps, and getting a dead car going again, in the game scene with empty streets.

var game: Game


func before_all():
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	game.traffic_enabled = false
	game.police_enabled = false
	add_child(game)
	await wait_physics_frames(30)


func after_all():
	game.free()


func after_each():
	game.pause_menu.close()
	game.hideout.close_panel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func _put_on_foot_beside_the_car() -> void:
	if game.player.state.mode == PlayerState.Mode.DRIVING:
		game.player.state.exit_car()
	await wait_physics_frames(5)


# --- pausing ---


func test_the_keys_are_bound_as_the_screen_says():
	for pair: Array in [[&"pause", KEY_ESCAPE], [&"map", KEY_M]]:
		var keys := InputMap.action_get_events(pair[0]).filter(func(e: InputEvent) -> bool: return e is InputEventKey)
		assert_eq(keys[0].physical_keycode, pair[1])


func test_pause_stops_the_game_and_pause_again_goes_on():
	await _press(&"pause")
	assert_true(game.pause_menu.is_open())
	assert_true(get_tree().paused)
	var at := game.clock.now()
	for i in 10:
		await get_tree().physics_frame
	assert_eq(game.clock.now(), at, "the game's clock stands still")
	await _press(&"pause")
	assert_false(get_tree().paused)
	await wait_physics_frames(3)
	assert_gt(game.clock.now(), at)


func test_pausing_on_foot_lets_go_of_the_mouse_and_gives_it_back():
	# Headless there is no mouse to hold, so this is only worth asking where there is one.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var held := Input.mouse_mode
	game.pause_menu.open_menu()
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE)
	game.pause_menu.close()
	assert_eq(Input.mouse_mode, held)


func test_a_click_beside_the_buttons_goes_back_to_the_game_when_it_is_let_go():
	game.pause_menu.open_menu()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var shade: ColorRect = game.pause_menu.get_node("Shade")
	shade.gui_input.emit(click)
	assert_true(game.pause_menu.is_open(), "still down: it would be a shot")
	click.pressed = false
	shade.gui_input.emit(click)
	assert_false(game.pause_menu.is_open())


func test_esc_at_a_hideout_panel_only_closes_the_panel():
	game.hideout.use_station(&"map")
	await _press(&"pause")
	assert_false(game.pause_menu.is_open())
	assert_false(get_tree().paused)


func test_the_game_taken_away_while_paused_does_not_leave_the_tree_stopped():
	var menu := PauseMenu.new()
	add_child(menu)
	menu.open_menu()
	menu.free()
	assert_false(get_tree().paused)


# --- the maps ---


func test_the_map_key_opens_the_full_map_from_the_game_and_from_the_menu():
	await _press(&"map")
	assert_true(game.pause_menu.is_map_open())
	assert_true(get_tree().paused)
	await _press(&"map")
	assert_false(game.pause_menu.is_open())
	await _press(&"pause")
	assert_false(game.pause_menu.is_map_open())
	await _press(&"map")
	assert_true(game.pause_menu.is_map_open())


func test_the_full_map_has_everywhere_on_it_and_the_player_where_they_are():
	game.pause_menu.open_map()
	await get_tree().process_frame
	await get_tree().process_frame
	var map := game.pause_menu.map
	assert_gt(map.size.y, 300.0)
	assert_eq(map.player_at, game.player.state.location())
	for node in game.harbor.district.graph.nodes:
		assert_true(Rect2(Vector2.ZERO, map.size).has_point(map.to_px(node)), "%s is on the map" % node)
	var north := map.to_px(Vector3(0.0, 0.0, -100.0))
	assert_lt(north.y, map.to_px(Vector3.ZERO).y, "north is up")


func test_the_corner_map_turns_so_that_ahead_is_up():
	var map := game.street_hud.map
	for facing: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2(-0.6, 0.8)]:
		map.facing = facing
		map.player_at = Vector3(40.0, 0.0, -25.0)
		map.refresh()
		var me := map.to_px(map.player_at)
		var ahead := map.to_px(map.player_at + Vector3(facing.x, 0.0, facing.y) * 50.0)
		assert_almost_eq(ahead.x, me.x, 0.01, str(facing))
		assert_lt(ahead.y, me.y, str(facing))


func test_the_way_home_shows_on_the_edge_when_home_is_off_the_corner_map():
	var map := game.street_hud.map
	map.player_at = game.harbor.district.features.hideout.position + Vector3(400.0, 0.0, 0.0)
	map.refresh()
	var spot := map.to_px_on_map(game.harbor.district.features.hideout.position)
	assert_true(Rect2(Vector2.ZERO, map.size).has_point(spot))


func test_the_map_shows_the_car_the_player_has_left():
	await _put_on_foot_beside_the_car()
	game.street_hud.follow(0.0)
	assert_eq(game.street_hud.map.car_at, game.player.car.global_position)
	game.player.state.enter_car(game.player.car)
	game.street_hud.follow(0.0)
	assert_null(game.street_hud.map.car_at)


# --- the way to go ---


func test_the_way_to_go_is_drawn_from_the_player_to_where_the_job_is():
	var hud := game.street_hud
	hud.set_waypoint(null)
	hud.goal = game.harbor.district.features.dock_office.door
	hud._route_in = 0.0
	hud.follow(0.0)
	assert_gt(hud.route.size(), 2)
	assert_lt(hud.route[0].distance_to(game.player.state.location()), 12.0)
	assert_lt(hud.route[-1].distance_to(hud.goal), 20.0)
	assert_eq(hud.map.route, hud.route)
	assert_gt(hud.route_m, 500.0)
	hud.goal = null
	hud.follow(0.0)
	assert_eq(hud.route.size(), 0, "going nowhere")


func test_a_car_is_not_sent_down_an_alley_it_does_not_fit():
	var alley: Dictionary = game.harbor.district.features.narrow_alley
	game.player.state.enter_car(game.player.car)
	var way := game.street_hud.way_to(alley.position)
	assert_gt(way[-1].distance_to(alley.position), 5.0, "to the mouth of it at best")


func _click_map(at: Vector2) -> void:
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		game.pause_menu.map.gui_input.emit(click)


func test_a_click_on_the_map_sets_a_pin_and_a_click_on_the_pin_takes_it_away():
	game.pause_menu.open_map()
	await get_tree().process_frame
	await get_tree().process_frame
	var map := game.pause_menu.map
	var place := Vector3(150.0, 0.0, 60.0)
	_click_map(map.to_px(place))
	assert_not_null(game.street_hud.waypoint)
	assert_lt(game.street_hud.waypoint.distance_to(place), 60.0, "on a road near there")
	assert_gt(map.route.size(), 1, "with the way to it")
	_click_map(map.to_px(map.waypoint) - Vector2(0.0, 8.0))
	assert_null(game.street_hud.waypoint)


func test_the_pin_goes_once_the_player_is_there():
	game.street_hud.set_waypoint(game.player.state.location() + Vector3(5.0, 0.0, 0.0))
	game.street_hud.follow(0.0)
	assert_null(game.street_hud.waypoint)


func test_looking_closer_keeps_the_place_under_the_mouse_and_cannot_lose_the_city():
	game.pause_menu.open_map()
	await get_tree().process_frame
	await get_tree().process_frame
	var map := game.pause_menu.map
	var at := map.size * Vector2(0.35, 0.45)
	var was := map.to_world(at)
	map.zoom_at(at, 2.0)
	assert_lt(map.to_world(at).distance_to(was), 1.0)
	map.drag(Vector2(99999.0, 99999.0))
	assert_lte(absf(map.middle_m.x), map.district.size_m * 0.5)
	map.zoom_at(at, 0.01)
	assert_eq(map.zoom, 1.0)
	assert_eq(map.middle_m, Vector2.ZERO)


func test_a_street_has_no_name_where_the_yard_cuts_it():
	game.pause_menu.open_map()
	await get_tree().process_frame
	await get_tree().process_frame
	var map := game.pause_menu.map
	var street: Dictionary = game.harbor.district.streets[2]
	var yard: float = game.harbor.district.features.tunnel.position.z
	assert_false(map._has_road(map.to_px(Vector3(street.from.x, 0.0, yard)), "street"))
	assert_true(map._has_road(map.to_px(Vector3(street.from.x, 0.0, street.from.y + 60.0)), "street"))


func test_everything_over_the_street_fits_every_shape_of_window():
	var hud := game.street_hud
	hud.set_task("The planning map in the hideout has the job on it")
	hud.notify(Game.CAR_IN_POUND)
	hud.show_bar(0.5)
	for window: Vector2 in [Vector2(1280, 720), Vector2(1280, 960), Vector2(1680, 720)]:
		hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
		hud.size = window
		await wait_process_frames(2)
		for piece: Control in hud.get_children():
			assert_true(Rect2(Vector2.ZERO, window).grow(0.5).encloses(piece.get_rect()), "%s at %s" % [piece.get_rect(), window])
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func test_every_pause_page_fits_every_shape_of_window():
	for open: Callable in [game.pause_menu.open_menu, game.pause_menu.open_driving, game.pause_menu.open_map]:
		open.call()
		for page: Control in [game.pause_menu._menu, game.pause_menu._driving_page, game.pause_menu._map_page]:
			if not page.visible:
				continue
			for window: Vector2 in [Vector2(1280, 720), Vector2(1280, 960), Vector2(1680, 720)]:
				page.set_anchors_preset(Control.PRESET_TOP_LEFT)
				page.size = window
				await wait_process_frames(2)
				for piece: Control in page.find_children("*", "Control", true, false):
					if piece is Label or piece is Button or piece is HSlider:
						assert_true(Rect2(Vector2.ZERO, window).grow(0.5).encloses(piece.get_global_rect()), "%s %s at %s" % [piece, piece.get_global_rect(), window])
			page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func test_a_key_prompt_is_taken_apart_into_the_key_and_what_it_does():
	assert_eq(KeyPrompt.parts("E   Dealer"), {"before": "", "key": "E", "words": "Dealer"})
	assert_eq(KeyPrompt.parts("Hold E   Open the safe"), {"before": "Hold", "key": "E", "words": "Open the safe"})


# --- a dead car ---


func test_a_dead_engine_can_be_got_going_again_beside_the_car():
	var car := game.player.car
	if game.player.state.mode != PlayerState.Mode.DRIVING:
		game.player.state.enter_car(car)
	car.damage.apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE)
	car.check_destroyed()
	assert_eq(game.player.state.mode, PlayerState.Mode.ON_FOOT, "thrown out")
	assert_eq(game.street_hud.notice(), Game.ENGINE_DIED)
	await wait_physics_frames(5)
	await _press(&"enter_exit")
	assert_eq(game.player.state.mode, PlayerState.Mode.ON_FOOT, "not at once")
	assert_eq(game.street_hud.notice(), Game.ENGINE_WORK)
	game.player._work_on_engine(PlayerController.ENGINE_WORK_S)
	assert_eq(game.player.state.mode, PlayerState.Mode.DRIVING)
	assert_false(car.damage.stalled())
	assert_eq(car.damage.panels.front, CarDamage.PATCHED, "running, and still battered")
	# And it can die again.
	car.damage.apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE)
	car.check_destroyed()
	assert_eq(game.player.state.mode, PlayerState.Mode.ON_FOOT)
	car.damage = CarDamage.new()
	car.check_destroyed()


func test_walking_off_leaves_the_engine_dead():
	await _put_on_foot_beside_the_car()
	var car := game.player.car
	car.damage.apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE)
	car.check_destroyed()
	await _press(&"enter_exit")
	assert_eq(game.street_hud.notice(), Game.ENGINE_WORK)
	var home := game.player.foot.global_position
	game.player.foot.global_position += Vector3(0.0, 0.0, 12.0)
	game.player.state.position = game.player.foot.global_position
	game.player._work_on_engine(PlayerController.ENGINE_WORK_S)
	assert_true(car.damage.stalled())
	assert_eq(game.street_hud.notice(), Game.ENGINE_LEFT)
	game.player.foot.global_position = home
	car.damage = CarDamage.new()
	car.check_destroyed()


func test_a_car_saved_dead_runs_when_the_game_starts_again():
	var kept := game.hideout.garage.damage_of(Garage.START_CARS[0])
	kept.apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE)
	assert_true(kept.stalled())
	game._on_player_car_spawned(game.player.car)
	assert_false(game.player.car.damage.stalled())


# --- starting over ---


func _new_game_button() -> Button:
	return game.pause_menu.get_node("Menu/Box/NewGame")


func test_a_new_game_takes_two_presses():
	watch_signals(game.pause_menu)
	# The game's own answer would start the test run's scene again.
	game.pause_menu.new_game_requested.disconnect(game._start_new_game)
	game.pause_menu.open_menu()
	var first := _new_game_button().text
	_new_game_button().pressed.emit()
	assert_signal_not_emitted(game.pause_menu, "new_game_requested")
	assert_ne(_new_game_button().text, first, "it asks")
	game.pause_menu.close()
	game.pause_menu.open_menu()
	assert_eq(_new_game_button().text, first, "the question does not wait for the next time the menu opens")
	_new_game_button().pressed.emit()
	_new_game_button().pressed.emit()
	assert_signal_emit_count(game.pause_menu, "new_game_requested", 1)
	game.pause_menu.new_game_requested.connect(game._start_new_game)


func test_a_new_game_leaves_nothing_of_the_old_one_in_the_save():
	var path := "user://test_new_game.json"
	var old := SaveGame.new()
	Hideout.start_new_game(old)
	old.data["cash"] = 9000
	old.data["cars"][0]["impounded"] = true
	old.data["story"] = {"heard": ["dock_office"]}
	assert_eq(old.save_to(path), OK)
	assert_eq(Game.erase_progress(path), OK)
	var fresh := SaveGame.load_from(path)
	assert_eq(fresh.data, SaveGame.defaults())
	assert_true(Hideout.is_new_game(fresh))
	DirAccess.remove_absolute(path)


# --- a car in the pound ---


func test_a_player_whose_car_is_in_the_pound_is_told_where_to_get_it_back():
	await _put_on_foot_beside_the_car()
	var at := game.player.state.position
	assert_ne(game.job.task(), Game.CAR_IN_POUND)
	game.hideout.garage.impound(Garage.START_CARS[0])
	await wait_physics_frames(3)
	assert_eq(game.street_hud.task(), Game.CAR_IN_POUND)
	assert_eq(game.street_hud.goal, game.harbor.district.features.hideout.door, "the map points at home")
	await _press(&"enter_exit")
	assert_eq(game.street_hud.notice(), Game.CAR_IN_POUND, "and F says so too")
	game.hideout.wallet.cash = Garage.IMPOUND_FEE
	assert_true(game.hideout.garage.recover_impounded(game.hideout.wallet, Garage.START_CARS[0]))
	await wait_physics_frames(3)
	assert_ne(game.street_hud.task(), Game.CAR_IN_POUND)
	assert_null(game.street_hud.goal)
	assert_true(is_instance_valid(game.player.car))
	game.player.stand_at(at)


# --- how the car handles ---


func test_the_driving_page_changes_the_car_the_player_drives():
	game.pause_menu.open_menu()
	game.pause_menu.open_driving()
	assert_true(game.pause_menu.is_driving_open())
	assert_same(game.pause_menu.driving, game.player.tuning, "what the page changes is what the car answers to")
	var bar: HSlider = game.pause_menu.find_child("handbrake", true, false)
	bar.value = 0.6
	assert_almost_eq(game.player.tuning.handbrake, 0.6, 0.001)
	assert_eq(game.player.tuning.feel(), &"", "the player's own")
	game.pause_menu._on_feel(&"Loose")
	assert_almost_eq(bar.value, 1.4, 0.001, "the sliders follow the feel")
	game.pause_menu._on_feel(&"Standard")
	game.pause_menu.close()
	assert_false(game.pause_menu.is_driving_open())


func test_only_the_car_being_driven_is_tuned():
	if game.player.state.mode != PlayerState.Mode.DRIVING:
		game.player.car.teleport(Transform3D(game.player.car.global_basis, game.player.car.global_position))
		game.player.state.enter_car(game.player.car)
	await wait_physics_frames(3)
	assert_same(game.player.car.tuning, game.player.tuning)
	var other: Car = autofree(load("res://scenes/car_saloon.tscn").instantiate())
	assert_null(other.tuning)
