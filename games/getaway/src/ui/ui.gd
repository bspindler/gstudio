class_name Ui
## The look shared by everything drawn over the game: its letters, colours and the few pieces it is made of.
##
## The letters are Barlow, which was drawn from highway signs and number plates. Words the player glances at while
## driving are in the narrow heavy cut, and anything to be read is in the wider one.

const HEAVY: Font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const NARROW: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const BODY: Font = preload("res://assets/fonts/BarlowSemiCondensed-Medium.ttf")
const FROSTED: Shader = preload("res://src/ui/frosted.gdshader")

## The white of a road sign, and the same words when they matter less.
const SIGN := Color(0.94, 0.945, 0.92)
const QUIET := Color(0.66, 0.71, 0.74)
## A sodium street lamp: where you are going, and what is picked.
const LAMP := Color(1.0, 0.72, 0.3)
const HOME := Color(0.42, 0.85, 0.58)
const POLICE := Color(0.36, 0.6, 1.0)
const ALARM := Color(1.0, 0.34, 0.27)
const SLATE := Color(0.045, 0.06, 0.072)
## What a small panel over the game is filled with.
const GLASS := Color(0.045, 0.06, 0.072, 0.74)

const MPH_PER_MS := 2.23694
const FEET_PER_M := 3.28084
const METRES_PER_MILE := 1609.34


static func mph(metres_per_second: float) -> int:
	return roundi(absf(metres_per_second) * MPH_PER_MS)


## A distance as it would be said: to the nearest ten feet, or in tenths of a mile from a thousand feet.
static func distance(metres: float) -> String:
	var feet := metres * FEET_PER_M
	if feet < 995.0:
		return "%d ft" % (roundi(feet / 10.0) * 10)
	return "%.1f mi" % (metres / METRES_PER_MILE)


static func label(into: Node, text: String, font: Font, font_size: int, colour := SIGN) -> Label:
	var made := Label.new()
	made.text = text
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_override("font", font)
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", colour)
	into.add_child(made)
	return made


## Words with nothing behind them but the street: a soft dark edge keeps them readable over a lamp.
static func over_street(words: Label) -> Label:
	words.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	words.add_theme_constant_override("shadow_offset_x", 0)
	words.add_theme_constant_override("shadow_offset_y", 1)
	words.add_theme_constant_override("shadow_outline_size", 7)
	return words


static func box(colour: Color, corner := 8, pad_x := 14.0, pad_y := 8.0) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = colour
	made.set_corner_radius_all(corner)
	made.content_margin_left = pad_x
	made.content_margin_right = pad_x
	made.content_margin_top = pad_y
	made.content_margin_bottom = pad_y
	return made


## The game behind a menu, out of focus.
static func frosted() -> ColorRect:
	var made := ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = FROSTED
	made.material = material
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return made


## A key as it looks on the keyboard, drawn with its left edge at `at` and centred on it. Returns how wide it is.
static func draw_key(on: CanvasItem, key: String, at: Vector2, font_size := 20) -> float:
	var words := HEAVY.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var high := font_size * 1.45
	var wide := maxf(words + font_size * 0.8, high)
	var cap := Rect2(at - Vector2(0.0, high * 0.5), Vector2(wide, high))
	var side := box(Color(0.62, 0.64, 0.62), 5)
	on.draw_style_box(side, Rect2(cap.position + Vector2(0.0, 3.0), cap.size))
	on.draw_style_box(box(SIGN, 5), cap)
	var rise := (HEAVY.get_ascent(font_size) - HEAVY.get_descent(font_size)) * 0.5
	on.draw_string(HEAVY, Vector2(at.x + (wide - words) * 0.5, at.y + rise), key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, SLATE)
	return wide


## Buttons and sliders for the menus. A button is a line of words; the one that is picked has the lamp on it.
static func theme() -> Theme:
	var made := Theme.new()
	made.default_font = BODY
	made.default_font_size = 20
	var plain := box(Color.TRANSPARENT, 0, 18.0, 5.0)
	var lit := box(Color(LAMP, 0.13), 0, 18.0, 5.0)
	lit.border_color = LAMP
	lit.border_width_left = 5
	var down := lit.duplicate() as StyleBoxFlat
	down.bg_color = Color(LAMP, 0.28)
	made.set_stylebox("normal", "Button", plain)
	made.set_stylebox("disabled", "Button", plain)
	made.set_stylebox("hover", "Button", lit)
	made.set_stylebox("pressed", "Button", down)
	made.set_stylebox("hover_pressed", "Button", down)
	made.set_stylebox("focus", "Button", lit)
	made.set_font("font", "Button", NARROW)
	made.set_font_size("font_size", "Button", 32)
	made.set_color("font_color", "Button", SIGN)
	for state: String in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		made.set_color(state, "Button", Color.WHITE)
	made.set_color("font_disabled_color", "Button", Color(QUIET, 0.5))
	var groove := box(Color(SIGN, 0.16), 3, 0.0, 3.0)
	var filled := box(LAMP, 3, 0.0, 3.0)
	made.set_stylebox("slider", "HSlider", groove)
	made.set_stylebox("grabber_area", "HSlider", filled)
	made.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var knob := _knob(Color.WHITE)
	made.set_icon("grabber", "HSlider", knob)
	made.set_icon("grabber_highlight", "HSlider", _knob(LAMP.lightened(0.5)))
	made.set_icon("grabber_disabled", "HSlider", knob)
	return made


static func _knob(colour: Color) -> Texture2D:
	var across := 22
	var image := Image.create(across, across, false, Image.FORMAT_RGBA8)
	for x in across:
		for y in across:
			var out := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * across * 0.5)
			image.set_pixel(x, y, Color(colour, clampf(across * 0.5 - 1.0 - out, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
