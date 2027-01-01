class_name HideoutPanel
extends Control
## One of the hideout's screens, each a surface under a work lamp with the real things laid out on it: the
## dealer's gun case, the workbench's cutting mat, the car from above in the garage, a paper street map. It
## fills the window and is rebuilt from the hideout's state whenever that changes.
##
## Its buttons carry what they act on as the metadata `item` (button_for()).

## Emitted after a button changed the hideout's state. A press that was refused emits nothing.
signal acted
## Emitted when the player closes the panel.
signal close_requested

const TITLES := {&"dealer": "Dealer", &"workbench": "Workbench", &"garage": "Garage", &"map": "Planning map"}
const THROWABLE_NAMES := {
	&"frag": "Frag grenade",
	&"flash": "Flashbang",
	&"smoke": "Smoke grenade",
	&"concussion": "Concussion grenade",
}

const PAPER := Color(0.87, 0.82, 0.7)
const INK := Color(0.14, 0.13, 0.13)
const BRASS := Color(0.95, 0.69, 0.29)
const MUTED := Color(0.66, 0.68, 0.7)
const GOOD := Color(0.45, 0.82, 0.55)
const BAD := Color(0.93, 0.4, 0.32)
## What each station's things lie on.
const _SURFACES := {
	&"dealer": Color(0.13, 0.145, 0.16), &"workbench": Color(0.2, 0.145, 0.1), &"garage": Color(0.17, 0.175, 0.18),
	&"map": Color(0.17, 0.125, 0.09),
}
const _MAT := Color(0.09, 0.24, 0.21)

const _MARGIN := 36
const _COUNT_S := 0.45

## What a stat is called, the number that fills its bar, whether more of it is better, and how it reads.
const _STATS := [
	[&"damage", "Damage", 110.0, true], [&"rpm", "Fire rate", 900.0, true], [&"spread_deg", "Accuracy", 7.0, false],
	[&"noise_m", "Quiet", 150.0, false], [&"mag", "Magazine", 45.0, true],
]

## Which station this is the panel of: one of the TITLES keys.
@export var kind: StringName = &"dealer"

var _hideout: Hideout
var _body: Control
var _cash: Label
var _reputation: Label
var _parts: Label
var _close: Button
## The cash on show, which runs to the real figure after a purchase.
var _shown_cash := -1
## Which of the guns is on the bench, and which of the cars is in the bay.
var _picked := 0
var _stats_box: VBoxContainer
var _bold: FontVariation


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bold = FontVariation.new()
	_bold.base_font = get_theme_default_font()
	_bold.variation_embolden = 0.9
	# Narrow and heavy, as on a shipping label.
	_bold.variation_transform = Transform2D(Vector2(0.86, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_bold.spacing_glyph = -2
	theme = _build_theme()
	hide()

	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		page.add_theme_constant_override("margin_" + side, _MARGIN)
	add_child(page)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 16)
	page.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 36)
	column.add_child(header)
	var title := _label(header, TITLES.get(kind, ""), 40, Color.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cash = _label(header, "", 30, BRASS, true)
	_reputation = _label(header, "", 20, MUTED)
	_parts = _label(header, "", 20, MUTED)
	_close = _button(header, "Leave", true, &"leave")
	_close.pressed.connect(func() -> void: close_requested.emit())

	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)


## Shows the panel for an opened hideout.
func show_for(hideout: Hideout) -> void:
	_hideout = hideout
	_shown_cash = hideout.wallet.cash
	refresh()
	show()
	_close.grab_focus()


## The button that acts on `item`: a gun's, a throwable's, an attachment's or a car's id, or `part`. Null when
## nothing can be done with it.
func button_for(item: StringName) -> Button:
	for button: Button in find_children("*", "Button", true, false):
		if button.get_meta(&"item", &"") == item:
			return button
	return null


## Lays everything out from the hideout's state as it is now.
func refresh() -> void:
	if _hideout == null or _body == null:
		return
	var wallet := _hideout.wallet
	_count_cash_to(wallet.cash)
	_reputation.text = "Reputation %d" % wallet.reputation
	_parts.text = "%d salvaged part%s" % [wallet.parts, "" if wallet.parts == 1 else "s"]
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var item: StringName = focused.get_meta(&"item", &"") if focused != null and is_ancestor_of(focused) else &""
	# Out of the tree now, but freed at the end of the frame: one of them holds the button being pressed.
	for old in _body.get_children():
		_body.remove_child(old)
		old.queue_free()
	_stats_box = null
	match kind:
		&"dealer":
			_fill_dealer()
		&"workbench":
			_fill_workbench()
		&"garage":
			_fill_garage()
		&"map":
			_fill_map()
	# Whoever is playing with keys or a pad stays where they were.
	if item != &"" and is_visible_in_tree():
		var again := button_for(item)
		(again if again != null and not again.disabled else _close).grab_focus()


