extends GutTest

const WEAPONS := "res://data/weapons/"
const ATTACHMENTS := "res://data/attachments/"
const WEAPON_IDS := ["p9_service", "vx_smg", "breacher12", "kr_rifle", "harbor_marksman"]
const ATTACHMENT_IDS := ["suppressor", "red_dot", "ext_mag"]


func _weapon_spec(id: String) -> WeaponSpec:
	return load(WEAPONS + id + ".tres")


func _attachment(id: String) -> AttachmentSpec:
	return load(ATTACHMENTS + id + ".tres")


## A hand-made spec, so tests of the firing logic don't move when the data files are tuned.
func _spec() -> WeaponSpec:
	var spec := WeaponSpec.new()
	spec.id = &"test_gun"
	spec.damage = 20.0
	spec.rpm = 600.0  # one shot every 0.1 s
	spec.mag = 3
	spec.reload_s = 2.0
	spec.spread_deg = 2.0
	spec.penetration = 0.3
	spec.noise_m = 100.0
	return spec


func _empty(weapon: Weapon, clock: Clock.ManualClock) -> void:
	while weapon.ammo_in_mag > 0:
		assert_true(weapon.fire(clock))
		clock.advance(1.0)


# --- data files ---


func test_every_weapon_file_loads_with_its_id_and_sane_numbers():
	for id in WEAPON_IDS:
		var spec := _weapon_spec(id)
		assert_not_null(spec, id)
		if spec == null:
			continue
		assert_eq(spec.id, StringName(id))
		assert_ne(spec.display_name, "", id)
		assert_gt(spec.damage, 0.0, id)
		assert_gt(spec.rpm, 0.0, id)
		assert_gt(spec.mag, 0, id)
		assert_gt(spec.reload_s, 0.0, id)
		assert_gte(spec.spread_deg, 0.0, id)
		assert_gt(spec.recoil_pattern.size(), 0, id)
		assert_between(spec.penetration, 0.0, 1.0, id)
		assert_gt(spec.noise_m, 0.0, id)
		assert_gte(spec.pellets, 1, id)
		assert_gte(spec.price, 0, id)
		assert_gte(spec.rep_required, 0, id)


func test_every_attachment_file_loads_with_its_id_and_a_parts_cost():
	for id in ATTACHMENT_IDS:
		var attachment := _attachment(id)
		assert_not_null(attachment, id)
		if attachment == null:
			continue
		assert_eq(attachment.id, StringName(id))
		assert_gt(attachment.parts_cost, 0, id)
		assert_gt(attachment.mods.size(), 0, id)


func test_dealer_prices_and_reputation_match_the_plan():
	assert_eq([_weapon_spec("vx_smg").price, _weapon_spec("vx_smg").rep_required], [2500, 0])
	assert_eq([_weapon_spec("breacher12").price, _weapon_spec("breacher12").rep_required], [3500, 10])
	assert_eq([_weapon_spec("kr_rifle").price, _weapon_spec("kr_rifle").rep_required], [6000, 25])


func test_earned_weapon_not_buyable():
	for id in WEAPON_IDS:
		assert_eq(_weapon_spec(id).buyable, id != "harbor_marksman", id)


func test_only_the_shotgun_has_more_than_one_pellet():
	for id in WEAPON_IDS:
		assert_eq(_weapon_spec(id).pellets, 8 if id == "breacher12" else 1, id)


func test_shotgun_fires_8_pellets():
	var weapon := Weapon.new(_weapon_spec("breacher12"))
	var clock := Clock.ManualClock.new()
	var shells := weapon.ammo_in_mag

	assert_true(weapon.fire(clock))
	var pellets := Ballistics.shot_directions(Vector3.FORWARD, weapon, Rng.new(51723))

	assert_eq(pellets.size(), 8)
	assert_eq(weapon.ammo_in_mag, shells - 1, "one shell, however many pellets")
	var spread: float = weapon.effective().spread_deg
	for dir in pellets:
		assert_lt(rad_to_deg(dir.angle_to(Vector3.FORWARD)), spread + 0.0001)


# --- firing ---


func test_starts_with_a_full_magazine():
	assert_eq(Weapon.new(_spec()).ammo_in_mag, 3)


