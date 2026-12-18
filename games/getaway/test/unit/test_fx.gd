extends GutTest

const GROUND_ZERO := Vector3(3.0, 1.0, -2.0)

var fx: Fx
var world_root: Node3D


func before_each():
	world_root = add_child_autofree(Node3D.new())
	fx = Fx.new()
	world_root.add_child(fx)


## Every particle emitter in an effect: its root and any below it.
func _emitters(effect: Node) -> Array[GPUParticles3D]:
	return Fx.emitters(effect)


## The effects of one kind now in the world under `parent`.
func _effects(kind: StringName, parent: Node = fx) -> Array[Node]:
	var found: Array[Node] = []
	for child in parent.get_children():
		if child.scene_file_path == Fx.SCENES[kind]:
			found.append(child)
	return found


func _spec() -> WeaponSpec:
	var spec := WeaponSpec.new()
	spec.id = &"test_gun"
	spec.damage = 40.0
	spec.penetration = 0.2
	spec.rpm = 600.0
	spec.mag = 2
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
	world_root.add_child(body)
	return body


func _throwable(kind: String) -> Throwable:
	var throwable: Throwable = load("res://scenes/throwables/%s.tscn" % kind).instantiate()
	throwable.freeze = true
	throwable.position = GROUND_ZERO
	world_root.add_child(throwable)
	throwable.arm(Throwable.Context.new(Clock.ManualClock.new(), null, null, "harbor"))
	return throwable


# --- the nine scenes ---


func test_there_are_nine_effects():
	var kinds: Array = Fx.SCENES.keys().map(func(kind): return String(kind))
	kinds.sort()
	assert_eq(
		kinds,
		[
			"concussion_puff", "explosion", "flash_burst", "impact_dust", "impact_sparks", "muzzle_flash",
			"rain_splash", "smoke_cloud", "tyre_smoke",
		]
	)


func test_every_fx_scene_loads_and_emits():
	var effects := {}
	for kind in Fx.SCENES:
		var scene: PackedScene = load(Fx.SCENES[kind])
		assert_not_null(scene, "%s loads" % kind)
		var effect: Node3D = scene.instantiate()
		assert_true(effect is GPUParticles3D, "%s is a particle emitter" % kind)
		world_root.add_child(effect)
		Fx.set_emitting(effect, true)
		for emitter in _emitters(effect):
			assert_true(emitter.emitting, "%s/%s starts" % [kind, emitter.name])
		effects[kind] = effect
	await wait_seconds(0.5)
	for kind in effects:
		assert_true(is_instance_valid(effects[kind]), "%s is still there" % kind)
		for emitter in _emitters(effects[kind]):
			# A burst stops emitting once its lifetime is up, so only the short ones may have finished by now.
			if not emitter.one_shot or emitter.lifetime >= 1.5:
				assert_true(emitter.emitting, "%s/%s is still emitting" % [kind, emitter.name])


func test_every_emitter_has_something_to_draw():
	for kind in Fx.SCENES:
		for emitter in _emitters(autofree(Fx.make(kind))):
			assert_true(emitter.process_material is ParticleProcessMaterial, "%s/%s moves" % [kind, emitter.name])
			assert_not_null(emitter.draw_pass_1, "%s/%s has a mesh" % [kind, emitter.name])
			assert_not_null(emitter.draw_pass_1.surface_get_material(0), "%s/%s has a material" % [kind, emitter.name])


func test_bursts_are_one_shot_and_the_rest_wait_to_be_switched_on():
	for kind in Fx.SCENES:
		var continuous: bool = kind in Fx.CONTINUOUS
		for emitter in _emitters(autofree(Fx.make(kind))):
			assert_eq(emitter.one_shot, not continuous, "%s/%s one_shot" % [kind, emitter.name])
			assert_false(emitter.emitting, "%s/%s is off until started" % [kind, emitter.name])
	assert_eq(Fx.CONTINUOUS, [&"tyre_smoke", &"rain_splash"] as Array[StringName])


