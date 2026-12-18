extends GutTest

const FRONT := Vector3.FORWARD
const REAR := Vector3.BACK
const LEFT := Vector3.LEFT
const RIGHT := Vector3.RIGHT
## Wheel order in CarDamage.wheels, the same as Car's.
const FL := 0
const FR := 1
const RL := 2
const RR := 3
const HALF := CarDamage.WRECK_IMPULSE * 0.5


## A CarDamage with every panel at `panel` and every wheel at `wheel`.
func _damage_of(panel: float, wheel: float) -> CarDamage:
	var damage := CarDamage.new()
	for key: String in damage.panels:
		damage.panels[key] = panel
	damage.wheels.fill(wheel)
	return damage


# --- Impacts ---


func test_new_car_has_no_damage():
	var damage := CarDamage.new()
	assert_eq(damage.panels, {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0})
	assert_eq(damage.wheels, [0.0, 0.0, 0.0, 0.0])
	assert_eq(damage.handling_mult(), 1.0)
	assert_eq(damage.top_speed_mult(), 1.0)
	assert_false(damage.stalled())
	assert_eq(damage.repair_cost(), 0)


func test_front_impact_damages_front_panel():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT, HALF)
	assert_almost_eq(damage.panels["front"], 0.5, 0.001)
	assert_eq(damage.panels["rear"], 0.0)
	assert_eq(damage.panels["left"], 0.0)
	assert_eq(damage.panels["right"], 0.0)


func test_each_side_takes_its_own_impacts():
	var hits := {"rear": REAR, "left": LEFT, "right": RIGHT}
	for panel: String in hits:
		var damage := CarDamage.new()
		damage.apply_impact(hits[panel], HALF)
		assert_almost_eq(damage.panels[panel], 0.5, 0.001, panel)
		assert_eq(damage.panels["front"], 0.0, "%s hit leaves the front alone" % panel)


func test_corner_impact_is_shared_by_the_two_panels():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT + RIGHT, HALF)
	assert_almost_eq(damage.panels["front"], 0.25, 0.001)
	assert_almost_eq(damage.panels["right"], 0.25, 0.001)
	assert_eq(damage.panels["rear"], 0.0)
	assert_eq(damage.panels["left"], 0.0)


func test_a_harder_impact_does_more_damage():
	var soft := CarDamage.new()
	var hard := CarDamage.new()
	soft.apply_impact(FRONT, HALF * 0.5)
	hard.apply_impact(FRONT, HALF)
	assert_gt(hard.panels["front"], soft.panels["front"])


func test_impacts_add_up_and_stop_at_one():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT, HALF)
	damage.apply_impact(FRONT, HALF * 0.5)
	assert_almost_eq(damage.panels["front"], 0.75, 0.001)
	damage.apply_impact(FRONT, CarDamage.WRECK_IMPULSE * 5.0)
	assert_eq(damage.panels["front"], 1.0)
	assert_eq(damage.wheels[FL], 1.0)


func test_impact_damages_the_wheels_at_that_end():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT, HALF)
	assert_gt(damage.wheels[FL], 0.0)
	assert_eq(damage.wheels[FL], damage.wheels[FR])
	assert_lt(damage.wheels[FL], damage.panels["front"], "a wheel takes less than the panel in front of it")
	assert_eq(damage.wheels[RL], 0.0)
	assert_eq(damage.wheels[RR], 0.0)


func test_corner_impact_hits_that_corners_wheel_hardest():
	var damage := CarDamage.new()
	damage.apply_impact(REAR + LEFT, HALF)
	assert_gt(damage.wheels[RL], damage.wheels[RR])
	assert_gt(damage.wheels[RL], damage.wheels[FL])
	assert_eq(damage.wheels[FR], 0.0)


func test_impact_from_above_or_below_is_spread_over_the_whole_car():
	var damage := CarDamage.new()
	damage.apply_impact(Vector3.DOWN, HALF)
	for panel: String in damage.panels:
		assert_almost_eq(damage.panels[panel], 0.125, 0.001, panel)
	assert_eq(damage.wheels[FL], damage.wheels[RR])
	assert_gt(damage.wheels[FL], 0.0)


func test_impact_from_partly_above_is_partly_spread():
	var damage := CarDamage.new()
	# Half of this hit is from the front and half from above, which is shared by the four panels.
	damage.apply_impact(FRONT + Vector3.UP, HALF)
	assert_almost_eq(damage.panels["front"], 0.3125, 0.001)
	for panel: String in ["rear", "left", "right"]:
		assert_almost_eq(damage.panels[panel], 0.0625, 0.001, panel)


