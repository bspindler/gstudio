class_name PauseMenu
extends CanvasLayer
## The pause screen and the full map. Esc (`pause`) stops the game and lets go of the mouse; M (`map`) does the
## same and shows the map. Either key, or a click beside the buttons, goes back to the game.
##
## The map fills the screen. The wheel looks closer, pushing it moves it, and a click puts a pin where the player
## wants to go, or takes it away again.
##
## While the hideout has a panel open Esc is the panel's, which it closes.

## The player wants to start again from the hideout.
signal restart_requested
## The player wants to throw their progress away and start from the beginning. They have been asked twice.
signal new_game_requested
## The player wants to leave the game.
signal quit_requested
## The player has changed how the car handles: `driving` has what they chose.
signal driving_changed
## The player has put a pin on the map at `place`, or taken it away (null).
signal waypoint_changed(place: Variant)

## The credit the license of the player's car asks for (see ASSETS.md).
const CREDIT := "Your car is based on \"Car Concept\" by Eric Chadwick, © 2024 Darmstadt Graphics Group GmbH, CC BY 4.0, resized and with its logos removed."

const SLIDER_TEXT := {
	&"steering": ["Steering", "How quickly and how far the wheel turns"],
	&"throttle": ["Throttle", "How hard the engine pulls"],
	&"brakes": ["Brakes", "How hard the brakes stop the car"],
	&"handbrake": ["Handbrake", "How easily it throws the tail out"],
	&"slide_help": ["Slide help", "How much the car straightens itself"],
}
const SLIDER_STEP := 0.05

## What each line of the menu does, shown while it is picked.
const _ABOUT := {
	"Resume": "Back to the street.",
	"Map": "The whole city. Click it to set where you want to go.",
	"Driving": "How your car handles.",
	"Restart from the hideout": "Puts you back at the hideout with your car, money and guns. A car in the police pound stays there.",
	_NEW_GAME: "Begins again from the first phone call, with nothing kept.",
	"Quit": "Leaves the game. Your progress is kept as it was at the hideout.",
}
const _NEW_GAME := "Start a new game"
const _NEW_GAME_SURE := "Erase everything? Press again"
const _KEY_WIDTH := 300.0
## A push of the map shorter than this is a click.
const _CLICK_PX := 6.0
const _ZOOM_STEP := 1.25
## A click this near the pin takes it away.
const _PIN_PX := 22.0

## Turned off, the keys do nothing: a panel is open.
var allowed := Callable()
## Called with the full map just before it is shown, to put what the player knows on it.
var fill_map := Callable()
## Returns what the pause screen shows of how things stand: { task, cash, reputation, heat, damage }.
var fill_status := Callable()
var map: CityMap
## What the driving page changes, straight away.
var driving := DriveTuning.new()

var _menu: Control
var _map_page: Control
var _driving_page: Control
var _sliders := {}
var _feels := {}
var _resume: Button
var _new_game: Button
var _about: Label
var _status: Control
var _pushed_from := Vector2.ZERO
var _pushing := false
var _mouse_was := Input.MOUSE_MODE_VISIBLE


func _init() -> void:
	layer = 10
	visible = false
	# The one part of the game that runs while the rest is stopped.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := Ui.frosted()
	shade.name = "Shade"
	shade.gui_input.connect(_on_shade_input)
	add_child(shade)
	_menu = _build_menu()
	add_child(_menu)
	_map_page = _build_map_page()
	add_child(_map_page)
	_driving_page = _build_driving_page()
	add_child(_driving_page)
	for page: Control in [_menu, _map_page, _driving_page]:
		page.theme = Ui.theme()


func is_open() -> bool:
	return visible


func is_map_open() -> bool:
	return visible and _map_page.visible


func open_menu() -> void:
	_new_game.text = _NEW_GAME
	_open(_menu)
	_fill_status()
	_resume.grab_focus()


func open_map() -> void:
	_open(_map_page)
	if fill_map.is_valid():
		fill_map.call(map)
	map.zoom_at(map.size * 0.5, 0.0)


func open_driving() -> void:
	_open(_driving_page)
	_show_driving()
	(_sliders[DriveTuning.SLIDERS[0]][0] as HSlider).grab_focus()


func is_driving_open() -> bool:
	return visible and _driving_page.visible


## Goes back to the game, and gives the mouse back to whatever had it.
func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_was


func _open(page: Control) -> void:
	if not visible:
		visible = true
		get_tree().paused = true
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.visible = page == _menu
	_map_page.visible = page == _map_page
	_driving_page.visible = page == _driving_page


func _exit_tree() -> void:
	# The tree outlives the game: a game started again must not start stopped.
	if visible:
		visible = false
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	var for_map := event.is_action_pressed(&"map")
	if not for_map and not event.is_action_pressed(&"pause"):
		return
	if not visible and allowed.is_valid() and not allowed.call():
		return
	get_viewport().set_input_as_handled()
	if for_map and not is_map_open():
		open_map()
	elif visible:
		close()
	else:
		open_menu()