func test_fire_uses_one_round():
	var weapon := Weapon.new(_spec())
	assert_true(weapon.fire(Clock.ManualClock.new()))
	assert_eq(weapon.ammo_in_mag, 2)


func test_rpm_limits_fire_rate():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new(10.0)

	assert_true(weapon.fire(clock))
	assert_false(weapon.fire(clock), "same instant")
	clock.set_now(10.05)
	assert_false(weapon.fire(clock), "half the interval")
	assert_eq(weapon.ammo_in_mag, 2, "a refused shot uses no round")
	clock.set_now(10.11)
	assert_true(weapon.fire(clock), "600 rpm allows a shot every 0.1 s")
	assert_eq(weapon.ammo_in_mag, 1)


func test_fire_rate_does_not_depend_on_the_frame_rate():
	# 840 rpm is a shot every 71.4 ms. Asked once a frame, a gun that waited a whole interval from the frame it
	# fired on would lose the part of the frame it overshot by, and fire slower the lower the frame rate.
	for fps: float in [60.0, 144.0, 30.0]:
		var spec := _spec()
		spec.rpm = 840.0
		spec.mag = 1000
		var weapon := Weapon.new(spec)
		var clock := Clock.ManualClock.new(5.0)
		var shots := 0
		for frame in int(10.0 * fps):
			clock.set_now(5.0 + frame / fps)
			if weapon.fire(clock):
				shots += 1
		assert_almost_eq(shots, 140, 1, "840 rpm for 10 s at %d fps" % fps)


func test_a_late_trigger_pull_does_not_bank_shots():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new(10.0)
	assert_true(weapon.fire(clock))
	clock.set_now(13.0)
	assert_true(weapon.fire(clock))
	clock.set_now(13.05)
	assert_false(weapon.fire(clock), "the wait starts again from a shot fired after a pause")


func test_a_shot_after_a_short_pause_does_not_bring_the_next_one_forward():
	# The shotgun: 75 rpm, a shot every 0.8 s.
	var weapon := Weapon.new(_weapon_spec("breacher12"))
	var clock := Clock.ManualClock.new(20.0)
	assert_true(weapon.fire(clock))
	clock.set_now(21.5)
	assert_true(weapon.fire(clock), "0.7 s past when it was ready")
	clock.set_now(21.6)
	assert_false(weapon.fire(clock), "not 0.1 s later")
	clock.set_now(22.29)
	assert_false(weapon.fire(clock), "nor any time short of the whole 0.8 s")
	clock.set_now(22.31)
	assert_true(weapon.fire(clock))


func test_kick_follows_the_recoil_pattern_through_a_burst():
	var spec := _spec()
	spec.mag = 10
	spec.recoil_pattern = PackedVector2Array([Vector2(0.0, 1.0), Vector2(0.5, 0.8), Vector2(-0.5, 0.6)])
	var weapon := Weapon.new(spec)
	var clock := Clock.ManualClock.new()
	assert_eq(weapon.kick(), Vector2.ZERO, "nothing has been fired")
	var kicks := []
	for shot in 4:
		assert_true(weapon.fire(clock))
		kicks.append(weapon.kick())
		clock.advance(0.1)
	assert_eq(kicks, [Vector2(0.0, 1.0), Vector2(0.5, 0.8), Vector2(-0.5, 0.6), Vector2(-0.5, 0.6)], "past the end it keeps the last entry")
	clock.advance(1.0)
	assert_true(weapon.fire(clock))
	assert_eq(weapon.kick(), Vector2(0.0, 1.0), "letting go of the trigger starts the pattern again")


func test_a_gun_with_no_recoil_pattern_does_not_kick():
	var weapon := Weapon.new(_spec())
	assert_true(weapon.fire(Clock.ManualClock.new()))
	assert_eq(weapon.kick(), Vector2.ZERO)


func test_empty_magazine_does_not_fire():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new()
	_empty(weapon, clock)

	assert_eq(weapon.ammo_in_mag, 0)
	assert_false(weapon.fire(clock))
	assert_eq(weapon.ammo_in_mag, 0)


