extends GutTest
## The few lines a new game opens with: when they show and what clears them.

const HOME := Vector3(4.0, 0.0, -8.0)
const DRIVING := PlayerState.Mode.DRIVING

var brief: NewGameBrief


func before_each():
	brief = NewGameBrief.new()
	add_child_autofree(brief)
	# Time is handed to it by the tests.
	brief.set_process(false)


func test_a_new_game_shows_who_you_are_and_where_home_is():
	brief.begin(Hideout.is_new_game(SaveGame.new()), HOME, DRIVING)
	assert_true(brief.visible)
	assert_string_contains(brief.text, "You drive for people")
	assert_string_contains(brief.text, "is home")


func test_a_started_save_shows_nothing():
	var save := SaveGame.new()
	Hideout.start_new_game(save)
	brief.begin(Hideout.is_new_game(save), HOME, DRIVING)
	assert_false(brief.visible)


func test_it_takes_no_input():
	assert_eq(brief.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(brief.focus_mode, Control.FOCUS_NONE)


func test_it_stays_a_while_then_fades_away():
	brief.begin(true, HOME, DRIVING)
	brief.advance(NewGameBrief.HOLD_S - 0.1)
	assert_true(brief.visible)
	assert_eq(brief.modulate.a, 1.0)
	brief.advance(0.1 + NewGameBrief.FADE_S * 0.5)
	assert_almost_eq(brief.modulate.a, 0.5, 0.01)
	brief.advance(NewGameBrief.FADE_S)
	assert_false(brief.visible)


func test_the_car_settling_does_not_clear_it():
	brief.begin(true, HOME, DRIVING)
	brief.follow(HOME + Vector3(0.3, -0.5, 0.2), DRIVING)
	brief.advance(NewGameBrief.FADE_S)
	assert_eq(brief.modulate.a, 1.0)


func test_driving_off_clears_it():
	brief.begin(true, HOME, DRIVING)
	brief.follow(HOME + Vector3(0.0, 0.0, -NewGameBrief.MOVED_OFF_M - 0.1), DRIVING)
	brief.advance(NewGameBrief.FADE_S + 0.01)
	assert_false(brief.visible)


func test_getting_out_clears_it():
	brief.begin(true, HOME, DRIVING)
	brief.follow(HOME, PlayerState.Mode.ON_FOOT)
	brief.advance(NewGameBrief.FADE_S + 0.01)
	assert_false(brief.visible)