func _draw() -> void:
	var surface: Color = _SURFACES.get(kind, Color.BLACK)
	draw_rect(Rect2(Vector2.ZERO, size), surface.darkened(0.62))
	# The lamp hangs over the middle of the table, and its light falls off before the edges.
	var centre := Vector2(size.x * 0.44, size.y * 0.5)
	var rings := 48
	for i in rings:
		var out := 1.0 - float(i) / rings
		draw_circle(centre, size.length() * 0.56 * out, Color(surface.lightened(0.07), 0.045))
	if kind == &"workbench" or kind == &"map":
		_draw_planks(surface)
	elif kind == &"garage":
		_draw_bay()


func _draw_planks(surface: Color) -> void:
	var high := size.y / 6.0
	for i in range(1, 6):
		draw_line(Vector2(0.0, high * i), Vector2(size.x, high * i), Color(surface.darkened(0.7), 0.7), 3.0)
		for k in 3:
			var y := high * (i - 1) + high * (0.25 + 0.24 * k)
			draw_line(Vector2(size.x * 0.13 * k, y), Vector2(size.x * (0.55 + 0.15 * k), y + 3.0), Color(0.0, 0.0, 0.0, 0.14), 2.0, true)


func _draw_bay() -> void:
	# The painted lines of the bay the car stands in.
	for x: float in [0.04, 0.48]:
		draw_line(Vector2(size.x * x, size.y * 0.17), Vector2(size.x * x, size.y), Color(BRASS, 0.3), 9.0)


# ---- the dealer ----


func _fill_dealer() -> void:
	var wallet := _hideout.wallet
	var dealer := _hideout.dealer
	var table := _columns()
	var case := GridContainer.new()
	case.columns = 2
	case.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	case.size_flags_stretch_ratio = 1.9
	case.add_theme_constant_override("h_separation", 14)
	case.add_theme_constant_override("v_separation", 14)
	table.add_child(case)
	for spec in dealer.stock(wallet.reputation):
		var foot := _gun_slot(case, spec, false)
		if dealer.owns(spec.id):
			_button(foot, "Owned", false, spec.id)
		else:
			_act(_button(foot, "Buy", wallet.cash >= spec.price, spec.id), func() -> bool: return dealer.buy(wallet, spec))
	for spec in dealer.locked(wallet.reputation):
		var foot := _gun_slot(case, spec, true)
		_label(foot, "Needs reputation %d" % spec.rep_required, 17, BRASS)

	var shelf := VBoxContainer.new()
	shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf.add_theme_constant_override("separation", 10)
	table.add_child(shelf)
	for throwable: StringName in Dealer.THROWABLE_PRICES:
		var price: int = Dealer.THROWABLE_PRICES[throwable]
		var carried := dealer.pouch.count(throwable)
		var most := Throwable.MAX_CARRIED_PER_KIND
		_shelf_row(
			shelf, throwable, THROWABLE_NAMES[throwable], price, "Carrying %d of %d" % [carried, most],
			wallet.cash >= price and carried < most, func() -> bool: return dealer.buy_throwable(wallet, throwable)
		)
	_shelf_row(
		shelf, &"part", "Salvaged part", Dealer.PART_PRICE, "For the workbench", wallet.cash >= Dealer.PART_PRICE,
		func() -> bool: return dealer.buy_part(wallet)
	)


# One gun in the case. Returns the row at its foot, which has the price in it and takes the button.
func _gun_slot(into: Control, spec: WeaponSpec, locked: bool) -> HBoxContainer:
	# Grey foam, which the gun lies in.
	var column := _card(into, Color(0.235, 0.255, 0.275))
	var art := _canvas(column, Vector2(0.0, 90.0), func(on: Control) -> void:
		Sketch.gun(on, spec.id, Rect2(Vector2.ZERO, on.size).grow(-8.0), [], locked))
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label(column, spec.display_name, 24, MUTED if locked else Color.WHITE, true)
	if not locked:
		var bars := GridContainer.new()
		bars.columns = 2
		bars.add_theme_constant_override("h_separation", 20)
		column.add_child(bars)
		var stats := Weapon.new(spec).effective()
		for stat: Array in _STATS.slice(0, 4):
			_stat_bar(bars, stat, stats, stats, false)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	column.add_child(foot)
	var price := _label(foot, _money(spec.price), 24, MUTED if locked else BRASS, true)
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return foot


