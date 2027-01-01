extends GutTest
## The game scene as it is played: with a save file, and with traffic on the streets.
##
## One game is built for the whole script. Its save file is a scratch one, removed afterwards.

var game: Game
var save_file := "user://test_game_running_%d.json" % OS.get_process_id()


func before_all():
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = save_file
	add_child(game)
	# Long enough for the streets to fill: the spawner adds at most one car a tick.
	await wait_physics_frames(180)


func after_all():
	game.free()
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(save_file)


func after_each():
	game.hideout.close_panel()


## The button on the row of a hideout panel whose text starts with `text`.
func _button_on_row(station: StringName, text: String) -> Button:
	for row in game.hideout.panel(station).get_node("Margin/Box/Rows").get_children():
		if row is HBoxContainer and row.get_child(0).text.begins_with(text):
			return row.get_child(1)
	return null


# --- saving ---


func test_a_purchase_is_written_to_the_save_file():
	assert_eq(game.hideout.save_path, save_file, "the hideout writes where the game says")
	var cash := game.hideout.wallet.cash
	var parts := game.hideout.wallet.parts
	assert_true(game.hideout.use_station(&"dealer"))
	var buy := _button_on_row(&"dealer", "Salvaged part")
	assert_not_null(buy)
	assert_false(buy.disabled, "a new game can afford a part")
	buy.pressed.emit()
	assert_eq(game.hideout.wallet.parts, parts + 1)

	assert_true(FileAccess.file_exists(save_file), "the purchase wrote the file")
	var reloaded := SaveGame.load_from(save_file)
	assert_eq(reloaded.last_load_notice, "", "and it reads back clean")
	var wallet := Wallet.from_save(reloaded)
	assert_eq(wallet.parts, parts + 1, "the part is in the saved game")
	assert_eq(wallet.cash, cash - Dealer.PART_PRICE, "and so is what it cost")
	assert_eq(game.hideout.status_text(), "", "nothing went wrong that the player needs telling")


func test_lying_low_is_written_to_the_save_file():
	var day := game.clock.day()
	assert_true(game.hideout.use_station(&"bed"))
	assert_eq(Wallet.whole(SaveGame.load_from(save_file).data.get("day")), day + 1)


# --- traffic ---


func test_the_streets_have_traffic_and_people():
	assert_not_null(game.traffic)
	assert_same(game.traffic.get_parent(), game)
	assert_gt(game.traffic.cars().size(), 10, "cars are out within three seconds")
	assert_gt(game.traffic.pedestrians().size(), 3, "and people")
	assert_same(game.traffic.camera, game.player.camera_rig.camera, "nothing appears where the chase camera looks")
	assert_same(game.traffic.player, game.player.car, "the traffic is kept round the player's car")
	assert_not_null(game.traffic.signals, "the traffic lights are up")


func test_every_traffic_car_is_dressed_once():
	var paints := {}
	for car in game.traffic.cars():
		var smokes := car.get_children().filter(func(child: Node) -> bool: return child is TyreSmoke)
		assert_eq(smokes.size(), 1, "one set of tyre smoke")
		var look: CarLook = car.get_node("Look")
		paints[look.paint] = true
		assert_has(TrafficSpawner._PAINTS, look.paint, "in a traffic colour")
		for lamp in look.headlights:
			assert_false(lamp.shadow_enabled, "traffic head lamps cast no shadows")
			assert_false(lamp.is_in_group(LookPresets.HEADLIGHT_GROUP), "whatever the preset")
		assert_false(look.headlights[1].visible, "one beam to a traffic car")
		assert_eq(look.headlights[0].distance_fade_begin, Game.TRAFFIC_LIGHT_REACH_M)
		assert_false(car.is_in_group(PlayerController.DRIVABLE_GROUP))
		if is_failing():
			return
	assert_gt(paints.size(), 2, "not all one colour")

	var car := game.traffic.cars()[0]
	var window: Breakable = car.get_node("Look").windows()[0]
	var pieces := game.debris.count()
	window.hit(100.0, window.global_position, Vector3.ZERO)
	assert_gt(game.debris.count(), pieces, "its glass breaks into the game's debris")

	game.dress_car(car)
	game.dress_car(car, true)
	assert_eq(car.get_children().filter(func(child: Node) -> bool: return child is TyreSmoke).size(), 1, "dressing twice adds nothing")