func test_reload_takes_reload_s():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new()
	_empty(weapon, clock)
	var start := clock.now()

	assert_true(weapon.reload(clock))
	assert_true(weapon.is_reloading(clock))
	clock.set_now(start + 1.9)
	assert_true(weapon.is_reloading(clock))
	assert_eq(weapon.ammo_in_mag, 0)
	assert_false(weapon.fire(clock), "no firing during a reload")

	clock.set_now(start + 2.0)
	assert_false(weapon.is_reloading(clock))
	assert_eq(weapon.ammo_in_mag, 3)
	assert_true(weapon.fire(clock))


func test_reload_is_refused_when_full_or_already_reloading():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new()
	assert_false(weapon.reload(clock), "full magazine")

	weapon.fire(clock)
	assert_true(weapon.reload(clock))
	clock.advance(1.5)
	assert_false(weapon.reload(clock), "a second press does not restart the reload")
	clock.advance(0.5)
	assert_false(weapon.is_reloading(clock))
	assert_eq(weapon.ammo_in_mag, 3)


# --- attachments ---


func test_effective_without_attachments_is_the_spec():
	var spec := _spec()
	assert_eq(Weapon.new(spec).effective(), {
		"damage": 20.0,
		"rpm": 600.0,
		"mag": 3,
		"reload_s": 2.0,
		"spread_deg": 2.0,
		"penetration": 0.3,
		"noise_m": 100.0,
		"pellets": 1,
	})


func test_suppressor_mods():
	var stats := Weapon.new(_spec(), [_attachment("suppressor")]).effective()
	assert_almost_eq(stats.noise_m, 35.0, 0.0001)
	assert_almost_eq(stats.damage, 19.0, 0.0001)
	assert_eq(stats.mag, 3)
	assert_eq(stats.spread_deg, 2.0)


func test_red_dot_tightens_spread():
	var stats := Weapon.new(_spec(), [_attachment("red_dot")]).effective()
	assert_almost_eq(stats.spread_deg, 1.6, 0.0001)
	assert_eq(stats.damage, 20.0)


func test_ext_mag_rounds():
	var spec := _spec()
	for case in [[15, 23], [30, 45], [6, 9], [10, 15], [3, 5]]:
		spec.mag = case[0]
		var stats := Weapon.new(spec, [_attachment("ext_mag")]).effective()
		assert_eq(stats.mag, case[1], "mag %d" % case[0])
		assert_eq(typeof(stats.mag), TYPE_INT)


func test_attachments_combine():
	var all: Array[AttachmentSpec] = [_attachment("suppressor"), _attachment("red_dot"), _attachment("ext_mag")]
	var spec := _spec()
	spec.mag = 15
	var stats := Weapon.new(spec, all).effective()
	assert_almost_eq(stats.noise_m, 35.0, 0.0001)
	assert_almost_eq(stats.damage, 19.0, 0.0001)
	assert_almost_eq(stats.spread_deg, 1.6, 0.0001)
	assert_eq(stats.mag, 23)


func test_attachments_never_change_the_spec():
	var spec := _spec()
	Weapon.new(spec, [_attachment("suppressor"), _attachment("ext_mag")]).effective()
	assert_eq(spec.noise_m, 100.0)
	assert_eq(spec.damage, 20.0)
	assert_eq(spec.mag, 3)


func test_ext_mag_fills_on_the_next_reload():
	var weapon := Weapon.new(_spec())
	var clock := Clock.ManualClock.new()
	weapon.attachments.append(_attachment("ext_mag"))
	assert_eq(weapon.ammo_in_mag, 3, "fitting adds no rounds by itself")

	assert_true(weapon.reload(clock))
	clock.advance(2.0)
	assert_false(weapon.is_reloading(clock))
	assert_eq(weapon.ammo_in_mag, 5)


func test_removing_ext_mag_drops_the_extra_rounds():
	var weapon := Weapon.new(_spec(), [_attachment("ext_mag")])
	assert_eq(weapon.ammo_in_mag, 5)
	weapon.attachments.clear()
	assert_true(weapon.fire(Clock.ManualClock.new()))
	assert_eq(weapon.ammo_in_mag, 2, "clamped to the plain magazine of 3, then one fired")


func test_suppressed_gun_fires_and_reloads_as_usual():
	var weapon := Weapon.new(_spec(), [_attachment("suppressor")])
	var clock := Clock.ManualClock.new()
	assert_true(weapon.fire(clock))
	assert_eq(weapon.ammo_in_mag, 2)
