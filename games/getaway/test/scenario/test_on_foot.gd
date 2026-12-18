extends GutTest
## The player out of the car: walking, cover, shooting, shooting from the car, and being thrown out of a wreck
## with the police after them. Everything runs in a real physics world on a flat plane.

const SALOON := "res://scenes/car_saloon.tscn"
const KMH := 1.0 / 3.6
const CAR_DESC := {"model": "sedan", "colour": "red"}
const ACTIONS: Array[StringName] = [
	&"throttle", &"brake", &"steer_left", &"steer_right", &"enter_exit", &"look", &"fire", &"reload", &"sprint",
	&"cover", &"next_weapon", &"move_forward", &"move_back",
]


## Something to shoot at: a post with hit points.
class Dummy:
	extends StaticBody3D

	var health := Health.new()
	var hp: float:
		get:
			return health.hp

	func damage(amount: float, source: Variant = null) -> void:
		health.damage(amount, source)


var clock: Clock.ManualClock


func before_each():
	clock = Clock.ManualClock.new()
	_add_box("TestPlane", Vector3(4000.0, 2.0, 4000.0), Vector3(0.0, -1.0, 0.0))


func after_each():
	for action in ACTIONS:
		Input.action_release(action)


func _add_box(box_name: String, size: Vector3, at: Vector3, body: StaticBody3D = null) -> StaticBody3D:
	if body == null:
		body = StaticBody3D.new()
	body.name = box_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _space() -> PhysicsDirectSpaceState3D:
	return get_tree().root.get_world_3d().direct_space_state


## A controller with no Harbor: the player starts in the saloon at `at`, facing -Z, or on foot beside it.
func _controller(in_car := true, at := Vector3.ZERO) -> PlayerController:
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	controller.start_in_car = in_car
	controller.position = at
	add_child_autofree(controller)
	controller.arms.setup(clock, Rng.new(3), null)
	return controller


## A controller with the player on foot at `at` and no car anywhere.
func _on_foot(at := Vector3.ZERO) -> PlayerController:
	var controller := PlayerController.new()
	controller.position = at
	add_child_autofree(controller)
	controller.arms.setup(clock, Rng.new(3), null)
	return controller


func _dispatcher() -> Dispatcher:
	var graph := RoadGraph.new()
	for i in 3:
		graph.add_node(Vector3(i * 100.0, 0.0, 0.0))
	graph.add_edge(0, 1, "street", 2, 9.0)
	graph.add_edge(1, 2, "street", 2, 9.0)
	return Dispatcher.new(clock, Rng.new(7), graph, HeatState.new(), HabitMemory.new(), "harbor")


## A gun with no spread, so a shot goes where it is pointed.
func _straight_gun(damage := 25.0) -> Weapon:
	var spec := WeaponSpec.new()
	spec.id = &"test_gun"
	spec.damage = damage
	spec.rpm = 600.0
	spec.mag = 12
	spec.reload_s = 1.0
	spec.noise_m = 80.0
	return Weapon.new(spec)


# --- cover ---


func test_cover_snaps_within_1_5m():
	_add_box("Wall", Vector3(6.0, 3.0, 0.4), Vector3(0.0, 1.5, -1.4))
	await _ticks(2)
	var cover := Cover.new()
	assert_true(cover.snap(_space(), Vector3.ZERO), "the wall's face is 1.2 m away")
	assert_true(cover.active)
	assert_almost_eq(cover.normal, Vector3.BACK, Vector3.ONE * 0.01, "the cover's face looks back at the player")
	assert_almost_eq(cover.anchor.z, -1.2 + Cover.STAND_OFF, 0.02, "the player is put against it")

	var far := Cover.new()
	assert_false(far.snap(_space(), Vector3(0.0, 0.0, 0.8)), "2 m away is out of reach")
	assert_false(far.active)


