extends GutTest
## The job in the game's world: what is put there, what the player's keys do, what raises the alarm, and what going
## down or being caught leads to.

var game: Game


func before_each():
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	game.traffic_enabled = false
	add_child(game)
	await wait_physics_frames(5)


func after_each():
	Input.action_release(&"interact")
	game.free()


func _plan(guns: Array = [&"p9_service"], spot := -1) -> void:
	assert_true(game.job.runner.plan("saloon", guns, spot))


func _office(local: Vector3) -> Vector3:
	return DockOffice.place(game.job._plot, local)


func _stand(at: Vector3) -> void:
	game.player.stand_at(at + Vector3.UP * 0.05)
	await wait_physics_frames(3)


func _blindfold() -> void:
	for guard in game.job.guards:
		guard.watch(null)


func _reach_the_safe() -> void:
	_plan()
	_blindfold()
	await _stand(game.job._safe_at)
	assert_eq(game.job.runner.state(), &"hit")


func _take_the_box() -> void:
	await _reach_the_safe()
	Input.action_press(&"interact")
	await wait_physics_frames(roundi(JobDirector.SAFE_S * 60.0) + 5)
	Input.action_release(&"interact")
	assert_true(game.job.runner.has_box())


func test_the_plan_puts_guards_a_safe_and_a_locked_door_there_and_calling_it_off_takes_them_away():
	_plan()
	await wait_physics_frames(2)
	assert_eq(game.job.guards.size(), 4)
	assert_eq(game.job.task(), "Drive to the dock office")
	assert_not_null(game.street_hud.goal)
	assert_true(game.job._place.has_node("Safe"))
	assert_true(game.job._place.has_node("LockedDoor"))
	assert_true(game.job.runner.call_off())
	assert_eq(game.job.guards.size(), 0)
	assert_eq(game.job.runner.state(), &"brief")


func test_only_the_guns_taken_are_carried():
	game.hideout.dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"vx_smg")))
	_plan([&"vx_smg"])
	assert_eq(game.player.arms.weapons.map(func(gun: Weapon) -> StringName: return gun.spec.id), [&"vx_smg"])
	game.job.runner.call_off()
	assert_eq(game.player.arms.weapons.size(), 2)


func test_letting_go_of_the_safe_starts_it_again():
	await _reach_the_safe()
	Input.action_press(&"interact")
	await wait_physics_frames(120)
	assert_between(game.job.safe_share, 0.25, 0.45)
	Input.action_release(&"interact")
	await wait_physics_frames(2)
	assert_eq(game.job.safe_share, 0.0)
	assert_false(game.job.runner.has_box())


func test_a_guard_who_sees_the_player_raises_the_alarm_and_the_police_come():
	_plan()
	var guard := game.job.guards[0]
	guard.beat = []
	guard.global_position = _office(Vector3(0.0, 0.1, -5.0))
	guard.rotation.y = 0.0
	var heat := game.heat.get_heat(Game.DISTRICT)
	await _stand(_office(Vector3(0.0, 0.0, -9.0)))
	game.player.foot.health.max_hp = 100000.0
	game.player.foot.health.restore()
	await wait_physics_frames(60)
	assert_false(game.job.runner.is_loud(), "a glimpse is not enough")
	await wait_physics_frames(330)
	assert_true(game.job.runner.is_loud())
	assert_eq(game.police.dispatcher.state(), &"pursuit")
	assert_gt(game.heat.get_heat(Game.DISTRICT), heat)


func test_a_guard_can_be_put_down_with_the_key():
	_plan()
	var guard := game.job.guards[0]
	guard.beat = []
	guard.global_position = _office(Vector3(0.0, 0.1, -6.0))
	guard.rotation.y = 0.0
	await _stand(_office(Vector3(0.0, 0.0, -4.8)))
	assert_eq(game.job.prompt(), "E   Put them down quietly")
	assert_true(game.job.interact())
	assert_eq(guard.state(), &"down")
	assert_false(game.job.runner.is_loud())


func test_a_quiet_box_is_paid_for_at_home_and_odile_rings_again():
	await _take_the_box()
	assert_string_starts_with(game.job.task(), "Get the box home. They find the safe in 1:")
	var cash := game.hideout.wallet.cash
	await _stand(game.hideout.global_position)
	await wait_physics_frames(2)
	assert_eq(game.hideout.wallet.cash, cash + 6000)
	assert_true(game.slip.visible)
	assert_false(game.player.foot.controls_enabled)
	game.slip.close()
	assert_true(game.player.foot.controls_enabled)
	await wait_physics_frames(3)
	assert_eq(game.phone.call_id(), "dock_office_done")
	assert_eq(game.job.runner.guards, 5, "one more next time")
	assert_true(game.job.has_node("Floodlights"))


