extends GutTest
## A guard with nothing wrong: the beat it walks, what it hears, being put down quietly, and being found.

const TICK := 1.0 / 60.0

var clock: Clock.ManualClock
var sight: Sight
var who: CharacterBody3D


func before_each():
	clock = Clock.ManualClock.new()
	sight = Sight.new(clock, get_tree().root.get_world_3d())
	_box(Vector3(200.0, 2.0, 200.0), Vector3(0.0, -1.0, 0.0))
	who = CharacterBody3D.new()
	who.collision_layer = Pedestrian.PEOPLE_MASK
	who.position = Vector3(0.0, 0.0, 90.0)
	add_child_autofree(who)


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 | Sight.SIGHT_BLOCKERS_MASK
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)


func _guard(at: Vector3, beat: Array[Vector3] = []) -> EnemyAI:
	var guard: EnemyAI = load("res://scenes/guard.tscn").instantiate()
	guard.position = at
	guard.beat = beat
	guard.setup(clock, Rng.new(3), sight, null)
	guard.watch(who)
	add_child_autofree(guard)
	return guard


func _run(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		clock.advance(TICK)
		await get_tree().physics_frame


func test_it_walks_its_beat_there_and_back():
	var guard := _guard(Vector3.ZERO, [Vector3(0.0, 0.0, -6.0), Vector3.ZERO])
	await _run(5.0)
	assert_lt(guard.global_position.z, -5.0, "at the far end")
	assert_eq(guard.state(), &"idle")
	await _run(8.5)
	assert_gt(guard.global_position.z, -1.0, "and back")


func test_someone_running_behind_it_is_heard_and_someone_walking_is_not():
	var guard := _guard(Vector3.ZERO)
	who.global_position = Vector3(0.0, 0.0, 5.0)
	who.velocity = Vector3(4.0, 0.0, 0.0)
	await _run(1.0)
	assert_gt((-guard.global_basis.z).dot(Vector3.FORWARD), 0.95, "walking: it has not turned")
	who.velocity = Vector3(7.0, 0.0, 0.0)
	await _run(1.0)
	assert_gt((-guard.global_basis.z).dot(Vector3.BACK), 0.9, "running: it has turned to look")


func test_it_can_be_put_down_from_behind_and_not_from_in_front():
	var guard := _guard(Vector3.ZERO)
	assert_false(guard.can_be_taken(Vector3(0.0, 0.0, -1.2)))
	assert_false(guard.can_be_taken(Vector3(0.0, 0.0, 3.0)), "too far")
	who.global_position = Vector3(0.0, 0.0, 1.2)
	watch_signals(guard)
	assert_true(guard.take_down(who))
	assert_eq(guard.state(), &"down")
	await _run(4.0)
	assert_signal_not_emitted(guard, "alarm_raised")
	assert_signal_not_emitted(guard, "gunfire")


func test_it_cannot_be_put_down_once_it_has_noticed():
	var guard := _guard(Vector3.ZERO)
	guard.hear_gunfire(Vector3(0.0, 0.0, 5.0), 50.0)
	assert_false(guard.can_be_taken(Vector3(0.0, 0.0, 1.2)))


func test_one_lying_in_view_raises_the_alarm_and_one_behind_a_wall_does_not():
	var fallen := _guard(Vector3(0.0, 0.0, -8.0))
	var guard := _guard(Vector3.ZERO)
	_box(Vector3(6.0, 3.0, 0.3), Vector3(20.0, 1.5, -4.0))
	var other := _guard(Vector3(20.0, 0.0, 0.0))
	watch_signals(guard)
	watch_signals(other)
	who.global_position = Vector3(0.0, 0.0, -6.8)
	assert_true(fallen.can_be_taken(who.global_position))
	fallen.take_down(who)
	who.global_position = Vector3(0.0, 0.0, 90.0)
	await _run(1.0)
	assert_eq(guard.state(), &"alert")
	assert_eq(other.state(), &"idle", "a wall between")
	await _run(3.0)
	assert_signal_emitted(guard, "alarm_raised")


func test_on_a_beat_someone_far_off_is_noticed_later_than_someone_near():
	var guard := _guard(Vector3.ZERO, [Vector3.ZERO])
	who.global_position = Vector3(0.0, 0.0, -18.0)
	await _run(2.5)
	assert_eq(guard.state(), &"suspicious", "18 m: something is there")
	who.global_position = Vector3(0.0, 0.0, -5.0)
	await _run(2.1)
	assert_eq(guard.state(), &"alert", "5 m: no doubt about it")


func test_on_a_beat_someone_at_the_far_end_of_the_building_is_not_seen():
	var guard := _guard(Vector3.ZERO, [Vector3.ZERO])
	who.global_position = Vector3(0.0, 0.0, -30.0)
	await _run(3.0)
	assert_eq(guard.state(), &"idle")
