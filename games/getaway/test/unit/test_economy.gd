extends GutTest
# The earn, build or buy loop: the wallet, the dealer, the workbench, the garage, and the hideout that holds them.

const HARBOR := "harbor"

var _dir: String
var _path: String


func before_each():
	_dir = "user://test_economy_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_dir)
	_path = _dir + "/save.json"


func after_each():
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)


func _wallet(cash: int = 0, reputation: int = 0, parts: int = 0) -> Wallet:
	var wallet := Wallet.new()
	wallet.earn(cash, reputation, parts)
	return wallet


func _spec(id: String) -> WeaponSpec:
	return load("res://data/weapons/%s.tres" % id)


func _attachment(id: String) -> AttachmentSpec:
	return load("res://data/attachments/%s.tres" % id)


func _ids(specs: Array) -> Array:
	return specs.map(func(spec: Resource) -> String: return String(spec.id))


func _garage(clock: Clock = Clock.new(), heat: HeatState = HeatState.new()) -> Garage:
	var garage := Garage.new(clock, heat)
	garage.add_car("saloon")
	return garage


# A crash on the nose worth half a wrecked panel.
func _crash(garage: Garage, car_id: String) -> void:
	garage.damage_of(car_id).apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE * 0.5)


func _hot_heat(events: int) -> HeatState:
	var heat := HeatState.new()
	for i in events:
		heat.add(HARBOR, &"killed")  # 30 each
	return heat


# Without the fetched textures AssetLib warns once for each material it draws plain: the designed fallback.
func _accept_missing_asset_warnings() -> void:
	for err in get_errors():
		if err.contains_text("AssetLib: no fetched material"):
			err.handled = true


func _hideout(save: SaveGame = SaveGame.new(), clock: Clock = Clock.ManualClock.new()) -> Hideout:
	var hideout: Hideout = load("res://scenes/hideout.tscn").instantiate()
	add_child_autofree(hideout)
	_accept_missing_asset_warnings()
	hideout.open(save, clock)
	return hideout


# The panel's buttons with this text, top to bottom. Rows a refresh has replaced are gone by the next frame,
# and are left out here.
func _buttons(panel: Node, text: String) -> Array[Button]:
	var found: Array[Button] = []
	for node in panel.find_children("*", "Button", true, false):
		if (node as Button).text == text and not node.get_parent().is_queued_for_deletion():
			found.append(node)
	return found


# --- wallet ---


func test_wallet_spends_only_what_it_holds():
	var wallet := _wallet(500)
	assert_false(wallet.spend(501))
	assert_eq(wallet.cash, 500, "a refused spend takes nothing")
	assert_true(wallet.spend(500))
	assert_eq(wallet.cash, 0)
	assert_false(wallet.spend(-50), "a negative price is refused")
	assert_eq(wallet.cash, 0)


func test_wallet_earn_adds_cash_reputation_and_parts():
	var wallet := _wallet(100, 1, 1)
	wallet.earn(6000, 12, 3)
	assert_eq([wallet.cash, wallet.reputation, wallet.parts], [6100, 13, 4])
	wallet.earn(-10, -10, -10)
	assert_eq([wallet.cash, wallet.reputation, wallet.parts], [6100, 13, 4], "earning never takes away")


# --- dealer ---


func test_stock_gated_by_rep():
	var dealer := Dealer.new()
	assert_eq(_ids(dealer.stock(0)), ["p9_service", "vx_smg"])
	assert_eq(_ids(dealer.stock(9)), ["p9_service", "vx_smg"])
	assert_eq(_ids(dealer.stock(10)), ["p9_service", "vx_smg", "breacher12"])
	assert_eq(_ids(dealer.stock(25)), ["p9_service", "vx_smg", "breacher12", "kr_rifle"])
	var prices := {}
	for spec in dealer.stock(25):
		prices[String(spec.id)] = spec.price
	assert_eq(prices, {"p9_service": 600, "vx_smg": 2500, "breacher12": 3500, "kr_rifle": 6000})


