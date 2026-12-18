extends GutTest

const EYE := Vector3(0.0, 1.0, 0.0)
const NORTH := Vector3(0.0, 0.0, -1.0)

var clock: Clock.ManualClock
var sight: Sight
var world_root: Node3D


func before_each():
	clock = Clock.ManualClock.new()
	world_root = add_child_autofree(Node3D.new())
	sight = Sight.new(clock, world_root.get_world_3d())


## Adds a static box to the test world and returns it. `layer` is the physics layer number it sits on.
func add_box(center: Vector3, size: Vector3, layer: int = Sight.LAYER_SIGHT_BLOCKERS) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(layer, true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	world_root.add_child(body)
	return body


## A tunnel running north from z = -20 to z = -60: a roof and two side walls, open at both ends.
func add_tunnel() -> void:
	add_box(Vector3(0.0, 5.5, -40.0), Vector3(12.0, 1.0, 40.0))
	add_box(Vector3(-5.5, 2.5, -40.0), Vector3(1.0, 5.0, 40.0))
	add_box(Vector3(5.5, 2.5, -40.0), Vector3(1.0, 5.0, 40.0))


func see(target: Vector3, fov_deg: float = Sight.PATROL_CAR_FOV_DEG, range_m: float = Sight.PATROL_CAR_RANGE_M) -> bool:
	return sight.can_see(EYE, NORTH, fov_deg, range_m, target)


func test_defaults_for_patrol_car_and_traffic_camera():
	assert_eq(Sight.PATROL_CAR_FOV_DEG, 110.0)
	assert_eq(Sight.PATROL_CAR_RANGE_M, 90.0)
	assert_eq(Sight.CAMERA_FOV_DEG, 60.0)
	assert_eq(Sight.CAMERA_RANGE_M, 60.0)


func test_target_ahead_in_the_open_is_seen():
	assert_true(see(Vector3(0.0, 1.0, -50.0)))


func test_out_of_range_not_seen():
	assert_true(see(Vector3(0.0, 1.0, -89.9)), "just inside 90 m")
	assert_false(see(Vector3(0.0, 1.0, -90.1)), "just outside 90 m")
	assert_false(see(Vector3(0.0, 1.0, -61.0), Sight.CAMERA_FOV_DEG, Sight.CAMERA_RANGE_M), "camera range is 60 m")


func test_outside_fov_not_seen():
	# 110 degrees is the whole cone: 55 to each side of forward.
	var inside := NORTH.rotated(Vector3.UP, deg_to_rad(54.0)) * 30.0 + EYE
	var outside := NORTH.rotated(Vector3.UP, deg_to_rad(56.0)) * 30.0 + EYE
	assert_true(see(inside), "54 degrees off forward")
	assert_false(see(outside), "56 degrees off forward")
	assert_false(see(Vector3(0.0, 1.0, 30.0)), "directly behind")
	assert_false(see(inside, Sight.CAMERA_FOV_DEG), "a 60 degree camera reaches 30 to each side")


func test_forward_need_not_be_unit_length():
	assert_true(sight.can_see(EYE, NORTH * 7.0, 110.0, 90.0, Vector3(0.0, 1.0, -50.0)))
	assert_false(sight.can_see(EYE, NORTH * 7.0, 110.0, 90.0, Vector3(0.0, 1.0, 50.0)))


func test_observer_with_no_facing_sees_nothing():
	assert_false(sight.can_see(EYE, Vector3.ZERO, 110.0, 90.0, Vector3(0.0, 1.0, -50.0)))


func test_target_at_the_observer_is_seen():
	assert_true(see(EYE))


func test_wall_blocks():
	add_box(Vector3(0.0, 2.0, -25.0), Vector3(10.0, 4.0, 1.0))
	await wait_physics_frames(2)
	assert_false(see(Vector3(0.0, 1.0, -50.0)), "behind the wall")
	assert_true(see(Vector3(0.0, 1.0, -20.0)), "in front of the wall")
	assert_true(see(Vector3(20.0, 1.0, -50.0)), "the sight line passes beside the wall")


func test_only_sight_blocker_layer_blocks():
	add_box(Vector3(0.0, 2.0, -25.0), Vector3(10.0, 4.0, 1.0), 1)
	await wait_physics_frames(2)
	assert_true(see(Vector3(0.0, 1.0, -50.0)), "a body on another layer is seen through")


func test_removed_wall_stops_blocking():
	var wall := add_box(Vector3(0.0, 2.0, -25.0), Vector3(10.0, 4.0, 1.0))
	await wait_physics_frames(2)
	assert_false(see(Vector3(0.0, 1.0, -50.0)))
	wall.free()
	await wait_physics_frames(2)
	assert_true(see(Vector3(0.0, 1.0, -50.0)))


func test_smoke_blocks_until_expiry():
	clock.set_now(0.0)
	sight.register_smoke(Vector3(0.0, 1.0, -25.0), 6.0, clock.now() + 12.0)
	var target := Vector3(0.0, 1.0, -50.0)
	assert_false(see(target), "blocked as soon as it is registered")
	clock.set_now(11.9)
	assert_false(see(target), "still blocked at 11.9 s")
	clock.set_now(12.1)
	assert_true(see(target), "clear at 12.1 s")


func test_smoke_blocks_only_sight_lines_that_cross_it():
	sight.register_smoke(Vector3(0.0, 1.0, -25.0), 6.0, 12.0)
	assert_true(see(Vector3(0.0, 1.0, -18.0)), "target in front of the cloud")
	assert_true(see(Vector3(20.0, 1.0, -25.0)), "sight line passes beside the cloud")
	assert_false(see(Vector3(0.0, 1.0, -25.0)), "target inside the cloud")
	assert_false(see(Vector3(5.0, 1.0, -50.0)), "sight line clips the cloud")


func test_smoke_around_the_observer_blocks():
	sight.register_smoke(EYE, 6.0, 12.0)
	assert_false(see(Vector3(0.0, 1.0, -50.0)))


func test_each_smoke_cloud_expires_on_its_own_time():
	sight.register_smoke(Vector3(0.0, 1.0, -20.0), 6.0, 12.0)
	sight.register_smoke(Vector3(0.0, 1.0, -40.0), 6.0, 20.0)
	var target := Vector3(0.0, 1.0, -50.0)
	clock.set_now(15.0)
	assert_false(see(target), "the second cloud is still up")
	assert_true(see(Vector3(0.0, 1.0, -30.0)), "the first cloud is gone")
	clock.set_now(20.1)
	assert_true(see(target))


func test_in_tunnel_not_seen_from_above():
	add_tunnel()
	await wait_physics_frames(2)
	var in_tunnel := Vector3(0.0, 1.0, -40.0)
	var before_tunnel := Vector3(0.0, 1.0, -10.0)
	# A unit on the overpass above the tunnel, looking down and north.
	var above := Vector3(0.0, 30.0, -20.0)
	var down_north := Vector3(0.0, -1.0, -1.0)
	assert_false(sight.can_see(above, down_north, 110.0, 90.0, in_tunnel), "the roof hides the car")
	assert_true(sight.can_see(above, Vector3(0.0, -1.0, 0.3), 110.0, 90.0, before_tunnel), "seen on the open road")
	# From beside the tunnel at road level, the side wall hides it.
	assert_false(sight.can_see(Vector3(30.0, 1.0, -40.0), Vector3.LEFT, 110.0, 90.0, in_tunnel))
	# A unit that follows to the tunnel mouth sees straight down it.
	assert_true(sight.can_see(Vector3(0.0, 1.0, -5.0), NORTH, 110.0, 90.0, in_tunnel))
