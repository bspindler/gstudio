extends GutTest

const DISTRICT := "harbor"
const GROUND_ZERO := Vector3(0.0, 1.0, 0.0)
const NORTH := Vector3(0.0, 0.0, -1.0)

var clock: Clock.ManualClock
var sight: Sight
var heat: HeatState
var context: Throwable.Context
var world_root: Node3D


## Stands in for a character until Health (Task 17) and EnemyAI (Task 19) exist: it records what a throwable does
## to it through the same damage / blind / stun methods.
class Person:
	extends StaticBody3D

	var hp := 100.0
	var damage_taken := 0.0
	var damage_sources: Array = []
	var blinded_for := 0.0
	var stunned_for := 0.0
	## Another node that leaves the world the moment this person is killed.
	var takes_down_with_it: Node

	func damage(amount: float, source: Variant) -> void:
		damage_taken += amount
		damage_sources.append(source)
		hp = maxf(hp - amount, 0.0)
		if hp <= 0.0 and is_instance_valid(takes_down_with_it):
			takes_down_with_it.free()

	func blind(seconds: float) -> void:
		blinded_for = seconds

	func stun(seconds: float) -> void:
		stunned_for = seconds


## A character whose physics body is a child of the node that carries the methods, as in a character scene.
class PersonRoot:
	extends Node3D

	var hp := 100.0
	var damage_taken := 0.0
	var stunned_for := 0.0

	func damage(amount: float, _source: Variant) -> void:
		damage_taken += amount
		hp = maxf(hp - amount, 0.0)

	func stun(seconds: float) -> void:
		stunned_for = seconds


func before_each():
	clock = Clock.ManualClock.new()
	heat = HeatState.new()
	world_root = add_child_autofree(Node3D.new())
	sight = Sight.new(clock, world_root.get_world_3d())
	context = Throwable.Context.new(clock, sight, heat, DISTRICT)


func ball_shape(radius: float = 0.4) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = radius
	shape.shape = ball
	return shape


## Adds a person at pos, facing along `facing`.
func add_person(pos: Vector3, facing: Vector3 = NORTH) -> Person:
	var person := Person.new()
	person.add_child(ball_shape())
	world_root.add_child(person)
	person.look_at_from_position(pos, pos + facing)
	return person


func add_crate(pos: Vector3, mass: float = 10.0) -> RigidBody3D:
	var crate := RigidBody3D.new()
	crate.mass = mass
	crate.gravity_scale = 0.0
	crate.add_child(ball_shape())
	crate.position = pos
	world_root.add_child(crate)
	return crate


func add_wall(center: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = Sight.SIGHT_BLOCKERS_MASK
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = center
	world_root.add_child(wall)
	return wall


## A throwable of the given kind from its scene, armed and held still at pos.
func add_throwable(kind: String, pos: Vector3 = GROUND_ZERO, thrower: Node = null) -> Throwable:
	var throwable: Throwable = load("res://scenes/throwables/%s.tscn" % kind).instantiate()
	throwable.freeze = true
	throwable.position = pos
	world_root.add_child(throwable)
	throwable.arm(context, thrower)
	return throwable


## Lets the physics server take in the bodies just added, then sets the throwable off.
func set_off(throwable: Throwable) -> void:
	await wait_physics_frames(2)
	throwable.detonate()


## Collects where the throwable goes off, once for each time its `detonated` signal fires. GUT's watch_signals is
## not used on throwables: they free themselves, and GUT can hang at the end of a test that watched freed objects.
func detonations_of(throwable: Throwable) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	throwable.detonated.connect(func(pos: Vector3) -> void: positions.append(pos))
	return positions


func test_each_scene_is_a_throwable_of_its_kind():
	for kind: String in ["frag", "flash", "smoke", "concussion"]:
		var throwable: Throwable = autofree(load("res://scenes/throwables/%s.tscn" % kind).instantiate())
		assert_eq(throwable.kind, StringName(kind))
		assert_true(Throwable.KINDS.has(throwable.kind), "%s has a spec" % kind)


func test_fuse_is_2_5s_on_the_game_clock():
	var frag := add_throwable("frag", Vector3(3.0, 1.0, 4.0))
	var went_off_at := detonations_of(frag)
	clock.set_now(2.4)
	await wait_physics_frames(2)
	assert_eq(went_off_at, [] as Array[Vector3], "not yet at 2.4 s")
	clock.set_now(2.5)
	await wait_physics_frames(2)
	assert_eq(went_off_at, [Vector3(3.0, 1.0, 4.0)] as Array[Vector3], "goes off at 2.5 s, where it lies")


func test_unarmed_throwable_never_goes_off():
	var frag: Throwable = load("res://scenes/throwables/frag.tscn").instantiate()
	frag.freeze = true
	world_root.add_child(frag)
	var went_off_at := detonations_of(frag)
	clock.set_now(60.0)
	await wait_physics_frames(2)
	assert_eq(went_off_at.size(), 0)


func test_detonates_once_and_leaves_the_world():
	var person := add_person(GROUND_ZERO + Vector3(2.0, 0.0, 0.0))
	var frag := add_throwable("frag")
	var went_off_at := detonations_of(frag)
	await set_off(frag)
	frag.detonate()
	assert_eq(went_off_at.size(), 1, "the second call does nothing")
	assert_eq(person.damage_sources.size(), 1)
	await wait_physics_frames(2)
	assert_false(is_instance_valid(frag), "freed after it goes off")


func test_frag_damage_falloff():
	var at_centre := add_person(GROUND_ZERO)
	var at_2m := add_person(GROUND_ZERO + Vector3(2.0, 0.0, 0.0))
	var at_4m := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 4.0))
	var at_6m := add_person(GROUND_ZERO + Vector3(-6.0, 0.0, 0.0))
	var at_10m := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -10.0))
	var thrower: Node = autofree(Node.new())
	await set_off(add_throwable("frag", GROUND_ZERO, thrower))
	assert_almost_eq(at_centre.damage_taken, 120.0, 0.01)
	assert_almost_eq(at_2m.damage_taken, 90.0, 0.01)
	assert_almost_eq(at_4m.damage_taken, 60.0, 0.01)
	assert_almost_eq(at_6m.damage_taken, 30.0, 0.01)
	assert_eq(at_10m.damage_taken, 0.0, "outside the 8 m radius")
	assert_eq(at_10m.damage_sources.size(), 0, "never touched")
	assert_eq(at_2m.damage_sources, [thrower], "the thrower is the damage source")


