extends GutTest

const FULL := 100.0


func _spec(damage: float, penetration: float) -> WeaponSpec:
	var spec := WeaponSpec.new()
	spec.id = &"test_gun"
	spec.damage = damage
	spec.penetration = penetration
	spec.rpm = 600.0
	spec.mag = 10
	return spec


## A 4 x 4 m slab, 0.2 m thick, facing the shooter at `z`. An empty `material` leaves the body untagged.
func _slab(z: float, material: StringName = &"") -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, 0.0, z)
	if material != &"":
		body.set_meta(Ballistics.MATERIAL_META, material)
	add_child_autofree(body)
	return body


func _ballistics() -> Ballistics:
	return Ballistics.new(get_viewport().find_world_3d().direct_space_state)


func test_concrete_stops_everything():
	assert_eq(Ballistics.penetrate(FULL, 0.0, &"concrete"), 0.0)
	assert_eq(Ballistics.penetrate(FULL, 0.6, &"concrete"), 0.0)
	assert_eq(Ballistics.penetrate(FULL, 1.0, &"concrete"), 0.0)


func test_car_door_reduces_by_formula():
	# damage x (1 - loss x (1 - penetration)), with a car door's loss of 0.35
	assert_almost_eq(Ballistics.penetrate(100.0, 0.0, &"car_door"), 65.0, 0.0001)
	assert_almost_eq(Ballistics.penetrate(100.0, 0.6, &"car_door"), 86.0, 0.0001)
	assert_almost_eq(Ballistics.penetrate(100.0, 1.0, &"car_door"), 100.0, 0.0001)
	assert_almost_eq(Ballistics.penetrate(40.0, 0.2, &"car_door"), 28.8, 0.0001)


func test_thin_wall_and_glass_use_their_own_loss():
	assert_almost_eq(Ballistics.penetrate(100.0, 0.0, &"thin_wall"), 50.0, 0.0001)
	assert_almost_eq(Ballistics.penetrate(100.0, 0.0, &"glass"), 90.0, 0.0001)


func test_unknown_material_stops_the_bullet_like_concrete():
	assert_eq(Ballistics.penetrate(FULL, 0.9, &"mystery_alloy"), 0.0)


func test_penetration_outside_0_to_1_is_clamped():
	assert_almost_eq(Ballistics.penetrate(100.0, 5.0, &"car_door"), 100.0, 0.0001)
	assert_almost_eq(Ballistics.penetrate(100.0, -5.0, &"car_door"), 65.0, 0.0001)


func test_trace_passes_through_door_and_hits_target_behind():
	var door := _slab(-5.0, &"car_door")
	var target := _slab(-10.0)
	_slab(-15.0)
	await wait_physics_frames(2)

	var weapon := Weapon.new(_spec(40.0, 0.2))
	var hits := _ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 50.0, weapon)

	assert_eq(hits.size(), 2, "the door and the target; nothing behind the target")
	if hits.size() != 2:
		return
	assert_eq(hits[0].collider, door)
	assert_almost_eq(hits[0].damage, 40.0, 0.0001)
	assert_almost_eq(hits[0].point.z, -4.9, 0.01)
	assert_eq(hits[1].collider, target)
	assert_almost_eq(hits[1].damage, 28.8, 0.0001)
	assert_almost_eq(hits[1].point.z, -9.9, 0.01)


func test_trace_stops_at_concrete():
	var wall := _slab(-5.0, &"concrete")
	_slab(-10.0)
	await wait_physics_frames(2)

	var hits := _ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec(40.0, 0.9)))

	assert_eq(hits.size(), 1)
	if hits.size() == 1:
		assert_eq(hits[0].collider, wall)


func test_trace_loses_damage_at_each_layer_in_order():
	var glass := _slab(-3.0, &"glass")
	var wall := _slab(-6.0, &"thin_wall")
	var target := _slab(-9.0)
	await wait_physics_frames(2)

	var hits := _ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec(100.0, 0.0)))

	assert_eq(hits.map(func(h): return h.collider), [glass, wall, target])
	if hits.size() == 3:
		assert_almost_eq(hits[0].damage, 100.0, 0.0001)
		assert_almost_eq(hits[1].damage, 90.0, 0.0001)
		assert_almost_eq(hits[2].damage, 45.0, 0.0001)