# --- the Low preset ---


func test_low_preset_scales_particle_amounts():
	for kind in Fx.SCENES:
		var high := _emitters(autofree(Fx.make(kind, "High")))
		var low := _emitters(autofree(Fx.make(kind, "Low")))
		assert_eq(low.size(), high.size())
		for i in high.size():
			var authored: int = high[i].amount
			assert_gt(authored, 1, "%s/%s has an amount worth scaling" % [kind, high[i].name])
			assert_eq(low[i].amount, maxi(1, roundi(authored * Fx.LOW_AMOUNT_SCALE)))
			assert_lt(low[i].amount, authored, "%s/%s has fewer particles on Low" % [kind, high[i].name])


func test_high_preset_keeps_the_authored_amounts():
	for kind in Fx.SCENES:
		var authored := _emitters(autofree(load(Fx.SCENES[kind]).instantiate()))
		var high := _emitters(autofree(Fx.make(kind, "High")))
		for i in authored.size():
			assert_eq(high[i].amount, authored[i].amount)


func test_spawner_uses_its_settings_preset():
	var settings := Settings.new()
	fx.settings = settings
	var high := fx.spawn(&"explosion", Transform3D.IDENTITY)
	settings.preset = "Low"
	var low := fx.spawn(&"explosion", Transform3D.IDENTITY)
	assert_lt(low.amount, high.amount)
	var attached := fx.attach(&"tyre_smoke", world_root)
	assert_lt(attached.amount, autofree(load(Fx.SCENES[&"tyre_smoke"]).instantiate()).amount)


func test_spawner_without_settings_is_high():
	assert_eq(fx.spawn(&"explosion", Transform3D.IDENTITY).amount, autofree(Fx.make(&"explosion")).amount)


# --- spawning ---


func test_spawn_puts_a_burst_in_the_world_and_starts_it():
	var effect := fx.spawn(&"explosion", Transform3D(Basis.IDENTITY, GROUND_ZERO))
	assert_eq(effect.get_parent(), fx)
	assert_almost_eq(effect.global_position, GROUND_ZERO, Vector3.ONE * 0.001)
	for emitter in _emitters(effect):
		assert_true(emitter.emitting, "%s is emitting" % emitter.name)


func test_a_burst_removes_itself_when_it_is_over():
	var effect := fx.spawn(&"impact_sparks", Transform3D.IDENTITY)
	var lasts := Fx.duration(effect)
	assert_between(lasts, 0.1, 1.0)
	await wait_seconds(lasts + 0.3)
	assert_false(is_instance_valid(effect), "the sparks are gone")


func test_duration_counts_the_last_particle_born():
	var emitter := GPUParticles3D.new()
	emitter.lifetime = 2.0
	emitter.explosiveness = 0.75
	autofree(emitter)
	# Particles are born over the first quarter of the lifetime, and each lives a full lifetime.
	assert_almost_eq(Fx.duration(emitter), 2.5, 0.001)


func test_spawn_of_an_unknown_kind_warns_and_returns_null():
	assert_null(fx.spawn(&"confetti", Transform3D.IDENTITY))
	assert_null(fx.attach(&"confetti", world_root))
	assert_null(Fx.make(&"confetti"))
	assert_push_warning_count(3)


func test_spawn_refuses_a_continuous_kind_and_attach_refuses_a_burst():
	assert_null(fx.spawn(&"tyre_smoke", Transform3D.IDENTITY))
	assert_null(fx.attach(&"explosion", world_root))
	assert_push_warning_count(2)
	assert_eq(fx.get_child_count(), 0)