# On letting the button go, so that the click is not still held down, as a shot, when the game goes on.
func _on_shade_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
		close()


func _on_new_game() -> void:
	if _new_game.text == _NEW_GAME:
		_new_game.text = _NEW_GAME_SURE
	else:
		new_game_requested.emit()


# A page whose words start at the same place on the left as every other.
func _page(page_name: String, width: float) -> Control:
	var page := Control.new()
	page.name = page_name
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	box.offset_left = 84.0
	box.offset_right = 84.0 + width
	box.offset_top = 44.0
	box.offset_bottom = -36.0
	page.add_child(box)
	return page


func _build_menu() -> Control:
	var page := _page("Menu", 420.0)
	var box := page.get_node("Box") as VBoxContainer
	box.add_theme_constant_override("separation", 4)
	Ui.label(box, Larkport.NAME, Ui.HEAVY, 84)
	_gap(box, 14.0)
	_resume = _button(box, "Resume", close)
	_button(box, "Map", open_map)
	_button(box, "Driving", open_driving)
	_button(box, "Restart from the hideout", func() -> void: restart_requested.emit())
	_new_game = _button(box, _NEW_GAME, _on_new_game)
	_new_game.name = "NewGame"
	_button(box, "Quit", func() -> void: quit_requested.emit())
	_gap(box, 12.0)
	_about = _wrapped(box, "", 19, Ui.QUIET)
	_about.custom_minimum_size.y = 78.0
	for button: Button in box.find_children("*", "Button", false, false):
		var says: String = _ABOUT[button.text]
		button.focus_entered.connect(func() -> void: _about.text = says)
		button.mouse_entered.connect(button.grab_focus)
	var credit := _wrapped(page, CREDIT, 13, Color(Ui.QUIET, 0.75))
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.offset_left = -500.0
	credit.offset_right = -48.0
	credit.offset_top = -70.0
	credit.offset_bottom = -30.0
	_status = Control.new()
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_status)
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_status.offset_left = -500.0
	_status.offset_right = -48.0
	_status.offset_top = -200.0
	_status.offset_bottom = 200.0
	return page


# How things stand, beside the menu: the job, the money, how hot the city is, and the car.
func _fill_status() -> void:
	for old in _status.get_children():
		_status.remove_child(old)
		old.queue_free()
	if not fill_status.is_valid():
		return
	var it: Dictionary = fill_status.call()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 30)
	_status.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var facts := VBoxContainer.new()
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 0)
	row.add_child(facts)
	if it.task != "":
		_wrapped(facts, it.task, 24, Ui.LAMP)
		_gap(facts, 18.0)
	for fact: Array in [
		["Cash", HideoutPanel._money(it.cash)], ["Reputation", str(it.reputation)], ["Heat", "%d of 100" % roundi(it.heat)],
	]:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		facts.add_child(line)
		var what := Ui.label(line, fact[0], Ui.BODY, 20, Ui.QUIET)
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		Ui.label(line, fact[1], Ui.HEAVY, 34)
	if it.damage != null:
		var car := Control.new()
		car.mouse_filter = Control.MOUSE_FILTER_IGNORE
		car.custom_minimum_size = Vector2(130.0, 0.0)
		car.draw.connect(func() -> void: Sketch.car(car, Rect2(Vector2.ZERO, car.size).grow(-6.0), it.damage))
		row.add_child(car)


# Three feels to start from, and a slider for each part of one.
func _build_driving_page() -> Control:
	var page := _page("DrivingPage", 720.0)
	page.visible = false
	var box := page.get_node("Box") as VBoxContainer
	box.add_theme_constant_override("separation", 12)
	Ui.label(box, "Driving", Ui.HEAVY, 64)
	var feels := HBoxContainer.new()
	feels.add_theme_constant_override("separation", 10)
	box.add_child(feels)
	for feel: StringName in DriveTuning.FEELS:
		var button := _button(feels, feel, _on_feel.bind(feel))
		button.toggle_mode = true
		button.custom_minimum_size.x = 170.0
		_feels[feel] = button
	_gap(box, 2.0)
	for slider: StringName in DriveTuning.SLIDERS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		box.add_child(row)
		var words := VBoxContainer.new()
		words.custom_minimum_size.x = 300.0
		words.add_theme_constant_override("separation", -2)
		row.add_child(words)
		Ui.label(words, SLIDER_TEXT[slider][0], Ui.NARROW, 26)
		Ui.label(words, SLIDER_TEXT[slider][1], Ui.BODY, 17, Ui.QUIET)
		var bar := HSlider.new()
		bar.name = String(slider)
		bar.min_value = DriveTuning.MIN
		bar.max_value = DriveTuning.MAX
		bar.step = SLIDER_STEP
		bar.custom_minimum_size = Vector2(320.0, 40.0)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var share := Ui.label(row, "", Ui.HEAVY, 26)
		share.custom_minimum_size.x = 64.0
		share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		share.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.value_changed.connect(_on_slider.bind(slider))
		_sliders[slider] = [bar, share]
	_gap(box, 2.0)
	Ui.label(box, "Only your car changes. It is kept for next time.", Ui.BODY, 18, Ui.QUIET)
	_button(box, "Back", open_menu)
	return page