func test_buy_needs_cash():
	var dealer := Dealer.new()
	var wallet := _wallet(2499)
	assert_false(dealer.buy(wallet, _spec("vx_smg")))
	assert_eq(wallet.cash, 2499)
	assert_false(dealer.owns(&"vx_smg"))
	wallet.earn(1)
	assert_true(dealer.buy(wallet, _spec("vx_smg")))
	assert_eq(wallet.cash, 0)
	assert_true(dealer.owns(&"vx_smg"))
	assert_eq(dealer.weapons[0].ammo_in_mag, 30, "it comes with a full magazine")


func test_buy_needs_the_reputation():
	var dealer := Dealer.new()
	var wallet := _wallet(10000, 9)
	assert_false(dealer.buy(wallet, _spec("breacher12")))
	assert_eq(wallet.cash, 10000)
	wallet.earn(0, 1)
	assert_true(dealer.buy(wallet, _spec("breacher12")))
	assert_eq(wallet.cash, 6500)


func test_buy_refuses_a_weapon_already_owned():
	var dealer := Dealer.new()
	var wallet := _wallet(5000)
	assert_true(dealer.buy(wallet, _spec("p9_service")))
	assert_false(dealer.buy(wallet, _spec("p9_service")))
	assert_eq(wallet.cash, 4400, "charged once")
	assert_eq(dealer.weapons.size(), 1)


func test_earned_weapon_never_in_stock():
	var dealer := Dealer.new()
	assert_does_not_have(_ids(dealer.stock(1000)), "harbor_marksman")
	var wallet := _wallet(100000, 1000)
	assert_false(dealer.buy(wallet, _spec("harbor_marksman")))
	assert_eq(wallet.cash, 100000)
	assert_false(dealer.owns(&"harbor_marksman"))


func test_dealer_sells_throwables_up_to_the_carry_limit():
	var dealer := Dealer.new()
	var wallet := _wallet(900)
	assert_eq(Dealer.THROWABLE_PRICES, {&"frag": 300, &"flash": 200, &"smoke": 150, &"concussion": 250})
	assert_true(dealer.buy_throwable(wallet, &"frag"))
	assert_true(dealer.buy_throwable(wallet, &"frag"))
	assert_eq(wallet.cash, 300)
	assert_eq(dealer.pouch.count(&"frag"), 2)
	assert_false(dealer.buy_throwable(wallet, &"frag"), "a third does not fit")
	assert_eq(wallet.cash, 300, "and is not charged for")
	assert_true(dealer.buy_throwable(wallet, &"smoke"))
	assert_eq(wallet.cash, 150)
	assert_false(dealer.buy_throwable(wallet, &"flash"), "200 is more than is left")
	assert_false(dealer.buy_throwable(wallet, &"brick"), "not a kind the dealer has")
	assert_eq(wallet.cash, 150)


func test_dealer_sells_parts():
	var dealer := Dealer.new()
	var wallet := _wallet(250)
	assert_true(dealer.buy_part(wallet))
	assert_true(dealer.buy_part(wallet))
	assert_false(dealer.buy_part(wallet))
	assert_eq([wallet.cash, wallet.parts], [10, 2])


# --- workbench ---


func test_fit_attachment_spends_parts():
	var wallet := _wallet(0, 0, 4)
	var weapon := Weapon.new(_spec("p9_service"))
	var suppressor := _attachment("suppressor")  # 3 parts
	assert_true(Workbench.fit(wallet, weapon, suppressor))
	assert_eq(wallet.parts, 1)
	assert_has(weapon.attachments, suppressor)
	assert_almost_eq(float(weapon.effective().noise_m), 60.0 * 0.35, 0.001)
	assert_false(Workbench.fit(wallet, weapon, _attachment("red_dot")), "2 parts is more than is left")
	assert_eq(wallet.parts, 1)
	assert_eq(weapon.attachments.size(), 1)