func test_cover_takes_the_nearest_face_and_ignores_people():
	_add_box("Wall", Vector3(6.0, 3.0, 0.4), Vector3(0.0, 1.5, -1.4))
	_add_box("Crate", Vector3(1.0, 1.0, 1.0), Vector3(1.2, 0.5, 0.0))
	var walker := Pedestrian.new()
	walker.position = Vector3(-0.6, 0.0, 0.0)
	add_child_autofree(walker)
	await _ticks(2)
	var cover := Cover.new()
	assert_true(cover.snap(_space(), Vector3.ZERO))
	assert_almost_eq(cover.normal, Vector3.LEFT, Vector3.ONE * 0.01, "the crate's face, 0.7 m off, is nearer than the wall")


func test_cover_peeks_round_an_edge_but_not_through_a_long_wall():
	# The wall runs from x = -6 to x = 0.5: its right end is half a metre to the player's right.
	_add_box("Wall", Vector3(6.5, 3.0, 0.4), Vector3(-2.75, 1.5, -1.0))
	await _ticks(2)
	var cover := Cover.new()
	assert_true(cover.snap(_space(), Vector3.ZERO))
	assert_false(cover.low, "the wall is taller than the player")
	assert_eq(cover.fire_origin().x, cover.blind_fire_origin().x, "hidden, a shot is blind fire")

	assert_false(cover.peek(Cover.LEFT), "the wall goes on to the left")
	assert_false(cover.peek(Cover.OVER), "and it is too tall to look over")
	assert_false(cover.peeking)
	assert_true(cover.peek(Cover.RIGHT), "its end is within reach on the right")
	assert_true(cover.peeking)
	assert_gt(cover.stand_position().x, 0.5, "peeking steps the player out past the end")
	assert_gt(cover.fire_origin().x, 0.5)
	cover.hide()
	assert_false(cover.peeking)
	assert_almost_eq(cover.stand_position(), cover.anchor, Vector3.ONE * 0.001)


func test_low_cover_is_peeked_over():
	_add_box("Barrier", Vector3(8.0, 1.0, 0.4), Vector3(0.0, 0.5, -1.0))
	await _ticks(2)
	var cover := Cover.new()
	assert_true(cover.snap(_space(), Vector3.ZERO))
	assert_true(cover.low)
	assert_true(cover.peek(Cover.OVER))
	assert_almost_eq(cover.stand_position(), cover.anchor, Vector3.ONE * 0.001, "looking over, the player stays put")
	assert_gt(cover.fire_origin().y, 1.0, "the gun clears the top")


func test_blind_fire_spreads_2_5_times_wider():
	_add_box("Barrier", Vector3(8.0, 1.0, 0.4), Vector3(0.0, 0.5, -1.0))
	await _ticks(2)
	var cover := Cover.new()
	assert_eq(cover.blind_fire_spread_mult, 2.5)
	assert_eq(cover.spread_mult(), 1.0, "out of cover a gun has its own spread")
	cover.snap(_space(), Vector3.ZERO)
	assert_eq(cover.spread_mult(), 2.5, "fired from hiding")
	cover.peek(Cover.OVER)
	assert_eq(cover.spread_mult(), 1.0, "aimed from a peek")
	cover.leave()
	assert_false(cover.active)
	assert_eq(cover.spread_mult(), 1.0)


func test_spread_multiplier_widens_the_cone():
	var gun := _straight_gun()
	gun.spec.spread_deg = 2.0
	var widest := 0.0
	var widest_blind := 0.0
	var rng := Rng.new(11)
	for i in 200:
		widest = maxf(widest, Vector3.FORWARD.angle_to(Ballistics.shot_directions(Vector3.FORWARD, gun, rng)[0]))
		widest_blind = maxf(widest_blind, Vector3.FORWARD.angle_to(Ballistics.shot_directions(Vector3.FORWARD, gun, rng, 2.5)[0]))
	assert_between(rad_to_deg(widest), 1.5, 2.001)
	assert_between(rad_to_deg(widest_blind), 3.75, 5.001)