func _on_slider(value: float, slider: StringName) -> void:
	driving.set(slider, value)
	_show_driving()
	driving_changed.emit()


func _on_feel(feel: StringName) -> void:
	driving.set_feel(feel)
	_show_driving()
	driving_changed.emit()


func _show_driving() -> void:
	for slider: StringName in _sliders:
		var share: float = driving.get(slider)
		(_sliders[slider][0] as HSlider).set_value_no_signal(share)
		(_sliders[slider][1] as Label).text = "%d%%" % roundi(share * 100.0)
	var at := driving.feel()
	for feel: StringName in _feels:
		(_feels[feel] as Button).set_pressed_no_signal(feel == at)


func _build_map_page() -> Control:
	var page := Control.new()
	page.name = "MapPage"
	page.visible = false
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = CityMap.new()
	map.named = true
	map.inset_right = _KEY_WIDTH
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.gui_input.connect(_on_map_input)
	page.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var key := PanelContainer.new()
	key.name = "Key"
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.add_theme_stylebox_override("panel", Ui.box(Color(Ui.SLATE, 0.9), 0, 30.0, 30.0))
	page.add_child(key)
	key.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	key.offset_left = -_KEY_WIDTH
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 5)
	key.add_child(box)
	Ui.label(box, Larkport.NAME, Ui.HEAVY, 54)
	_gap(box, 8.0)
	_key_line(box, "You", func(on: Control, at: Vector2) -> void: CityMap.draw_player(on, at, Vector2.UP))
	_key_line(box, "Your car", func(on: Control, at: Vector2) -> void: CityMap.draw_car_mark(on, at, Ui.SIGN))
	_key_line(box, "Where the job is", func(on: Control, at: Vector2) -> void: CityMap.draw_pin(on, at + Vector2(0.0, 13.0), Ui.LAMP))
	_key_line(box, "Your pin", func(on: Control, at: Vector2) -> void: CityMap.draw_pin(on, at + Vector2(0.0, 13.0), Ui.SIGN))
	for place: String in CityMap.PLACES:
		_key_line(box, CityMap.PLACES[place][1], func(on: Control, at: Vector2) -> void: CityMap.draw_place(on, at, place, CityMap.PLACES[place][0]))
	_key_line(box, "Police you have seen", func(on: Control, at: Vector2) -> void:
		on.draw_circle(at, 7.0, Ui.POLICE, true, -1.0, true)
		on.draw_circle(at, 2.3, Color.WHITE, true, -1.0, true))
	_key_line(box, "Where they are looking", func(on: Control, at: Vector2) -> void:
		on.draw_circle(at, 11.0, Color(Ui.ALARM, 0.2), true, -1.0, true)
		on.draw_arc(at, 11.0, 0.0, TAU, 32, Ui.ALARM, 2.0, true))
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(space)
	_wrapped(box, "Click to set a pin. Drag to move, wheel to look closer. M or Esc goes back.", 18, Ui.QUIET)
	return page


func _key_line(into: Control, words: String, draw_mark: Callable) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	into.add_child(row)
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = Vector2(30.0, 31.0)
	mark.draw.connect(func() -> void: draw_mark.call(mark, mark.size * 0.5))
	row.add_child(mark)
	Ui.label(row, words, Ui.BODY, 19)


func _on_map_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_pushing = _pushing or motion.position.distance_to(_pushed_from) > _CLICK_PX
		if _pushing:
			map.drag(motion.relative)
	if button == null:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
		map.zoom_at(button.position, _ZOOM_STEP)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
		map.zoom_at(button.position, 1.0 / _ZOOM_STEP)
	elif button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_pushed_from = button.position
			_pushing = false
		elif not _pushing:
			_put_pin(button.position)


# The pin goes on the road nearest the click, where a car can get to.
func _put_pin(at: Vector2) -> void:
	if map.waypoint != null and map.to_px(map.waypoint).distance_to(at + Vector2(0.0, 8.0)) < _PIN_PX:
		map.waypoint = null
	else:
		var graph := map.district.graph
		var place := map.to_world(at)
		map.waypoint = graph.on_edge(graph.nearest_edge(place), place)
	waypoint_changed.emit(map.waypoint)
	if fill_map.is_valid():
		fill_map.call(map)
	map.refresh()


func _gap(into: Control, high: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = high
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(gap)


func _wrapped(into: Control, text: String, font_size: int, colour: Color) -> Label:
	var label := Ui.label(into, text, Ui.BODY, font_size, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(into: Control, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(on_press)
	into.add_child(button)
	return button
