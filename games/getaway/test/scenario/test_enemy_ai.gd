extends GutTest
## Guards and police on foot: noticing the player, raising the alarm, fighting from cover, flanking, and what
## smoke, a flash and a concussion do to them. Everything runs in a real physics world on a flat plane.

const GUARD := "res://scenes/guard.tscn"
const OFFICER := "res://scenes/police/foot_officer.tscn"
const FLASH := "res://scenes/throwables/flash.tscn"
const TICK := 1.0 / 60.0


## Who the guards watch and shoot at: a body with hit points, on the people layer like the player's.
class Mark:
	extends StaticBody3D

	var health := Health.new()
	var hp: float:
		get:
			return health.hp

	func _init() -> void:
		collision_layer = Pedestrian.PEOPLE_MASK
		collision_mask = 0
		set_meta(Ballistics.MATERIAL_META, Ballistics.FLESH)
		health.max_hp = 100000.0
		health.hp = 100000.0
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.8
		shape.shape = capsule
		shape.position.y = 0.9
		add_child(shape)

	func damage(amount: float, source: Variant = null) -> void:
		health.damage(amount, source)


var clock: Clock.ManualClock
var sight: Sight
var dispatcher: Dispatcher
var _next_seed := 11


func before_each():
	clock = Clock.ManualClock.new()
	sight = Sight.new(clock, get_tree().root.get_world_3d())
	dispatcher = _dispatcher()
	_next_seed = 11
	_add_box("TestPlane", Vector3(4000.0, 2.0, 4000.0), Vector3(0.0, -1.0, 0.0))