func test_impact_with_no_direction_is_spread_over_the_whole_car():
	var damage := CarDamage.new()
	damage.apply_impact(Vector3.ZERO, HALF)
	for panel: String in damage.panels:
		assert_almost_eq(damage.panels[panel], 0.125, 0.001, panel)


func test_a_hit_is_shared_out_never_multiplied():
	for from: Vector3 in [FRONT, FRONT + RIGHT, Vector3(1.0, 2.0, 3.0), Vector3.UP, Vector3(-4.0, -0.5, 0.2)]:
		var damage := CarDamage.new()
		damage.apply_impact(from, HALF)
		var total := 0.0
		for panel: String in damage.panels:
			total += damage.panels[panel]
		assert_almost_eq(total, 0.5, 0.001, str(from))


func test_impact_with_no_force_does_nothing():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT, 0.0)
	damage.apply_impact(FRONT, -500.0)
	assert_eq(damage.repair_cost(), 0)


# --- Handling and speed ---


func test_wheel_damage_reduces_handling_mult():
	var damage := CarDamage.new()
	damage.wheels[FL] = 0.5
	var one_wheel := damage.handling_mult()
	assert_lt(one_wheel, 1.0)
	damage.wheels[FR] = 0.5
	assert_lt(damage.handling_mult(), one_wheel, "more wheel damage, worse handling")


func test_panel_damage_reduces_handling_less_than_wheel_damage():
	var panels := _damage_of(1.0, 0.0).handling_mult()
	var wheels := _damage_of(0.0, 1.0).handling_mult()
	assert_lt(panels, 1.0)
	assert_lt(wheels, panels)


func test_handling_mult_bottoms_out_at_a_half():
	assert_almost_eq(_damage_of(1.0, 1.0).handling_mult(), 0.5, 0.0001)


func test_front_damage_reduces_top_speed_most():
	var front := CarDamage.new()
	front.panels["front"] = 0.6
	var rear := CarDamage.new()
	rear.panels["rear"] = 0.6
	assert_lt(rear.top_speed_mult(), 1.0)
	assert_lt(front.top_speed_mult(), rear.top_speed_mult(), "the engine is in the front")


func test_wheel_damage_leaves_top_speed_alone():
	assert_eq(_damage_of(0.0, 1.0).top_speed_mult(), 1.0)


func test_top_speed_mult_bottoms_out_at_a_half():
	assert_almost_eq(_damage_of(1.0, 1.0).top_speed_mult(), 0.5, 0.0001)


# --- Stalling ---


func test_stall_threshold():
	var damage := CarDamage.new()
	damage.panels["front"] = 0.95
	assert_false(damage.stalled(), "front at 0.95 still runs")
	damage.panels["front"] = 0.96
	assert_true(damage.stalled(), "front past 0.95 stalls")

	assert_false(_damage_of(0.85, 0.85).stalled(), "an average of 0.85 still runs")
	assert_true(_damage_of(0.86, 0.86).stalled(), "an average past 0.85 stalls")


func test_stall_average_counts_panels_and_wheels():
	# Front kept at 0.9 so only the average can stall it: (0.9 + 3 * 1.0 + 4 * wheel) / 8.
	var damage := _damage_of(1.0, 0.7)
	damage.panels["front"] = 0.9
	assert_false(damage.stalled(), "average 0.8375")
	damage.wheels.fill(0.8)
	assert_true(damage.stalled(), "average 0.8875")


func test_wrecked_rear_alone_does_not_stall():
	var damage := CarDamage.new()
	damage.panels["rear"] = 1.0
	assert_false(damage.stalled())


# --- Repair ---


func test_repair_cost_formula():
	var damage := CarDamage.new()
	damage.panels["front"] = 0.5
	damage.panels["left"] = 0.25
	damage.wheels[FL] = 0.1
	damage.wheels[RR] = 0.2
	# Panels: (0.5 + 0.25) * 40 * 100 = 3000. Wheels: (0.1 + 0.2) * 60 * 100 = 1800.
	assert_eq(damage.repair_cost(), 4800)


func test_repair_cost_of_a_wreck():
	assert_eq(_damage_of(1.0, 1.0).repair_cost(), 40000)