func test_the_cover_key_puts_the_player_in_cover_and_moving_away_leaves_it():
	var controller := _on_foot()
	_add_box("Wall", Vector3(6.0, 3.0, 0.4), Vector3(0.0, 1.5, -1.4))
	await _ticks(20)
	await _tap(&"cover")
	await _ticks(2)
	assert_true(controller.foot.cover.active)
	assert_gt(controller.foot.global_position.z, -0.6, "the body moves to the cover, it does not jump there")
	await _ticks(10)
	assert_almost_eq(controller.foot.global_position.z, -1.2 + Cover.STAND_OFF, 0.05)
	# The camera looks along -Z at the start, so "back" walks away from the wall.
	Input.action_press(&"brake")
	await _ticks(30)
	assert_false(controller.foot.cover.active, "walking away from the cover leaves it")
	assert_gt(controller.foot.global_position.z, 0.0)


func test_cover_that_goes_away_is_left():
	var controller := _on_foot()
	var crate := _add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(0.0, 0.5, -1.4))
	await _ticks(20)
	assert_true(controller.foot.take_cover())
	await _ticks(3)
	assert_true(controller.foot.cover.active)
	crate.free()
	await _ticks(3)
	assert_false(controller.foot.cover.active)


# --- walking ---


func test_walks_where_the_camera_looks_and_sprints_faster():
	var controller := _on_foot()
	await _ticks(20)
	assert_almost_eq(controller.foot.global_position.y, 0.0, 0.05, "standing on the ground")
	Input.action_press(&"throttle")
	await _ticks(60)
	var walk_speed := controller.foot.velocity.length()
	assert_almost_eq(walk_speed, PlayerFoot.WALK_SPEED, 0.2)
	assert_lt(controller.foot.global_position.z, -1.0, "forward is the way the camera looks")
	assert_almost_eq(controller.state.position, controller.foot.global_position, Vector3.ONE * 0.01, "the state knows where they are")
	Input.action_press(&"sprint")
	await _ticks(60)
	assert_almost_eq(controller.foot.velocity.length(), PlayerFoot.SPRINT_SPEED, 0.2)
	assert_true(controller.foot.is_sprinting())
	Input.action_press(&"look")
	await _ticks(60)
	assert_true(controller.foot.is_aiming())
	assert_false(controller.foot.is_sprinting(), "aiming and sprinting don't go together")
	assert_almost_eq(controller.foot.velocity.length(), PlayerFoot.AIM_SPEED, 0.2)
	assert_true(controller.camera_rig.aiming, "the camera comes in over the shoulder")


func test_walls_stop_the_player():
	var controller := _on_foot()
	_add_box("Wall", Vector3(6.0, 3.0, 0.4), Vector3(0.0, 1.5, -3.0))
	Input.action_press(&"throttle")
	await _ticks(180)
	assert_gt(controller.foot.global_position.z, -2.8 + PlayerState.BODY_RADIUS - 0.05)


func test_the_camera_stays_where_it_is_pointed_on_foot():
	var controller := _on_foot()
	await _ticks(5)
	assert_true(controller.camera_rig.on_foot)
	controller.camera_rig.add_look(1.0, 0.0)
	for i in 40:
		controller.camera_rig.advance(0.1)
	assert_almost_eq(controller.camera_rig.look_yaw, 1.0, 0.001, "the view does not swing back behind someone on foot")


# --- the figure ---


func test_the_figure_shows_how_the_body_is_moving():
	var controller := _on_foot()
	var figure: Humanoid = controller.foot.get_node("Figure")
	await _ticks(20)
	assert_eq(figure.current_pose(), &"armed", "standing, gun in hand")
	Input.action_press(&"throttle")
	await _ticks(40)
	assert_eq(figure.current_pose(), &"run")
	Input.action_press(&"sprint")
	await _ticks(40)
	assert_eq(figure.current_pose(), &"sprint")
	Input.action_release(&"sprint")
	Input.action_press(&"look")
	await _ticks(40)
	assert_eq(figure.current_pose(), &"walk", "aiming on the move is a walk")
	Input.action_release(&"throttle")
	await _ticks(30)
	assert_eq(figure.current_pose(), &"aim", "aiming, standing still")
	Input.action_release(&"look")
	await _ticks(5)
	assert_eq(figure.current_pose(), &"armed")