func test_attach_gives_a_continuous_emitter_that_is_off_until_switched_on():
	var wheel: Node3D = Node3D.new()
	world_root.add_child(wheel)
	for kind in Fx.CONTINUOUS:
		var effect := fx.attach(kind, wheel)
		assert_eq(effect.get_parent(), wheel)
		assert_eq(effect.scene_file_path, Fx.SCENES[kind])
		for emitter in _emitters(effect):
			assert_false(emitter.emitting)
		Fx.set_emitting(effect, true)
		for emitter in _emitters(effect):
			assert_true(emitter.emitting)
		Fx.set_emitting(effect, false)
		for emitter in _emitters(effect):
			assert_false(emitter.emitting)


func test_tyre_smoke_stays_in_the_world_behind_the_wheel():
	assert_false(autofree(Fx.make(&"tyre_smoke")).local_coords)


func test_aimed_points_minus_z_along_the_direction():
	for dir in [Vector3.UP, Vector3.DOWN, Vector3.RIGHT, Vector3(1.0, 2.0, -3.0).normalized()]:
		var at := Fx.aimed(GROUND_ZERO, dir)
		assert_almost_eq(at.origin, GROUND_ZERO, Vector3.ONE * 0.001)
		assert_almost_eq(-at.basis.z, dir, Vector3.ONE * 0.001)
	assert_eq(Fx.aimed(GROUND_ZERO, Vector3.ZERO).basis, Basis.IDENTITY)


# --- weapons ---


func test_muzzle_flash_on_each_shot_fired():
	var muzzle := Node3D.new()
	world_root.add_child(muzzle)
	muzzle.look_at_from_position(Vector3(0.0, 1.5, 0.0), Vector3(10.0, 1.5, 0.0))
	var clock := Clock.ManualClock.new()
	var weapon := Weapon.new(_spec())
	fx.watch_weapon(weapon, muzzle)

	assert_true(weapon.fire(clock))
	var flashes := _effects(&"muzzle_flash", muzzle)
	assert_eq(flashes.size(), 1)
	# It rides on the muzzle, pointing the way the barrel points.
	assert_almost_eq(flashes[0].global_position, muzzle.global_position, Vector3.ONE * 0.001)
	assert_almost_eq(-flashes[0].global_basis.z, Vector3.RIGHT, Vector3.ONE * 0.001)
	assert_true(flashes[0].emitting)

	# Too soon for the next shot at this rpm: no shot, no flash.
	assert_false(weapon.fire(clock))
	assert_eq(_effects(&"muzzle_flash", muzzle).size(), 1)

	clock.advance(0.1)
	assert_true(weapon.fire(clock))
	assert_eq(_effects(&"muzzle_flash", muzzle).size(), 2)

	# The magazine held two rounds.
	clock.advance(0.1)
	assert_false(weapon.fire(clock))
	assert_eq(_effects(&"muzzle_flash", muzzle).size(), 2)


func test_a_weapon_whose_muzzle_is_gone_fires_without_a_flash():
	var muzzle := Node3D.new()
	world_root.add_child(muzzle)
	var weapon := Weapon.new(_spec())
	fx.watch_weapon(weapon, muzzle)
	muzzle.free()
	assert_true(weapon.fire(Clock.ManualClock.new()))
	assert_eq(fx.get_child_count(), 0)


func test_a_weapon_outlives_the_spawner():
	var weapon := Weapon.new(_spec())
	var muzzle := Node3D.new()
	world_root.add_child(muzzle)
	fx.watch_weapon(weapon, muzzle)
	fx.free()
	assert_true(weapon.fire(Clock.ManualClock.new()))
	assert_eq(muzzle.get_child_count(), 0)


# --- impacts ---


func test_trace_hits_carry_the_surface_normal():
	_slab(-5.0, &"car_door")
	await wait_physics_frames(2)
	var ballistics := Ballistics.new(world_root.get_world_3d().direct_space_state)
	var hits := ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec()))
	assert_eq(hits.size(), 1)
	# The slab's near face looks back at the shooter.
	assert_almost_eq(hits[0].normal, Vector3.BACK, Vector3.ONE * 0.001)


