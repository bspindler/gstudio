extends GutTest

const DISTRICT := "harbor"
const SCENES := ["glass_pane", "crate", "barrier", "car_window"]
const EAST := Vector3(1.0, 0.0, 0.0)

var clock: Clock.ManualClock
var heat: HeatState
var debris: Breakable.Debris
var context: Breakable.Context
var world_root: Node3D


func before_each():
	clock = Clock.ManualClock.new()
	heat = HeatState.new()
	world_root = add_child_autofree(Node3D.new())
	debris = Breakable.Debris.new(clock)
	world_root.add_child(debris)
	context = Breakable.Context.new(debris, heat, DISTRICT)


## A breakable from its scene, standing at pos and set up with the test's context.
func add_breakable(scene: String, pos: Vector3 = Vector3.ZERO) -> Breakable:
	var breakable: Breakable = load("res://scenes/breakables/%s.tscn" % scene).instantiate()
	breakable.position = pos
	world_root.add_child(breakable)
	breakable.setup(context)
	return breakable


## Counts how often the breakable's `broken` signal fires. GUT's watch_signals is avoided, as for throwables.
func breaks_of(breakable: Breakable) -> Array[int]:
	var count: Array[int] = [0]
	breakable.broken.connect(func() -> void: count[0] += 1)
	return count


## How many pieces the breakable's broken scene holds.
func piece_count(breakable: Breakable) -> int:
	var pieces: Node = autofree(breakable.broken_scene.instantiate())
	return pieces.get_children().filter(func(child: Node) -> bool: return child is RigidBody3D).size()


## The bodies still standing under the breakable: its whole form.
func whole_bodies(breakable: Breakable) -> Array[Node]:
	return breakable.get_children().filter(
		func(child: Node) -> bool: return child is CollisionObject3D and not child.is_queued_for_deletion()
	)


## A broken scene of `count` small boxes, for filling the debris quickly.
func rubble_scene(count: int) -> PackedScene:
	var root := Node3D.new()
	for i in count:
		var piece := RigidBody3D.new()
		piece.name = "Piece%d" % i
		piece.gravity_scale = 0.0
		piece.collision_layer = 0
		piece.collision_mask = 0
		root.add_child(piece)
		piece.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func add_rubble_breakable(pieces: int) -> Breakable:
	var breakable := Breakable.new()
	breakable.threshold = 1.0
	breakable.broken_scene = rubble_scene(pieces)
	world_root.add_child(breakable)
	breakable.setup(context)
	return breakable


func test_each_scene_is_a_breakable_with_a_whole_and_a_broken_form():
	for scene: String in SCENES:
		var breakable := add_breakable(scene)
		assert_gt(breakable.threshold, 0.0, "%s has a threshold" % scene)
		assert_eq(whole_bodies(breakable).size(), 1, "%s has one whole body" % scene)
		assert_not_null(breakable.broken_scene, "%s has a broken scene" % scene)
		assert_gt(piece_count(breakable), 3, "%s breaks into several pieces" % scene)


func test_below_threshold_stays_whole():
	var crate := add_breakable("crate")
	var breaks := breaks_of(crate)
	crate.hit(crate.threshold - 0.1, crate.global_position, EAST)
	assert_false(crate.is_broken())
	assert_eq(whole_bodies(crate).size(), 1, "the whole crate still stands")
	assert_eq(debris.count(), 0, "no pieces")
	assert_eq(breaks[0], 0, "no broken signal")


func test_above_threshold_breaks_into_pieces():
	var crate := add_breakable("crate", Vector3(10.0, 0.0, -4.0))
	var breaks := breaks_of(crate)
	var pieces := piece_count(crate)
	crate.hit(crate.threshold, crate.global_position, EAST)
	assert_true(crate.is_broken())
	assert_eq(whole_bodies(crate).size(), 0, "the whole crate is gone")
	assert_eq(debris.count(), pieces, "every piece of the broken scene is in the world")
	assert_eq(breaks[0], 1)
	for piece in debris.pieces():
		assert_true(piece is RigidBody3D)
		assert_lt(piece.global_position.distance_to(Vector3(10.0, 0.5, -4.0)), 1.0, "pieces lie where the crate stood")


func test_pieces_keep_their_place_when_the_breakable_is_turned():
	var pane := add_breakable("glass_pane", Vector3(5.0, 0.0, 0.0))
	pane.rotation.y = PI / 2.0
	pane.hit(pane.threshold, pane.global_position, EAST)
	for piece in debris.pieces():
		# The pane is wide along its own x, so turned a quarter its pieces are spread along z and not along x.
		assert_almost_eq(piece.global_position.x, 5.0, 0.05)