func test_only_the_players_head_lamps_follow_the_preset():
	var msaa := get_viewport().msaa_3d
	var atlas := get_viewport().positional_shadow_atlas_size
	var scale := get_viewport().scaling_3d_scale
	var upscaler := get_viewport().scaling_3d_mode
	var was := game.night.preset
	game.set_preset("High")
	for lamp in game.player.car.get_node("Look").headlights:
		assert_true(lamp.shadow_enabled, "the player's own lamps cast shadows on High")
	var shadowed := 0
	for car in game.traffic.cars():
		for lamp in car.get_node("Look").headlights:
			shadowed += int(lamp.shadow_enabled)
	assert_eq(shadowed, 0, "no traffic lamp does")
	game.set_preset(was)
	get_viewport().msaa_3d = msaa
	get_viewport().positional_shadow_atlas_size = atlas
	get_viewport().scaling_3d_scale = scale
	get_viewport().scaling_3d_mode = upscaler


func test_a_shot_from_a_watched_weapon_panics_the_traffic_near_it():
	var cars := game.traffic.cars()
	var near := cars[0]
	var far: TrafficCar = null
	for car in cars:
		if car.global_position.distance_to(near.global_position) > TrafficSpawner.GUNFIRE_PANIC_RADIUS * 2.0:
			far = car
			break
	assert_not_null(far, "a second car well away from the first")
	var muzzle := Node3D.new()
	add_child_autofree(muzzle)
	muzzle.global_position = near.global_position + Vector3(4.0, 1.0, 0.0)
	var spec := WeaponSpec.new()
	spec.id = &"test_gun"
	spec.rpm = 600.0
	spec.mag = 2
	spec.noise_m = TrafficSpawner.LOUD_SHOT_NOISE_M
	var weapon := Weapon.new(spec)
	game.watch_weapon(weapon, muzzle)
	assert_false(near.is_panicking())
	assert_true(weapon.fire(game.clock))
	assert_true(near.is_panicking(), "the car beside the shot takes fright")
	assert_false(far.is_panicking(), "one streets away does not")
	assert_eq(muzzle.get_child_count(), 1, "and the shot shows its muzzle flash")

	muzzle.free()
	game.clock.advance(1.0)
	assert_true(weapon.fire(game.clock), "a weapon whose muzzle is gone still fires, with no error")


func test_the_players_own_gunfire_reaches_the_traffic():
	var near: TrafficCar = game.traffic.cars().filter(func(car: TrafficCar) -> bool: return not car.is_panicking())[0]
	game.player.arms.gunfire.emit(near.global_position + Vector3(4.0, 1.0, 0.0), 80.0)
	assert_true(near.is_panicking(), "PlayerArms tells the spawner of each shot")


func test_a_new_preset_reaches_the_traffic():
	var msaa := get_viewport().msaa_3d
	var atlas := get_viewport().positional_shadow_atlas_size
	var scale := get_viewport().scaling_3d_scale
	var upscaler := get_viewport().scaling_3d_mode
	var was := game.night.preset
	game.set_preset("Low")
	assert_eq(game.traffic._car_target, TrafficSpawner.CAR_COUNT.Low)
	game.set_preset("High")
	assert_eq(game.traffic._car_target, TrafficSpawner.CAR_COUNT.High)
	game.set_preset(was)
	get_viewport().msaa_3d = msaa
	get_viewport().positional_shadow_atlas_size = atlas
	get_viewport().scaling_3d_scale = scale
	get_viewport().scaling_3d_mode = upscaler