func test_the_box_is_not_paid_for_with_the_police_still_looking():
	await _take_the_box()
	game.police.dispatcher.report_sighting(_office(Vector3.ZERO), {})
	var cash := game.hideout.wallet.cash
	await _stand(game.hideout.global_position)
	await wait_physics_frames(2)
	assert_eq(game.hideout.wallet.cash, cash)
	assert_eq(game.job.runner.state(), &"escape")
	game.police.dispatcher.stand_down()
	await wait_physics_frames(3)
	assert_eq(game.hideout.wallet.cash, cash + 6000, "let in once they have given up")


func test_a_quiet_thief_is_not_known_when_the_safe_is_found_open():
	await _take_the_box()
	game.job.runner.tick(game.job.runner.def.found_out_after_s)
	assert_eq(game.police.dispatcher.state(), &"pursuit", "they are told of the robbery")
	assert_true(game.police_description().get("unseen", false), "and not who did it")
	game.police.dispatcher.stand_down()
	assert_false(game.police_description().has("unseen"))


func test_going_down_wakes_the_player_at_home_without_the_car():
	_plan()
	_blindfold()
	await _stand(_office(Vector3(0.0, 0.0, -14.0)))
	game.player.foot.damage(1000.0)
	assert_eq(game.player.state.mode, PlayerState.Mode.DOWN)
	await wait_physics_frames(roundi(Game.WAKE_AFTER_S * 60.0) + 10)
	assert_eq(game.player.state.mode, PlayerState.Mode.ON_FOOT)
	assert_lt(game.player.state.location().distance_to(game.hideout.station_position(&"bed")), 2.0)
	assert_eq(game.player.foot.hp, 100.0)
	assert_null(game.player.car)
	assert_true(game.hideout.garage.is_impounded("saloon"))
	assert_true(game.slip.visible)
	assert_eq(game.job.guards.size(), 0)
	assert_eq(game.job.runner.state(), &"brief", "it can be tried again")
	assert_true(game.hideout.dealer.owns(&"p9_service"), "never left with no gun")
	game.slip.close()
	await wait_physics_frames(3)
	assert_eq(game.phone.call_id(), "dock_office_lost")
	# With no money for the fee, on credit.
	game.hideout.wallet.cash = 100
	game.hideout.use_station(&"garage")
	game.hideout.panel(&"garage").button_for(&"saloon").pressed.emit()
	assert_not_null(game.player.car)
	assert_eq(game.hideout.wallet.owed, 1400)
	assert_same(game.player.car.damage, game.hideout.garage.damage_of("saloon"))


func test_being_caught_is_the_same_as_going_down():
	game.police.caught.emit()
	assert_eq(game.player.state.mode, PlayerState.Mode.DOWN)
	assert_eq(game.street_hud.notice(), "The police have you.")
	await wait_physics_frames(roundi(Game.WAKE_AFTER_S * 60.0) + 10)
	assert_eq(game.player.state.mode, PlayerState.Mode.ON_FOOT)
	assert_true(game.hideout.garage.is_impounded("saloon"))


func test_changing_into_the_second_car_unseen_makes_the_player_somebody_else():
	_plan([], 1)
	assert_not_null(game.job.second_car)
	await _stand(game.job.second_car.global_position + Vector3(2.0, 0.0, 0.0))
	game.police.dispatcher.report_sighting(_office(Vector3.ZERO), {})
	await wait_physics_frames(roundi(Dispatcher.LOST_SIGHT_TIME * 60.0) + 10)
	assert_eq(game.police.dispatcher.state(), &"search")
	assert_true(game.player.state.enter_car(game.job.second_car))
	assert_true(game.police_description().get("clean", false))
	game.player.state.exit_car()
	assert_false(game.police_description().has("clean"), "and only while in it")


func test_story_survives_a_save():
	var story := Story.new()
	story.heard("dock_office")
	story.write_to(game.save)
	var again := Story.from_save(game.save)
	assert_true(again.has_heard("dock_office"))
	assert_eq(again.next_call(0), "")
	assert_eq(again.next_call(1), "dock_office_done")
	again.went_down()
	assert_eq(again.next_call(0), "dock_office_lost")
	again.heard("dock_office_lost")
	assert_eq(again.next_call(0), "")
