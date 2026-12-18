extends GutTest
## Enemies who have lost the player: they go to where the player was last seen, each to a place of its own,
## and stop when they cannot get there.

const GUARD := "res://scenes/guard.tscn"
const TICK := 1.0 / 60.0
const NAV_GROUP := &"test_hunt_nav_source"


var clock: Clock.ManualClock
var sight: Sight
var _next_seed := 31


func before_each():
	clock = Clock.ManualClock.new()
	sight = Sight.new(clock, get_tree().root.get_world_3d())
	_next_seed = 31
	var plane := StaticBody3D.new()
	plane.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	plane.add_child(shape)
	plane.position = Vector3(0.0, -1.0, 0.0)
	plane.add_to_group(NAV_GROUP)
	add_child_autofree(plane)


func _run(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		clock.advance(TICK)
		await get_tree().physics_frame


## Somebody to look for, far out of sight unless put somewhere.
func _mark(at: Vector3) -> StaticBody3D:
	var mark := StaticBody3D.new()
	mark.collision_layer = Pedestrian.PEOPLE_MASK
	mark.position = at
	add_child_autofree(mark)
	return mark


func _guard(at: Vector3, mark: Node3D) -> EnemyAI:
	var guard: EnemyAI = load(GUARD).instantiate()
	guard.position = at
	guard.setup(clock, Rng.new(_next_seed), sight, null)
	_next_seed += 1
	guard.watch(mark)
	add_child_autofree(guard)
	return guard


## A building 12 m square and 8 m high round the origin, as the Harbor makes them.
func _building() -> StaticBody3D:
	var batch := BuildingKit.Batch.new()
	BuildingKit.walls(batch, "brick", Rect2(-6.0, -6.0, 12.0, 12.0), 8.0)
	var body := batch.build_body(1 | Sight.SIGHT_BLOCKERS_MASK)
	body.add_to_group(NAV_GROUP)
	add_child_autofree(body)
	return body


func _bake_navmesh() -> void:
	var region := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.agent_radius = 0.5
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	mesh.geometry_source_group_name = NAV_GROUP
	mesh.filter_baking_aabb = AABB(Vector3(-40.0, -1.0, -40.0), Vector3(80.0, 4.0, 80.0))
	region.navigation_mesh = mesh
	add_child_autofree(region)
	region.bake_navigation_mesh(false)
	await _run(0.1)


func _level_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _closest_pair(guards: Array[EnemyAI]) -> float:
	var closest := INF
	for i in guards.size():
		for j in range(i + 1, guards.size()):
			closest = minf(closest, _level_distance(guards[i].global_position, guards[j].global_position))
	return closest


func test_hunter_gives_up_on_a_player_on_a_roof_it_cannot_reach():
	_building()
	var mark := _mark(Vector3(0.0, 8.0, 0.0))
	var guard := _guard(Vector3(0.0, 0.0, 20.0), mark)
	watch_signals(guard)
	await _run(0.1)
	guard.engage(mark.global_position)
	assert_false(guard.sees_target(), "the roof's edge hides the player")
	# 5 s to start the hunt, 9 s to walk to the wall, and EnemyAI.HUNT_STALL_S against it.
	await _run(EnemyAI.HUNT_AFTER_S + 9.0 + EnemyAI.HUNT_STALL_S + 1.0)
	assert_true(guard.is_holding(), "getting no nearer, it stops walking at the wall")
	assert_signal_emit_count(guard, "lost_player", 1, "and says it has lost the player")
	var held_at := guard.global_position
	await _run(5.0)
	assert_true(guard.is_holding())
	assert_almost_eq(guard.global_position, held_at, Vector3.ONE * 0.05, "it stays where it stopped")
	assert_signal_emit_count(guard, "lost_player", 1)


func test_hunter_on_a_navmesh_stops_at_the_nearest_place_it_can_reach():
	_building()
	await _bake_navmesh()
	var mark := _mark(Vector3(0.0, 8.0, 3.0))
	var guard := _guard(Vector3(0.0, 0.0, 20.0), mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	await _run(EnemyAI.HUNT_AFTER_S + 9.0 + 1.0)
	assert_true(guard.is_holding(), "the route ends short of the roof, and so does the hunter")
	assert_gt(_level_distance(guard.global_position, Vector3.ZERO), 6.0, "outside the building")
	assert_lt(_level_distance(guard.global_position, Vector3.ZERO), 9.5, "but up to it")


func test_hunter_picks_the_fight_up_again_when_it_sees_the_player():
	_building()
	var mark := _mark(Vector3(0.0, 8.0, 0.0))
	var guard := _guard(Vector3(0.0, 0.0, 20.0), mark)
	await _run(0.1)
	guard.engage(mark.global_position)
	await _run(EnemyAI.HUNT_AFTER_S + 9.0 + EnemyAI.HUNT_STALL_S + 1.0)
	assert_true(guard.is_holding())
	mark.position = guard.global_position + Vector3(8.0, 0.0, 3.0)
	# It looks round as it holds, so the player comes into view within one turn.
	await _run(TAU / EnemyAI.LOOK_ROUND_RATE + 0.5)
	assert_false(guard.is_holding())
	assert_true(guard.sees_target())


func test_four_hunters_end_at_places_of_their_own():
	var mark := _mark(Vector3(0.0, 0.0, -300.0))
	var guards: Array[EnemyAI] = []
	for i in 4:
		guards.append(_guard(Vector3(-3.0 + i * 2.0, 0.0, 0.0), mark))
	await _run(0.1)
	for guard in guards:
		guard.engage(Vector3(0.0, 0.0, -20.0))
	# 5 s to start the hunt and 15 s to walk the 20 m and a little more.
	await _run(EnemyAI.HUNT_AFTER_S + 15.0)
	for guard in guards:
		assert_true(guard.is_holding(), "every hunter got to its place")
		assert_lt(_level_distance(guard.global_position, Vector3(0.0, 0.0, -20.0)), EnemyAI.HUNT_SPREAD_M + 1.0, "round where the player was")
	var closest := INF
	for i in 24:
		await _run(0.5)
		closest = minf(closest, _closest_pair(guards))
	assert_gt(closest, 1.5, "for the next 12 s no two of them stand in a pile")


func test_enemies_sent_to_one_spot_step_apart():
	var mark := _mark(Vector3(0.0, 0.0, -300.0))
	var guards: Array[EnemyAI] = []
	for i in 3:
		guards.append(_guard(Vector3(0.0, 0.0, i * 0.05), mark))
	await _run(3.0)
	assert_gt(_closest_pair(guards), 0.9, "enemies that start on top of each other move apart")
