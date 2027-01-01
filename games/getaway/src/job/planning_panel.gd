class_name PlanningPanel
extends HideoutPanel
## The planning map with a job pinned to it: what is known of the place, who will be watching the ways out, and what the
## player takes. Starting the job is done from here.

## What each district feature is called when the police have taken to watching it.
const _WATCHED_NAMES := {"tunnel": "the tunnel", "narrow_alley": "the alley", "garage": "the parking garage"}
const _SPOTS := ["Parking garage", "North-east car park", "South-west car park"]
const _DOOR_WORDS := {&"side": "side door", &"back": "back door", &"front": "front door"}

var _swap := -1
## The ids of the guns left at home.
var _left_behind := {}


func _fill_map() -> void:
	var runner := _hideout.runner
	if runner == null:
		super()
		return
	var desk := _columns()
	_lay_map(desk, runner)
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.45
	right.add_theme_constant_override("separation", 14)
	desk.add_child(right)
	_lay_notes(right, runner)
	_lay_choices(right, runner)


func _lay_map(desk: Control, runner: JobRunner) -> void:
	var map := CityMap.new()
	map.paper = true
	map.named = true
	map.show_player = false
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk.add_child(map)
	if _hideout.harbor == null or _hideout.harbor.district == null:
		return
	var district := _hideout.harbor.district
	for node in district.graph.path(district.features.hideout.node, district.features[runner.def.place].node):
		map.route.append(district.graph.nodes[node])
	map.swap_at = district.features.swap_spots[_swap].position if _swap >= 0 else null
	map.show_district(district)


func _lay_notes(into: Control, runner: JobRunner) -> void:
	var plan := DockOffice.plan(runner.layout)
	var done := runner.successes()
	var notes := _card(into, PAPER)
	notes.add_theme_constant_override("separation", 9)
	_label(notes, runner.def.title, 27, INK, true)
	_wrapped(notes, "Castellan Freight, on the quay. The cash box is in a safe.", 17, INK)
	_line(notes, "Pays", _money(runner.def.cash_reward), INK)
	_line(notes, "Guards", str(runner.guards), INK)
	_wrapped(notes, "The %s is locked. The other two are not. I don't know which room the safe is in." % _DOOR_WORDS[plan.locked], 17, INK)
	if done > 0:
		_wrapped(notes, "You have been there %s. They lit the yard and put on another man." % ("before" if done == 1 else "%d times" % done), 17, INK)
	else:
		_wrapped(notes, "Go quietly and they won't find the safe open for a minute and a half.  O.", 17, INK)
	notes.add_child(HSeparator.new())
	var heat := _hideout.heat.get_heat(runner.def.district)
	_line(notes, "Heat", "%d of %d" % [roundi(heat), roundi(HeatState.MAX_HEAT)], INK)
	_canvas(notes, Vector2(0.0, 30.0), _draw_heat.bind(heat))
	_wrapped(notes, "Hot: they will send everyone, with roadblocks. A day in bed takes %d off." % roundi(HeatState.DECAY_PER_DAY_LYING_LOW) if heat >= HeatState.LEVEL_2_HEAT else "Three cars, if they come.", 16, INK)
	var watched: Array = _hideout.habits.watched(runner.def.district, _hideout.clock.day()).map(func(id: String) -> String: return _WATCHED_NAMES.get(id, id))
	if not watched.is_empty():
		_wrapped(notes, "They have a car at %s. You use it too often." % " and ".join(watched), 17, Color(0.66, 0.12, 0.08))


func _lay_choices(into: Control, runner: JobRunner) -> void:
	var choices := _card(into, Color(0.0, 0.0, 0.0, 0.5))
	choices.add_theme_constant_override("separation", 7)
	var car := Garage.START_CARS[0]
	var garage := _hideout.garage
	var held := garage.is_impounded(car)
	if runner.is_under_way():
		_label(choices, "The job is on", 24, Color.WHITE, true)
		_wrapped(choices, "Everything you chose is set." if runner.state() == &"approach" else "Finish it or lose it.", 17, MUTED)
		if runner.state() == &"approach":
			_act(_button(choices, "Call it off", true, &"call_off"), runner.call_off)
		return
	_label(choices, "Take", 22, Color.WHITE, true)
	for gun in _hideout.dealer.weapons:
		var id := gun.spec.id
		var row := HBoxContainer.new()
		choices.add_child(row)
		_label(row, gun.spec.display_name, 18, MUTED if _left_behind.has(id) else Color.WHITE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_choice(_button(row, "Left" if _left_behind.has(id) else "Taken", true, id), func() -> void:
			if not _left_behind.erase(id):
				_left_behind[id] = true)
	_label(choices, "A second car, left at", 22, Color.WHITE, true)
	for spot in range(-1, _SPOTS.size()):
		var pick := _button(choices, "Nowhere" if spot < 0 else _SPOTS[spot], true, StringName("swap %d" % spot))
		pick.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y = 32.0
		pick.size_flags_stretch_ratio = 0.2
		if spot != _swap:
			pick.self_modulate = Color(0.5, 0.5, 0.5)
		_choice(pick, func() -> void: _swap = spot)
	_wrapped(choices, "Change cars where nobody sees and they are looking for the wrong one.", 15, MUTED)
	if held:
		_wrapped(choices, "Your car is in the pound. Get it back at the garage first.", 17, BRASS)
	var start := _button(choices, "Start the job", not held, &"start")
	start.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	start.pressed.connect(func() -> void:
		var guns := _hideout.dealer.weapons.map(func(gun: Weapon) -> StringName: return gun.spec.id).filter(func(id: StringName) -> bool: return not _left_behind.has(id))
		if runner.plan(car, guns, _swap):
			close_requested.emit())


# A button that changes what is chosen, and nothing in the hideout.
func _choice(button: Button, on_press: Callable) -> void:
	button.pressed.connect(func() -> void:
		on_press.call()
		refresh())
