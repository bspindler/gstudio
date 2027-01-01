extends GutTest
## The rules of a job, with no world: what it pays, what going down costs, and when the police are told.

const HARBOR := "harbor"

var save: SaveGame
var clock: Clock.ManualClock
var heat: HeatState
var habits: HabitMemory
var wallet: Wallet
var dealer: Dealer
var garage: Garage
var def: JobDef
var calls: Array[float]


func before_each():
	save = SaveGame.new()
	Hideout.start_new_game(save)
	clock = Clock.ManualClock.new()
	heat = HeatState.from_dict({HARBOR: 40.0})
	habits = HabitMemory.new()
	wallet = Wallet.from_save(save)
	dealer = Dealer.from_save(save)
	garage = Garage.from_save(save, clock, heat)
	def = load("res://data/jobs/dock_office.tres")
	calls = []


func _runner(seed_value := 5) -> JobRunner:
	var runner := JobRunner.new(wallet, dealer, garage, clock, habits, HARBOR)
	runner.police_called.connect(func() -> void: calls.append(clock.now()))
	runner.start(def, save, seed_value)
	return runner


## Plays the job through to the hideout with nobody the wiser, and returns what it came to.
func _quiet_run() -> Dictionary:
	var runner := _runner()
	runner.plan("saloon", [&"p9_service"], -1)
	runner.on_arrived()
	runner.on_box_taken()
	assert_true(runner.on_reached_hideout(true))
	return runner.result()


func test_the_dock_office_is_what_the_brief_says():
	assert_eq(def.id, "dock_office")
	assert_eq([def.cash_reward, def.rep_reward, def.parts_reward], [6000, 12, 3])
	assert_eq(def.earned_weapon, &"harbor_marksman")


func test_it_goes_from_the_brief_to_the_payout_in_order():
	var runner := _runner()
	var seen: Array[StringName] = [runner.state()]
	runner.state_changed.connect(func(state: StringName) -> void: seen.append(state))
	runner.on_box_taken()
	runner.on_arrived()
	assert_eq(seen, [&"brief"], "nothing happens before the plan is made")
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.on_box_taken()
	runner.on_police_lost()
	runner.on_reached_hideout(true)
	assert_eq(seen, [&"brief", &"approach", &"hit", &"escape", &"home", &"done"])


func test_first_success_pays_6000_12rep_3parts_and_marksman():
	var cash := wallet.cash
	var parts := wallet.parts
	var result := _quiet_run()
	assert_eq(wallet.cash, cash + 6000)
	assert_eq(wallet.reputation, 12)
	assert_eq(wallet.parts, parts + 3)
	assert_true(dealer.owns(&"harbor_marksman"))
	assert_eq(save.data["earned_weapons"], ["harbor_marksman"])
	assert_eq(save.data["job_runs"], {"dock_office": 1})
	assert_eq(result, {"won": true, "cash": 6000, "rep": 12, "parts": 3, "weapon": &"harbor_marksman", "owed": 0, "run": 1, "lost": []})


func test_replay_pays_full_cash_half_rep():
	_quiet_run()
	var result := _quiet_run()
	assert_eq([result.cash, result.rep, result.run], [6000, 6, 2])


func test_rep_floor_1():
	save.data["job_runs"] = {"dock_office": 9}
	assert_eq(_quiet_run().rep, 1)


func test_marksman_only_first_time():
	_quiet_run()
	dealer.weapons.erase(dealer.weapon(&"harbor_marksman"))
	assert_eq(_quiet_run().weapon, &"", "not given twice, even to someone who has lost it")
	assert_false(dealer.owns(&"harbor_marksman"))


func test_no_payout_while_police_searching():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.on_box_taken()
	var cash := wallet.cash
	assert_false(runner.on_reached_hideout(false))
	assert_eq(wallet.cash, cash)
	assert_eq(runner.state(), &"escape")


func test_no_payout_without_the_box():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	assert_false(runner.on_reached_hideout(true))


func test_seen_again_on_the_way_home_is_an_escape_again():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.on_box_taken()
	runner.on_police_lost()
	assert_eq(runner.state(), &"home")
	runner.on_police_after()
	assert_eq(runner.state(), &"escape")


