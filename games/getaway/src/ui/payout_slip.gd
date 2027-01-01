class_name PayoutSlip
extends Control
## What a job came to, as it lies on the table: a torn sheet with the sums on it and, the first time, the page of the
## ledger that was under the money. Or, when it went wrong, what it cost. It is read and put away with E.

signal put_away

const _PAPER := Color(0.9, 0.87, 0.77)
const _LEDGER := Color(0.76, 0.73, 0.6)
const _INK := Color(0.13, 0.13, 0.16)
const _RED := Color(0.62, 0.11, 0.09)
## The lines of the ledger that show. The marked one is from the night the player's crew went down.
const _PAGE := [
	["3 Mar", "harbour stn., monthly", "900", false], ["19 Mar", "customs, two nights", "1,250", false],
	["2 Apr", "harbour stn., monthly", "900", false], ["11 Apr", "O.M., for the crew", "4,000", true],
	["30 Apr", "harbour stn., monthly", "900", false],
]

var _table: HBoxContainer
var _close: Button


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table = HBoxContainer.new()
	_table.add_theme_constant_override("separation", 26)
	middle.add_child(_table)


## `result` is JobRunner.result(). `heat` is the district's heat now, and `bill` what the car's damage would cost.
func show_result(title: String, result: Dictionary, heat: float, bill: int) -> void:
	for old in _table.get_children():
		_table.remove_child(old)
		old.queue_free()
	var sheet := _sheet(_PAPER, 470.0)
	_text(sheet, title if result.won else "It went wrong", 38, _INK)
	_rule(sheet)
	if result.won:
		_row(sheet, "In the box", HideoutPanel._money(result.cash), _INK, 24)
		if result.owed > 0:
			_row(sheet, "Odile's, for the pound", HideoutPanel._money(-result.owed), _RED)
		_row(sheet, "Reputation", "+%d" % result.rep, _INK)
		_row(sheet, "Salvaged parts", "+%d" % result.parts, _INK)
		if result.weapon != &"":
			_row(sheet, "Behind the safe", Dealer.weapon_spec(result.weapon).display_name, _INK)
	else:
		_row(sheet, "The car", "in the police pound", _RED)
		for id: StringName in result.lost:
			_row(sheet, Dealer.weapon_spec(id).display_name, "taken", _RED)
		_row(sheet, "The night", "gone", _INK)
		_text(sheet, "Get the car back at the garage bay, here in the hideout.", 18, _INK)
	_rule(sheet)
	if result.won:
		_row(sheet, "Damage to the car", "none" if bill <= 0 else HideoutPanel._money(bill), _INK if bill <= 0 else _RED)
	_row(sheet, "Heat in the Harbor", "%d of 100" % roundi(heat), _INK if heat < HeatState.LEVEL_2_HEAT else _RED)
	_close = Button.new()
	_close.text = "Put it away  (E)"
	_close.add_theme_font_size_override("font_size", 20)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close.pressed.connect(close)
	sheet.add_child(_close)
	if result.won and result.run == 1:
		_lay_ledger()
	visible = true
	_close.grab_focus()


func close() -> void:
	if visible:
		visible = false
		put_away.emit()


func _lay_ledger() -> void:
	var page := _sheet(_LEDGER, 430.0)
	_text(page, "Under the money, a book", 24, _INK)
	_rule(page)
	for entry: Array in _PAGE:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		page.add_child(row)
		var colour: Color = _RED if entry[3] else Color(_INK, 0.72)
		_text(row, entry[0], 20, colour).custom_minimum_size.x = 76.0
		_text(row, entry[1], 20, colour).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(row, entry[2], 20, colour)
	_rule(page)
	var note := _text(page, "The eleventh of April, eight years ago. That was the night.", 21, _INK)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _sheet(colour: Color, width: float) -> VBoxContainer:
	var paper := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_content_margin_all(30.0)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	box.shadow_size = 14
	paper.add_theme_stylebox_override("panel", box)
	paper.custom_minimum_size.x = width
	paper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_table.add_child(paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 11)
	paper.add_child(column)
	return column


func _rule(into: Control) -> void:
	var line := ColorRect.new()
	line.color = Color(_INK, 0.35)
	line.custom_minimum_size.y = 2.0
	into.add_child(line)


func _row(into: Control, what: String, value: String, colour: Color, font_size := 20) -> void:
	var row := HBoxContainer.new()
	into.add_child(row)
	_text(row, what, font_size, _INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(row, value, font_size, colour)


func _text(into: Control, text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	into.add_child(label)
	return label