func test_on_foot_the_traffic_is_kept_round_the_players_body():
	game.player.state.exit_car()
	await wait_physics_frames(3)
	assert_same(game.traffic.player, game.player.get_node("Figure"))
	game.player.state.enter_car(game.player.car)
	await wait_physics_frames(3)
	assert_same(game.traffic.player, game.player.car)


func test_a_suppressed_shot_frightens_the_traffic_over_less_ground():
	# Calm the street first: earlier tests fired shots here.
	for car in game.traffic.cars():
		car._panic_for = INF
	var near: TrafficCar = game.traffic.cars()[0]
	var loud := TrafficSpawner.LOUD_SHOT_NOISE_M
	# 12 m away: inside a loud shot's reach, outside a suppressed one's (0.35 of it).
	var shot := near.global_position + Vector3(12.0, 1.0, 0.0)
	game.player.arms.gunfire.emit(shot, loud * 0.35)
	assert_false(near.is_panicking(), "a suppressed shot 12 m off is not heard for what it is")
	game.player.arms.gunfire.emit(shot, loud)
	assert_true(near.is_panicking(), "a loud one is")


func test_a_suppressed_watched_weapon_frightens_less_too():
	for car in game.traffic.cars():
		car._panic_for = INF
	var near: TrafficCar = game.traffic.cars()[0]
	var muzzle := Node3D.new()
	add_child_autofree(muzzle)
	muzzle.global_position = near.global_position + Vector3(12.0, 1.0, 0.0)
	var spec := WeaponSpec.new()
	spec.id = &"test_quiet_gun"
	spec.rpm = 600.0
	spec.mag = 2
	spec.noise_m = TrafficSpawner.LOUD_SHOT_NOISE_M * 0.35
	var weapon := Weapon.new(spec)
	game.watch_weapon(weapon, muzzle)
	assert_true(weapon.fire(game.clock))
	assert_false(near.is_panicking(), "the quiet gun's shot does not carry 12 m")


func test_the_police_are_on_the_streets_and_idle_until_they_see_something():
	assert_not_null(game.police)
	assert_same(game.police.get_parent(), game)
	assert_gt(game.police.units().size(), 0, "patrol cars are out")
	assert_eq(game.police.dispatcher.state(), &"idle", "nothing has been witnessed")
	assert_same(game.player.foot.dispatcher, game.police.dispatcher)
	for unit in game.police.units():
		assert_not_null(unit.get_node_or_null("TyreSmoke"), "dressed like every other car")
		var look := unit.get_node_or_null("Look") as CarLook
		if look != null:
			for lamp in look.headlights:
				assert_false(lamp.shadow_enabled, "police head lamps cast no shadows")


func test_the_police_are_after_the_players_car_or_body():
	var car := game.player.car
	assert_true(game.player.state.mode == PlayerState.Mode.DRIVING or game.player.state.enter_car(car))
	await wait_physics_frames(3)
	assert_same(game.police.target, car)
	game.player.state.exit_car()
	await wait_physics_frames(3)
	assert_same(game.police.target, game.player.get_node("Figure"))
	game.player.state.enter_car(car)
	await wait_physics_frames(3)
	assert_same(game.police.target, car)


func test_the_police_response_reaches_the_sirens():
	assert_false(game.audio.sirens_on)
	game.police.dispatcher.report_sighting(game.player.car.global_position, {})
	assert_true(game.audio.sirens_on)


func test_a_car_taken_out_of_the_tree_is_not_what_the_traffic_is_kept_round():
	var car := game.player.car
	assert_true(game.player.state.mode == PlayerState.Mode.DRIVING or game.player.state.enter_car(car))
	await wait_physics_frames(2)
	var parent := car.get_parent()
	parent.remove_child(car)
	# The tick before the player's own node notices: the traffic must not be left looking at the car.
	game._physics_process(1.0 / 60.0)
	assert_true(game.traffic.player == null or game.traffic.player.is_inside_tree(), "never a node outside the tree")
	parent.add_child(car)
	await wait_physics_frames(3)
	assert_not_null(game.traffic.player, "and it is kept round the player again")
	assert_true(game.traffic.player.is_inside_tree())
