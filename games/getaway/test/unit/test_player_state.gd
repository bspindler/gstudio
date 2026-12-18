extends GutTest
## Getting into and out of cars: PlayerState with a real saloon standing on a flat plane.

const SALOON := "res://scenes/car_saloon.tscn"
## The saloon's half width and half length, from data/cars/saloon.tres.
const HALF_WIDTH := 0.925
const HALF_LENGTH := 2.35

var _modes: Array = []


## Stands in for a CarDamage: all PlayerState asks of one is stalled().
class Damage:
	extends RefCounted
	var is_stalled := false

	func stalled() -> bool:
		return is_stalled


## Stands in for a car that carries damage.
class DamagedCar:
	extends RefCounted
	var damage := Damage.new()


func before_each():
	_modes.clear()
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 2.0, 400.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


## A saloon facing -Z, so its driver's door is on the -X side.
func _car(at := Vector3.ZERO) -> Car:
	var car: Car = load(SALOON).instantiate()
	car.position = at
	add_child_autofree(car)
	await _ticks(30)
	return car


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _player(at: Vector3) -> PlayerState:
	var player := PlayerState.new()
	player.position = at
	player.mode_changed.connect(func(mode: PlayerState.Mode) -> void: _modes.append(mode))
	return player


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	add_child_autofree(wall)
	return wall


## True when a standing person fits at `spot` without touching anything but the ground.
func _fits(spot: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = PlayerState.BODY_RADIUS
	capsule.height = PlayerState.BODY_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * (PlayerState.BODY_HEIGHT * 0.5 + 0.1))
	return get_tree().root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty()


func test_enter_out_of_range_fails():
	var car := await _car()
	# 2.6 m clear of the driver's door.
	var player := _player(Vector3(-HALF_WIDTH - 2.6, 0.0, 0.0))
	assert_false(player.enter_car(car), "2.6 m from the car is out of reach")
	assert_eq(player.mode, PlayerState.Mode.ON_FOOT)
	assert_null(player.car)
	assert_eq(_modes, [], "a failed entry changes nothing")


func test_enter_within_range_drives_the_car():
	var car := await _car()
	var player := _player(Vector3(-HALF_WIDTH - 2.4, 0.0, 0.0))
	assert_true(player.enter_car(car), "2.4 m from the car is within reach")
	assert_eq(player.mode, PlayerState.Mode.DRIVING)
	assert_eq(player.car, car)


func test_range_is_measured_from_the_bodywork_not_the_middle_of_the_car():
	var car := await _car()
	# Behind the boot: 4.35 m from the middle of the car, 2 m from its bumper.
	var player := _player(Vector3(0.0, 0.0, HALF_LENGTH + 2.0))
	assert_true(player.enter_car(car))


func test_enter_fails_while_already_driving_or_down():
	var car := await _car()
	var other := await _car(Vector3(4.0, 0.0, 0.0))
	var player := _player(Vector3(2.0, 0.0, 0.0))
	assert_true(player.enter_car(car))
	assert_false(player.enter_car(other), "already in a car")
	assert_eq(player.car, car)
	player.go_down()
	assert_false(player.enter_car(other), "a player who is down cannot get in")


func test_enter_fails_for_a_freed_car():
	var car: Car = load(SALOON).instantiate()
	car.free()
	var player := _player(Vector3.ZERO)
	assert_false(player.enter_car(car))
	assert_eq(_modes, [])


func test_a_stalled_car_is_a_wreck():
	var car := DamagedCar.new()
	assert_false(PlayerState.is_wreck(car), "a car with damage that has not stalled")
	car.damage.is_stalled = true
	assert_true(PlayerState.is_wreck(car))


func test_a_car_without_damage_is_not_a_wreck():
	assert_false(PlayerState.is_wreck(RefCounted.new()))


func test_enter_fails_for_a_stalled_car():
	var car := await _car()
	var damage: Variant = car.get(&"damage")
	if damage == null:
		pending("Car has no damage yet (Task 7); is_wreck is covered by test_a_stalled_car_is_a_wreck")
		return
	damage.panels["front"] = 1.0
	var player := _player(Vector3(-2.0, 0.0, 0.0))
	assert_false(player.enter_car(car), "a stalled wreck cannot be driven")
	assert_eq(player.mode, PlayerState.Mode.ON_FOOT)


