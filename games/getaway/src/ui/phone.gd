class_name Phone
extends Control
## The cheap phone in the player's pocket: it rings, it is answered, and what the caller says comes up on its little
## screen a line at a time while the player goes on doing whatever they were doing. It takes nothing over.
##
## ring() starts a call, answer() takes it, next() hurries it on, say() is a few words sent during a job.

## The phone rang, once. Whoever plays the sound listens.
signal rang
## A call was heard to its end.
signal ended(id: String)

const WIDTH := 392.0
const RING_EVERY_S := 3.0
## A line stays long enough to be read: this long, and this much more for each letter.
const LINE_S := 1.5
const LETTER_S := 0.055
const _SCREEN := Color(0.62, 0.7, 0.53)
const _DIGITS := Color(0.1, 0.15, 0.09)
const _CASE := Color(0.1, 0.105, 0.115)

var _call := {}
var _id := ""
var _line := -1
var _left := 0.0
var _ring_in := 0.0
var _screen: PanelContainer
var _who: Label
var _words: Label
var _keys: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var case := PanelContainer.new()
	case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.add_theme_stylebox_override("panel", _box(_CASE, 12.0, [14, 14, 22, 10]))
	case.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	case.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	case.grow_vertical = Control.GROW_DIRECTION_BEGIN
	case.custom_minimum_size.x = WIDTH
	case.offset_right = -24.0
	# Above the speed and the gun.
	case.offset_bottom = -142.0
	case.offset_left = -24.0 - WIDTH
	add_child(case)
	_screen = PanelContainer.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_theme_stylebox_override("panel", _box(_SCREEN, 3.0, [14, 14, 10, 12]))
	case.add_child(_screen)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	_who = _label(head, 17)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bars := Control.new()
	bars.custom_minimum_size = Vector2(48.0, 16.0)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.draw.connect(func() -> void:
		for i in 4:
			bars.draw_rect(Rect2(i * 6.0, 13.0 - i * 3.0, 4.0, 3.0 + i * 3.0), _DIGITS)
		bars.draw_rect(Rect2(28.0, 4.0, 17.0, 11.0), _DIGITS, false, 1.5)
		bars.draw_rect(Rect2(30.0, 6.0, 5.0, 7.0), _DIGITS))
	head.add_child(bars)
	_words = _label(column, 21)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size = Vector2(WIDTH - 60.0, 56.0)
	_keys = _label(column, 15)
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(into: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", _DIGITS)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(label)
	return label


static func _box(colour: Color, corner: float, margins: Array) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(int(corner))
	box.content_margin_left = margins[0]
	box.content_margin_right = margins[1]
	box.content_margin_top = margins[2]
	box.content_margin_bottom = margins[3]
	return box


## Starts ringing. `call` is { from, lines }. It rings until it is answered or hung up.
func ring(id: String, call: Dictionary) -> void:
	_id = id
	_call = call
	_line = -1
	_ring_in = 0.0
	_who.text = call.from
	_words.text = "calling"
	_keys.text = "E  Answer"
	visible = true


func is_ringing() -> bool:
	return visible and _id != "" and _line < 0


func is_talking() -> bool:
	return visible and _line >= 0


## Which call is ringing or being heard, or "".
func call_id() -> String:
	return _id if visible else ""


func words() -> String:
	return _words.text if is_talking() else ""


func answer() -> void:
	if is_ringing():
		_show_line(0)


## On to the next line, or to the end of the call.
func next() -> void:
	if not is_talking():
		return
	if _line + 1 < _call.lines.size():
		_show_line(_line + 1)
		return
	var id := _id
	hang_up()
	if id != "":
		ended.emit(id)


func hang_up() -> void:
	visible = false
	_id = ""
	_line = -1


## A few words sent during a job, which need no answering. They take the place of any before them.
func say(from: String, text: String) -> void:
	_id = ""
	_call = {"from": from, "lines": [text]}
	_who.text = from
	visible = true
	_show_line(0)


func _show_line(index: int) -> void:
	_line = index
	_words.text = _call.lines[index]
	_left = LINE_S + LETTER_S * _words.text.length()
	_keys.text = "" if _id == "" else ("E  Go on" if index + 1 < _call.lines.size() else "E  Hang up")


func _process(delta: float) -> void:
	if is_ringing():
		_ring_in -= delta
		if _ring_in <= 0.0:
			_ring_in = RING_EVERY_S
			rang.emit()
		# The screen lights as it rings.
		_screen.self_modulate = Color.WHITE.lerp(Color(1.3, 1.3, 1.2), 1.0 if fmod(RING_EVERY_S - _ring_in, 0.5) < 0.25 and _ring_in > 1.5 else 0.0)
	elif is_talking():
		_screen.self_modulate = Color.WHITE
		_left -= delta
		if _left <= 0.0:
			next()