func test_breaks_only_once():
	var crate := add_breakable("crate")
	var breaks := breaks_of(crate)
	crate.hit(100.0, crate.global_position, EAST)
	var pieces := debris.count()
	crate.hit(100.0, crate.global_position, EAST)
	assert_eq(breaks[0], 1)
	assert_eq(debris.count(), pieces, "a second hit makes no more pieces")
	await wait_physics_frames(2)
	assert_true(is_instance_valid(crate), "the broken breakable stays, so its owner can still ask is_broken")


func test_pieces_inherit_impulse():
	var crate := add_breakable("crate")
	var amount := crate.threshold
	crate.hit(amount, crate.global_position + Vector3(-0.5, 0.5, 0.0), EAST * 3.0)
	var momentum := Vector3.ZERO
	for piece in debris.pieces():
		momentum += piece.linear_velocity * piece.mass
		assert_gt(piece.linear_velocity.x, 0.0, "every piece moves the way the hit pushed")
	var expected := EAST * amount * Breakable.IMPULSE_PER_AMOUNT
	assert_almost_eq(momentum.x, expected.x, 0.01, "the pieces carry the hit's whole impulse between them")
	assert_almost_eq(momentum.y, 0.0, 0.01)
	assert_almost_eq(momentum.z, 0.0, 0.01)


func test_pieces_nearest_the_hit_fly_fastest():
	var pane := add_breakable("glass_pane")
	var point := pane.global_position + Vector3(-1.0, 0.2, 0.0)
	pane.hit(10.0, point, Vector3.FORWARD)
	var nearest: RigidBody3D
	var farthest: RigidBody3D
	for piece in debris.pieces():
		if nearest == null or piece.global_position.distance_to(point) < nearest.global_position.distance_to(point):
			nearest = piece
		if farthest == null or piece.global_position.distance_to(point) > farthest.global_position.distance_to(point):
			farthest = piece
	assert_gt(nearest.linear_velocity.length(), farthest.linear_velocity.length())


func test_piece_speed_is_capped():
	var crate := add_breakable("crate")
	crate.hit(1_000_000.0, crate.global_position, EAST)
	for piece in debris.pieces():
		assert_almost_eq(piece.linear_velocity.length(), Breakable.MAX_PIECE_SPEED, 0.001)


func test_hit_without_a_direction_drops_the_pieces_where_they_are():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold, crate.global_position, Vector3.ZERO)
	assert_true(crate.is_broken())
	for piece in debris.pieces():
		assert_eq(piece.linear_velocity, Vector3.ZERO)


func test_pieces_fall_in_a_heap_and_do_not_burst_apart():
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(20.0, 1.0, 20.0)
	floor_shape.shape = slab
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	world_root.add_child(floor_body)
	for scene: String in ["crate", "barrier", "glass_pane"]:
		var breakable := add_breakable(scene)
		await wait_physics_frames(2)
		breakable.damage(breakable.threshold, null)
		var fastest := 0.0
		for frame in 30:
			await wait_physics_frames(1)
			for piece in debris.pieces():
				fastest = maxf(fastest, piece.linear_velocity.length())
		# Nothing here pushes the pieces: falling a metre is the most speed any should pick up.
		assert_lt(fastest, 5.0, "%s pieces are not thrown apart by overlapping the whole or each other" % scene)
		for piece in debris.pieces():
			assert_gt(piece.global_position.y, -0.1, "%s pieces rest on the floor" % scene)
			assert_lt(Vector2(piece.global_position.x, piece.global_position.z).length(), 2.5)
			piece.free()
		debris.update()


func test_pieces_sleep_after_4s():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold, crate.global_position, Vector3.ZERO)
	for piece in debris.pieces():
		piece.gravity_scale = 0.0
	clock.set_now(3.9)
	debris.update()
	assert_eq(debris.pieces().filter(func(p: RigidBody3D) -> bool: return p.sleeping).size(), 0, "awake at 3.9 s")
	clock.set_now(4.0)
	debris.update()
	assert_eq(debris.pieces().filter(func(p: RigidBody3D) -> bool: return not p.sleeping).size(), 0, "asleep at 4 s")


func test_a_piece_still_flying_at_4s_is_left_awake_until_it_slows():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold, crate.global_position, Vector3.ZERO)
	var flying := debris.pieces()[0]
	flying.linear_velocity = Vector3(0.0, -6.0, 0.0)
	clock.set_now(4.0)
	debris.update()
	assert_false(flying.sleeping, "not frozen in mid-air")
	flying.linear_velocity = Vector3.ZERO
	debris.update()
	assert_true(flying.sleeping)