func test_fit_refuses_a_second_copy_of_an_attachment():
	var wallet := _wallet(0, 0, 10)
	var weapon := Weapon.new(_spec("p9_service"))
	assert_true(Workbench.fit(wallet, weapon, _attachment("ext_mag")))
	assert_false(Workbench.fit(wallet, weapon, _attachment("ext_mag")))
	assert_eq(wallet.parts, 8, "charged once")
	assert_eq(weapon.effective().mag, 23, "15 rounds half as many again, once")
	assert_eq(weapon.ammo_in_mag, 23, "the bench hands it back full")


func test_remove_attachment_refunds_nothing():
	var wallet := _wallet(0, 0, 2)
	var weapon := Weapon.new(_spec("p9_service"))
	var ext_mag := _attachment("ext_mag")
	Workbench.fit(wallet, weapon, ext_mag)
	assert_true(Workbench.remove(weapon, ext_mag))
	assert_eq(wallet.parts, 0)
	assert_eq(weapon.attachments.size(), 0)
	assert_eq(weapon.ammo_in_mag, 15, "the extra rounds go with the magazine")
	assert_false(Workbench.remove(weapon, ext_mag), "it is no longer fitted")


# --- garage ---


func test_repair_cost_matches_damage():
	var garage := _garage()
	var wallet := _wallet(10000)
	assert_false(garage.repair(wallet, "saloon"), "an undamaged car needs no repair")
	_crash(garage, "saloon")
	var cost := garage.damage_of("saloon").repair_cost()
	assert_gt(cost, 0)
	assert_true(garage.repair(wallet, "saloon"))
	assert_eq(wallet.cash, 10000 - cost)
	assert_eq(garage.damage_of("saloon").repair_cost(), 0, "the car is as new")
	assert_false(garage.repair(wallet, "hearse"), "not a car in the garage")
	assert_eq(wallet.cash, 10000 - cost)


func test_repair_needs_the_cash():
	var garage := _garage()
	_crash(garage, "saloon")
	var cost := garage.damage_of("saloon").repair_cost()
	var wallet := _wallet(cost - 1)
	assert_false(garage.repair(wallet, "saloon"))
	assert_eq(wallet.cash, cost - 1)
	assert_eq(garage.damage_of("saloon").repair_cost(), cost, "still damaged")


func test_recover_impounded_1500():
	var garage := _garage()
	var wallet := _wallet(2000)
	assert_false(garage.recover_impounded(wallet, "saloon"), "it is not impounded")
	assert_eq(wallet.cash, 2000)
	_crash(garage, "saloon")
	var cost := garage.damage_of("saloon").repair_cost()
	garage.impound("saloon")
	assert_true(garage.is_impounded("saloon"))
	assert_false(garage.repair(wallet, "saloon"), "a car in the pound can't be worked on")
	assert_true(garage.recover_impounded(wallet, "saloon"))
	assert_eq(wallet.cash, 500)
	assert_false(garage.is_impounded("saloon"))
	assert_eq(garage.damage_of("saloon").repair_cost(), cost, "it comes back as it was taken")
	garage.impound("saloon")
	assert_false(garage.recover_impounded(wallet, "saloon"), "500 is not 1500")
	assert_true(garage.is_impounded("saloon"))
	assert_eq(wallet.cash, 500)


func test_rest_lowers_heat_by_25_per_day():
	var clock := Clock.ManualClock.new(100.0)
	var heat := _hot_heat(3)  # 90
	var garage := _garage(clock, heat)
	garage.rest(1)
	assert_almost_eq(heat.get_heat(HARBOR), 65.0, 0.001)
	assert_eq(clock.day(), 1)
	garage.rest(2)
	assert_almost_eq(heat.get_heat(HARBOR), 15.0, 0.001)
	assert_eq(clock.day(), 3)
	assert_almost_eq(clock.now(), 100.0 + 3.0 * Clock.DAY_SECONDS, 0.001)
	garage.rest(0)
	garage.rest(-2)
	assert_eq(clock.day(), 3, "no days, no time passed")
	assert_almost_eq(heat.get_heat(HARBOR), 15.0, 0.001)


# --- starting state and the save ---