func _shelf_row(into: Control, item: StringName, title: String, price: int, note: String, enabled: bool, buy: Callable) -> void:
	var column := _card(into, Color(0.085, 0.095, 0.105, 0.9))
	(column.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	_canvas(row, Vector2(62.0, 62.0), func(on: Control) -> void: Sketch.item(on, item, Rect2(Vector2.ZERO, on.size)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_label(words, title, 20, Color.WHITE, true)
	_label(words, note, 15, MUTED)
	_label(row, _money(price), 20, BRASS, true)
	_act(_button(row, "Buy", enabled, item), buy)


# ---- the workbench ----


func _fill_workbench() -> void:
	var wallet := _hideout.wallet
	var guns := _hideout.dealer.weapons
	if guns.is_empty():
		_label(_columns(), "You have no guns to work on. The dealer sells them.", 24, Color.WHITE)
		return
	_picked = clampi(_picked, 0, guns.size() - 1)
	var weapon := guns[_picked]
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 14)
	_body.add_child(column)
	if guns.size() > 1:
		_picker(column, guns.map(func(gun: Weapon) -> String: return gun.spec.display_name))

	var bench := HBoxContainer.new()
	bench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bench.add_theme_constant_override("separation", 14)
	column.add_child(bench)
	var fitted := weapon.attachments.map(func(part: AttachmentSpec) -> StringName: return part.id)
	var mat := _canvas(bench, Vector2(0.0, 200.0), func(on: Control) -> void: _draw_mat(on, weapon.spec.id, fitted))
	mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mat.size_flags_stretch_ratio = 2.6
	var side := _card(bench, Color(0.0, 0.0, 0.0, 0.5))
	_label(side, weapon.spec.display_name, 28, Color.WHITE, true)
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 12)
	side.add_child(_stats_box)
	_show_stats(weapon.effective(), weapon.effective())

	var tray := HBoxContainer.new()
	tray.add_theme_constant_override("separation", 14)
	column.add_child(tray)
	for part in Workbench.catalogue():
		_part_card(tray, wallet, weapon, part)


func _part_card(into: Control, wallet: Wallet, weapon: Weapon, part: AttachmentSpec) -> void:
	var on_it := Workbench.has_fitted(weapon, part)
	var column := _card(into, Color(0.0, 0.0, 0.0, 0.5))
	_label(column, part.display_name, 22, BRASS if on_it else Color.WHITE, true)
	_wrapped(column, _what_it_does(weapon, part, on_it), 16, MUTED)
	var foot := HBoxContainer.new()
	column.add_child(foot)
	var button: Button
	if on_it:
		_label(foot, "Fitted", 17, GOOD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button = _button(foot, "Remove", true, part.id)
		button.tooltip_text = "You do not get the salvaged parts back."
		_act(button, func() -> bool: return Workbench.remove(weapon, part))
	else:
		# The price, as the parts themselves: the ones the player has are bright.
		var price := _canvas(foot, Vector2(34.0 * part.parts_cost, 32.0), func(on: Control) -> void:
			for i in part.parts_cost:
				on.draw_set_transform(Vector2(34.0 * i, 0.0))
				Sketch.item(on, &"part", Rect2(0.0, 1.0, 30.0, 30.0))
				if i >= wallet.parts:
					on.draw_circle(Vector2(15.0, 16.0), 15.0, Color(0.05, 0.05, 0.05, 0.75)))
		price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button = _button(foot, "Fit", wallet.parts >= part.parts_cost, part.id)
		_act(button, func() -> bool: return Workbench.fit(wallet, weapon, part))
	# Looking at a part shows what the gun would be with it, or without it.
	var now := weapon.effective()
	var then := now.duplicate()
	for stat: StringName in part.mods:
		if then.has(stat):
			then[stat] = now[stat] / part.mods[stat] if on_it else now[stat] * part.mods[stat]
	for enter: Signal in [button.mouse_entered, button.focus_entered]:
		enter.connect(_show_stats.bind(now, then))
	for leave: Signal in [button.mouse_exited, button.focus_exited]:
		leave.connect(_show_stats.bind(now, now))


func _what_it_does(weapon: Weapon, part: AttachmentSpec, on_it: bool) -> String:
	var now := weapon.effective()
	var says: PackedStringArray = []
	for stat: StringName in part.mods:
		var times: float = part.mods[stat]
		var with: float = now.get(stat, 0.0) * (1.0 if on_it else times)
		match stat:
			&"mag":
				says.append("Holds %d rounds." % roundi(with))
			&"spread_deg":
				says.append("Shots land %d%% closer together." % roundi((1.0 - times) * 100.0))
			&"noise_m":
				says.append("Heard from %d m." % roundi(with))
			&"damage":
				says.append("%d%% less damage." % roundi((1.0 - times) * 100.0))
	return " ".join(says)


func _show_stats(now: Dictionary, then: Dictionary) -> void:
	if not is_instance_valid(_stats_box):
		return
	for old in _stats_box.get_children():
		_stats_box.remove_child(old)
		old.queue_free()
	for stat: Array in _STATS:
		_stat_bar(_stats_box, stat, now, then, true)


func _draw_mat(on: Control, gun: StringName, fitted: Array) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, on.size), _MAT)
	var step := 28.0
	var i := 1
	while i * step < maxf(on.size.x, on.size.y):
		var line := Color(0.75, 0.9, 0.7, 0.2 if i % 5 == 0 else 0.08)
		if i * step < on.size.x:
			on.draw_line(Vector2(i * step, 0.0), Vector2(i * step, on.size.y), line, 1.0)
		if i * step < on.size.y:
			on.draw_line(Vector2(0.0, i * step), Vector2(on.size.x, i * step), line, 1.0)
		i += 1
	var box := Rect2(Vector2.ZERO, on.size).grow_individual(-50.0, -34.0, -50.0, -34.0)
	Sketch.gun(on, gun, box, fitted, false, true)
	for part: StringName in [&"red_dot", &"ext_mag", &"suppressor"]:
		if not fitted.has(part):
			# Where it would go.
			on.draw_arc(Sketch.mount(gun, part, box), 15.0, 0.0, TAU, 24, Color(BRASS, 0.7), 2.0, true)