func test_the_figure_crouches_behind_low_cover_and_comes_up_to_aim():
	var controller := _on_foot()
	var figure: Humanoid = controller.foot.get_node("Figure")
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(0.0, 0.5, -1.4))
	await _ticks(20)
	assert_true(controller.foot.take_cover())
	await _ticks(3)
	assert_eq(figure.current_pose(), &"crouch")
	Input.action_press(&"look")
	await _ticks(5)
	assert_eq(figure.current_pose(), &"aim", "up over the crate to aim")
	Input.action_release(&"look")
	await _ticks(5)
	assert_eq(figure.current_pose(), &"crouch")


func test_the_figure_stands_behind_high_cover():
	var controller := _on_foot()
	var figure: Humanoid = controller.foot.get_node("Figure")
	_add_box("Wall", Vector3(6.0, 3.0, 0.4), Vector3(0.0, 1.5, -1.4))
	await _ticks(20)
	assert_true(controller.foot.take_cover())
	await _ticks(3)
	assert_eq(figure.current_pose(), &"armed", "a wall is tall enough to stand behind")


func test_the_figure_is_dazed_by_a_stun_and_falls_when_the_player_goes_down():
	var controller := _on_foot()
	var figure: Humanoid = controller.foot.get_node("Figure")
	await _ticks(5)
	controller.foot.stun(0.5)
	await _ticks(3)
	assert_eq(figure.current_pose(), &"dazed")
	await _ticks(40)
	assert_eq(figure.current_pose(), &"armed")
	controller.foot.damage(200.0, null)
	await _ticks(3)
	assert_eq(figure.current_pose(), &"down")
	controller.state.get_up(Vector3(5.0, 0.0, 5.0))
	await _ticks(3)
	assert_eq(figure.current_pose(), &"armed", "back on their feet")


func test_the_figure_fires_when_the_gun_does():
	var controller := _on_foot()
	var figure: Humanoid = controller.foot.get_node("Figure")
	await _ticks(5)
	if not figure.has_model():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	assert_true(controller.arms.fire_on_foot())
	assert_eq(figure.current_act(), &"fire")


# --- health on the body ---


func test_the_body_takes_damage_and_goes_down_at_zero():
	var controller := _on_foot()
	await _ticks(5)
	var foot := controller.foot
	assert_eq(foot.hp, 100.0)
	foot.damage(30.0, null)
	assert_eq(foot.hp, 70.0, "a blast reads hp on the body it damaged")
	foot.damage(200.0, null)
	assert_eq(controller.state.mode, PlayerState.Mode.DOWN)
	assert_true(is_instance_valid(foot), "going down frees nothing")
	Input.action_press(&"throttle")
	await _ticks(30)
	assert_almost_eq(foot.velocity.length(), 0.0, 0.01, "someone who is down does not walk")
	controller.state.get_up(Vector3(5.0, 0.0, 5.0))
	assert_eq(foot.hp, 100.0, "back on their feet with full health")
	assert_almost_eq(foot.global_position, Vector3(5.0, 0.0, 5.0), Vector3.ONE * 0.05)


func test_a_frag_wounds_the_player_through_the_body():
	var controller := _on_foot()
	await _ticks(5)
	var frag: Throwable = load("res://scenes/throwables/frag.tscn").instantiate()
	frag.position = controller.foot.global_position + Vector3(2.0, 0.3, 0.0)
	add_child_autofree(frag)
	frag.arm(Throwable.Context.new(clock, null, null, "harbor"))
	await _ticks(2)
	frag.detonate()
	assert_lt(controller.foot.hp, 100.0)
	assert_gt(controller.foot.hp, 0.0)


func test_a_stunned_player_cannot_move_or_fire():
	var controller := _on_foot()
	await _ticks(5)
	controller.foot.stun(1.0)
	assert_true(controller.foot.is_stunned())
	Input.action_press(&"throttle")
	Input.action_press(&"fire")
	await _ticks(30)
	assert_almost_eq(controller.foot.velocity.length(), 0.0, 0.01)
	assert_eq(controller.arms.current.ammo_in_mag, controller.arms.current.effective().mag)
	await _ticks(45)
	assert_false(controller.foot.is_stunned(), "it wears off")