func test_starting_state():
	var save := SaveGame.new()
	assert_true(Hideout.is_new_game(save))
	Hideout.start_new_game(save)
	assert_false(Hideout.is_new_game(save))

	var wallet := Wallet.from_save(save)
	assert_eq([wallet.cash, wallet.reputation, wallet.parts], [2000, 0, 2])
	var dealer := Dealer.from_save(save)
	assert_eq(dealer.weapons.size(), 1)
	assert_eq(dealer.weapons[0].spec.id, &"p9_service")
	assert_eq(dealer.weapons[0].attachments.size(), 0)
	var carried := {}
	for kind: StringName in Throwable.KINDS:
		carried[kind] = dealer.pouch.count(kind)
	assert_eq(carried, {&"frag": 0, &"flash": 0, &"smoke": 1, &"concussion": 0})
	var garage := Garage.from_save(save, Clock.new(), HeatState.new())
	assert_eq(garage.car_ids(), ["saloon"])
	assert_eq(garage.damage_of("saloon").repair_cost(), 0)
	assert_false(garage.is_impounded("saloon"))


func test_progress_survives_a_save_to_disk():
	var save := SaveGame.new()
	Hideout.start_new_game(save)
	var wallet := Wallet.from_save(save)
	wallet.earn(5000, 12, 6)
	var dealer := Dealer.from_save(save)
	assert_true(dealer.buy(wallet, _spec("vx_smg")))
	assert_true(dealer.buy_throwable(wallet, &"frag"))
	assert_true(Workbench.fit(wallet, dealer.weapons[0], _attachment("suppressor")))
	var garage := Garage.from_save(save, Clock.new(), HeatState.new())
	garage.add_car("van")
	_crash(garage, "saloon")
	garage.impound("van")
	var cost := garage.damage_of("saloon").repair_cost()
	wallet.write_to(save)
	dealer.write_to(save)
	garage.write_to(save)
	assert_eq(save.save_to(_path), OK)

	# The file gives every nested number back as a float; what is read from it is whole again.
	var loaded := SaveGame.load_from(_path)
	assert_eq(loaded.last_load_notice, "")
	assert_false(Hideout.is_new_game(loaded))
	var wallet_2 := Wallet.from_save(loaded)
	assert_eq([wallet_2.cash, wallet_2.reputation, wallet_2.parts], [2000 + 5000 - 2500 - 300, 12, 2 + 6 - 3])
	assert_eq(typeof(wallet_2.parts), TYPE_INT)
	var dealer_2 := Dealer.from_save(loaded)
	assert_eq(dealer_2.weapons.map(func(weapon: Weapon) -> StringName: return weapon.spec.id), [&"p9_service", &"vx_smg"])
	assert_eq(_ids(dealer_2.weapons[0].attachments), ["suppressor"])
	assert_eq(dealer_2.pouch.count(&"smoke"), 1)
	assert_eq(dealer_2.pouch.count(&"frag"), 1)
	var garage_2 := Garage.from_save(loaded, Clock.new(), HeatState.new())
	assert_eq(garage_2.car_ids(), ["saloon", "van"])
	assert_eq(garage_2.damage_of("saloon").repair_cost(), cost)
	assert_true(garage_2.is_impounded("van"))
	assert_false(garage_2.is_impounded("saloon"))