func test_pieces_despawn_after_30s():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold, crate.global_position, Vector3.ZERO)
	var old_pieces := debris.pieces()
	clock.set_now(20.0)
	var barrier := add_breakable("barrier", Vector3(6.0, 0.0, 0.0))
	barrier.hit(barrier.threshold, barrier.global_position, Vector3.ZERO)
	var newer := debris.count() - old_pieces.size()
	clock.set_now(29.9)
	debris.update()
	assert_eq(debris.count(), old_pieces.size() + newer, "all there at 29.9 s")
	clock.set_now(30.0)
	debris.update()
	assert_eq(debris.count(), newer, "the crate's pieces are gone at 30 s; the barrier's are 10 s old")
	await wait_physics_frames(2)
	for piece in old_pieces:
		assert_false(is_instance_valid(piece), "despawned pieces leave the world")


func test_debris_tidies_itself_every_physics_frame():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold, crate.global_position, Vector3.ZERO)
	clock.set_now(30.0)
	await wait_physics_frames(2)
	assert_eq(debris.count(), 0)


func test_piece_cap_200():
	assert_eq(Breakable.Debris.MAX_PIECES, 200)
	var first := add_rubble_breakable(120)
	first.hit(1.0, Vector3.ZERO, Vector3.ZERO)
	var oldest := debris.pieces()
	clock.advance(1.0)
	var second := add_rubble_breakable(120)
	second.hit(1.0, Vector3.ZERO, Vector3.ZERO)
	assert_eq(debris.count(), 200, "never more than 200 pieces")
	var kept := debris.pieces()
	for i in 40:
		assert_false(kept.has(oldest[i]), "the 40 oldest pieces went first")
	assert_true(kept.has(oldest[40]), "the 41st oldest is still there")
	await wait_physics_frames(2)
	assert_false(is_instance_valid(oldest[0]), "pieces over the cap leave the world")
	assert_true(is_instance_valid(oldest[40]))


func test_breaking_adds_property_damage_heat():
	var crate := add_breakable("crate")
	crate.hit(crate.threshold - 0.1, crate.global_position, EAST)
	assert_eq(heat.get_heat(DISTRICT), 0.0, "a hit that breaks nothing raises no heat")
	crate.hit(crate.threshold, crate.global_position, EAST)
	assert_eq(heat.get_heat(DISTRICT), HeatState.EVENT_HEAT[&"property_damage"])
	crate.hit(crate.threshold, crate.global_position, EAST)
	assert_eq(heat.get_heat(DISTRICT), HeatState.EVENT_HEAT[&"property_damage"], "only once")


func test_breaks_without_heat_or_debris():
	var no_heat := add_breakable("crate")
	no_heat.setup(Breakable.Context.new(debris, null, DISTRICT))
	no_heat.hit(no_heat.threshold, no_heat.global_position, EAST)
	assert_true(no_heat.is_broken())

	var bare: Breakable = load("res://scenes/breakables/crate.tscn").instantiate()
	bare.position = Vector3(8.0, 0.0, 0.0)
	world_root.add_child(bare)
	var before := debris.count()
	bare.hit(bare.threshold, bare.global_position, EAST)
	assert_true(bare.is_broken())
	assert_eq(debris.count(), before, "with no context, its pieces are in no debris")
	var own_pieces := bare.get_children().filter(func(child: Node) -> bool: return child is RigidBody3D)
	assert_eq(own_pieces.size(), piece_count(bare), "they stay under the breakable itself")
	assert_lt(own_pieces[0].global_position.distance_to(Vector3(8.0, 0.5, 0.0)), 1.0)


func test_breakable_with_no_broken_scene_just_goes():
	var breakable := Breakable.new()
	breakable.threshold = 5.0
	breakable.add_child(StaticBody3D.new())
	world_root.add_child(breakable)
	breakable.setup(context)
	breakable.hit(5.0, Vector3.ZERO, EAST)
	assert_true(breakable.is_broken())
	assert_eq(whole_bodies(breakable).size(), 0)
	assert_eq(debris.count(), 0)


func test_damage_breaks_like_a_hit():
	var crate := add_breakable("crate")
	crate.damage(crate.threshold - 0.1, null)
	assert_false(crate.is_broken())
	crate.damage(crate.threshold, self)
	assert_true(crate.is_broken())


func test_frag_breaks_a_crate_and_a_window_nearby():
	var crate := add_breakable("crate", Vector3(2.0, 0.0, 0.0))
	var window := add_breakable("glass_pane", Vector3(0.0, 0.0, -5.0))
	var far_crate := add_breakable("crate", Vector3(7.0, 0.0, 0.0))
	var frag: Throwable = load("res://scenes/throwables/frag.tscn").instantiate()
	frag.freeze = true
	frag.position = Vector3(0.0, 0.5, 0.0)
	world_root.add_child(frag)
	frag.arm(Throwable.Context.new(clock, null, null, DISTRICT))
	await wait_physics_frames(2)
	frag.detonate()
	assert_true(crate.is_broken(), "2 m from a frag")
	assert_true(window.is_broken(), "glass goes at any blast that reaches it")
	assert_false(far_crate.is_broken(), "7 m away the blast is too weak for a crate")