# --- shooting ---


func test_starts_with_the_starting_pistol_and_a_dealer_supplies_the_loadout():
	var controller := _on_foot()
	assert_eq(controller.arms.current.spec.id, &"p9_service", "with no dealer, the gun a new game starts with")
	var dealer := Dealer.new()
	dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"vx_smg")))
	dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"breacher12")))
	controller.arms.setup(clock, Rng.new(3), dealer)
	assert_eq(controller.arms.current.spec.id, &"vx_smg")
	controller.arms.next_weapon()
	assert_eq(controller.arms.current.spec.id, &"breacher12")
	controller.arms.next_weapon()
	assert_eq(controller.arms.current.spec.id, &"vx_smg", "round to the first again")
	dealer.weapons.clear()
	assert_null(controller.arms.current, "a dealer left with no guns leaves the player unarmed")
	assert_false(controller.arms.shoot(Vector3.UP, Vector3.FORWARD))


func test_a_shot_damages_what_it_hits_and_reports_gunfire():
	var controller := _on_foot()
	var dummy: Dummy = _add_box("Dummy", Vector3(0.6, 1.8, 0.6), Vector3(0.0, 0.9, -10.0), Dummy.new())
	await _ticks(3)
	var arms := controller.arms
	arms.weapons = [_straight_gun(25.0)] as Array[Weapon]
	watch_signals(arms)
	assert_true(arms.shoot(Vector3(0.0, 1.2, 0.0), Vector3.FORWARD))
	assert_eq(dummy.hp, 75.0)
	assert_eq(arms.current.ammo_in_mag, 11)
	assert_signal_emitted_with_parameters(arms, "gunfire", [Vector3(0.0, 1.2, 0.0), 80.0])
	assert_false(arms.shoot(Vector3(0.0, 1.2, 0.0), Vector3.FORWARD), "the gun is not ready again in the same instant")
	assert_eq(dummy.hp, 75.0)


func test_a_shot_does_not_hit_the_shooter():
	var controller := _on_foot()
	await _ticks(5)
	controller.arms.weapons = [_straight_gun()] as Array[Weapon]
	# From behind the player's own back, straight through where they stand.
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 2.0), Vector3.FORWARD))
	assert_eq(controller.foot.hp, 100.0)


func test_a_shot_knocks_a_pedestrian_down_and_raises_heat():
	var controller := _on_foot()
	var walker := Pedestrian.new()
	walker.position = Vector3(0.0, 0.0, -8.0)
	add_child_autofree(walker)
	await _ticks(3)
	var heat := HeatState.new()
	controller.arms.heat = heat
	controller.arms.district = "harbor"
	controller.arms.weapons = [_straight_gun()] as Array[Weapon]
	assert_eq(Ballistics.material_of(walker), Ballistics.FLESH)
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3.FORWARD))
	assert_true(walker.is_down())
	assert_eq(heat.get_heat("harbor"), HeatState.EVENT_HEAT[&"shots_fired"] + HeatState.EVENT_HEAT[&"wounded"])
	clock.advance(0.2)
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3.RIGHT))
	assert_eq(
		heat.get_heat("harbor"),
		HeatState.EVENT_HEAT[&"shots_fired"] + HeatState.EVENT_HEAT[&"wounded"],
		"the shots of one fight count once",
	)


func test_a_shotgun_blast_on_a_pedestrian_is_one_wounding():
	var controller := _on_foot()
	var walker := Pedestrian.new()
	walker.position = Vector3(0.0, 0.0, -1.5)
	add_child_autofree(walker)
	await _ticks(3)
	var heat := HeatState.new()
	controller.arms.heat = heat
	controller.arms.district = "harbor"
	controller.arms.weapons = [Weapon.new(Dealer.weapon_spec(&"breacher12"))] as Array[Weapon]
	var shots: float = HeatState.EVENT_HEAT[&"shots_fired"]
	var wounded: float = HeatState.EVENT_HEAT[&"wounded"]
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3.FORWARD))
	assert_true(walker.is_down())
	assert_eq(heat.get_heat("harbor"), shots + wounded, "eight pellets in one person is one wounding")
	assert_true(walker.stays_down(), "point blank, most of the pellets land")

	clock.advance(1.0)
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3(0.0, -0.4, -1.0)))
	assert_eq(heat.get_heat("harbor"), shots + wounded, "shooting someone already down adds nothing")
	for i in roundi((Pedestrian.DOWN_SECONDS + Pedestrian.RISE_SECONDS + 1.0) * 60):
		await get_tree().physics_frame
	assert_true(walker.is_down(), "it does not get up")


