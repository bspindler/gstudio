extends GutTest
## Walking up kerbs: the player, guards and police officers, on a flat plane with a pavement as the Harbor
## builds it.

const EDGE_X := 3.0

var clock: Clock.ManualClock


func before_each():
	clock = Clock.ManualClock.new()
	_box(Vector3(200.0, 2.0, 200.0), Vector3(0.0, -1.0, 0.0))


func after_each():
	Input.action_release(&"steer_right")
	Input.action_release(&"throttle")


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)


## A raised block whose near edge runs north and south at EDGE_X.
func _raised(height: float) -> void:
	_box(Vector3(20.0, height, 60.0), Vector3(EDGE_X + 10.0, height * 0.5, 0.0))


func _player() -> PlayerController:
	var controller := PlayerController.new()
	add_child_autofree(controller)
	controller.arms.setup(clock, Rng.new(3), null)
	return controller


func test_the_player_walks_up_a_kerb_head_on_and_at_a_slant():
	_raised(Harbor.KERB_HEIGHT)
	for slant: bool in [false, true]:
		var player := _player()
		await wait_physics_frames(10)
		Input.action_press(&"steer_right")
		if slant:
			Input.action_press(&"throttle")
		await wait_physics_frames(100)
		Input.action_release(&"steer_right")
		Input.action_release(&"throttle")
		await wait_physics_frames(15)
		var at := player.foot.global_position
		assert_gt(at.x, EDGE_X + 1.0, "slant %s: up on the pavement" % slant)
		assert_almost_eq(at.y, Harbor.KERB_HEIGHT, 0.02, "slant %s: standing on it" % slant)
		player.free()


func test_going_up_a_kerb_does_not_throw_the_player_about():
	_raised(Harbor.KERB_HEIGHT)
	var foot := _player().foot
	await wait_physics_frames(10)
	Input.action_press(&"steer_right")
	var last := foot.global_position
	for i in 90:
		await wait_physics_frames(1)
		var moved := foot.global_position - last
		last = foot.global_position
		assert_lt(Vector2(moved.x, moved.z).length(), 0.2, "no jump forward")
		assert_lt(last.y, Harbor.KERB_HEIGHT + 0.03, "never above the pavement")
		if is_failing():
			return


func test_the_player_walks_down_again():
	_raised(Harbor.KERB_HEIGHT)
	var foot := _player().foot
	foot.global_position = Vector3(EDGE_X + 2.0, Harbor.KERB_HEIGHT + 0.01, 0.0)
	await wait_physics_frames(5)
	Input.action_press(&"steer_left")
	await wait_physics_frames(70)
	Input.action_release(&"steer_left")
	assert_lt(foot.global_position.x, EDGE_X - 0.5)
	assert_almost_eq(foot.global_position.y, 0.0, 0.02)


func test_nobody_climbs_what_is_higher_than_a_step():
	_raised(0.6)
	var foot := _player().foot
	await wait_physics_frames(10)
	Input.action_press(&"steer_right")
	await wait_physics_frames(100)
	assert_lt(foot.global_position.x, EDGE_X)
	assert_almost_eq(foot.global_position.y, 0.0, 0.02)


func test_guards_and_officers_walk_up_a_kerb_too():
	_raised(Harbor.KERB_HEIGHT)
	var guard: EnemyAI = load("res://scenes/guard.tscn").instantiate()
	guard.setup(clock, Rng.new(5), Sight.new(clock, get_tree().root.get_world_3d()), null)
	add_child_autofree(guard)
	await wait_physics_frames(10)
	guard.set_physics_process(false)
	for i in 120:
		guard._wish = Vector3(3.0, 0.0, 0.0)
		guard._move(1.0 / 60.0)
		await wait_physics_frames(1)
	assert_gt(guard.global_position.x, EDGE_X + 1.0)
	assert_almost_eq(guard.global_position.y, Harbor.KERB_HEIGHT, 0.02)