func test_trace_reaches_no_further_than_max_m():
	_slab(-5.0, &"car_door")
	await wait_physics_frames(2)

	var weapon := Weapon.new(_spec(40.0, 0.2))
	assert_eq(_ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 4.0, weapon).size(), 0)
	assert_eq(_ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 6.0, weapon).size(), 1)


func test_trace_skips_excluded_bodies():
	var shooter := _slab(-1.0)
	var target := _slab(-5.0)
	await wait_physics_frames(2)

	var ballistics := _ballistics()
	ballistics.exclude = [shooter.get_rid()]
	var hits := ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec(40.0, 0.2)))

	assert_eq(hits.size(), 1)
	if hits.size() == 1:
		assert_eq(hits[0].collider, target)


func test_trace_uses_the_weapon_with_its_attachments():
	var target := _slab(-5.0)
	await wait_physics_frames(2)

	var suppressor: AttachmentSpec = load("res://data/attachments/suppressor.tres")
	var weapon := Weapon.new(_spec(40.0, 0.2), [suppressor])
	var hits := _ballistics().trace(Vector3.ZERO, Vector3.FORWARD, 50.0, weapon)

	assert_eq(hits.size(), 1)
	if hits.size() == 1:
		assert_eq(hits[0].collider, target)
		assert_almost_eq(hits[0].damage, 38.0, 0.0001)


func test_trace_with_no_direction_hits_nothing():
	_slab(-5.0)
	await wait_physics_frames(2)

	assert_eq(_ballistics().trace(Vector3.ZERO, Vector3.ZERO, 50.0, Weapon.new(_spec(40.0, 0.2))), [])


func test_shot_directions_stay_inside_the_spread_cone():
	var spec := _spec(10.0, 0.0)
	spec.spread_deg = 5.0
	spec.pellets = 8
	var aim := Vector3(1.0, 0.5, -2.0)
	var dirs := Ballistics.shot_directions(aim, Weapon.new(spec), Rng.new(51723))

	assert_eq(dirs.size(), 8)
	for dir in dirs:
		assert_almost_eq(dir.length(), 1.0, 0.0001)
		assert_lt(rad_to_deg(dir.angle_to(aim)), 5.0001)
	assert_ne(dirs[0], dirs[1], "pellets scatter")


func test_shot_directions_repeat_for_the_same_seed():
	var spec := _spec(10.0, 0.0)
	spec.spread_deg = 3.0
	var weapon := Weapon.new(spec)
	assert_eq(
		Ballistics.shot_directions(Vector3.FORWARD, weapon, Rng.new(9)),
		Ballistics.shot_directions(Vector3.FORWARD, weapon, Rng.new(9))
	)


func test_zero_spread_shoots_straight():
	var spec := _spec(10.0, 0.0)
	spec.spread_deg = 0.0
	var dirs := Ballistics.shot_directions(Vector3(0.0, 0.0, -3.0), Weapon.new(spec), Rng.new(1))
	assert_eq(dirs.size(), 1)
	assert_almost_eq(dirs[0], Vector3.FORWARD, Vector3.ONE * 0.0001)


func test_first_stop_is_the_first_thing_no_round_gets_through():
	_slab(-2.0, &"glass")
	_slab(-4.0, &"car_door")
	var wall := _slab(-6.0)
	_slab(-8.0)
	await get_tree().physics_frame
	var space := get_viewport().find_world_3d().direct_space_state
	var stop := Ballistics.first_stop(space, Vector3.ZERO, Vector3(0.0, 0.0, -20.0))
	assert_same(stop.collider, wall, "past the glass and the car door, the first concrete")
	assert_almost_eq(stop.position.z, -5.9, 0.01)


func test_first_stop_is_empty_when_a_round_gets_there():
	_slab(-2.0, &"glass")
	_slab(-4.0, &"thin_wall")
	_slab(-30.0)
	await get_tree().physics_frame
	var space := get_viewport().find_world_3d().direct_space_state
	assert_true(Ballistics.first_stop(space, Vector3.ZERO, Vector3(0.0, 0.0, -20.0)).is_empty())


func test_first_stop_skips_excluded_bodies_and_stops_at_a_person():
	var own_cover := _slab(-1.0)
	var person := _slab(-5.0, Ballistics.FLESH)
	await get_tree().physics_frame
	var space := get_viewport().find_world_3d().direct_space_state
	var stop := Ballistics.first_stop(space, Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [own_cover.get_rid()])
	assert_same(stop.collider, person)