func test_exit_puts_the_player_beside_the_drivers_door():
	var car := await _car(Vector3(10.0, 0.0, 5.0))
	var player := _player(Vector3(8.0, 0.0, 5.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_eq(player.mode, PlayerState.Mode.ON_FOOT)
	assert_null(player.car)
	assert_eq(player.position, spot, "the player stands where exit_car says")
	assert_almost_eq(spot.x, 10.0 - HALF_WIDTH - PlayerState.DOOR_CLEARANCE, 0.05, "on the driver's side")
	assert_almost_eq(spot.y, 0.0, 0.05, "standing on the ground")
	assert_true(_fits(spot))


func test_exit_follows_the_way_the_car_faces():
	var car: Car = load(SALOON).instantiate()
	# Facing +X: the driver's door is now on the -Z side.
	car.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	add_child_autofree(car)
	await _ticks(30)
	var player := _player(Vector3(0.0, 0.0, -2.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_almost_eq(spot.z, -HALF_WIDTH - PlayerState.DOOR_CLEARANCE, 0.05)


func test_exit_finds_free_spot_when_door_blocked():
	var car := await _car()
	# A wall along the driver's side, 0.3 m off the paint: no room to stand there.
	_wall(Vector3(-HALF_WIDTH - 0.3 - 0.25, 1.5, 0.0), Vector3(0.5, 3.0, 12.0))
	await _ticks(2)
	var player := _player(Vector3(2.0, 0.0, 0.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_gt(spot.x, -HALF_WIDTH, "not on the walled side, and not beyond the wall")
	assert_almost_eq(spot.y, 0.0, 0.05, "standing on the ground")
	assert_true(_fits(spot), "nothing in the way at %s" % spot)
	assert_lt(spot.distance_to(car.global_position), 4.5, "still beside the car")


func test_exit_does_not_put_the_player_through_a_thin_wall():
	var car := await _car()
	# A fence so thin that the spot beside the door, taken alone, is clear on the far side of it.
	_wall(Vector3(-HALF_WIDTH - 0.15, 1.5, 0.0), Vector3(0.1, 3.0, 12.0))
	await _ticks(2)
	var player := _player(Vector3(2.0, 0.0, 0.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_gt(spot.x, -HALF_WIDTH - 0.1, "on the car's side of the fence")


func test_exit_skips_a_spot_with_no_ground_under_it():
	var car := await _car(Vector3(0.0, 20.0, 0.0))
	# A platform only as wide as the car plus the passenger side: nothing under the driver's door.
	_wall(Vector3(1.0, 19.5, 0.0), Vector3(2.0 + HALF_WIDTH * 2.0, 1.0, 12.0))
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 20.0, 0.0)))
	await _ticks(30)
	var player := _player(Vector3(2.0, 20.0, 0.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_gt(spot.x, 0.0, "the passenger side, where there is floor")
	assert_almost_eq(spot.y, 20.0, 0.05)


func test_exit_with_every_spot_blocked_puts_the_player_on_the_roof():
	var car := await _car()
	# Boxed in on all four sides.
	_wall(Vector3(-HALF_WIDTH - 0.5, 1.5, 0.0), Vector3(0.5, 3.0, 30.0))
	_wall(Vector3(HALF_WIDTH + 0.5, 1.5, 0.0), Vector3(0.5, 3.0, 30.0))
	_wall(Vector3(0.0, 1.5, -HALF_LENGTH - 0.5), Vector3(30.0, 3.0, 0.5))
	_wall(Vector3(0.0, 1.5, HALF_LENGTH + 0.5), Vector3(30.0, 3.0, 0.5))
	await _ticks(2)
	var player := _player(Vector3(0.5, 0.0, 0.0))
	player.enter_car(car)
	var spot := player.exit_car()
	assert_eq(player.mode, PlayerState.Mode.ON_FOOT, "the player still gets out")
	assert_gt(spot.y, 1.3, "on top of the car")
	assert_lt(Vector2(spot.x, spot.z).length(), 0.5)


func test_exit_parks_the_car():
	var car := await _car()
	var player := _player(Vector3(2.0, 0.0, 0.0))
	player.enter_car(car)
	car.set_input(1.0, 0.0, 0.0, false)
	player.exit_car()
	await _ticks(120)
	assert_lt(car.speed_kmh(), 1.0, "a car left with the throttle down does not drive off")


func test_exit_when_not_driving_changes_nothing():
	var player := _player(Vector3(3.0, 0.0, 4.0))
	assert_eq(player.exit_car(), Vector3(3.0, 0.0, 4.0))
	assert_eq(_modes, [])


func test_exit_after_the_car_was_freed_leaves_the_player_where_it_last_was():
	var car: Car = load(SALOON).instantiate()
	car.position = Vector3(30.0, 0.0, 0.0)
	add_child(car)
	await _ticks(30)
	var player := _player(Vector3(28.0, 0.0, 0.0))
	player.enter_car(car)
	assert_almost_eq(player.location().x, 30.0, 0.05)
	car.free()
	var spot := player.exit_car()
	assert_eq(player.mode, PlayerState.Mode.ON_FOOT)
	assert_almost_eq(spot.x, 30.0, 0.05)


func test_location_is_the_car_while_driving():
	var car := await _car(Vector3(15.0, 0.0, 0.0))
	var player := _player(Vector3(13.0, 0.0, 0.0))
	assert_eq(player.location(), Vector3(13.0, 0.0, 0.0))
	player.enter_car(car)
	assert_almost_eq(player.location().x, 15.0, 0.05)


func test_mode_signals():
	var car := await _car()
	var player := _player(Vector3(2.0, 0.0, 0.0))
	player.enter_car(car)
	player.exit_car()
	player.enter_car(car)
	player.go_down()
	player.go_down()
	player.get_up(Vector3(50.0, 0.0, 0.0))
	assert_eq(
		_modes,
		[
			PlayerState.Mode.DRIVING,
			PlayerState.Mode.ON_FOOT,
			PlayerState.Mode.DRIVING,
			PlayerState.Mode.DOWN,
			PlayerState.Mode.ON_FOOT,
		],
		"one signal for each change of mode, and none for going down twice"
	)
	assert_null(player.car, "going down takes the player out of the car")
	assert_eq(player.position, Vector3(50.0, 0.0, 0.0))