func test_sparks_off_metal_and_dust_off_everything_else():
	_slab(-5.0, &"car_door")
	_slab(-7.0, &"glass")
	_slab(-9.0, &"thin_wall")
	_slab(-11.0)
	await wait_physics_frames(2)
	var ballistics := Ballistics.new(world_root.get_world_3d().direct_space_state)
	fx.watch_ballistics(ballistics)
	var hits := ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec()))
	assert_eq(hits.size(), 4)

	var sparks := _effects(&"impact_sparks")
	assert_eq(sparks.size(), 1)
	assert_almost_eq(sparks[0].global_position.z, -4.9, 0.05)
	# Thrown back off the face that was hit.
	assert_almost_eq(-sparks[0].global_basis.z, Vector3.BACK, Vector3.ONE * 0.001)
	assert_true(sparks[0].emitting)

	var dust := _effects(&"impact_dust")
	assert_eq(dust.size(), 3)
	var dust_z := dust.map(func(d): return snappedf(d.global_position.z, 0.1))
	assert_eq(dust_z, [-6.9, -8.9, -10.9])


func test_a_miss_spawns_nothing():
	var ballistics := Ballistics.new(world_root.get_world_3d().direct_space_state)
	fx.watch_ballistics(ballistics)
	assert_eq(ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec())).size(), 0)
	assert_eq(fx.get_child_count(), 0)


func test_impact_fx_names_real_materials_and_real_effects():
	for material in Fx.IMPACT_FX:
		assert_has(Ballistics.MATERIAL_LOSS, material)
		if Fx.IMPACT_FX[material] != Fx.NO_FX:
			assert_has(Fx.SCENES, Fx.IMPACT_FX[material])
	assert_has(Fx.SCENES, Fx.DEFAULT_IMPACT_FX)


func test_a_hit_on_a_body_throws_no_dust():
	assert_eq(Fx.IMPACT_FX[Ballistics.FLESH], Fx.NO_FX)
	var person := _slab(-5.0, Ballistics.FLESH)
	var wall := _slab(-9.0)
	await wait_physics_frames(2)
	var ballistics := Ballistics.new(world_root.get_world_3d().direct_space_state)
	fx.watch_ballistics(ballistics)
	var hits := ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec()))
	assert_eq(hits.size(), 1, "a body stops the bullet, as an untagged one always did")
	assert_eq(hits[0].collider, person)
	assert_eq(fx.get_child_count(), 0, "and there is no puff of dust off it")
	# The same shot at the bare wall, for contrast.
	person.free()
	await wait_physics_frames(2)
	assert_eq(ballistics.trace(Vector3.ZERO, Vector3.FORWARD, 50.0, Weapon.new(_spec()))[0].collider, wall)
	assert_eq(_effects(&"impact_dust").size(), 1, "an untagged wall still throws dust")


# --- throwables ---


func test_frag_leaves_an_explosion_in_the_world_not_on_itself():
	var frag := _throwable("frag")
	fx.watch_throwable(frag)
	frag.detonate()
	var blasts := _effects(&"explosion")
	assert_eq(blasts.size(), 1)
	assert_almost_eq(blasts[0].global_position, GROUND_ZERO, Vector3.ONE * 0.001)
	assert_true(blasts[0].emitting)
	await wait_physics_frames(2)
	assert_false(is_instance_valid(frag), "the frag has freed itself")
	assert_true(is_instance_valid(blasts[0]), "the explosion goes on without it")