func test_repair_cost_is_a_whole_number():
	var damage := CarDamage.new()
	damage.panels["rear"] = 0.123456
	assert_typeof(damage.repair_cost(), TYPE_INT)
	assert_eq(damage.repair_cost(), 494)


# --- Saving ---


func test_round_trip_dict():
	var damage := CarDamage.new()
	damage.apply_impact(FRONT + LEFT * 0.5, HALF)
	damage.apply_impact(REAR + RIGHT, HALF * 0.3)
	# Through JSON, as SaveGame stores it.
	var loaded := CarDamage.from_dict(JSON.parse_string(JSON.stringify(damage.to_dict())))
	# JSON text keeps about 15 digits of a number, so the values come back equal to within a rounding.
	for panel: String in damage.panels:
		assert_gt(damage.panels[panel], 0.0, "%s was damaged, so the round trip is tested on it" % panel)
		assert_almost_eq(loaded.panels[panel], damage.panels[panel], 1e-9, panel)
	assert_eq(loaded.wheels.size(), 4)
	for i in 4:
		assert_gt(damage.wheels[i], 0.0, "wheel %d was damaged" % i)
		assert_almost_eq(loaded.wheels[i], damage.wheels[i], 1e-9, "wheel %d" % i)
	assert_eq(loaded.repair_cost(), damage.repair_cost())
	assert_almost_eq(loaded.handling_mult(), damage.handling_mult(), 1e-9)


func test_to_dict_is_a_copy():
	var damage := CarDamage.new()
	var saved := damage.to_dict()
	damage.apply_impact(FRONT, HALF)
	assert_eq(saved["panels"]["front"], 0.0)
	assert_eq(saved["wheels"][FL], 0.0)


func test_from_dict_takes_whole_numbers():
	var loaded := CarDamage.from_dict({"panels": {"front": 1, "rear": 0}, "wheels": [1, 0, 0, 1]})
	assert_eq(loaded.panels["front"], 1.0)
	assert_typeof(loaded.panels["front"], TYPE_FLOAT)
	assert_eq(loaded.wheels, [1.0, 0.0, 0.0, 1.0])


func test_from_dict_resets_what_it_cannot_read():
	var loaded := CarDamage.from_dict(
		{"panels": {"front": "bent", "rear": 7.0, "left": -2.0, "roof": 0.5}, "wheels": [0.5, null, 3.0]}
	)
	assert_eq(loaded.panels, {"front": 0.0, "rear": 1.0, "left": 0.0, "right": 0.0})
	assert_eq(loaded.wheels, [0.5, 0.0, 1.0, 0.0])


func test_from_dict_of_nothing_is_an_undamaged_car():
	for empty: Dictionary in [{}, {"panels": [], "wheels": {}}]:
		var loaded := CarDamage.from_dict(empty)
		assert_eq(loaded.repair_cost(), 0)
		assert_eq(loaded.wheels.size(), 4)


# ---- flat tyres ----


func test_deflate_wrecks_the_wheel_and_flattens_its_tyre():
	var damage := CarDamage.new()
	damage.deflate(RL)
	assert_eq(damage.wheels, [0.0, 0.0, 1.0, 0.0])
	assert_eq(damage.flat, [false, false, true, false])
	assert_eq(damage.tyre_grip_mult(RL), CarDamage.FLAT_TYRE_GRIP)
	assert_eq(CarDamage.FLAT_TYRE_GRIP, 0.3)
	assert_eq(damage.tyre_grip_mult(FL), 1.0)
	damage.deflate(7)
	assert_eq(damage.flat, [false, false, true, false], "a wheel the car does not have is ignored")


func test_a_wheel_wrecked_in_a_crash_is_not_flat():
	var damage := CarDamage.new()
	damage.wheels[FL] = 1.0
	assert_eq(damage.tyre_grip_mult(FL), 1.0)


func test_flat_tyres_are_saved_and_loaded():
	var damage := CarDamage.new()
	damage.deflate(FR)
	var loaded := CarDamage.from_dict(JSON.parse_string(JSON.stringify(damage.to_dict())))
	assert_eq(loaded.flat, [false, true, false, false])
	assert_eq(loaded.wheels[FR], 1.0)
	assert_eq(CarDamage.from_dict({"flat": [true, "yes", 1]}).flat, [true, false, false, false], "only a true counts")
	assert_eq(CarDamage.from_dict({"wheels": [1, 0, 0, 0]}).flat, [false, false, false, false], "an older save has none")
