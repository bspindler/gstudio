extends GutTest
## The game's root scene, scenes/main.tscn: the shared effects, debris and hideout are there and joined up.
##
## One game is built for the whole script, because building the Harbor is the slow part.

const ACTIONS: Array[StringName] = [&"interact", &"throttle", &"handbrake"]

var game: Game
var shipped_save_path := ""


func before_all():
	game = load("res://scenes/main.tscn").instantiate()
	# The navigation mesh takes most of the build time and nothing here walks on it.
	game.get_node("Harbor").bake_navmesh = false
	# The scene's own save file is the player's: these tests play a new game and write nothing.
	shipped_save_path = game.save_path
	game.save_path = ""
	# Traffic has its own tests below, in a game of its own; here the alley and street stay empty.
	game.traffic_enabled = false
	game.police_enabled = false
	add_child(game)
	await wait_physics_frames(60)


func after_all():
	game.free()


func after_each():
	for action in ACTIONS:
		Input.action_release(action)
	game.hideout.close_panel()
	# A test that rests at the bed leaves it day.
	game.night.daylight = false


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tap(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().process_frame
	await get_tree().process_frame
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame


## Stands the player, on foot, at a station.
func _walk_to(station: StringName) -> void:
	if game.player.state.mode == PlayerState.Mode.DRIVING:
		game.player.state.exit_car()
	_stand_at(game.hideout.station_position(station))
	await get_tree().process_frame


# Puts the player, on foot, at a place: their body and what the state says of it.
func _stand_at(place: Vector3) -> void:
	game.player.state.position = place
	game.player.foot.global_position = place
	game.player.foot.velocity = Vector3.ZERO
	game.player.foot.reset_physics_interpolation()


func test_a_new_game_opens_with_its_brief():
	var brief: NewGameBrief = game.get_node("HUD/Brief")
	assert_true(brief.visible, "the scene's save is blank, so this is a new game")


func test_one_fx_node_and_one_debris_with_a_context():
	var effects := game.get_children().filter(func(node: Node) -> bool: return node is Fx)
	var heaps := game.get_children().filter(func(node: Node) -> bool: return node is Breakable.Debris)
	assert_eq(effects, [game.fx], "one Fx node")
	assert_eq(heaps, [game.debris], "one Debris")
	assert_same(game.fx.settings, game.settings)
	assert_same(game.fx.clock, game.clock, "smoke clouds last by the game clock")
	assert_same(game.break_context.debris, game.debris)
	assert_same(game.break_context.heat, game.heat, "breaking things raises the game's heat")
	assert_eq(game.break_context.district, "harbor")
	assert_same(game.heat, game.hideout.heat, "the heat the hideout shows and cools")


func test_the_game_clock_runs_with_the_physics():
	var before := game.clock.now()
	await _ticks(30)
	assert_almost_eq(game.clock.now() - before, 0.5, 0.05)


func test_with_traffic_off_the_streets_are_empty():
	var cars := get_tree().get_nodes_in_group(PlayerController.DRIVABLE_GROUP)
	assert_eq(cars, [game.player.car], "only the player's car can be got into")
	assert_null(game.traffic, "and with traffic switched off there is none")


func test_the_players_car_is_dressed():
	var car := game.player.car
	var look: CarLook = car.get_node("Look")
	assert_eq(look.windows().size(), 2 if CarModel.available() else 4, "the detailed car has a window in each door")
	look.windows()[0].hit(100.0, look.windows()[0].global_position, Vector3.ZERO)
	assert_gt(game.debris.count(), 0, "its windows break into the game's debris")
	assert_gt(game.heat.get_heat("harbor"), 0.0, "and that is noticed")
	for lamp in look.headlights:
		assert_eq(lamp.shadow_enabled, LookPresets.headlight_shadows(game.night.preset), "shadows by the preset")
	assert_not_null(car.get_node_or_null("TyreSmoke"))
	assert_same(car.damage, game.hideout.garage.damage_of(Garage.START_CARS[0]), "the garage repairs this car's damage")


func test_a_car_spawned_later_is_dressed_too():
	var car: Car = load("res://scenes/car_van.tscn").instantiate()
	car.position = game.player.car.global_position + Vector3(0.0, 0.0, 30.0)
	add_child_autofree(car)
	game.dress_car(car)
	assert_not_null(car.get_node_or_null("TyreSmoke"))
	var window: Breakable = car.get_node("Look").windows()[0]
	var before := game.debris.count()
	window.hit(100.0, window.global_position, Vector3.ZERO)
	assert_gt(game.debris.count(), before)


func test_the_rain_wets_the_road_under_every_car():
	assert_true(game.night.raining, "it rains all night")
	assert_true(game.player.car.surface_wet, "the player's car drives on a wet road")
	var later := Car.new()
	later.spec = load("res://data/cars/cruiser.tres")
	later.position = game.player.car.position + Vector3(0.0, 0.0, 12.0)
	game.add_child(later)
	assert_true(later.surface_wet, "and so does any car that joins the world later")
	later.free()


func test_a_dry_night_leaves_the_road_dry():
	game.night.raining = false
	var dry := Car.new()
	dry.spec = load("res://data/cars/saloon.tres")
	dry.position = game.player.car.position + Vector3(0.0, 0.0, 12.0)
	game.add_child(dry)
	assert_false(dry.surface_wet)
	assert_false(game.player.car.surface_wet, "the cars already there dry out with it")
	dry.free()
	game.night.raining = true
	assert_true(game.player.car.surface_wet)


func test_lying_low_turns_night_to_day_and_back():
	assert_false(game.night.daylight, "a new game starts at night")
	assert_true(game.hideout.use_station(&"bed"))
	assert_true(game.night.daylight)
	assert_false(game.player.car.surface_wet, "dry grip")
	assert_false(game.audio.rain_player().playing)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(game.rain_splashes.is_raining())
	assert_true(game.hideout.use_station(&"bed"))
	assert_false(game.night.daylight)
	assert_true(game.player.car.surface_wet)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(game.rain_splashes.is_raining())


func test_switching_the_preset_reaches_the_look_the_effects_and_the_head_lamps():
	var was := game.night.preset
	var msaa := get_viewport().msaa_3d
	var atlas := get_viewport().positional_shadow_atlas_size
	var scale := get_viewport().scaling_3d_scale
	var upscaler := get_viewport().scaling_3d_mode
	var look: CarLook = game.player.car.get_node("Look")
	game.set_preset("Low")
	assert_eq(game.night.preset, "Low")
	assert_eq(game.settings.preset, "Low")
	assert_false(look.headlights[0].shadow_enabled)
	assert_eq(game.fx.spawn(&"explosion", Transform3D.IDENTITY).find_children("*", "Light3D", true, false).size(), 0)
	game.set_preset("High")
	assert_true(look.headlights[0].shadow_enabled)
	game.set_preset(was)
	get_viewport().msaa_3d = msaa
	get_viewport().positional_shadow_atlas_size = atlas
	get_viewport().scaling_3d_scale = scale
	get_viewport().scaling_3d_mode = upscaler


func test_the_render_scale_is_applied_and_kept_for_the_next_run():
	var path := "user://test_game_settings_%d.cfg" % OS.get_process_id()
	var viewport := get_viewport()
	var was := [viewport.scaling_3d_scale, viewport.scaling_3d_mode, viewport.msaa_3d]
	game.set_render_scale(0.8, path)
	assert_almost_eq(viewport.scaling_3d_scale, 0.8, 0.0001)
	assert_almost_eq(Settings.load_from(path).render_scale, 0.8, 0.0001)
	game.set_preset("Low")
	assert_almost_eq(viewport.scaling_3d_scale, 0.8, 0.0001, "the player's choice outlasts a change of preset")
	game.set_render_scale(Settings.RENDER_SCALE_AUTO, path)
	assert_eq(viewport.scaling_3d_scale, LookPresets.render_scale_for("Low"))
	DirAccess.remove_absolute(path)
	viewport.scaling_3d_scale = was[0]
	viewport.scaling_3d_mode = was[1]
	viewport.msaa_3d = was[2]


func test_the_tyres_smoke_while_the_handbrake_slides_the_car():
	var car := game.player.car
	var smoke: TyreSmoke = car.get_node("TyreSmoke")
	var emitters := Fx.emitters(smoke)
	assert_eq(emitters.size(), 4, "one at each wheel")
	for i in 4:
		assert_false(smoke.is_smoking(i), "none while parked")
		assert_false(emitters[i].emitting)
		assert_almost_eq(emitters[i].global_position.y, 0.05, 0.1, "at the road, under the wheel")
	Input.action_press(&"throttle")
	# Not for longer: the alley's end is 24 m off.
	await _ticks(100)
	assert_gt(car.speed_kmh(), 25.0)
	for i in 4:
		assert_false(smoke.is_smoking(i), "none while rolling straight")
	Input.action_release(&"throttle")
	Input.action_press(&"handbrake")
	await _ticks(10)
	# Wheels are counted front left, front right, rear left, rear right; the handbrake locks the rear pair.
	assert_false(smoke.is_smoking(0))
	assert_false(smoke.is_smoking(1))
	assert_true(smoke.is_smoking(2), "the locked rear tyres smoke")
	assert_true(smoke.is_smoking(3))
	assert_true(emitters[2].emitting)
	await _ticks(240)
	assert_lt(car.speed_kmh(), 1.0)
	assert_false(smoke.is_smoking(2), "and stop when the car does")
	assert_false(emitters[2].emitting)


func test_the_rain_splashes_under_open_sky_and_not_under_a_roof():
	var splashes := game.rain_splashes
	assert_same(splashes.get_parent(), game.night.get_node("Rain"), "it shows and hides with the rain")
	assert_eq(splashes.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF)
	var camera := get_viewport().get_camera_3d()
	await get_tree().process_frame
	assert_true(splashes.is_raining(), "the chase camera is out in the alley")
	assert_true(Fx.emitters(splashes)[0].emitting)
	assert_almost_eq(splashes.global_position.y, 0.03, 0.3, "on the ground")
	assert_lt(Vector2(splashes.global_position.x - camera.global_position.x, splashes.global_position.z - camera.global_position.z).length(), RainSplashes.LEAD_M + 0.1)

	var floor_middle := game.hideout.global_position + Vector3.UP * 1.5
	assert_null(splashes.ground_under(floor_middle), "inside the hideout there is a roof overhead")
	assert_not_null(splashes.ground_under(game.harbor.district.features.hideout.position + Vector3.UP * 1.5))


func test_the_hideout_stands_on_its_lot_with_a_game_opened():
	var feature: Dictionary = game.harbor.district.features.hideout
	var lot: Dictionary = game.harbor.district.lots[feature.lot]
	assert_same(game.hideout.harbor, game.harbor)
	assert_almost_eq(game.hideout.global_position, Vector3(lot.rect.get_center().x, 0.0, lot.rect.get_center().y), Vector3.ONE * 0.01)
	assert_same(game.hideout.save, game.save)
	assert_same(game.hideout.clock, game.clock)
	assert_eq(shipped_save_path, "user://getaway_save.json", "the scene as shipped keeps a save file")
	assert_gt(game.hideout.wallet.cash, 0, "a new game starts with its cash")


func test_interact_is_bound_to_a_key_and_a_gamepad_button():
	var keys: Array = []
	var buttons: Array = []
	for event in InputMap.action_get_events(&"interact"):
		if event is InputEventKey:
			keys.append(event.physical_keycode)
		elif event is InputEventJoypadButton:
			buttons.append(event.button_index)
	assert_eq(keys, [KEY_E])
	assert_eq(buttons, [JOY_BUTTON_X])
	for action in InputMap.get_actions():
		if action == &"interact" or String(action).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				assert_ne(event.physical_keycode, KEY_E, "%s does not share E" % action)
			elif event is InputEventJoypadButton:
				assert_ne(event.button_index, JOY_BUTTON_X, "%s does not share X" % action)


func test_interact_at_a_station_opens_its_panel_and_holds_the_controls():
	var prompt: KeyPrompt = game.get_node("HUD/Prompt")
	await _walk_to(&"dealer")
	await get_tree().process_frame
	assert_true(prompt.visible, "the prompt shows in reach of a station")
	assert_string_contains(prompt.text, game.hideout.station_title(&"dealer"))
	await _tap(&"interact")
	assert_eq(game.hideout.open_station(), &"dealer")
	assert_false(game.player.controls_enabled, "the player does not walk or drive behind a panel")
	assert_false(game.player.foot.controls_enabled, "nor shoot, on foot")
	await get_tree().process_frame
	assert_false(prompt.visible, "no prompt while a panel is open")
	game.hideout.close_panel()
	assert_true(game.player.controls_enabled)


func test_interact_away_from_the_stations_does_nothing():
	if game.player.state.mode == PlayerState.Mode.DRIVING:
		game.player.state.exit_car()
	_stand_at(game.harbor.district.features.hideout.position + Vector3(0.0, 0.0, -30.0))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(game.get_node("HUD/Prompt").visible)
	await _tap(&"interact")
	assert_eq(game.hideout.open_station(), &"")
	assert_true(game.player.controls_enabled)


func test_interact_at_the_bed_lies_low_for_a_day():
	game.heat.add("harbor", &"shots_fired")
	var before := game.heat.get_heat("harbor")
	await _walk_to(&"bed")
	await _tap(&"interact")
	assert_eq(game.hideout.open_station(), &"", "the bed has no panel")
	assert_lt(game.heat.get_heat("harbor"), before, "a day lying low cools the district")
	assert_true(game.player.controls_enabled)


func test_a_repair_in_the_garage_mends_the_car_in_the_world():
	var car := game.player.car
	car.damage.apply_impact(Vector3.FORWARD, 8000.0)
	assert_gt(car.damage.repair_cost(), 0)
	game.hideout.wallet.earn(100000)
	assert_true(game.hideout.garage.repair(game.hideout.wallet, Garage.START_CARS[0]))
	assert_eq(car.damage.repair_cost(), 0, "the car out in the world is the one repaired")
	assert_same(car.damage, game.hideout.garage.damage_of(Garage.START_CARS[0]))


func test_there_is_one_audio_node_on_the_games_settings():
	var players := game.get_children().filter(func(node: Node) -> bool: return node is Audio)
	assert_eq(players, [game.audio], "one Audio node")
	assert_same(game.audio.settings, game.settings)


func test_the_players_car_is_heard_when_it_crashes():
	var links := game.player.car.crashed.get_connections().filter(
		func(link: Dictionary) -> bool: return link.callable.get_object() == game.audio)
	assert_eq(links.size(), 1, "joined once, however often the player gets in")


func test_the_players_guns_are_the_dealers_on_the_games_clock():
	var arms := game.player.arms
	assert_same(arms.weapons, game.hideout.dealer.weapons, "a gun bought at the dealer is in hand")
	assert_same(arms.fx, game.fx)
	assert_same(arms.heat, game.heat)
	assert_eq(arms.district, Game.DISTRICT)
	assert_same(arms._clock, game.clock, "the gun's rate of fire runs on game time")
	assert_same(arms._rng, game.rng)


func test_each_gun_the_player_carries_is_heard_once():
	var arms := game.player.arms
	assert_gt(arms.weapons.size(), 0)
	for weapon in arms.weapons:
		assert_eq(weapon.fired.get_connections().filter(
			func(link: Dictionary) -> bool: return link.callable.get_object() == game.audio).size(), 1)
	# Closing a panel looks for new guns; the ones already heard are not joined up twice.
	game._on_panel_closed()
	for weapon in arms.weapons:
		assert_eq(weapon.fired.get_connections().filter(
			func(link: Dictionary) -> bool: return link.callable.get_object() == game.audio).size(), 1)


func test_a_slide_in_the_rain_is_heard_as_wet_scrub():
	var car := game.player.car
	if game.player.state.mode != PlayerState.Mode.DRIVING:
		_stand_at(car.global_position + car.global_basis.x * 1.5)
		assert_true(game.player.state.enter_car(car))
	assert_true(game.night.raining and car.surface_wet, "the game's road is wet")
	var engine: EngineSound = car.get_children().filter(func(node: Node) -> bool: return node is EngineSound)[0]
	var screech: AudioStreamPlayer3D = engine.get_node("Tyres")
	var scrub: AudioStreamPlayer3D = engine.get_node("Scrub")
	# Sideways across the road on all four tyres, as at the top of a handbrake turn.
	var was := car.transform
	car.linear_velocity = car.global_basis.x * 12.0
	await _ticks(3)
	assert_gt(car.tyre_slide_speed(), EngineSound.SLIDE_FULL_MS * 0.5, "the tyres are sliding")
	engine.follow(1.0)
	assert_true(scrub.playing and screech.playing, "the slide is heard")
	assert_gt(scrub.volume_db, screech.volume_db + 6.0, "the wet scrub leads; the screech is a faint edge")
	assert_between(scrub.pitch_scale, 0.94, 1.06)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.transform = was
	await _ticks(3)
	engine.follow(1.0)
	assert_false(scrub.playing or screech.playing, "and stops with it")


func test_the_engine_runs_only_while_the_player_drives():
	var car := game.player.car
	if game.player.state.mode != PlayerState.Mode.DRIVING:
		_stand_at(car.global_position + car.global_basis.x * 1.5)
		assert_true(game.player.state.enter_car(car))
	var engines := car.get_children().filter(func(node: Node) -> bool: return node is EngineSound)
	assert_eq(engines.size(), 1, "one engine sound on the car")
	assert_true(engines[0].running)
	game.player.state.exit_car()
	assert_false(engines[0].running, "a parked car nobody is driving is silent")
	assert_true(game.player.state.enter_car(car))
	assert_true(engines[0].running)
	assert_eq(car.get_children().filter(func(node: Node) -> bool: return node is EngineSound).size(), 1, "and no second one")


func test_a_gun_got_later_is_heard_and_a_gun_that_is_gone_is_forgotten():
	var arms := game.player.arms
	var spec := WeaponSpec.new()
	spec.id = &"test_late_gun"
	var late := Weapon.new(spec)
	var heard_before := game._heard_guns.size()
	arms.weapons.append(late)
	game._on_panel_closed()
	assert_eq(late.fired.get_connections().filter(
		func(link: Dictionary) -> bool: return link.callable.get_object() == game.audio).size(), 1, "the new gun is heard")
	assert_eq(game._heard_guns.size(), heard_before + 1)
	# Lost or sold: once nothing holds the gun, the game stops keeping count of it.
	arms.weapons.erase(late)
	late = null
	game._on_panel_closed()
	assert_eq(game._heard_guns.size(), heard_before, "no entry is kept for a gun that no longer exists")


func test_the_engine_of_a_freed_car_is_forgotten():
	var car: Car = load("res://scenes/car_saloon.tscn").instantiate()
	game.add_child(car)
	car.global_position = game.player.car.global_position + Vector3(0.0, 0.5, 40.0)
	game._engines[car.get_instance_id()] = game.audio.attach_car(car)
	var kept := game._engines.size()
	car.free()
	game._on_panel_closed()
	assert_eq(game._engines.size(), kept - 1, "no entry is kept for a car that is gone")


func test_a_panel_opened_on_foot_keeps_the_on_foot_view():
	await _walk_to(&"dealer")
	await _ticks(2)
	assert_true(game.player.camera_rig.on_foot)
	assert_true(game.hideout.use_station(&"dealer"))
	await _ticks(2)
	assert_false(game.player.foot.controls_enabled)
	assert_true(game.player.camera_rig.on_foot, "the camera does not pull out to the chase view behind a panel")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(game.player.camera_rig.look_held, "and the mouse is left free to work the panel")
	game.hideout.close_panel()
	await _ticks(2)
	await get_tree().process_frame
	assert_true(game.player.camera_rig.look_held, "with the panel closed the mouse turns the view again")
