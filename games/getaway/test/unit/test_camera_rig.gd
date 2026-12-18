extends GutTest
## CameraRig: the chase camera, stepped by hand so every test sees the same frames.

const FRAME := 1.0 / 60.0

var _target: RigidBody3D
var _rig: CameraRig


func before_each():
	# A frozen body facing -Z: it stays where it is put, and its velocity is whatever the test says.
	_target = RigidBody3D.new()
	_target.freeze = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.6)
	shape.shape = box
	shape.position = Vector3(0.0, 0.7, 0.0)
	_target.add_child(shape)
	add_child_autofree(_target)
	_rig = CameraRig.new()
	add_child_autofree(_rig)
	# The tests step the rig themselves.
	_rig.set_process(false)
	_rig.target = _target
	_rig.snap()


func _run(seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		_rig.advance(FRAME)


func _wall(at: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	add_child_autofree(wall)


## How far the camera is behind the target, along the ground.
func _behind() -> float:
	return _rig.camera.global_position.z - _target.global_position.z


func _view_direction() -> Vector3:
	return -_rig.camera.global_basis.z


func test_camera_sits_behind_and_above_looking_forward():
	var at := _rig.camera.global_position
	assert_almost_eq(at.x, 0.0, 0.01, "straight behind")
	assert_gt(at.z, 3.0, "behind a target that faces -Z")
	assert_gt(at.y, 1.8, "above the roof")
	assert_lt(_view_direction().z, -0.9, "looking the way the target faces")
	assert_lt(_view_direction().y, 0.0, "and a little down")


func test_distance_grows_with_speed():
	assert_eq(CameraRig.distance_for_speed(0.0), CameraRig.DISTANCE_NEAR)
	assert_eq(CameraRig.distance_for_speed(CameraRig.FAR_SPEED), CameraRig.DISTANCE_FAR)
	assert_eq(CameraRig.distance_for_speed(CameraRig.FAR_SPEED * 3.0), CameraRig.DISTANCE_FAR, "and no further")
	assert_gt(CameraRig.distance_for_speed(20.0), CameraRig.distance_for_speed(10.0))


func test_camera_pulls_back_and_widens_as_the_target_speeds_up():
	var parked := _behind()
	var parked_fov := _rig.camera.fov
	_target.linear_velocity = Vector3(0.0, 0.0, -CameraRig.FAR_SPEED)
	_run(3.0)
	assert_gt(_behind(), parked + 1.0, "further back at speed")
	assert_gt(_rig.camera.fov, parked_fov + 5.0, "with a wider lens")
	_target.linear_velocity = Vector3.ZERO
	_run(4.0)
	assert_almost_eq(_behind(), parked, 0.1, "and back in when the target stops")


func test_lens_is_70_degrees_at_rest_and_85_at_200_kmh():
	assert_almost_eq(_rig.camera.fov, 70.0, 0.01, "parked")
	_target.linear_velocity = Vector3(0.0, 0.0, -100.0 / 3.6)
	_run(5.0)
	assert_between(_rig.camera.fov, 76.0, 79.0, "half way there at 100 km/h")
	_target.linear_velocity = Vector3(0.0, 0.0, -200.0 / 3.6)
	_run(5.0)
	assert_almost_eq(_rig.camera.fov, 85.0, 0.1, "at 200 km/h")
	_target.linear_velocity = Vector3(0.0, 0.0, -240.0 / 3.6)
	_run(5.0)
	assert_almost_eq(_rig.camera.fov, 85.0, 0.1, "and no wider above it")


func test_camera_is_furthest_back_at_200_kmh():
	assert_eq(CameraRig.distance_for_speed(200.0 / 3.6), CameraRig.DISTANCE_FAR)
	assert_lt(CameraRig.distance_for_speed(150.0 / 3.6), CameraRig.DISTANCE_FAR, "still coming back at 150 km/h")
	assert_between(CameraRig.DISTANCE_FAR - CameraRig.DISTANCE_NEAR, 2.0, 3.5, "it pulls back a little, not far")


func test_lens_does_not_jump_when_the_player_gets_into_a_car():
	_rig.on_foot = true
	_run(2.0)
	assert_almost_eq(_rig.camera.fov, CameraRig.FOOT_FOV, 0.1, "on foot")
	_rig.on_foot = false
	_rig.advance(FRAME)
	assert_lt(_rig.camera.fov - CameraRig.FOOT_FOV, 1.5, "no jump in one frame")
	_run(3.0)
	assert_almost_eq(_rig.camera.fov, CameraRig.FOV_NEAR, 0.1, "and the car's lens soon after")


func test_no_shake_at_150_kmh_or_below():
	for i in 50:
		assert_eq(CameraRig.shake_at(150.0 / 3.6, i * 0.037), Vector2.ZERO)
	_target.linear_velocity = Vector3(0.0, 0.0, -140.0 / 3.6)
	_run(8.0)
	var before := _rig.camera.global_position
	_run(0.5)
	assert_almost_eq(_rig.camera.global_position, before, Vector3.ONE * 0.001, "the camera is steady at 140 km/h")


func test_shake_above_150_kmh_is_slight_and_grows_with_speed():
	var at_180 := 0.0
	var at_240 := 0.0
	for i in 600:
		at_180 = maxf(at_180, CameraRig.shake_at(180.0 / 3.6, i / 60.0).length())
		at_240 = maxf(at_240, CameraRig.shake_at(240.0 / 3.6, i / 60.0).length())
	assert_gt(at_180, 0.001, "it trembles at 180 km/h")
	assert_gt(at_240, at_180 * 2.0, "more at 240 km/h")
	assert_lt(at_240, 0.05, "and never by more than 5 cm")
	assert_eq(CameraRig.shake_at(300.0 / 3.6, 1.234), CameraRig.shake_at(240.0 / 3.6, 1.234), "no more above 240 km/h")


func test_camera_trembles_at_220_kmh():
	_target.linear_velocity = Vector3(0.0, 0.0, -220.0 / 3.6)
	_run(8.0)
	var lowest := INF
	var highest := -INF
	for i in 60:
		_rig.advance(FRAME)
		lowest = minf(lowest, _rig.camera.global_position.y)
		highest = maxf(highest, _rig.camera.global_position.y)
	assert_between(highest - lowest, 0.01, 0.08, "up and down by a few centimetres")
	_target.linear_velocity = Vector3.ZERO
	_run(8.0)
	var before := _rig.camera.global_position
	_run(0.5)
	assert_almost_eq(_rig.camera.global_position, before, Vector3.ONE * 0.001, "and steady again once the car has stopped")


func test_distance_changes_smoothly():
	_target.linear_velocity = Vector3(0.0, 0.0, -CameraRig.FAR_SPEED)
	var before := _behind()
	_rig.advance(FRAME)
	assert_lt(_behind() - before, 0.2, "no jump in one frame")


func test_camera_swings_round_behind_a_target_that_turns():
	_target.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)  # now facing +X
	_rig.advance(FRAME)
	assert_gt(_rig.camera.global_position.z, 2.0, "it does not snap round in one frame")
	_run(3.0)
	assert_lt(_rig.camera.global_position.x, -3.0, "three seconds later it is behind the target again")
	assert_almost_eq(_rig.camera.global_position.z, 0.0, 0.3)


func test_camera_leans_toward_the_way_a_sliding_target_travels():
	# Facing -Z but travelling forward and to its right, as in a drift.
	_target.linear_velocity = Vector3(15.0, 0.0, -15.0)
	_run(3.0)
	var at := _rig.camera.global_position
	assert_lt(at.x, -0.5, "the camera moves to the side the car is sliding away from")
	assert_gt(at.z, 3.0, "but stays behind the car")


func test_camera_stays_behind_a_reversing_target():
	_target.linear_velocity = Vector3(0.0, 0.0, 8.0)
	_run(3.0)
	assert_gt(_behind(), 3.0)
	assert_almost_eq(_rig.camera.global_position.x, 0.0, 0.05)


func test_free_look_turns_the_view():
	_rig.add_look(PI * 0.5, 0.0)
	_rig.advance(FRAME)
	# Turned a quarter turn to the left, the camera sits to the target's right and looks left across it.
	assert_gt(_rig.camera.global_position.x, 3.0)
	assert_lt(_view_direction().x, -0.9)


func test_free_look_holds_for_1_5_s_then_returns():
	_rig.add_look(PI * 0.5, 0.2)
	_run(CameraRig.LOOK_RETURN_DELAY - 0.1)
	assert_gt(_rig.camera.global_position.x, 3.0, "still looking where it was turned to, just before 1.5 s")
	assert_almost_eq(_rig.look_yaw, PI * 0.5, 0.0001)
	_run(0.2)
	assert_lt(_rig.look_yaw, PI * 0.5, "it starts back after 1.5 s")
	_run(3.0)
	assert_almost_eq(_rig.look_yaw, 0.0, 0.01)
	assert_almost_eq(_rig.look_pitch, 0.0, 0.01)
	assert_almost_eq(_rig.camera.global_position.x, 0.0, 0.1, "behind the target again")


func test_more_looking_restarts_the_wait():
	_rig.add_look(0.5, 0.0)
	_run(1.0)
	_rig.add_look(0.1, 0.0)
	_run(1.0)
	assert_almost_eq(_rig.look_yaw, 0.6, 0.0001, "1 s after the last look input, nothing has moved")


func test_holding_look_keeps_the_view():
	_rig.add_look(1.0, 0.0)
	_rig.look_held = true
	_run(5.0)
	assert_almost_eq(_rig.look_yaw, 1.0, 0.0001, "held: it does not return")
	_rig.look_held = false
	_run(CameraRig.LOOK_RETURN_DELAY + 3.0)
	assert_almost_eq(_rig.look_yaw, 0.0, 0.01, "let go: it returns after the wait")


func test_look_returns_the_short_way_round():
	_rig.add_look(PI * 1.75, 0.0)
	assert_almost_eq(_rig.look_yaw, -PI * 0.25, 0.0001, "seven eighths of a turn left is one eighth right")


func test_look_pitch_is_limited():
	_rig.add_look(0.0, 10.0)
	assert_eq(_rig.look_pitch, CameraRig.LOOK_PITCH_UP)
	_rig.add_look(0.0, -20.0)
	assert_eq(_rig.look_pitch, -CameraRig.LOOK_PITCH_DOWN)


func test_wall_behind_pulls_the_camera_in():
	var open := _behind()
	# A wall 3 m behind the target's middle, where the camera would otherwise be.
	_wall(Vector3(0.0, 5.0, 3.5), Vector3(20.0, 10.0, 1.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	assert_lt(_behind(), 3.0, "in front of the wall at once, not eased through it")
	assert_gt(_behind(), 0.5, "and still behind the target")
	assert_lt(_behind(), open)


func test_camera_eases_back_out_when_the_wall_is_gone():
	_wall(Vector3(0.0, 5.0, 3.5), Vector3(20.0, 10.0, 1.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	var pinned := _behind()
	_target.global_position = Vector3(100.0, 0.0, 0.0)
	_rig.advance(FRAME)
	assert_lt(_behind(), pinned + 0.5, "no jump back out in one frame")
	_run(2.0)
	assert_gt(_behind(), pinned + 1.5)


func test_other_cars_do_not_pull_the_camera_in():
	var open := _behind()
	var other := RigidBody3D.new()
	other.freeze = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 6.0, 1.0)
	shape.shape = box
	other.add_child(shape)
	other.position = Vector3(0.0, 2.0, 3.5)
	add_child_autofree(other)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	assert_almost_eq(_behind(), open, 0.01, "only the world blocks the camera, not things that move")


func test_snap_puts_the_camera_behind_a_target_that_jumped():
	_rig.add_look(1.0, 0.0)
	_target.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(50.0, 0.0, 50.0))  # facing +Z
	_rig.snap()
	assert_almost_eq(_rig.camera.global_position.x, 50.0, 0.01)
	assert_lt(_rig.camera.global_position.z, 47.0, "behind a target that faces +Z, with the free look cleared")


func test_a_rig_with_no_target_stays_put():
	_rig.target = null
	var before := _rig.camera.global_transform
	_run(0.5)
	assert_eq(_rig.camera.global_transform, before)


func test_a_freed_target_does_not_break_the_rig():
	var doomed := Node3D.new()
	add_child(doomed)
	_rig.target = doomed
	_rig.advance(FRAME)
	doomed.free()
	_run(0.5)
	pass_test("no error")


func test_the_rig_takes_over_the_view():
	assert_true(_rig.camera.current)


func test_a_lamp_post_behind_does_not_pull_the_camera_in():
	var open := _behind()
	# The same wall as above, but in the group for things too thin to hide the car.
	_wall(Vector3(0.0, 5.0, 3.5), Vector3(20.0, 10.0, 1.0))
	get_child(get_child_count() - 1).add_to_group(CameraRig.SEES_PAST_GROUP)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	assert_almost_eq(_behind(), open, 0.01)


func test_a_wall_beyond_a_lamp_post_still_pulls_the_camera_in():
	_wall(Vector3(0.0, 5.0, 2.8), Vector3(0.3, 10.0, 0.3))
	get_child(get_child_count() - 1).add_to_group(CameraRig.SEES_PAST_GROUP)
	_wall(Vector3(0.0, 5.0, 3.5), Vector3(20.0, 10.0, 1.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	assert_lt(_behind(), 3.0)


func test_glass_behind_does_not_pull_the_camera_in():
	var open := _behind()
	# The car's own rear side windows are between its middle and the camera.
	_wall(Vector3(0.0, 5.0, 3.5), Vector3(20.0, 10.0, 0.1))
	var glass: StaticBody3D = get_child(get_child_count() - 1)
	glass.collision_layer = Breakable.GLASS_MASK
	glass.collision_mask = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig.advance(FRAME)
	assert_almost_eq(_behind(), open, 0.01)