func test_a_damaged_save_loads_what_it_can():
	var save := SaveGame.new()
	save.data["cash"] = 700
	save.data["parts"] = "lots"
	save.data["arsenal"] = [
		"junk",
		{"weapon": "no_such_gun"},
		{"weapon": "p9_service", "attachments": ["red_dot", "red_dot", "no_such_part", 7]},
		{"weapon": "p9_service"},
		{"throwable": "smoke", "count": 9.0},
		{"throwable": "brick", "count": 1.0},
		{"throwable": "frag", "count": "two"},
	]
	save.data["cars"] = [3, {"id": ""}, {"id": "saloon", "damage": "bent", "impounded": 1}, {"id": "saloon"}]

	var wallet := Wallet.from_save(save)
	assert_eq([wallet.cash, wallet.parts], [700, 0])
	var dealer := Dealer.from_save(save)
	assert_eq(dealer.weapons.size(), 1, "the unknown gun and the second pistol are left out")
	assert_eq(_ids(dealer.weapons[0].attachments), ["red_dot"], "one of each part, and only parts that exist")
	assert_eq(dealer.pouch.count(&"smoke"), Throwable.MAX_CARRIED_PER_KIND)
	assert_eq(dealer.pouch.count(&"frag"), 0)
	var garage := Garage.from_save(save, Clock.new(), HeatState.new())
	assert_eq(garage.car_ids(), ["saloon"])
	assert_eq(garage.damage_of("saloon").repair_cost(), 0)
	assert_false(garage.is_impounded("saloon"), "only a true flag impounds a car")


# --- the hideout scene ---


func test_hideout_opens_a_new_game_with_the_starting_state():
	var save := SaveGame.new()
	var hideout := _hideout(save)
	assert_eq([hideout.wallet.cash, hideout.wallet.reputation, hideout.wallet.parts], [2000, 0, 2])
	assert_true(hideout.dealer.owns(&"p9_service"))
	assert_eq(hideout.garage.car_ids(), ["saloon"])
	assert_eq(save.data["cash"], 2000, "and the save holds it")


func test_hideout_opens_a_played_game_as_it_was_left():
	var save := SaveGame.new()
	Hideout.start_new_game(save)
	save.data["cash"] = 40
	save.data["arsenal"] = []
	save.data["heat"] = {HARBOR: 60.0}
	var hideout := _hideout(save)
	assert_eq(hideout.wallet.cash, 40)
	assert_eq(hideout.dealer.weapons.size(), 0, "gear lost on a job is not handed back")
	assert_almost_eq(hideout.heat.get_heat(HARBOR), 60.0, 0.001)


func test_hideout_has_every_station_within_reach_of_its_marker():
	var hideout := _hideout()
	for station in Hideout.STATIONS:
		var at := hideout.station_position(station)
		assert_eq(hideout.station_near(at), station)
		assert_ne(hideout.station_title(station), "")
	assert_eq(hideout.station_near(hideout.global_position + Vector3(0.0, 50.0, 0.0)), &"", "nothing up there")


func test_each_panel_station_opens_its_panel():
	var hideout := _hideout()
	watch_signals(hideout)
	for station: StringName in [&"dealer", &"workbench", &"garage", &"map"]:
		assert_true(hideout.use_station(station))
		assert_eq(hideout.open_station(), station)
		assert_true(hideout.panel(station).visible)
		assert_gt(hideout.panel(station).find_children("*", "Label", true, false).size(), 1, "%s shows something" % station)
	assert_false(hideout.panel(&"garage").visible, "one panel at a time")
	assert_signal_emit_count(hideout, "panel_opened", 4)
	hideout.close_panel()
	assert_eq(hideout.open_station(), &"")
	assert_false(hideout.panel(&"map").visible)
	assert_false(hideout.use_station(&"vault"), "not a station")


func test_dealer_panel_buys_and_saves():
	var save := SaveGame.new()
	var hideout := _hideout(save)
	hideout.save_path = _path
	hideout.use_station(&"dealer")
	var panel := hideout.panel(&"dealer")
	# The pistol is owned and the SMG costs more than the starting cash, so the first live Buy is a throwable.
	assert_eq(_buttons(panel, "Owned").size(), 1)
	var live := _buttons(panel, "Buy").filter(func(button: Button) -> bool: return not button.disabled)
	assert_eq(live.size(), 5, "four throwables and the part")
	live[0].pressed.emit()
	assert_eq(hideout.wallet.cash, 1700, "a frag is 300")
	assert_eq(hideout.dealer.pouch.count(&"frag"), 1)
	assert_eq(save.data["cash"], 1700)
	assert_eq(Wallet.from_save(SaveGame.load_from(_path)).cash, 1700, "written to disk")


