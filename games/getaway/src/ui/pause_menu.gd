class_name PauseMenu
extends CanvasLayer
## The pause screen and the full map. Esc (`pause`) stops the game and lets go of the mouse; M (`map`) does the
## same and shows the map. Either key, or a click beside the buttons, goes back to the game.
##
## While the hideout has a panel open Esc is the panel's, which it closes.

## The player wants to start again from the hideout.
signal restart_requested
## The player wants to throw their progress away and start from the beginning. They have been asked twice.
signal new_game_requested
## The player wants to leave the game.
signal quit_requested

## The credit the license of the player's car asks for (see ASSETS.md).
const CREDIT := "Your car is based on \"Car Concept\" by Eric Chadwick, © 2024 Darmstadt Graphics Group GmbH, CC BY 4.0, resized and with its logos removed."

const _NEW_GAME := "Start a new game"
const _NEW_GAME_SURE := "Erase everything? Press again"

## Turned off, the keys do nothing: a panel is open.
var allowed := Callable()
## Called with the full map just before it is shown, to put what the player knows on it.
var fill_map := Callable()
var map: CityMap

var _menu: Control
var _map_page: Control
var _resume: Button
var _new_game: Button
var _mouse_was := Input.MOUSE_MODE_VISIBLE


func _init() -> void:
	layer = 10
	visible = false
	# The one part of the game that runs while the rest is stopped.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.0, 0.0, 0.0, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_on_shade_input)
	add_child(shade)
	_menu = _build_menu()
	add_child(_menu)
	_map_page = _build_map_page()
	add_child(_map_page)


func is_open() -> bool:
	return visible


func is_map_open() -> bool:
	return visible and _map_page.visible


func open_menu() -> void:
	_new_game.text = _NEW_GAME
	_open(_menu)
	_resume.grab_focus()


func open_map() -> void:
	_open(_map_page)
	if fill_map.is_valid():
		fill_map.call(map)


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


func _build_menu() -> Control:
	var middle := CenterContainer.new()
	middle.name = "Menu"
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 12)
	middle.add_child(box)
	_text(box, "Paused", 40)
	_resume = _button(box, "Resume", close)
	_button(box, "Map", open_map)
	_button(box, "Restart from the hideout", func() -> void: restart_requested.emit())
	_new_game = _button(box, _NEW_GAME, _on_new_game)
	_new_game.name = "NewGame"
	_button(box, "Quit", func() -> void: quit_requested.emit())
	_text(box, "Restarting puts you back at the hideout with your car, money and guns. A car in the police pound stays there.\nA new game starts from the first phone call, with nothing kept.", 16)
	_text(box, CREDIT, 13)
	return middle


func _build_map_page() -> Control:
	var page := MarginContainer.new()
	page.name = "MapPage"
	page.visible = false
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		page.add_theme_constant_override("margin_" + side, 32)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(box)
	var square := AspectRatioContainer.new()
	square.size_flags_vertical = Control.SIZE_EXPAND_FILL
	square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(square)
	map = CityMap.new()
	map.named = true
	square.add_child(map)
	_text(box, "Arrow: you.  Square: your car.  Blue: police you have seen.  Red circle: where they are looking.", 18)
	_text(box, "Green roads are alleys, purple is the tunnel, yellow is the high road.    M or Esc: back", 18)
	return page


func _text(into: Control, text: String, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	into.add_child(label)


func _button(into: Control, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(340.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(on_press)
	into.add_child(button)
	return button
