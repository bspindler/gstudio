class_name StreetHud
extends Control
## What the player is shown while playing: the small map in the corner, and a line of text when something has
## happened that they need to know (notify()). It also keeps what the player knows of the police, which the
## full map shows too: the cars they have had in sight in the last few seconds, and the area being searched.

const MAP_SIZE := Vector2(230.0, 230.0)
const MAP_MARGIN := 24.0
const NOTICE_SECONDS := 6.0
const NOTICE_FADE_SECONDS := 0.8
## The player makes out a police car this far off, when nothing solid or smoke is in between.
const SEES_POLICE_M := 160.0
const LOOK_EVERY_S := 0.25
## A police car that has gone out of sight stays on the map, where it was last seen, for this long.
const REMEMBERS_S := 4.0

var map: CityMap
## Where the player is being sent, and where a second car waits for them, or null.
var goal: Variant = null
var swap_at: Variant = null

var _player: PlayerController
var _police: PoliceForce
var _sight: Sight
var _notice: Label
var _task: Label
var _bar: Control
var _bar_share := 0.0
var _bar_colour := Color.WHITE
var _notice_left := 0.0
var _look_in := 0.0
# Police unit instance id -> { at, age }.
var _seen := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = CityMap.new()
	map.turning = true
	add_child(map)
	_notice = Label.new()
	_notice.visible = false
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", 26)
	_notice.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_notice.add_theme_constant_override("outline_size", 8)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)
	_task = Label.new()
	_task.visible = false
	_task.add_theme_font_size_override("font_size", 22)
	_task.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_task.add_theme_constant_override("outline_size", 7)
	_task.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_task)
	_bar = Control.new()
	_bar.visible = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(func() -> void:
		_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color(0.0, 0.0, 0.0, 0.7))
		_bar.draw_rect(Rect2(Vector2(3.0, 3.0), Vector2((_bar.size.x - 6.0) * _bar_share, _bar.size.y - 6.0)), _bar_colour))
	add_child(_bar)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	map.offset_left = MAP_MARGIN
	map.offset_right = MAP_MARGIN + MAP_SIZE.x
	map.offset_top = -MAP_MARGIN - MAP_SIZE.y
	map.offset_bottom = -MAP_MARGIN
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_notice.offset_top = 70.0
	_notice.offset_bottom = 150.0
	_task.position = Vector2(MAP_MARGIN, 20.0)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -130.0
	_bar.offset_right = 130.0
	_bar.offset_top = -100.0
	_bar.offset_bottom = -84.0


## `police` may be null: a world with none.
func setup(district: DistrictGen.District, player: PlayerController, police: PoliceForce, sight: Sight) -> void:
	_player = player
	_police = police
	_sight = sight
	map.show_district(district)
	follow(0.0)


## Shows a line of text near the top of the screen for a few seconds, in place of any before it.
func notify(text: String) -> void:
	_notice.text = text
	_notice_left = NOTICE_SECONDS
	_notice.modulate.a = 1.0
	_notice.visible = true


## What the player is doing now, kept in the corner of the screen. "" shows nothing.
func set_task(text: String) -> void:
	_task.text = text
	_task.visible = text != ""


func task() -> String:
	return _task.text


## A bar low on the screen for something that takes a moment, filled to `share`. Nothing is shown at 0.
func show_bar(share: float, colour := Color(0.95, 0.69, 0.29)) -> void:
	_bar.visible = share > 0.0
	_bar_share = clampf(share, 0.0, 1.0)
	_bar_colour = colour
	_bar.queue_redraw()


## The line on show, or "" when there is none.
func notice() -> String:
	return _notice.text if _notice.visible else ""


func _process(delta: float) -> void:
	if _notice.visible:
		_notice_left -= delta
		_notice.modulate.a = clampf(_notice_left / NOTICE_FADE_SECONDS, 0.0, 1.0)
		_notice.visible = _notice_left > 0.0
	follow(delta)


## Brings the map up to date with the world, `delta` seconds on.
func follow(delta: float) -> void:
	if _player == null:
		return
	_watch_for_police(delta)
	tell(map)


## Puts what the player knows now on a map: this one's, or the full one.
func tell(to: CityMap) -> void:
	var driving := _player.state.mode == PlayerState.Mode.DRIVING
	to.player_at = _player.state.location()
	var ahead := Vector3.ZERO
	if driving and is_instance_valid(_player.state.car):
		ahead = -_player.state.car.global_basis.z
	elif _player.camera_rig != null and _player.camera_rig.is_inside_tree():
		ahead = _player.camera_rig.view_direction()
	if Vector2(ahead.x, ahead.z).length() > 0.05:
		to.facing = Vector2(ahead.x, ahead.z).normalized()
	var car := _player.car
	to.car_at = car.global_position if not driving and is_instance_valid(car) and car.is_inside_tree() else null
	to.police_at.assign(_seen.values().map(func(one: Dictionary) -> Vector3: return one.at))
	to.search = _police.dispatcher.search_area() if _police != null and _police.dispatcher != null else null
	to.goal = goal
	to.swap_at = swap_at
	to.refresh()


func _watch_for_police(delta: float) -> void:
	if _police == null or _sight == null:
		return
	for id: int in _seen.keys():
		_seen[id].age += delta
		if _seen[id].age > REMEMBERS_S:
			_seen.erase(id)
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_EVERY_S
	var eyes := _player.state.location() + Vector3.UP * 1.6
	for unit in _police.units():
		var there := unit.global_position + Vector3.UP
		if _sight.can_see(eyes, there - eyes, 360.0, SEES_POLICE_M, there):
			_seen[unit.get_instance_id()] = {"at": unit.global_position, "age": 0.0}