func test_a_pedestrian_grazed_by_one_round_gets_up_again():
	var walker := Pedestrian.new()
	add_child_autofree(walker)
	assert_true(walker.hit_by_gunfire(Vector3.FORWARD, 20.0))
	assert_false(walker.hit_by_gunfire(Vector3.FORWARD, 0.0), "already down")
	assert_false(walker.stays_down())
	for i in roundi((Pedestrian.DOWN_SECONDS + Pedestrian.RISE_SECONDS + 0.5) * 60):
		await get_tree().physics_frame
	assert_false(walker.is_down())


func test_pellets_on_one_target_raise_heat_once():
	var controller := _on_foot()
	var dummy: Dummy = _add_box("Dummy", Vector3(3.0, 3.0, 0.6), Vector3(0.0, 1.5, -2.0), Dummy.new())
	await _ticks(3)
	var heat := HeatState.new()
	controller.arms.heat = heat
	controller.arms.district = "harbor"
	controller.arms.weapons = [Weapon.new(Dealer.weapon_spec(&"breacher12"))] as Array[Weapon]
	var shots: float = HeatState.EVENT_HEAT[&"shots_fired"]
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3.FORWARD))
	assert_eq(dummy.hp, 0.0, "eight pellets of 13")
	assert_eq(heat.get_heat("harbor"), shots + HeatState.EVENT_HEAT[&"killed"], "one killing, not eight woundings")
	clock.advance(1.0)
	assert_true(controller.arms.shoot(Vector3(0.0, 1.0, 0.0), Vector3.FORWARD))
	assert_eq(heat.get_heat("harbor"), shots + HeatState.EVENT_HEAT[&"killed"], "the dead take no more")


func test_a_shot_breaks_a_breakable():
	var controller := _on_foot()
	var crate: Breakable = load("res://scenes/breakables/crate.tscn").instantiate()
	crate.position = Vector3(0.0, 0.0, -6.0)
	add_child_autofree(crate)
	await _ticks(3)
	controller.arms.weapons = [_straight_gun(40.0)] as Array[Weapon]
	assert_true(controller.arms.shoot(Vector3(0.0, 0.4, 0.0), Vector3.FORWARD))
	assert_true(crate.is_broken())


func test_recoil_kicks_the_view_up():
	var controller := _on_foot()
	await _ticks(5)
	var gun := _straight_gun()
	gun.spec.recoil_pattern = PackedVector2Array([Vector2(1.0, 2.0)])
	controller.arms.weapons = [gun] as Array[Weapon]
	var yaw := controller.camera_rig.look_yaw
	var pitch := controller.camera_rig.look_pitch
	assert_true(controller.arms.shoot(Vector3(0.0, 1.2, 0.0), Vector3.FORWARD))
	assert_almost_eq(controller.camera_rig.look_pitch - pitch, deg_to_rad(2.0), 0.0001, "up")
	assert_almost_eq(controller.camera_rig.look_yaw - yaw, -deg_to_rad(1.0), 0.0001, "and to the right")