func test_glass_is_glass_to_a_bullet_whole_and_broken():
	for scene: String in ["glass_pane", "car_window"]:
		var glass := add_breakable(scene)
		assert_eq(Ballistics.material_of(whole_bodies(glass)[0]), &"glass", "%s whole" % scene)
		glass.hit(glass.threshold, glass.global_position, Vector3.ZERO)
		assert_gt(debris.count(), 0)
		for piece in debris.pieces():
			assert_eq(Ballistics.material_of(piece), &"glass", "%s piece" % scene)
		for piece in debris.pieces():
			piece.free()
		debris.update()


func test_crates_and_barriers_are_thin_cover():
	for scene: String in ["crate", "barrier"]:
		var cover := add_breakable(scene)
		assert_eq(Ballistics.material_of(whole_bodies(cover)[0]), &"thin_wall", scene)


func test_a_bullet_finds_the_breakable_behind_the_body_it_hits():
	var pane := add_breakable("glass_pane")
	await wait_physics_frames(2)
	var rifle := Weapon.new(load("res://data/weapons/kr_rifle.tres"))
	var ballistics := Ballistics.new(world_root.get_world_3d().direct_space_state)
	var hits := ballistics.trace(Vector3(0.0, 0.7, 5.0), Vector3.FORWARD, 20.0, rifle)
	assert_eq(hits.size(), 1)
	var body: Node = hits[0].collider
	assert_eq(body.owner, pane, "the body's owner is the breakable, which is where damage() lives")
	body.owner.hit(hits[0].damage, hits[0].point, Vector3.FORWARD)
	assert_true(pane.is_broken())


func test_car_window_is_out_of_the_way_of_car_bodies():
	var window := add_breakable("car_window")
	var body: CollisionObject3D = whole_bodies(window)[0]
	assert_eq(body.collision_layer & 1, 0, "not on the world layer, so the car it sits in does not collide with it")
	assert_eq(body.collision_mask, 0)


# --- follow-ups from the first review ---


func test_only_the_whole_form_goes_when_it_breaks():
	var window := add_breakable("car_window")
	var keepsake := Node3D.new()
	keepsake.name = "Decal"
	window.add_child(keepsake)
	window.hit(window.threshold, window.global_position, EAST)
	assert_true(window.is_broken())
	await wait_physics_frames(2)
	assert_true(is_instance_valid(keepsake), "a child that is not part of the whole form stays")
	assert_eq(keepsake.get_parent(), window)
	assert_eq(whole_bodies(window).size(), 0, "the whole pane is gone")
	assert_null(window.get_node_or_null("Whole"))


func test_the_whole_form_is_out_of_the_physics_world_at_once():
	var pane := add_breakable("glass_pane")
	await wait_physics_frames(2)
	var space := world_root.get_world_3d().direct_space_state
	var through := PhysicsRayQueryParameters3D.create(Vector3(0.0, 0.7, 5.0), Vector3(0.0, 0.7, -5.0))
	var body: CollisionObject3D = whole_bodies(pane)[0]
	assert_eq(space.intersect_ray(through).get("collider"), body, "whole, the pane stops the ray")
	pane.hit(pane.threshold, pane.global_position, Vector3.ZERO)
	# The same frame: the whole body is only queued for deletion, but nothing can find it any more.
	assert_true(is_instance_valid(body))
	assert_eq(body.collision_layer, 0)
	assert_eq(body.collision_mask, 0)
	var found: Variant = space.intersect_ray(through).get("collider")
	assert_ne(found, body, "a second bullet this frame does not hit the pane that just broke")


func test_a_context_whose_debris_is_gone_keeps_the_pieces_under_the_breakable():
	var crate := add_breakable("crate")
	var pieces := piece_count(crate)
	debris.free()
	crate.hit(crate.threshold, crate.global_position, EAST)
	assert_true(crate.is_broken(), "it still breaks, with no error")
	var kept := crate.get_children().filter(func(child: Node) -> bool: return child is RigidBody3D)
	assert_eq(kept.size(), pieces)
	assert_gt(heat.get_heat(DISTRICT), 0.0, "and the heat is still raised")
	# before_each makes a new one; this keeps after_each from freeing the dead one twice.
	debris = Breakable.Debris.new(clock)
	world_root.add_child(debris)
