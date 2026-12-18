class_name HideoutPanel
extends PanelContainer
## One of the hideout's panels: the dealer, the workbench, the garage or the planning map. It lists what the
## station offers, a row each with one button, and is rebuilt from the hideout's state whenever that changes.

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
const MAP_SIZE_PX := 320.0
const _ROAD_COLOURS := {"street": Color(0.6, 0.6, 0.6), "alley": Color(0.4, 0.4, 0.4), "elevated": Color(0.85, 0.8, 0.55)}
const _MAP_MARKS := {"hideout": Color(0.3, 0.85, 0.45), "dock_office": Color(0.9, 0.3, 0.25), "garage": Color(0.35, 0.6, 0.95)}

## Which station this is the panel of: one of the TITLES keys.
@export var kind: StringName = &"dealer"

var _hideout: Hideout


func _ready() -> void:
	_title().text = TITLES.get(kind, "")
	get_node("Margin/Box/Close").pressed.connect(func() -> void: close_requested.emit())


## Shows the panel for an opened hideout.
func show_for(hideout: Hideout) -> void:
	_hideout = hideout
	refresh()
	show()


## Rebuilds the rows from the hideout's state as it is now.
func refresh() -> void:
	if _hideout == null:
		return
	var wallet := _hideout.wallet
	get_node("Margin/Box/Wallet").text = "Cash $%d    Reputation %d    Parts %d" % [wallet.cash, wallet.reputation, wallet.parts]
	# The old rows are freed at the end of the frame, not now: one of them holds the button that is being
	# pressed. Hidden, they take no room in the meantime.
	for row in _rows().get_children():
		row.hide()
		row.queue_free()
	match kind:
		&"dealer":
			_fill_dealer()
		&"workbench":
			_fill_workbench()
		&"garage":
			_fill_garage()
		&"map":
			_fill_map()
	# Shrinks or grows to fit the new rows, and stays in the middle of the screen.
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _fill_dealer() -> void:
	var wallet := _hideout.wallet
	var dealer := _hideout.dealer
	for spec in dealer.stock(wallet.reputation):
		var label := "%s    $%d" % [spec.display_name, spec.price]
		if dealer.owns(spec.id):
			_row(label, "Owned", false, Callable())
		else:
			_row(label, "Buy", wallet.cash >= spec.price, func() -> bool: return dealer.buy(wallet, spec))
	for spec in dealer.locked(wallet.reputation):
		_line("%s    $%d    needs reputation %d" % [spec.display_name, spec.price, spec.rep_required])
	for throwable: StringName in Dealer.THROWABLE_PRICES:
		var price: int = Dealer.THROWABLE_PRICES[throwable]
		var carried := dealer.pouch.count(throwable)
		_row(
			"%s    $%d    carrying %d of %d" % [THROWABLE_NAMES[throwable], price, carried, Throwable.MAX_CARRIED_PER_KIND],
			"Buy",
			wallet.cash >= price and carried < Throwable.MAX_CARRIED_PER_KIND,
			func() -> bool: return dealer.buy_throwable(wallet, throwable),
		)
	_row("Salvaged part    $%d" % Dealer.PART_PRICE, "Buy", wallet.cash >= Dealer.PART_PRICE, func() -> bool: return dealer.buy_part(wallet))


func _fill_workbench() -> void:
	var wallet := _hideout.wallet
	if _hideout.dealer.weapons.is_empty():
		_line("There are no guns in the arsenal. The dealer sells them.")
	for weapon in _hideout.dealer.weapons:
		for part in Workbench.catalogue():
			var label := "%s: %s" % [weapon.spec.display_name, part.display_name]
			if Workbench.has_fitted(weapon, part):
				_row(label + "    fitted", "Remove", true, func() -> bool: return Workbench.remove(weapon, part))
			else:
				_row("%s    %d parts" % [label, part.parts_cost], "Fit", wallet.parts >= part.parts_cost, func() -> bool: return Workbench.fit(wallet, weapon, part))
	_line("Taking a part off does not give its parts back.")


func _fill_garage() -> void:
	var wallet := _hideout.wallet
	var garage := _hideout.garage
	for car_id in garage.car_ids():
		var car_name := car_id.capitalize()
		if garage.is_impounded(car_id):
			_row(
				"%s    in the police pound    $%d" % [car_name, Garage.IMPOUND_FEE],
				"Recover",
				wallet.cash >= Garage.IMPOUND_FEE,
				func() -> bool: return garage.recover_impounded(wallet, car_id),
			)
			continue
		var cost := garage.damage_of(car_id).repair_cost()
		if cost <= 0:
			_line("%s    no damage" % car_name)
		else:
			_row("%s    repair $%d" % [car_name, cost], "Repair", wallet.cash >= cost, func() -> bool: return garage.repair(wallet, car_id))


func _fill_map() -> void:
	_line("Day %d" % _hideout.clock.day())
	var lines := _hideout.heat_lines()
	if lines.is_empty():
		_line("No district has any heat.")
	for line in lines:
		_line(line)
	_line("A day lying low at the bed takes %d heat off every district." % roundi(HeatState.DECAY_PER_DAY_LYING_LOW))
	if _hideout.harbor == null or _hideout.harbor.district == null:
		return
	var canvas := Control.new()
	canvas.custom_minimum_size = Vector2(MAP_SIZE_PX, MAP_SIZE_PX)
	canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	canvas.draw.connect(_draw_map.bind(canvas))
	_rows().add_child(canvas)
	_line("Green: the hideout.  Red: the dock office.  Blue: the parking garage.")


# The district from above, north at the top: its roads, and a dot for each place worth knowing.
func _draw_map(canvas: Control) -> void:
	var district := _hideout.harbor.district
	var to_px := func(at: Vector3) -> Vector2:
		return (Vector2(at.x, at.z) / district.size_m + Vector2(0.5, 0.5)) * MAP_SIZE_PX
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(MAP_SIZE_PX, MAP_SIZE_PX)), Color(0.07, 0.08, 0.1))
	for edge in district.graph.edges:
		var colour: Color = _ROAD_COLOURS.get(edge.kind, _ROAD_COLOURS["street"])
		canvas.draw_line(to_px.call(district.graph.nodes[edge.a]), to_px.call(district.graph.nodes[edge.b]), colour, 1.5)
	for feature: String in _MAP_MARKS:
		canvas.draw_circle(to_px.call(district.features[feature].position), 5.0, _MAP_MARKS[feature])


# A row of text with one button. A disabled button shows why nothing can be done: bought, or not affordable.
# `on_press` does the thing and returns true if it was done.
func _row(text: String, action: String, enabled: bool, on_press: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := Button.new()
	button.text = action
	button.disabled = not enabled
	button.custom_minimum_size = Vector2(96.0, 0.0)
	if on_press.is_valid():
		button.pressed.connect(
			func() -> void:
				if on_press.call():
					acted.emit()
		)
	row.add_child(button)
	_rows().add_child(row)


func _line(text: String) -> void:
	var label := Label.new()
	label.text = text
	_rows().add_child(label)


func _title() -> Label:
	return get_node("Margin/Box/Title")


func _rows() -> VBoxContainer:
	return get_node("Margin/Box/Rows")
