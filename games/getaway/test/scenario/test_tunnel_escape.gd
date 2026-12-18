extends GutTest
## The tunnel escape, start to finish, with no player and no scene: a scripted car drives down the avenue past a
## parked patrol car and stops inside the tunnel. The patrol car reports what Sight lets it see, and the dispatcher
## must lose the car and give up.
##
## The roads and the tunnel come from DistrictGen. Only the tunnel's roof and the yard embankment either side of
## it are built, as boxes on the sight-blocker layer.

const HARBOR := "harbor"
const STEP := 1.0 / 60.0
const CAR_SPEED := 20.0
const EYE_HEIGHT := 1.0
const CAR := {"model": "sedan", "colour": "red"}

var clock: Clock.ManualClock
var sight: Sight
var dispatcher: Dispatcher
var district: DistrictGen.District
var world_root: Node3D
## The junction at the tunnel's north mouth.
var mouth: Vector3
## The patrol car: parked on the cross street east of the mouth, facing west along it.
var patrol_pos: Vector3
var patrol_fwd := Vector3.LEFT
var last_sighting := -1.0


func before_each():
	clock = Clock.ManualClock.new()
	district = DistrictGen.generate(Harbor.HARBOR_SEED)
	world_root = add_child_autofree(Node3D.new())
	sight = Sight.new(clock, world_root.get_world_3d())
	var tunnel: Dictionary = district.features.tunnel
	dispatcher = Dispatcher.new(clock, Rng.new(Harbor.HARBOR_SEED), district.graph, HeatState.new(), HabitMemory.new(), HARBOR, {"tunnel": tunnel.position})
	mouth = district.graph.nodes[tunnel.a]
	patrol_pos = mouth + Vector3(50.0, EYE_HEIGHT, 0.0)
	last_sighting = -1.0
	_build_tunnel(tunnel.rect)
	await wait_physics_frames(2)


## The roof over the roofed stretch of road, and a bank 100 m wide and as high as the roof on each side of it.
func _build_tunnel(rect: Rect2) -> void:
	var centre := rect.get_center()
	_add_blocker(Vector3(centre.x, 5.5, centre.y), Vector3(rect.size.x + 200.0, 1.0, rect.size.y))
	for side: float in [-1.0, 1.0]:
		var x := centre.x + side * (rect.size.x * 0.5 + 50.0)
		_add_blocker(Vector3(x, 2.5, centre.y), Vector3(100.0, 5.0, rect.size.y))


func _add_blocker(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(Sight.LAYER_SIGHT_BLOCKERS, true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	world_root.add_child(body)


## Drives the car south down the avenue from `from_z` (relative to the tunnel mouth) and stops it at `stop_z`, for
## `seconds` of game time. Each step the patrol car reports the car if it sees it, then the dispatcher ticks.
func _drive(from_z: float, stop_z: float, seconds: float) -> void:
	var z := from_z
	for step in int(seconds / STEP):
		clock.advance(STEP)
		z = minf(z + CAR_SPEED * STEP, stop_z)
		var car := mouth + Vector3(0.0, EYE_HEIGHT, z)
		if sight.can_see(patrol_pos, patrol_fwd, Sight.PATROL_CAR_FOV_DEG, Sight.PATROL_CAR_RANGE_M, car):
			last_sighting = clock.now()
			dispatcher.report_sighting(car, CAR)
		dispatcher.tick(STEP)
		if dispatcher.state() == &"gave_up":
			return


func test_tunnel_escape():
	var tunnel: Dictionary = district.features.tunnel
	var hiding_z: float = tunnel.position.z - mouth.z
	assert_eq(district.graph.edges[tunnel.edge].kind, "tunnel")
	assert_true(tunnel.rect.has_point(Vector2(tunnel.position.x, tunnel.position.z)), "the car waits under the roof")

	# Down the avenue and into the tunnel: about 6 s of driving.
	_drive(-100.0, hiding_z, 10.0)
	assert_gt(last_sighting, 0.0, "the patrol car saw the car go by")
	assert_lt(last_sighting, 10.0 - Dispatcher.LOST_SIGHT_TIME, "and lost it once it went under the roof")
	assert_eq(dispatcher.state(), &"search")
	assert_eq(dispatcher.level(), 1)
	assert_true(dispatcher.search_area().contains(tunnel.position), "the search starts round the tunnel mouth")

	# Then it waits.
	var lost_at := last_sighting
	_drive(hiding_z, hiding_z, 60.0)
	assert_eq(last_sighting, lost_at, "nothing sees the car in the tunnel")
	assert_eq(dispatcher.state(), &"gave_up")
	var took := clock.now() - lost_at
	assert_almost_eq(took, Dispatcher.LOSE_TIME_L1, 2.0 * STEP, "gave up 45 s after the last sighting")


func test_car_waiting_in_the_open_is_never_lost():
	# The same drive, but the car stops at the junction in front of the patrol car.
	_drive(-100.0, 0.0, 70.0)
	assert_eq(dispatcher.state(), &"pursuit")
	assert_almost_eq(last_sighting, clock.now(), STEP)