func test_smoke_grenade_leaves_a_cloud_that_matches_what_sight_is_told():
	var smoke := _throwable("smoke")
	fx.watch_throwable(smoke)
	smoke.detonate()
	var clouds := _effects(&"smoke_cloud")
	assert_eq(clouds.size(), 1)
	assert_almost_eq(clouds[0].global_position, GROUND_ZERO, Vector3.ONE * 0.001)
	assert_eq(_effects(&"explosion").size(), 0)

	# It lasts the 12 s the smoke hides things for.
	assert_almost_eq(Fx.duration(clouds[0]), Throwable.SMOKE_S, 0.25)

	# And it fills the 6 m radius: puffs start anywhere in a ball, and the thick middle of a puff (half the width
	# of its picture) carries the cloud on to the radius.
	var cloud: GPUParticles3D = clouds[0]
	var radius: float = Throwable.KINDS[&"smoke"].radius
	var process: ParticleProcessMaterial = cloud.process_material
	assert_eq(process.emission_shape, ParticleProcessMaterial.EMISSION_SHAPE_SPHERE)
	var puff: QuadMesh = cloud.draw_pass_1
	var reach: float = process.emission_sphere_radius + puff.size.x * process.scale_max * 0.25
	assert_between(reach, radius - 0.5, radius + 0.5)
	# It is still drawn while only its far edge is in view.
	for edge in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		assert_true(cloud.visibility_aabb.has_point(edge * radius + Vector3.UP), "drawn out to %s" % edge)


func test_a_flashbang_leaves_a_flash_and_a_concussion_a_puff():
	for pair: Array in [["flash", &"flash_burst"], ["concussion", &"concussion_puff"]]:
		var throwable := _throwable(pair[0])
		fx.watch_throwable(throwable)
		throwable.detonate()
		var bursts := _effects(pair[1])
		assert_eq(bursts.size(), 1, "%s leaves a %s" % pair)
		assert_almost_eq(bursts[0].global_position, GROUND_ZERO, Vector3.ONE * 0.001)
		assert_true(bursts[0].emitting)
		assert_lt(Fx.duration(bursts[0]), 2.0, "%s is over quickly" % pair[1])
	# The flash is the bright one: its light outshines the frag's and reaches as far as it blinds.
	var flash_light: OmniLight3D = _effects(&"flash_burst")[0].get_node("Light")
	var blast_light: OmniLight3D = autofree(Fx.make(&"explosion")).get_node("Light")
	assert_gt(flash_light.light_energy, blast_light.light_energy)
	assert_almost_eq(flash_light.omni_range, Throwable.KINDS[&"flash"].radius, 3.0)


# --- lights, the suppressor and the game clock ---


func _lights(effect: Node) -> Array[Node]:
	return effect.find_children("*", "Light3D", true, false)


func test_low_preset_drops_the_lights():
	var lit := 0
	for kind in Fx.SCENES:
		var high: Node = autofree(Fx.make(kind, "High"))
		var low: Node = autofree(Fx.make(kind, "Low"))
		lit += _lights(high).size()
		assert_eq(_lights(low).size(), 0, "%s has no light on Low" % kind)
	assert_gt(lit, 3, "on High the flash, the explosion, the flashbang and the puff are lit")


func test_spawner_on_low_spawns_without_lights():
	fx.settings = Settings.new()
	fx.settings.preset = "Low"
	assert_eq(_lights(fx.spawn(&"explosion", Transform3D.IDENTITY)).size(), 0)
	fx.settings.preset = "High"
	assert_eq(_lights(fx.spawn(&"explosion", Transform3D.IDENTITY)).size(), 1)


func test_a_suppressed_shot_shows_a_small_flash_and_no_light():
	var muzzle := Node3D.new()
	world_root.add_child(muzzle)
	var clock := Clock.ManualClock.new()
	var loud := Weapon.new(_spec())
	var quiet := Weapon.new(_spec(), [load("res://data/attachments/suppressor.tres")] as Array[AttachmentSpec])
	assert_false(loud.is_suppressed())
	assert_true(quiet.is_suppressed())
	assert_false(Weapon.new(_spec(), [load("res://data/attachments/red_dot.tres")] as Array[AttachmentSpec]).is_suppressed())

	fx.watch_weapon(loud, muzzle)
	assert_true(loud.fire(clock))
	var loud_flash := _effects(&"muzzle_flash", muzzle)[0]
	assert_eq(_lights(loud_flash).size(), 1)

	fx.watch_weapon(quiet, muzzle)
	assert_true(quiet.fire(clock))
	var quiet_flash := _effects(&"muzzle_flash", muzzle)[1]
	assert_eq(_lights(quiet_flash).size(), 0, "a suppressed shot lights nothing up")
	assert_lt(quiet_flash.amount, loud_flash.amount, "and shows less flame")
	assert_true(quiet_flash.emitting, "there is still a wisp at the muzzle")


