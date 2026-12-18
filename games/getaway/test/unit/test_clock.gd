extends GutTest


func test_starts_at_zero_on_day_zero():
	var clock := Clock.new()
	assert_eq(clock.now(), 0.0)
	assert_eq(clock.day(), 0)


func test_advance_adds_game_seconds():
	var clock := Clock.new()
	clock.advance(1.5)
	clock.advance(2.0)
	assert_almost_eq(clock.now(), 3.5, 0.0001)


func test_day_steps_at_1200_seconds():
	var clock := Clock.new()
	clock.advance(1199.9)
	assert_eq(clock.day(), 0)
	clock.advance(0.1)
	assert_eq(clock.day(), 1)
	clock.advance(1200.0 * 3)
	assert_eq(clock.day(), 4)


func test_advance_never_moves_time_backwards():
	var clock := Clock.new()
	clock.advance(10.0)
	clock.advance(-4.0)
	assert_eq(clock.now(), 10.0)


func test_manual_clock_is_a_clock_that_can_be_set():
	var clock := Clock.ManualClock.new(2400.0)
	assert_true(clock is Clock)
	assert_eq(clock.day(), 2)
	clock.set_now(11.9)
	assert_eq(clock.now(), 11.9)
	clock.advance(0.2)
	assert_almost_eq(clock.now(), 12.1, 0.0001)
