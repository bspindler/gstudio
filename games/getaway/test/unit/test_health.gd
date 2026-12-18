extends GutTest
## Health: hit points behind armour.


func test_starts_full_with_no_armor():
	var health := Health.new()
	assert_eq(health.hp, 100.0)
	assert_eq(health.armor, 0.0)
	assert_false(health.is_down())


func test_damage_with_no_armor_all_reaches_hp():
	var health := Health.new()
	health.damage(30.0, null)
	assert_eq(health.hp, 70.0)


func test_armor_absorbs_60pct():
	var health := Health.new()
	health.armor = 100.0
	health.damage(50.0, null)
	assert_almost_eq(health.armor, 70.0, 0.001, "the armour takes 60% of the hit")
	assert_almost_eq(health.hp, 80.0, 0.001, "and the body takes the rest")


func test_armor_that_runs_out_passes_the_rest_on():
	var health := Health.new()
	health.armor = 10.0
	health.damage(50.0, null)
	assert_eq(health.armor, 0.0)
	assert_almost_eq(health.hp, 60.0, 0.001, "armour had 10 of its 30 left to give, so the body takes 40")
	health.damage(10.0, null)
	assert_almost_eq(health.hp, 50.0, 0.001, "with no armour left the whole hit lands")


func test_down_signal_at_zero():
	var health := Health.new()
	watch_signals(health)
	health.damage(99.0, null)
	assert_signal_not_emitted(health, "down")
	health.damage(40.0, self)
	assert_eq(health.hp, 0.0, "hit points never go below zero")
	assert_true(health.is_down())
	assert_signal_emit_count(health, "down", 1)
	assert_eq(get_signal_parameters(health, "down"), [self], "the signal names what did it")
	health.damage(40.0, self)
	assert_signal_emit_count(health, "down", 1, "someone who is down does not go down again")


func test_harmless_amounts_do_nothing():
	var health := Health.new()
	watch_signals(health)
	health.damage(0.0, null)
	health.damage(-20.0, null)
	health.damage(NAN, null)
	assert_eq(health.hp, 100.0)
	assert_signal_not_emitted(health, "changed")


func test_restore_puts_someone_back_on_their_feet():
	var health := Health.new()
	health.armor = 20.0
	health.damage(500.0, null)
	health.restore()
	assert_eq(health.hp, 100.0)
	assert_eq(health.armor, 0.0, "armour that was shot away stays gone")
	assert_false(health.is_down())