func test_holding_fire_on_foot_shoots_and_reload_refills():
	var controller := _on_foot()
	var dummy: Dummy = _add_box("Dummy", Vector3(3.0, 3.0, 0.6), Vector3(0.0, 1.5, -10.0), Dummy.new())
	await _ticks(10)
	var gun := _straight_gun(10.0)
	controller.arms.weapons = [gun] as Array[Weapon]
	Input.action_press(&"look")
	Input.action_press(&"fire")
	for i in 30:
		clock.advance(1.0 / 60.0)
		await get_tree().physics_frame
	Input.action_release(&"fire")
	assert_between(gun.ammo_in_mag, 6, 8, "600 rpm for half a second is five shots, give or take a frame")
	assert_lt(dummy.hp, 100.0, "aimed down the middle of the view, the shots land on what is in front")
	await _tap(&"reload")
	await _ticks(2)
	assert_true(gun.is_reloading(clock))
	clock.advance(1.1)
	await _ticks(2)
	assert_eq(gun.ammo_in_mag, 12)


# --- from the car ---


func test_car_fire_blocked_above_25kmh():
	var controller := _controller()
	await _ticks(30)
	var car := controller.car
	var arms := controller.arms
	arms.weapons = [_straight_gun()] as Array[Weapon]
	var out_of_the_window := car.global_basis.x

	car.linear_velocity = -car.global_basis.z * 30.0 * KMH
	assert_false(PlayerArms.can_fire_from_car(car, out_of_the_window))
	assert_false(arms.fire_from_car(car, out_of_the_window), "too fast to shoot at 30 km/h")
	assert_eq(arms.current.ammo_in_mag, 12, "and no round is used")

	car.linear_velocity = -car.global_basis.z * 20.0 * KMH
	assert_true(arms.fire_from_car(car, out_of_the_window), "slow enough at 20 km/h")
	assert_eq(arms.current.ammo_in_mag, 11)


func test_car_fire_goes_out_of_the_side_windows_only():
	var controller := _controller()
	await _ticks(30)
	var car := controller.car
	var forward := -car.global_basis.z
	var right := car.global_basis.x
	assert_false(PlayerArms.can_fire_from_car(car, forward), "not through the windscreen")
	assert_false(PlayerArms.can_fire_from_car(car, -forward), "nor the rear window")
	assert_true(PlayerArms.can_fire_from_car(car, right))
	assert_true(PlayerArms.can_fire_from_car(car, -right))
	assert_true(PlayerArms.can_fire_from_car(car, (right + forward * 0.5).normalized()), "forward of square, still the side window")
	assert_false(PlayerArms.can_fire_from_car(car, (right * 0.5 + forward).normalized()))


func test_a_shot_from_the_car_leaves_by_the_window_and_spares_the_car():
	var controller := _controller()
	var dummy: Dummy = _add_box("Dummy", Vector3(0.6, 3.0, 3.0), Vector3(8.0, 1.5, 0.0), Dummy.new())
	await _ticks(30)
	controller.arms.weapons = [_straight_gun(25.0)] as Array[Weapon]
	Input.action_press(&"fire")
	await _ticks(3)
	assert_eq(controller.arms.current.ammo_in_mag, 12, "the view starts behind the car, looking ahead: no shot")
	Input.action_release(&"fire")
	assert_true(controller.arms.fire_from_car(controller.car, controller.car.global_basis.x))
	assert_eq(dummy.hp, 75.0, "the round reached what is beside the car at full strength")
	assert_true(controller.car.damage.panels.values().all(func(level: float) -> bool: return level == 0.0))


# --- thrown out, and the police ---


func test_destroyed_car_ejects_player_and_dispatch_switches_to_on_foot():
	var controller := _controller()
	var dispatcher := _dispatcher()
	controller.foot.dispatcher = dispatcher
	await _ticks(30)
	var car := controller.car
	dispatcher.report_sighting(car.global_position, CAR_DESC)
	assert_eq(dispatcher.car_description(), CAR_DESC)
	watch_signals(car)
	watch_signals(controller.state)

	car.damage.panels["front"] = 1.0
	car.check_destroyed()
	assert_signal_emit_count(car, "destroyed", 1)
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "thrown out on foot")
	assert_null(controller.state.car)
	assert_signal_emitted_with_parameters(controller.state, "ejected", [car])
	assert_eq(controller.foot.hp, 100.0 - PlayerFoot.EJECT_DAMAGE)
	assert_eq(PlayerFoot.EJECT_DAMAGE, 20.0)
	assert_gt(PlayerState.distance_to_car(car, controller.state.position), 0.3, "standing clear of the wreck")
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT, "the police are now after a person")
	assert_eq(Dispatcher.ON_FOOT, {"kind": "on foot"})
	assert_eq(dispatcher.state(), &"pursuit")
	assert_almost_eq(dispatcher.last_known_pos(), controller.state.position, Vector3.ONE * 0.01)

	await _ticks(3)
	assert_true(controller.foot.visible)
	assert_eq(controller.camera_rig.target, controller.foot)
	car.check_destroyed()
	assert_signal_emit_count(car, "destroyed", 1, "a wreck is destroyed once")
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT, "the wreck cannot be driven again")