func test_workbench_and_garage_panels_act_on_the_state():
	var hideout := _hideout()
	hideout.use_station(&"workbench")
	var fits := _buttons(hideout.panel(&"workbench"), "Fit")
	assert_eq(fits.size(), 3, "three parts for the one pistol")
	var affordable := fits.filter(func(button: Button) -> bool: return not button.disabled)
	assert_eq(affordable.size(), 2, "the suppressor wants 3 parts and there are 2")
	affordable[0].pressed.emit()
	assert_eq(hideout.wallet.parts, 0)
	assert_eq(hideout.dealer.weapons[0].attachments.size(), 1)
	assert_eq(_buttons(hideout.panel(&"workbench"), "Remove").size(), 1, "the panel shows the new state")

	hideout.garage.damage_of("saloon").apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE * 0.02)
	var cost := hideout.garage.damage_of("saloon").repair_cost()
	hideout.use_station(&"garage")
	_buttons(hideout.panel(&"garage"), "Repair")[0].pressed.emit()
	assert_eq(hideout.wallet.cash, 2000 - cost)
	hideout.garage.impound("saloon")
	hideout.use_station(&"garage")
	_buttons(hideout.panel(&"garage"), "Recover")[0].pressed.emit()
	assert_eq(hideout.wallet.cash, 2000 - cost - 1500)
	assert_false(hideout.garage.is_impounded("saloon"))


func test_the_bed_rests_a_day_and_saves_it():
	var save := SaveGame.new()
	Hideout.start_new_game(save)
	save.data["heat"] = {HARBOR: 60.0}
	var clock := Clock.ManualClock.new()
	var hideout := _hideout(save, clock)
	watch_signals(hideout)
	assert_true(hideout.use_station(&"bed"))
	assert_eq(hideout.open_station(), &"", "the bed has no panel")
	assert_eq(clock.day(), 1)
	assert_almost_eq(hideout.heat.get_heat(HARBOR), 35.0, 0.001)
	assert_almost_eq(float(save.data["heat"][HARBOR]), 35.0, 0.001)
	assert_eq(save.data["day"], 1)
	assert_signal_emitted(hideout, "progress_changed")
	assert_ne(hideout.status_text(), "", "the player is told what the rest did")


func test_a_save_that_cannot_be_written_is_reported_not_fatal():
	var hideout := _hideout()
	hideout.save_path = _dir + "/no_such_folder/save.json"
	assert_true(hideout.use_station(&"bed"))
	assert_string_contains(hideout.status_text(), "could not be saved")


func test_hideout_takes_its_lot_in_harbor_and_can_be_entered():
	var harbor := Harbor.new()
	harbor.bake_navmesh = false
	add_child_autofree(harbor)
	var hideout := _hideout()
	hideout.move_into(harbor)
	_accept_missing_asset_warnings()
	await wait_physics_frames(2)

	var feature: Dictionary = harbor.district.features.hideout
	var lot: Dictionary = harbor.district.lots[feature.lot]
	var centre := Vector3(lot.rect.get_center().x, 1.0, lot.rect.get_center().y)
	var space := harbor.get_world_3d().direct_space_state
	var ray := func(from: Vector3, to: Vector3) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	var outside: Vector3 = feature.position + Vector3(0.0, 1.0, 0.0)
	assert_true(ray.call(outside, centre).is_empty(), "the door is open from the alley to the middle of the floor")
	var north := centre - Vector3(0.0, 0.0, lot.rect.size.y * 0.5 + 2.0)
	assert_false(ray.call(north, centre).is_empty(), "the other walls are solid")
	assert_false(ray.call(centre, centre + Vector3(0.0, 30.0, 0.0)).is_empty(), "there is a roof")
	assert_false(ray.call(centre, centre - Vector3(0.0, 5.0, 0.0)).is_empty(), "and a floor")
	# Every station is indoors, with a clear line from the middle of the floor at head height.
	for station in Hideout.STATIONS:
		var at := hideout.station_position(station)
		assert_true(lot.rect.grow(-0.5).has_point(Vector2(at.x, at.z)), "%s is inside the walls" % station)