func test_watching_a_weapon_does_not_keep_it_alive():
	var muzzle := Node3D.new()
	world_root.add_child(muzzle)
	var weapon := Weapon.new(_spec())
	var held: WeakRef = weakref(weapon)
	fx.watch_weapon(weapon, muzzle)
	weapon = null
	assert_null(held.get_ref(), "the weapon is freed when its owner lets go")


func test_without_a_clock_a_smoke_cloud_runs_on_engine_time():
	var cloud: GPUParticles3D = fx.spawn(&"smoke_cloud", Transform3D.IDENTITY)
	await wait_seconds(0.3)
	assert_eq(cloud.speed_scale, 1.0)
	assert_false(fx.is_processing())


func test_a_smoke_cloud_stands_still_while_the_game_clock_does():
	var clock := Clock.ManualClock.new()
	fx.clock = clock
	var cloud: GPUParticles3D = fx.spawn(&"smoke_cloud", Transform3D(Basis.IDENTITY, GROUND_ZERO))
	await wait_seconds(0.4)
	assert_true(is_instance_valid(cloud))
	assert_eq(cloud.speed_scale, 0.0, "no game time has passed, so the smoke has not aged")


func test_a_smoke_cloud_keeps_pace_with_the_game_clock():
	var clock := Clock.ManualClock.new()
	fx.clock = clock
	var cloud: GPUParticles3D = fx.spawn(&"smoke_cloud", Transform3D.IDENTITY)
	# The test steps the spawner itself: frames of 50 ms in which the game clock moves 100 ms.
	fx.set_process(false)
	for frame in 6:
		clock.advance(0.1)
		fx._process(0.05)
	assert_almost_eq(cloud.speed_scale, 2.0, 0.001, "game time at twice the engine's, smoke at twice its pace")
	for frame in 6:
		clock.advance(0.025)
		fx._process(0.05)
	assert_almost_eq(cloud.speed_scale, 0.5, 0.001, "and at half")


func test_a_smoke_cloud_goes_when_its_twelve_game_seconds_are_up():
	var clock := Clock.ManualClock.new()
	fx.clock = clock
	var smoke := _throwable("smoke")
	fx.watch_throwable(smoke)
	smoke.detonate()
	var cloud: GPUParticles3D = _effects(&"smoke_cloud")[0]
	clock.advance(Throwable.SMOKE_S - 1.0)
	await wait_process_frames(3)
	assert_true(is_instance_valid(cloud), "still there with a second of Sight's block left")
	assert_false(cloud.is_queued_for_deletion())
	clock.advance(1.5)
	await wait_process_frames(3)
	assert_false(is_instance_valid(cloud), "gone once the block is over, however little engine time passed")
	assert_false(fx.is_processing(), "and the spawner stops watching the clock")


func test_only_the_smoke_cloud_is_clocked():
	fx.clock = Clock.ManualClock.new()
	var blast: GPUParticles3D = fx.spawn(&"explosion", Transform3D.IDENTITY)
	assert_false(fx.is_processing())
	await wait_seconds(Fx.duration(blast) + 0.5)
	assert_false(is_instance_valid(blast), "an explosion still ends on engine time")
	assert_eq(Fx.CLOCKED, [&"smoke_cloud"] as Array[StringName])


func test_detonation_fx_names_real_kinds_and_real_effects():
	for kind in Fx.DETONATION_FX:
		assert_has(Throwable.KINDS, kind)
		assert_has(Fx.SCENES, Fx.DETONATION_FX[kind])