# ---- the garage ----


func _fill_garage() -> void:
	var wallet := _hideout.wallet
	var garage := _hideout.garage
	var cars := garage.car_ids()
	if cars.is_empty():
		_label(_columns(), "You have no car.", 24, Color.WHITE)
		return
	_picked = clampi(_picked, 0, cars.size() - 1)
	var car_id := cars[_picked]
	var damage := garage.damage_of(car_id)
	var held := garage.is_impounded(car_id)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(column)
	if cars.size() > 1:
		_picker(column, cars.map(func(id: String) -> String: return id.capitalize()))
	var bay := HBoxContainer.new()
	bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bay.add_theme_constant_override("separation", 40)
	column.add_child(bay)
	var art := _canvas(bay, Vector2.ZERO, func(on: Control) -> void:
		if not held:
			Sketch.car(on, Rect2(Vector2.ZERO, on.size).grow(-6.0), damage))
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sheet := _card(bay, PAPER)
	sheet.add_theme_constant_override("separation", 12)
	(sheet.get_parent() as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label(sheet, car_id.capitalize(), 32, INK, true)
	if held:
		_wrapped(sheet, "The police have it in their pound. Pay the fee to get it back.", 19, INK)
		_bill(sheet, "Pound fee", Garage.IMPOUND_FEE)
		if wallet.cash >= Garage.IMPOUND_FEE:
			_act(_button(sheet, "Recover", true, StringName(car_id)), func() -> bool: return garage.recover_impounded(wallet, car_id))
		else:
			_wrapped(sheet, "You are %s short. Odile will cover it, and take it out of the next job." % _money(Garage.IMPOUND_FEE - wallet.cash), 17, INK)
			_act(_button(sheet, "Recover on credit", true, StringName(car_id)), func() -> bool: return garage.recover_on_credit(wallet, car_id))
		return
	for panel_key: String in CarDamage.PANEL_KEYS:
		var share: float = damage.panels[panel_key]
		var words := "No damage" if share < 0.005 else "%d%% damaged" % maxi(1, roundi(share * 100.0))
		_line(sheet, panel_key.capitalize() + (" and engine" if panel_key == "front" else ""), words, INK if share < 0.5 else Color(0.66, 0.12, 0.08))
	var flats := damage.flat.count(true)
	_line(sheet, "Tyres", "All sound" if flats == 0 else "%d flat" % flats, INK if flats == 0 else Color(0.66, 0.12, 0.08))
	var cost := damage.repair_cost()
	if cost <= 0:
		_wrapped(sheet, "Nothing to repair.", 19, INK)
		return
	_bill(sheet, "Repair everything", cost)
	if wallet.cash < cost:
		_wrapped(sheet, "You are %s short. It still drives as it is." % _money(cost - wallet.cash), 17, INK)
	_act(_button(sheet, "Repair", wallet.cash >= cost, StringName(car_id)), func() -> bool: return garage.repair(wallet, car_id))


func _bill(into: Control, what: String, cost: int) -> void:
	into.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	into.add_child(row)
	_label(row, what, 22, INK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row, _money(cost), 28, INK, true)


# ---- the planning map ----


func _fill_map() -> void:
	var desk := _columns()
	var has_district := _hideout.harbor != null and _hideout.harbor.district != null
	var map := CityMap.new()
	map.paper = true
	map.named = true
	map.show_player = false
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_stretch_ratio = 1.7
	desk.add_child(map)
	var notes := _card(desk, PAPER)
	notes.add_theme_constant_override("separation", 12)
	_label(notes, "Day %d" % _hideout.clock.day(), 32, INK, true)
	if has_district:
		var district := _hideout.harbor.district
		var graph := district.graph
		var route := graph.path(district.features.hideout.node, district.features.dock_office.node)
		var metres := 0.0
		for i in route.size():
			map.route.append(graph.nodes[route[i]])
			if i > 0:
				metres += graph.nodes[route[i - 1]].distance_to(graph.nodes[route[i]])
		map.show_district(district)
		_line(notes, "To the dock office", "%d m" % roundi(metres), INK)
	notes.add_child(HSeparator.new())
	_label(notes, "Heat", 24, INK, true)
	var by_district := _hideout.heat.to_dict()
	if by_district.is_empty():
		_wrapped(notes, "No district has any heat. Nobody is looking for you.", 18, INK)
	for district: String in by_district:
		var heat: float = by_district[district]
		_line(notes, district.capitalize(), "%d of %d" % [roundi(heat), roundi(HeatState.MAX_HEAT)], INK)
		_canvas(notes, Vector2(0.0, 30.0), _draw_heat.bind(heat))
		_wrapped(notes, "Police start at level %d." % _hideout.heat.level(district), 18, INK)
	_wrapped(notes, "A day lying low at the bed takes %d heat off." % roundi(HeatState.DECAY_PER_DAY_LYING_LOW), 18, INK)
	notes.add_child(HSeparator.new())
	_wrapped(notes, "Ways out of sight: the tunnel in purple, the alleys in green.", 18, INK)


func _draw_heat(on: Control, heat: float) -> void:
	var bar := Rect2(0.0, 6.0, on.size.x, 16.0)
	on.draw_rect(bar, Color(INK, 0.18))
	var share := heat / HeatState.MAX_HEAT
	on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.85, 0.55, 0.12).lerp(Color(0.75, 0.12, 0.08), share))
	# Where the police start harder.
	var at := bar.size.x * HeatState.LEVEL_2_HEAT / HeatState.MAX_HEAT
	on.draw_line(Vector2(at, 0.0), Vector2(at, 28.0), INK, 2.0)