func test_a_car_wrecked_under_a_dying_player_leaves_them_down_beside_it():
	var controller := _controller()
	await _ticks(30)
	controller.foot.health.hp = 15.0
	controller.car.damage.panels["front"] = 1.0
	controller.car.check_destroyed()
	assert_eq(controller.state.mode, PlayerState.Mode.DOWN)
	assert_eq(controller.foot.hp, 0.0)


func test_a_repaired_car_can_be_destroyed_again():
	var controller := _controller()
	await _ticks(30)
	var car := controller.car
	watch_signals(car)
	car.damage.panels["front"] = 1.0
	car.check_destroyed()
	car.damage = CarDamage.new()
	car.check_destroyed()
	car.damage.panels["front"] = 1.0
	car.check_destroyed()
	assert_signal_emit_count(car, "destroyed", 2)


func test_a_crash_that_wrecks_the_car_throws_the_player_out():
	var controller := _controller()
	await _ticks(30)
	var car := controller.car
	_add_box("Wall", Vector3(20.0, 4.0, 2.0), Vector3(0.0, 2.0, -14.0))
	# The front is nearly gone already; this crash finishes it.
	car.damage.panels["front"] = 0.9
	car.linear_velocity = Vector3.FORWARD * 70.0 * KMH
	await _ticks(90)
	assert_true(car.damage.stalled())
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	assert_eq(controller.foot.hp, 80.0)


func test_exit_mid_chase_keeps_pursuit_on_person():
	var controller := _controller()
	var dispatcher := _dispatcher()
	controller.foot.dispatcher = dispatcher
	await _ticks(30)
	dispatcher.report_sighting(controller.car.global_position, CAR_DESC)
	watch_signals(dispatcher)

	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.ON_FOOT)
	assert_eq(dispatcher.state(), &"pursuit", "getting out does not shake the police off")
	assert_signal_not_emitted(dispatcher, "state_changed")
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT)
	assert_almost_eq(dispatcher.last_known_pos(), controller.state.position, Vector3.ONE * 0.01, "they saw where the player got out")
	for unit: int in dispatcher.assignments():
		assert_almost_eq(dispatcher.assignments()[unit], controller.state.position, Vector3.ONE * 0.01, "every unit heads for the person")

	# Out of sight from here on: the search is laid round where the person was, not round the car.
	var got_out_at := controller.state.position
	for step in 12:
		dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"search")
	assert_almost_eq(dispatcher.search_area().center, got_out_at, Vector3.ONE * 0.01)
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT)


func test_getting_out_unseen_tells_the_police_nothing():
	var controller := _controller()
	var dispatcher := _dispatcher()
	controller.foot.dispatcher = dispatcher
	await _ticks(30)
	await _tap(&"enter_exit")
	assert_eq(dispatcher.state(), &"idle")
	assert_eq(dispatcher.car_description(), {})

	# In a search, the police learn they want a person, but not where the person got out.
	await _tap(&"enter_exit")
	assert_eq(controller.state.mode, PlayerState.Mode.DRIVING)
	var seen_at := Vector3(100.0, 0.0, 0.0)
	dispatcher.report_sighting(seen_at, CAR_DESC)
	for step in 12:
		dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"search")
	await _tap(&"enter_exit")
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT)
	assert_eq(dispatcher.last_known_pos(), seen_at)