func test_frag_damages_a_character_whose_body_is_a_child():
	var root := PersonRoot.new()
	var body := StaticBody3D.new()
	body.add_child(ball_shape())
	root.add_child(body)
	body.owner = root
	root.position = GROUND_ZERO + Vector3(4.0, 0.0, 0.0)
	world_root.add_child(root)
	await set_off(add_throwable("frag"))
	assert_almost_eq(root.damage_taken, 60.0, 0.01)


func test_frag_hits_a_many_bodied_character_once():
	var root := PersonRoot.new()
	for i in 3:
		var body := StaticBody3D.new()
		body.add_child(ball_shape())
		root.add_child(body)
		body.owner = root
	root.position = GROUND_ZERO + Vector3(4.0, 0.0, 0.0)
	world_root.add_child(root)
	await set_off(add_throwable("frag"))
	assert_almost_eq(root.damage_taken, 60.0, 0.01)


func test_frag_heat_is_shots_fired_plus_wounded_and_killed():
	add_person(GROUND_ZERO + Vector3(6.0, 0.0, 0.0))  # 30 damage: wounded
	add_person(GROUND_ZERO + Vector3(1.0, 0.0, 0.0))  # 105 damage: killed
	await set_off(add_throwable("frag"))
	var expected: float = HeatState.EVENT_HEAT[&"shots_fired"] + HeatState.EVENT_HEAT[&"wounded"] + HeatState.EVENT_HEAT[&"killed"]
	assert_almost_eq(heat.get_heat(DISTRICT), expected, 0.01)


func test_frag_that_hurts_nobody_adds_only_shots_fired():
	add_crate(GROUND_ZERO + Vector3(2.0, 0.0, 0.0))
	await set_off(add_throwable("frag"))
	assert_almost_eq(heat.get_heat(DISTRICT), 8.0, 0.01)


func test_frag_hurting_its_thrower_adds_no_wounded_heat():
	var thrower := add_person(GROUND_ZERO + Vector3(6.0, 0.0, 0.0))
	await set_off(add_throwable("frag", GROUND_ZERO, thrower))
	assert_almost_eq(thrower.damage_taken, 30.0, 0.01, "your own frag still hurts you")
	assert_almost_eq(heat.get_heat(DISTRICT), 8.0, 0.01)


func test_frag_pushes_rigid_bodies():
	var near := add_crate(GROUND_ZERO + Vector3(2.0, 0.0, 0.0))
	var far := add_crate(GROUND_ZERO + Vector3(0.0, 0.0, -6.0))
	var outside := add_crate(GROUND_ZERO + Vector3(-10.0, 0.0, 0.0))
	await set_off(add_throwable("frag"))
	await wait_physics_frames(2)
	assert_gt(near.linear_velocity.x, 1.0, "pushed away from the blast along +x")
	assert_almost_eq(near.linear_velocity.z, 0.0, 0.01)
	assert_lt(far.linear_velocity.z, -0.1, "pushed away from the blast along -z")
	assert_gt(near.linear_velocity.length(), far.linear_velocity.length(), "the nearer body is pushed harder")
	assert_eq(outside.linear_velocity, Vector3.ZERO, "outside the 8 m radius")