# ---- pieces ----


func _columns() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	_body.add_child(row)
	return row


# A tray to lay things in, and the column inside it.
func _card(into: Control, colour: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_content_margin_all(16.0 if colour != PAPER else 26.0)
	box.set_corner_radius_all(0 if colour == PAPER else 5)
	card.add_theme_stylebox_override("panel", box)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	into.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	return column


func _canvas(into: Control, least: Vector2, draw_it: Callable) -> Control:
	var canvas := Control.new()
	canvas.custom_minimum_size = least
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(func() -> void: draw_it.call(canvas))
	into.add_child(canvas)
	return canvas


func _label(into: Control, text: String, font_size: int, colour: Color, heavy := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	if heavy:
		label.add_theme_font_override("font", _bold)
	into.add_child(label)
	return label


func _wrapped(into: Control, text: String, font_size: int, colour: Color) -> void:
	_label(into, text, font_size, colour).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _line(into: Control, what: String, value: String, colour: Color) -> void:
	var row := HBoxContainer.new()
	into.add_child(row)
	_label(row, what, 19, INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row, value, 19, colour, true)


# One stat as a bar, longer being better. Where `then` differs from `now` the difference is green or red.
func _stat_bar(into: Control, stat: Array, now: Dictionary, then: Dictionary, with_number: bool) -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	into.add_child(box)
	var before := _share(stat, now)
	var after := _share(stat, then)
	var colour := Color.WHITE if is_equal_approx(before, after) else (GOOD if after > before else BAD)
	var words := HBoxContainer.new()
	box.add_child(words)
	_label(words, stat[1], 17 if with_number else 13, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if with_number:
		_label(words, _reading(stat[0], then), 17, colour, true)
	_canvas(box, Vector2(0.0, 9.0 if with_number else 5.0), func(on: Control) -> void:
		on.draw_rect(Rect2(Vector2.ZERO, on.size), Color(1.0, 1.0, 1.0, 0.12))
		on.draw_rect(Rect2(0.0, 0.0, on.size.x * minf(before, after), on.size.y), Color(0.85, 0.87, 0.88))
		if not is_equal_approx(before, after):
			on.draw_rect(Rect2(on.size.x * minf(before, after), 0.0, on.size.x * absf(after - before), on.size.y), colour))


static func _share(stat: Array, stats: Dictionary) -> float:
	var value := float(stats[stat[0]]) * (float(stats[&"pellets"]) if stat[0] == &"damage" else 1.0)
	var share := clampf(value / stat[2], 0.0, 1.0)
	return share if stat[3] else 1.0 - share


static func _reading(stat: StringName, stats: Dictionary) -> String:
	match stat:
		&"damage":
			var each := "%d" % roundi(stats[stat])
			return each if int(stats[&"pellets"]) == 1 else "%d × %s" % [stats[&"pellets"], each]
		&"rpm":
			return "%d a minute" % roundi(stats[stat])
		&"spread_deg":
			return "within %.1f°" % stats[stat]
		&"noise_m":
			return "heard from %d m" % roundi(stats[stat])
	return "%d rounds" % roundi(stats[stat])


# Tabs, when there is more than one thing to choose from.
func _picker(into: Control, names: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	into.add_child(row)
	for i in names.size():
		var tab := _button(row, names[i], true, StringName("pick %d" % i))
		tab.toggle_mode = true
		tab.button_pressed = i == _picked
		if i != _picked:
			tab.self_modulate = Color(0.55, 0.55, 0.55)
		tab.pressed.connect(func() -> void:
			_picked = i
			refresh())


func _button(into: Control, text: String, enabled: bool, item: StringName) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.custom_minimum_size = Vector2(96.0, 40.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.set_meta(&"item", item)
	into.add_child(button)
	return button


# `on_press` does the thing and returns true if it was done.
func _act(button: Button, on_press: Callable) -> void:
	button.pressed.connect(func() -> void:
		if on_press.call():
			acted.emit())


func _count_cash_to(cash: int) -> void:
	if _shown_cash < 0 or _shown_cash == cash or not is_visible_in_tree():
		_show_cash(cash)
		return
	_cash.modulate = BAD if cash < _shown_cash else GOOD
	var tween := create_tween()
	tween.tween_method(_show_cash, _shown_cash, cash, _COUNT_S)
	tween.parallel().tween_property(_cash, "modulate", Color.WHITE, _COUNT_S * 2.0)
	_shown_cash = cash


func _show_cash(cash: int) -> void:
	_cash.text = _money(cash)
	if not is_visible_in_tree():
		_shown_cash = cash


# 12500 as "$12,500".
static func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var i := digits.length() - 3
	while i > 0:
		digits = digits.insert(i, ",")
		i -= 3
	return ("-$" if amount < 0 else "$") + digits


func _build_theme() -> Theme:
	var built := Theme.new()
	var looks := {
		"normal": BRASS, "hover": BRASS.lightened(0.3), "pressed": BRASS.lightened(0.15), "disabled": Color(0.5, 0.5, 0.5, 0.25),
	}
	for state: String in looks:
		var box := StyleBoxFlat.new()
		box.bg_color = looks[state]
		box.set_corner_radius_all(3)
		box.set_content_margin_all(8.0)
		box.content_margin_left = 18.0
		box.content_margin_right = 18.0
		built.set_stylebox(state, "Button", box)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color.WHITE
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(5)
	ring.set_expand_margin_all(3.0)
	built.set_stylebox("focus", "Button", ring)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		built.set_color(state, "Button", INK)
	built.set_color("font_disabled_color", "Button", Color(0.62, 0.62, 0.62))
	built.set_font("font", "Button", _bold)
	built.set_font_size("font_size", "Button", 19)
	return built
