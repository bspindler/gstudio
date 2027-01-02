class_name KeyPrompt
extends Control
## What a key would do here: the key as it looks on the keyboard, and the words. The text is the key, two or more
## spaces and then the words, as in "E   Open the safe"; "Hold E   ..." says to hold it.

const _SIZE := 24
const _GAP := 10.0

var text := "":
	set(value):
		if text != value:
			text = value
			queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The text taken apart: { before, key, words }.
static func parts(of: String) -> Dictionary:
	var gap := of.find("  ")
	if gap < 0:
		return {"before": "", "key": "", "words": of}
	var key := of.left(gap).strip_edges()
	var before := ""
	if key.contains(" "):
		before = key.get_slice(" ", 0)
		key = key.get_slice(" ", 1)
	return {"before": before, "key": key, "words": of.substr(gap).strip_edges()}


func _draw() -> void:
	var it := parts(text)
	var width := func(words: String) -> float: return Ui.NARROW.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, _SIZE).x
	var key_wide := maxf(Ui.HEAVY.get_string_size(it.key, HORIZONTAL_ALIGNMENT_LEFT, -1, _SIZE).x + _SIZE * 0.8, _SIZE * 1.45) if it.key != "" else 0.0
	var before_wide: float = width.call(it.before) + _GAP if it.before != "" else 0.0
	var all: float = before_wide + key_wide + (_GAP if it.key != "" else 0.0) + width.call(it.words)
	var at := Vector2((size.x - all) * 0.5, size.y * 0.5)
	draw_style_box(Ui.box(Ui.GLASS, 8), Rect2(at.x - 16.0, at.y - 27.0, all + 32.0, 54.0))
	var base := at.y + (Ui.NARROW.get_ascent(_SIZE) - Ui.NARROW.get_descent(_SIZE)) * 0.5
	if it.before != "":
		draw_string(Ui.NARROW, Vector2(at.x, base), it.before, HORIZONTAL_ALIGNMENT_LEFT, -1, _SIZE, Ui.QUIET)
	if it.key != "":
		Ui.draw_key(self, it.key, Vector2(at.x + before_wide, at.y - 1.0), _SIZE)
	draw_string(Ui.NARROW, Vector2(at.x + all - width.call(it.words), base), it.words, HORIZONTAL_ALIGNMENT_LEFT, -1, _SIZE, Ui.SIGN)