func test_down_loses_loadout_keeps_earned_impounds_car_keeps_heat():
	dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"harbor_marksman")))
	dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"vx_smg")))
	dealer.weapons.append(Weapon.new(Dealer.weapon_spec(&"breacher12")))
	var runner := _runner()
	runner.plan("saloon", [&"harbor_marksman", &"vx_smg"], -1)
	runner.on_arrived()
	runner.on_player_down()
	assert_eq(runner.state(), &"failed")
	assert_eq(dealer.weapons.map(func(gun: Weapon) -> StringName: return gun.spec.id), [&"p9_service", &"harbor_marksman", &"breacher12"])
	assert_true(garage.is_impounded("saloon"))
	assert_eq(heat.get_heat(HARBOR), 40.0)
	assert_eq(clock.day(), 1, "they wake the next day")
	assert_eq(runner.result().lost, [&"vx_smg"])
	assert_eq(save.data["job_runs"], {}, "it can be tried again for everything it pays")


func test_someone_left_with_no_gun_is_given_the_old_pistol_back():
	var runner := _runner()
	runner.plan("saloon", [&"p9_service"], -1)
	runner.on_player_down()
	assert_true(dealer.owns(&"p9_service"))
	assert_eq(dealer.weapons.size(), 1)


func test_quiet_hit_reports_after_90s():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.tick(200.0)
	assert_eq(calls.size(), 0, "nothing is missing yet")
	runner.on_box_taken()
	runner.tick(89.0)
	assert_eq(calls.size(), 0)
	runner.tick(1.5)
	assert_eq(calls.size(), 1)
	runner.tick(200.0)
	assert_eq(calls.size(), 1, "once")


func test_alarm_reports_immediately():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.on_alarm()
	runner.on_alarm()
	assert_eq(calls.size(), 1)
	runner.on_box_taken()
	runner.tick(200.0)
	assert_eq(calls.size(), 1, "they are already coming")


func test_nobody_finds_the_safe_empty_once_the_job_is_over():
	var runner := _runner()
	runner.plan("saloon", [], -1)
	runner.on_arrived()
	runner.on_box_taken()
	runner.on_reached_hideout(true)
	runner.tick(200.0)
	assert_eq(calls.size(), 0)


func test_layout_varies_with_runs():
	var layouts := {}
	for run in 12:
		save.data["job_runs"] = {"dock_office": run}
		var runner := _runner()
		assert_between(runner.layout, 0, def.layouts - 1)
		assert_eq(_runner().layout, runner.layout, "the same job again is the same office")
		layouts[runner.layout] = true
	assert_eq(layouts.size(), def.layouts)


func test_there_is_one_more_guard_each_time_up_to_the_most():
	assert_eq(_runner().guards, 4)
	save.data["job_runs"] = {"dock_office": 1}
	assert_eq(_runner().guards, 5)
	save.data["job_runs"] = {"dock_office": 30}
	assert_eq(_runner().guards, def.guards_most)


func test_a_plan_with_a_car_in_the_pound_or_a_gun_not_owned_is_refused():
	var runner := _runner()
	assert_false(runner.plan("van", [], -1))
	assert_false(runner.plan("saloon", [&"kr_rifle"], -1))
	assert_false(runner.plan("saloon", [], 3))
	garage.impound("saloon")
	assert_false(runner.plan("saloon", [], -1))
	assert_eq(runner.state(), &"brief")


func test_what_was_used_to_get_away_is_remembered_once_the_job_is_done():
	for run in 2:
		var runner := _runner()
		runner.plan("saloon", [], -1)
		runner.on_arrived()
		runner.on_box_taken()
		runner.on_way_used("tunnel")
		runner.on_way_used("tunnel")
		runner.on_hid_at("garage")
		runner.on_reached_hideout(true)
		assert_eq(habits.watched(HARBOR, clock.day()), [] if run == 0 else ["tunnel", "garage"], "after run %d" % run)


func test_what_is_owed_for_the_pound_comes_out_of_the_pay():
	wallet.cash = 400
	garage.impound("saloon")
	assert_false(garage.recover_impounded(wallet, "saloon"))
	assert_true(garage.recover_on_credit(wallet, "saloon"))
	assert_false(garage.is_impounded("saloon"))
	assert_eq([wallet.cash, wallet.owed], [0, 1100])
	var result := _quiet_run()
	assert_eq([result.cash, result.owed], [6000, 1100])
	assert_eq([wallet.cash, wallet.owed], [4900, 0])


func test_credit_is_only_for_someone_who_cannot_pay():
	garage.impound("saloon")
	assert_false(garage.recover_on_credit(wallet, "saloon"), "2000 covers the fee")
	assert_true(garage.is_impounded("saloon"))


func test_what_is_owed_is_saved():
	wallet.owed = 700
	wallet.write_to(save)
	assert_eq(Wallet.from_save(save).owed, 700)