func _add_box(box_name: String, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _dispatcher() -> Dispatcher:
	var graph := RoadGraph.new()
	for i in 3:
		graph.add_node(Vector3(i * 100.0, 0.0, 0.0))
	graph.add_edge(0, 1, "street", 2, 9.0)
	graph.add_edge(1, 2, "street", 2, 9.0)
	return Dispatcher.new(clock, Rng.new(7), graph, HeatState.new(), HabitMemory.new(), "harbor")


## Runs the world for `seconds`, the game clock in step with physics.
func _run(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		clock.advance(TICK)
		await get_tree().physics_frame


func _mark(at: Vector3) -> Mark:
	var mark := Mark.new()
	mark.position = at
	add_child_autofree(mark)
	return mark


## A guard at `at` facing -Z, watching `mark`.
func _guard(at: Vector3, mark: Node3D, scene := GUARD) -> EnemyAI:
	var guard: EnemyAI = load(scene).instantiate()
	guard.position = at
	guard.setup(clock, Rng.new(_next_seed), sight, dispatcher)
	_next_seed += 1
	guard.watch(mark)
	add_child_autofree(guard)
	return guard


## A building as the Harbor makes them: BuildingKit walls on the world and sight-blocker layers.
func _building(plot: Rect2, height: float) -> StaticBody3D:
	var batch := BuildingKit.Batch.new()
	BuildingKit.walls(batch, "brick", plot, height)
	var body := batch.build_body(1 | Sight.SIGHT_BLOCKERS_MASK)
	body.name = "Building"
	add_child_autofree(body)
	return body


func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _ray_blocked(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Cover.MASK)
	return not get_tree().root.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# --- noticing ---


func test_guard_becomes_alert_after_2s_seen():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	assert_eq(guard.state(), &"suspicious", "a guard who sees the player is suspicious at once")
	await _run(1.7)
	assert_eq(guard.state(), &"suspicious", "1.8 s seen is not yet enough")
	assert_almost_eq(guard.suspicion, 1.8, 0.1, "suspicion rises at 1.0 a second")
	await _run(0.4)
	assert_eq(guard.state(), &"alert", "alert once suspicion reaches 2.0")


func test_guard_does_not_notice_what_is_behind_it():
	var mark := _mark(Vector3(0.0, 0.0, 10.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(3.0)
	assert_eq(guard.state(), &"idle")
	assert_eq(guard.suspicion, 0.0)


func test_suspicion_fades_when_the_player_goes_out_of_sight():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(1.0)
	mark.position = Vector3(0.0, 0.0, 10.0)
	await _run(1.0)
	assert_lt(guard.suspicion, 0.8, "it fades out of sight")
	assert_gt(guard.suspicion, 0.0, "but not at once")
	await _run(2.0)
	assert_eq(guard.state(), &"idle", "and the guard settles again")


# --- the alarm ---


func test_alarm_after_3s_unless_downed():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(2.1)
	assert_eq(guard.state(), &"alert")
	await _run(2.7)
	assert_eq(dispatcher.state(), &"idle", "2.8 s after going alert the alarm is not yet raised")
	assert_signal_not_emitted(guard, "alarm_raised")
	await _run(0.4)
	assert_signal_emit_count(guard, "alarm_raised", 1)
	assert_eq(dispatcher.state(), &"pursuit", "the alarm reports a sighting to dispatch")
	assert_almost_eq(dispatcher.last_known_pos(), mark.global_position, Vector3.ONE * 0.1)
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT, "the player was seen on foot")
	assert_eq(guard.state(), &"combat", "and the guard fights")
	await _run(4.0)
	assert_signal_emit_count(guard, "alarm_raised", 1, "one alarm from one guard")


func test_downed_guard_raises_no_alarm():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(2.1)
	assert_eq(guard.state(), &"alert")
	guard.damage(1000.0, mark)
	assert_eq(guard.state(), &"down")
	await _run(5.0)
	assert_signal_not_emitted(guard, "alarm_raised")
	assert_eq(dispatcher.state(), &"idle", "a guard downed inside the 3 s never calls it in")
	assert_eq(guard.state(), &"down")


func test_alarm_brings_the_other_guards_into_the_fight():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	# Round a corner: facing away, it never sees the player itself.
	var other := _guard(Vector3(12.0, 0.0, 6.0), mark)
	other.rotation.y = PI
	watch_signals(other)
	await _run(5.3)
	assert_eq(guard.state(), &"combat")
	assert_eq(other.state(), &"combat", "a guard in earshot of the alarm joins in")
	assert_signal_not_emitted(other, "alarm_raised", "the alarm is raised once")


func test_shot_guard_fights_back_and_still_raises_the_alarm():
	var mark := _mark(Vector3(0.0, 0.0, 10.0))
	var guard := _guard(Vector3.ZERO, mark)
	guard.damage(10.0, mark)
	assert_eq(guard.state(), &"combat", "a guard who is shot knows where from")
	await _run(2.8)
	assert_eq(dispatcher.state(), &"idle")
	await _run(0.4)
	assert_eq(dispatcher.state(), &"pursuit", "the alarm still comes 3 s after it was alerted")


func test_gunfire_in_earshot_alerts_a_guard():
	var mark := _mark(Vector3(0.0, 0.0, 30.0))
	var guard := _guard(Vector3.ZERO, mark)
	guard.hear_gunfire(Vector3(0.0, 0.0, 200.0), 60.0)
	assert_eq(guard.state(), &"idle", "200 m away, a shot heard to 60 m is not heard")
	guard.hear_gunfire(Vector3(0.0, 0.0, 30.0), 60.0)
	assert_eq(guard.state(), &"alert")


func test_police_on_foot_engage_at_once_during_a_response():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	dispatcher.report_sighting(Vector3(50.0, 0.0, 0.0), {"model": "sedan"})
	var officer := _guard(Vector3.ZERO, mark, OFFICER)
	await _run(0.2)
	assert_eq(officer.state(), &"combat", "the police are already after the player")
	assert_almost_eq(dispatcher.last_known_pos(), mark.global_position, Vector3.ONE * 0.1, "and report where")
	assert_eq(dispatcher.car_description(), Dispatcher.ON_FOOT)


func test_police_on_foot_take_their_time_with_no_response_out():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var officer := _guard(Vector3.ZERO, mark, OFFICER)
	await _run(1.0)
	assert_eq(officer.state(), &"suspicious", "with nobody wanted, an officer notices like a guard")


# --- combat ---


func test_combat_guard_moves_to_cover():
	var mark := _mark(Vector3(0.0, 0.0, -20.0))
	# A low crate off to one side, between the guard and the player.
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	assert_eq(guard.state(), &"combat")
	assert_false(guard.in_cover())
	await _run(5.0)
	assert_true(guard.in_cover(), "the guard got behind something")
	assert_almost_eq(guard.global_position.x, 4.0, 1.1, "behind the crate")
	assert_gt(guard.global_position.z, -4.5, "on the side away from the player")
	assert_lt(guard.global_position.z, -3.5, "and close up against it")
	var chest := mark.global_position + Vector3.UP * 1.1
	assert_true(
		_ray_blocked(guard.global_position + Vector3.UP * Cover.PROBE_HEIGHT, chest),
		"the crate is between the crouching guard and the player"
	)
	assert_false(
		_ray_blocked(guard.cover.anchor + Vector3.UP * Cover.HEAD_HEIGHT, chest),
		"and the guard can see the player over it"
	)


func test_guard_in_cover_fires_at_the_player():
	var mark := _mark(Vector3(0.0, 0.0, -20.0))
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(0.1)
	guard.engage(mark.global_position)
	await _run(12.0)
	assert_true(guard.in_cover())
	assert_signal_emitted(guard, "gunfire")
	assert_lt(mark.hp, 100000.0, "some of the shots land")
	assert_eq(guard.hp, 100.0, "and none of them hit the guard's own cover and come back")


func test_guard_with_no_cover_fights_in_the_open():
	var mark := _mark(Vector3(0.0, 0.0, -15.0))
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(0.1)
	guard.engage(mark.global_position)
	await _run(4.0)
	assert_false(guard.in_cover())
	assert_signal_emitted(guard, "gunfire")


func test_guard_never_takes_cover_with_a_building_between_it_and_the_player():
	var mark := _mark(Vector3(0.0, 0.0, -30.0))
	# The crate would be cover, but from behind it a building stands in the line to the player.
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	_building(Rect2(1.0, -16.0, 19.0, 4.0), 6.0)
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(0.1)
	assert_true(guard.sees_target(), "from where it stands the guard sees the player past the building")
	guard.engage(mark.global_position)
	await _run(6.0)
	assert_false(guard.in_cover(), "cover with no line to the player is not taken")
	assert_lt(guard.global_position.length(), 1.0, "it fights from where it has a shot")
	assert_signal_emitted(guard, "gunfire")


func test_guard_never_fires_into_a_building():
	var mark := _mark(Vector3(0.0, 0.0, -30.0))
	_building(Rect2(-10.0, -16.0, 20.0, 4.0), 6.0)
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(0.1)
	assert_false(guard.sees_target(), "the building hides the player")
	# Told where the player is: it knows, but the wall is in the way.
	guard.engage(mark.global_position)
	await _run(4.0)
	assert_signal_not_emitted(guard, "gunfire", "no shots at a player behind a building")


func test_guard_holds_fire_when_the_player_goes_behind_a_building():
	var mark := _mark(Vector3(0.0, 0.0, -30.0))
	_building(Rect2(4.0, -16.0, 20.0, 4.0), 6.0)
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	await _run(2.0)
	# The player steps behind the building's corner. For SUPPRESS_MEMORY_S the guard still fires at where they
	# were, which it can see; it never fires at the wall they are behind.
	mark.position = Vector3(14.0, 0.0, -30.0)
	await _run(EnemyAI.SUPPRESS_MEMORY_S + 0.5)
	watch_signals(guard)
	await _run(2.0)
	assert_signal_not_emitted(guard, "gunfire")


func test_separate_fights_share_out_roles_separately():
	var mark := _mark(Vector3(0.0, 0.0, -300.0))
	var near: Array[EnemyAI] = []
	for i in 3:
		near.append(_guard(Vector3(i * 3.0, 0.0, 0.0), mark))
	var far := _guard(Vector3(150.0, 0.0, 0.0), mark)
	await _run(0.1)
	for guard in near:
		guard.engage(Vector3(0.0, 0.0, -20.0))
	far.engage(Vector3(150.0, 0.0, -20.0))
	await _run(0.1)
	assert_eq(near[0].role, &"suppress")
	assert_eq(near[1].role, &"flank")
	assert_eq(near[2].role, &"suppress")
	assert_eq(far.role, &"suppress", "one alone, 150 m from the others, has nobody to flank for")


func test_two_guards_one_flanks():
	var mark := _mark(Vector3(0.0, 0.0, -25.0))
	var first := _guard(Vector3(-2.0, 0.0, 0.0), mark)
	var second := _guard(Vector3(2.0, 0.0, 0.0), mark)
	await _run(0.1)
	first.engage(mark.global_position)
	second.engage(mark.global_position)
	await _run(0.1)
	assert_true(
		(first.role == &"flank" and second.role == &"suppress") or (first.role == &"suppress" and second.role == &"flank"),
		"one flanks and one suppresses: %s, %s" % [first.role, second.role]
	)
	var flanker := first if first.role == &"flank" else second
	var suppressor := second if flanker == first else first
	watch_signals(flanker)
	watch_signals(suppressor)
	var flank_start := flanker.global_position
	var front_start := suppressor.global_position

	await _run(3.0)
	assert_signal_emitted(suppressor, "gunfire", "one keeps the player's head down")
	assert_signal_not_emitted(flanker, "gunfire", "while the other is on the move")
	assert_gt(flanker.global_position.distance_to(flank_start), 6.0, "the flanker is running")
	assert_lt(suppressor.global_position.distance_to(front_start), 3.0, "the suppressor holds its ground")

	await _run(6.0)
	var from_flank := _level(flanker.global_position - mark.global_position)
	var from_front := _level(suppressor.global_position - mark.global_position)
	assert_gt(rad_to_deg(from_flank.angle_to(from_front)), 45.0, "the flanker comes at the player from the side")
	assert_lt(from_flank.length(), 16.0, "and from close")
	assert_eq(flanker.role, &"flank")
	assert_eq(suppressor.role, &"suppress")


func test_flanker_goes_round_a_wall_along_the_navmesh():
	# A corner of two walls that a straight run at the flank ends up stuck in.
	var nav_group := &"test_enemy_nav_source"
	get_node("TestPlane").add_to_group(nav_group)
	_add_box("WallAcross", Vector3(22.0, 3.0, 0.5), Vector3(1.0, 1.5, -12.0)).add_to_group(nav_group)
	_add_box("WallAlong", Vector3(0.5, 3.0, 12.0), Vector3(12.0, 1.5, -6.0)).add_to_group(nav_group)
	var region := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.agent_radius = 0.5
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	mesh.geometry_source_group_name = nav_group
	mesh.filter_baking_aabb = AABB(Vector3(-40.0, -1.0, -40.0), Vector3(80.0, 4.0, 80.0))
	region.navigation_mesh = mesh
	add_child_autofree(region)
	region.bake_navigation_mesh(false)
	assert_gt(mesh.get_polygon_count(), 0, "the test's navmesh baked")
	await _run(0.1)

	var mark := _mark(Vector3(0.0, 0.0, -25.0))
	var first := _guard(Vector3(-2.0, 0.0, 0.0), mark)
	var second := _guard(Vector3(2.0, 0.0, 0.0), mark)
	await _run(0.1)
	first.engage(mark.global_position)
	second.engage(mark.global_position)
	await _run(0.1)
	var flanker := first if first.role == &"flank" else second
	await _run(11.0)
	assert_lt(flanker.global_position.z, -13.0, "the flanker found the way round the walls")
	assert_lt(_level(flanker.global_position - mark.global_position).length(), 16.0, "and closed on the player")


func test_last_guard_standing_stops_flanking():
	var mark := _mark(Vector3(0.0, 0.0, -25.0))
	var first := _guard(Vector3(-2.0, 0.0, 0.0), mark)
	var second := _guard(Vector3(2.0, 0.0, 0.0), mark)
	await _run(0.1)
	first.engage(mark.global_position)
	second.engage(mark.global_position)
	await _run(0.1)
	var flanker := first if first.role == &"flank" else second
	var suppressor := second if flanker == first else first
	suppressor.damage(1000.0, mark)
	await _run(0.1)
	assert_eq(flanker.role, &"suppress", "with nobody to cover it, the flanker fights where it is")


# --- smoke, flash, concussion ---


func test_smoke_breaks_guard_sight():
	var mark := _mark(Vector3(0.0, 0.0, -20.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(1.0)
	assert_true(guard.sees_target())
	sight.register_smoke(Vector3(0.0, 1.0, -10.0), 4.0, clock.now() + 5.0)
	await _run(0.1)
	assert_false(guard.sees_target(), "smoke between them hides the player")
	var seen_for := guard.suspicion
	await _run(3.0)
	assert_lt(guard.suspicion, seen_for, "suspicion stops rising")
	assert_ne(guard.state(), &"alert")
	await _run(2.5)
	assert_true(guard.sees_target(), "once the smoke clears the guard sees again")


func test_smoke_makes_a_fighting_guard_hold_fire():
	var mark := _mark(Vector3(0.0, 0.0, -15.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	sight.register_smoke(Vector3(0.0, 1.0, -8.0), 4.0, clock.now() + 60.0)
	# It fires for a moment at where the player was, then has nothing to shoot at.
	await _run(EnemyAI.SUPPRESS_MEMORY_S + 1.0)
	watch_signals(guard)
	await _run(3.0)
	assert_signal_not_emitted(guard, "gunfire", "a guard who cannot see the player does not shoot")


func test_flash_blinds_guard():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	var flash: Throwable = load(FLASH).instantiate()
	flash.freeze = true
	flash.position = Vector3(0.0, 1.0, -4.0)
	add_child_autofree(flash)
	flash.arm(Throwable.Context.new(clock, sight, null, "harbor"))
	flash.detonate()
	assert_eq(guard.state(), &"blinded", "a flash in front of the guard blinds it")
	watch_signals(guard)
	await _run(Throwable.FLASH_BLIND_S - 0.3)
	assert_eq(guard.state(), &"blinded")
	assert_false(guard.sees_target(), "a blinded guard sees nothing")
	assert_signal_not_emitted(guard, "gunfire", "and does not shoot")
	await _run(0.5)
	assert_eq(guard.state(), &"combat", "it wears off")
	assert_true(guard.sees_target())


func test_flash_behind_a_guard_does_nothing():
	var mark := _mark(Vector3(0.0, 0.0, 30.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	var flash: Throwable = load(FLASH).instantiate()
	flash.freeze = true
	flash.position = Vector3(0.0, 1.0, 4.0)
	add_child_autofree(flash)
	flash.arm(Throwable.Context.new(clock, sight, null, "harbor"))
	flash.detonate()
	assert_eq(guard.state(), &"idle")


func test_blinded_idle_guard_is_alert_when_it_recovers():
	var mark := _mark(Vector3(0.0, 0.0, 30.0))
	var guard := _guard(Vector3.ZERO, mark)
	await _run(0.1)
	guard.blind(1.0)
	assert_eq(guard.state(), &"blinded")
	await _run(1.2)
	assert_eq(guard.state(), &"alert", "a flash going off is reason enough")
	await _run(3.0)
	assert_eq(dispatcher.state(), &"pursuit", "and the alarm follows, 3 s after the flash")


func test_concussion_stuns_guard():
	var mark := _mark(Vector3(0.0, 0.0, -25.0))
	var first := _guard(Vector3(-2.0, 0.0, 0.0), mark)
	var second := _guard(Vector3(2.0, 0.0, 0.0), mark)
	await _run(0.1)
	first.engage(mark.global_position)
	second.engage(mark.global_position)
	await _run(1.0)
	var flanker := first if first.role == &"flank" else second
	flanker.stun(2.0)
	assert_eq(flanker.state(), &"stunned")
	await _run(0.3)
	var held_at := flanker.global_position
	watch_signals(flanker)
	await _run(1.5)
	assert_almost_eq(flanker.global_position, held_at, Vector3.ONE * 0.05, "a stunned guard goes nowhere")
	assert_signal_not_emitted(flanker, "gunfire")
	await _run(0.5)
	assert_eq(flanker.state(), &"combat")


# --- going down ---


func test_downed_guard_is_out_of_the_fight():
	var mark := _mark(Vector3(0.0, 0.0, -15.0))
	var guard := _guard(Vector3.ZERO, mark)
	watch_signals(guard)
	await _run(0.1)
	guard.engage(mark.global_position)
	guard.damage(1000.0, mark)
	assert_eq(guard.state(), &"down")
	assert_signal_emit_count(guard, "downed", 1)
	assert_eq(guard.collision_layer, 0, "bullets no longer find the body")
	await _run(3.0)
	assert_signal_not_emitted(guard, "gunfire")
	guard.blind(2.0)
	guard.stun(2.0)
	assert_eq(guard.state(), &"down", "nothing gets a downed guard up")


func test_guards_leave_a_downed_player_alone():
	var mark := _mark(Vector3(0.0, 0.0, -10.0))
	var player := PlayerState.new()
	player.position = mark.global_position
	var guard := _guard(Vector3.ZERO, mark)
	guard.watch(mark, player)
	await _run(0.1)
	guard.engage(mark.global_position)
	player.go_down()
	await _run(1.0)
	watch_signals(guard)
	await _run(4.0)
	assert_signal_not_emitted(guard, "gunfire", "nobody shoots a player who is down")