func test_frag_blocked_by_wall():
	var behind_wall := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -4.0))
	var in_the_open := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 4.0))
	var crate_behind_wall := add_crate(GROUND_ZERO + Vector3(1.0, 0.0, -4.0))
	var crate_in_the_open := add_crate(GROUND_ZERO + Vector3(4.0, 0.0, 0.0))
	add_wall(GROUND_ZERO + Vector3(0.0, 0.0, -2.0), Vector3(8.0, 6.0, 0.5))
	await set_off(add_throwable("frag"))
	await wait_physics_frames(2)
	assert_eq(behind_wall.damage_taken, 0.0, "the wall stops the blast")
	assert_almost_eq(in_the_open.damage_taken, 60.0, 0.01, "nothing in the way")
	assert_eq(crate_behind_wall.linear_velocity, Vector3.ZERO, "the wall stops the push too")
	assert_gt(crate_in_the_open.linear_velocity.x, 1.0)
	assert_almost_eq(heat.get_heat(DISTRICT), 8.0 + 15.0, 0.01, "shots fired and one wounded")


func test_frag_reaches_through_cover_that_is_not_a_sight_blocker():
	var behind_car := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -4.0))
	var car := add_wall(GROUND_ZERO + Vector3(0.0, 0.0, -2.0), Vector3(8.0, 6.0, 0.5))
	car.collision_layer = 1
	await set_off(add_throwable("frag"))
	assert_almost_eq(behind_car.damage_taken, 60.0, 0.01)


func test_frag_skips_a_target_freed_mid_blast():
	# Each takes the other out of the world when killed, so whichever the blast reaches first frees the second.
	var one := add_person(GROUND_ZERO + Vector3(1.0, 0.0, 0.0))
	var other := add_person(GROUND_ZERO + Vector3(-1.0, 0.0, 0.0))
	one.takes_down_with_it = other
	other.takes_down_with_it = one
	var bystander := add_person(GROUND_ZERO + Vector3(6.0, 0.0, 0.0))
	await set_off(add_throwable("frag"))
	assert_true(is_instance_valid(one) != is_instance_valid(other), "one of the pair was freed mid-blast")
	assert_almost_eq(bystander.damage_taken, 30.0, 0.01, "the rest of the blast still lands")
	assert_almost_eq(heat.get_heat(DISTRICT), 8.0 + 30.0 + 15.0, 0.01, "one killed, one wounded")


func test_concussion_blocked_by_wall():
	var behind_wall := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -4.0))
	var in_the_open := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 4.0))
	add_wall(GROUND_ZERO + Vector3(0.0, 0.0, -2.0), Vector3(8.0, 6.0, 0.5))
	await set_off(add_throwable("concussion"))
	assert_eq(behind_wall.stunned_for, 0.0, "the wall stops the blast")
	assert_eq(in_the_open.stunned_for, 3.0, "nothing in the way")


func test_flash_blinds_only_facing():
	var east := Vector3(10.0, 0.0, 0.0)
	var facing_it := add_person(GROUND_ZERO + east, Vector3.LEFT)
	var back_turned := add_person(GROUND_ZERO - east, Vector3.LEFT)
	var at_69_deg := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 10.0), NORTH.rotated(Vector3.UP, deg_to_rad(69.0)))
	var at_71_deg := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 8.0), NORTH.rotated(Vector3.UP, deg_to_rad(71.0)))
	var too_far := add_person(GROUND_ZERO + Vector3(13.0, 0.0, 3.0), Vector3.LEFT)
	var behind_wall := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -10.0), Vector3.BACK)
	add_wall(GROUND_ZERO + Vector3(0.0, 0.0, -5.0), Vector3(6.0, 6.0, 1.0))
	await set_off(add_throwable("flash"))
	assert_eq(facing_it.blinded_for, 4.0, "facing the flash")
	assert_eq(back_turned.blinded_for, 0.0, "back turned")
	assert_eq(at_69_deg.blinded_for, 4.0, "69 degrees off facing it")
	assert_eq(at_71_deg.blinded_for, 0.0, "71 degrees off facing it")
	assert_eq(too_far.blinded_for, 0.0, "outside the 12 m radius")
	assert_eq(behind_wall.blinded_for, 0.0, "a wall is in the way")
	assert_eq(facing_it.damage_taken, 0.0)
	assert_eq(heat.get_heat(DISTRICT), 0.0, "a flashbang adds no heat")


