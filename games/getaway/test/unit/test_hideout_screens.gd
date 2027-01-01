extends GutTest
## The hideout's screens: that they fill the window at any size with nothing falling off, and what they show.

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1680, 720), Vector2i(1280, 960)]

var game: Game


func before_all():
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	game.traffic_enabled = false
	game.police_enabled = false
	add_child(game)
	await wait_physics_frames(5)


func after_all():
	game.free()


func after_each():
	game.hideout.close_panel()


func test_screens_are_scaled_to_the_window():
	assert_eq(get_window().content_scale_mode, Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	assert_eq(get_window().content_scale_size, Game.SCREEN_SIZE)


func test_every_screen_fits_every_shape_of_window():
	# The fullest it gets: every gun owned or on sale, and a battered car.
	var hideout := game.hideout
	hideout.wallet.reputation = 30
	for spec in hideout.dealer.stock(30):
		if not hideout.dealer.owns(spec.id):
			hideout.dealer.weapons.append(Weapon.new(spec))
	hideout.garage.damage_of("saloon").apply_impact(Vector3.FORWARD, CarDamage.WRECK_IMPULSE * 0.5)
	hideout.heat.add("harbor", &"killed")
	for window in SIZES:
		for station: StringName in HideoutPanel.TITLES:
			hideout.use_station(station)
			var panel := hideout.panel(station)
			panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
			panel.size = window
			await wait_process_frames(3)
			var all := Rect2(Vector2.ZERO, window)
			assert_eq(panel.size, Vector2(window), "%s is no bigger than the window" % station)
			for control: Control in panel.find_children("*", "Control", true, false):
				if control is Label or control is Button:
					assert_true(all.grow(0.5).encloses(control.get_global_rect()), "%s at %s: %s" % [station, window, control.text])


func test_every_gun_on_sale_has_a_drawing():
	for spec in Dealer.catalogue():
		assert_true(Sketch.has_gun(spec.id), spec.id)


func test_looking_at_a_part_shows_what_the_gun_would_be():
	var hideout := game.hideout
	hideout.wallet.parts = 5
	hideout.use_station(&"workbench")
	var panel := hideout.panel(&"workbench")
	var readings := func() -> Array:
		return panel._stats_box.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	assert_has(readings.call(), "15 rounds")
	panel.button_for(&"ext_mag").mouse_entered.emit()
	assert_has(readings.call(), "23 rounds")
	panel.button_for(&"ext_mag").mouse_exited.emit()
	assert_has(readings.call(), "15 rounds")
	assert_eq(hideout.dealer.weapons[0].attachments.size(), 0, "only looking")


func test_the_desk_map_has_the_way_to_the_dock_office_on_it():
	game.hideout.use_station(&"map")
	var map: CityMap = game.hideout.panel(&"map").find_children("*", "CityMap", true, false)[0]
	var features := game.harbor.district.features
	assert_eq(map.route[0], game.harbor.district.graph.nodes[features.hideout.node])
	assert_eq(map.route[-1], game.harbor.district.graph.nodes[features.dock_office.node])


func test_money_is_written_with_commas():
	assert_eq(HideoutPanel._money(600), "$600")
	assert_eq(HideoutPanel._money(1234567), "$1,234,567")
	assert_eq(HideoutPanel._money(12500), "$12,500")