func test_smoke_registers_12s():
	var smoke_pos := Vector3(0.0, 1.0, -25.0)
	var eye := Vector3(0.0, 1.0, 0.0)
	var target := Vector3(0.0, 1.0, -50.0)
	clock.set_now(100.0)
	await set_off(add_throwable("smoke", smoke_pos))
	assert_false(sight.can_see(eye, NORTH, 110.0, 90.0, target), "blocked as soon as it goes off")
	# These two sight lines pass 5.4 m and 6.7 m from the cloud's centre: the cloud is 6 m in radius.
	assert_false(sight.can_see(eye, NORTH, 110.0, 90.0, Vector3(11.0, 1.0, -50.0)), "sight line clips the cloud")
	assert_true(sight.can_see(eye, NORTH, 110.0, 90.0, Vector3(14.0, 1.0, -50.0)), "sight line passes beside the cloud")
	clock.set_now(111.9)
	assert_false(sight.can_see(eye, NORTH, 110.0, 90.0, target), "still blocked after 11.9 s")
	clock.set_now(112.1)
	assert_true(sight.can_see(eye, NORTH, 110.0, 90.0, target), "clear after 12.1 s")
	assert_eq(heat.get_heat(DISTRICT), 0.0, "smoke adds no heat")


func test_concussion_stuns_without_damage_and_adds_3_heat():
	var near := add_person(GROUND_ZERO + Vector3(3.0, 0.0, 0.0))
	var back_turned := add_person(GROUND_ZERO + Vector3(0.0, 0.0, -6.5), NORTH)
	var outside := add_person(GROUND_ZERO + Vector3(0.0, 0.0, 7.5))
	await set_off(add_throwable("concussion"))
	assert_eq(near.stunned_for, 3.0)
	assert_eq(back_turned.stunned_for, 3.0, "a concussion works whichever way they face")
	assert_eq(outside.stunned_for, 0.0, "outside the 7 m radius")
	assert_eq(near.damage_taken, 0.0)
	assert_eq(near.hp, 100.0)
	assert_eq(heat.get_heat(DISTRICT), 3.0)


func test_throwable_without_a_context_goes_off_quietly():
	var person := add_person(GROUND_ZERO + Vector3(2.0, 0.0, 0.0), Vector3.LEFT)
	context = Throwable.Context.new(clock, null, null, DISTRICT)
	for kind: String in ["frag", "flash", "smoke", "concussion"]:
		var throwable := add_throwable(kind)
		var went_off_at := detonations_of(throwable)
		await set_off(throwable)
		assert_eq(went_off_at.size(), 1, kind)
	assert_almost_eq(person.damage_taken, 90.0, 0.01)
	assert_eq(person.blinded_for, 4.0, "with no Sight service, facing alone decides")
	assert_eq(person.stunned_for, 3.0)


func test_carry_limit_2():
	var pouch := Throwable.Pouch.new()
	assert_eq(Throwable.MAX_CARRIED_PER_KIND, 2)
	assert_eq(pouch.count(&"frag"), 0)
	assert_eq(pouch.add(&"frag"), 1)
	assert_eq(pouch.add(&"frag"), 1)
	assert_eq(pouch.add(&"frag"), 0, "a third frag does not fit")
	assert_eq(pouch.count(&"frag"), 2)
	assert_eq(pouch.add(&"smoke", 5), 2, "only two of five fit")
	assert_eq(pouch.count(&"smoke"), 2)
	assert_eq(pouch.add(&"flash"), 1, "each kind has its own limit")
	assert_eq(pouch.add(&"concussion", 2), 2)
	assert_eq(pouch.count(&"flash"), 1)


func test_pouch_take_and_clear():
	var pouch := Throwable.Pouch.new()
	pouch.add(&"flash", 2)
	assert_true(pouch.take(&"flash"))
	assert_eq(pouch.count(&"flash"), 1)
	assert_eq(pouch.add(&"flash", 2), 1, "room for one more after one is thrown")
	assert_true(pouch.take(&"flash"))
	assert_true(pouch.take(&"flash"))
	assert_false(pouch.take(&"flash"), "none left")
	assert_false(pouch.take(&"smoke"), "never carried")
	pouch.add(&"frag", 2)
	pouch.clear()
	assert_eq(pouch.count(&"frag"), 0, "going down loses the throwables carried")


func test_pouch_refuses_unknown_kinds():
	var pouch := Throwable.Pouch.new()
	assert_eq(pouch.add(&"molotov"), 0)
	assert_eq(pouch.count(&"molotov"), 0)
	assert_push_warning("molotov")


func test_throwable_of_unknown_kind_does_nothing_and_warns():
	var person := add_person(GROUND_ZERO + Vector3(2.0, 0.0, 0.0))
	var throwable := add_throwable("frag")
	throwable.kind = &"molotov"
	var went_off_at := detonations_of(throwable)
	await set_off(throwable)
	assert_eq(went_off_at.size(), 0)
	assert_eq(person.damage_taken, 0.0)
	assert_eq(heat.get_heat(DISTRICT), 0.0)
	assert_push_warning("molotov")
