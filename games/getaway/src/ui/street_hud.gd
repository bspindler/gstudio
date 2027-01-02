class_name StreetHud
extends Control
## What the player is shown while playing: the small map with the way to go and the street they are on, what they are
## doing, how fast the car is going and what state it is in, or the gun in hand and how hurt they are, how close the
## police are to giving up, and a line of text when something has happened that they need to know (notify()).
##
## It also keeps what the player knows of the police, which the full map shows too: the cars they have had in
## sight in the last few seconds, and the area being searched. And it works out the way to go: to the place they
## chose on the full map (waypoint) if there is one, or else to where the job sends them (goal).

const MAP_SIZE := Vector2(276.0, 196.0)
const MARGIN := 24.0
const NOTICE_SECONDS := 6.0
const NOTICE_FADE_SECONDS := 0.8
## The player makes out a police car this far off, when nothing solid or smoke is in between.
const SEES_POLICE_M := 160.0
const LOOK_EVERY_S := 0.25
## A police car that has gone out of sight stays on the map, where it was last seen, for this long.
const REMEMBERS_S := 4.0
## How often the way is worked out again.
const ROUTE_EVERY_S := 0.4
## This near the place they chose, they have got there.
const ARRIVED_M := 18.0
## A car is not sent down an alley narrower than this.
const CAR_NEEDS_M := 2.3
const _DIAL := Vector2(250.0, 104.0)
const _LAW := Vector2(300.0, 66.0)

var map: CityMap
## Where the player is being sent, and where a second car waits for them, or null.
var goal: Variant = null
var swap_at: Variant = null
## Where the player has chosen to go, or null.
var waypoint: Variant = null
## The way there by road from where the player is, and its length. Empty when they are going nowhere.
var route := PackedVector3Array()
var route_m := 0.0

var _player: PlayerController
var _police: PoliceForce
var _sight: Sight
var _notice_box: PanelContainer
var _notice: Label
var _task_box: VBoxContainer
var _task: Label
var _task_far: Label
var _street: Label
var _area: Label
var _bar: Control
var _bar_share := 0.0
var _bar_colour := Color.WHITE
var _dial: Control
var _law: Control
var _notice_left := 0.0
var _look_in := 0.0
var _route_in := 0.0
# Police unit instance id -> { at, age }.
var _seen := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = CityMap.new()
	map.turning = true
	map.corner = 14
	add_child(map)
	_street = Ui.over_street(Ui.label(self, "", Ui.HEAVY, 27))
	_area = Ui.over_street(Ui.label(self, "", Ui.BODY, 17, Ui.LAMP))

	_notice_box = PanelContainer.new()
	_notice_box.visible = false
	_notice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_box.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS, 8, 22.0, 11.0))
	add_child(_notice_box)
	_notice = Ui.label(_notice_box, "", Ui.BODY, 22)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_task_box = VBoxContainer.new()
	_task_box.visible = false
	_task_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_task_box.add_theme_constant_override("separation", 0)
	add_child(_task_box)
	_task = Ui.over_street(Ui.label(_task_box, "", Ui.NARROW, 28))
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_far = Ui.over_street(Ui.label(_task_box, "", Ui.NARROW, 23, Ui.LAMP))

	_bar = _drawn(_draw_bar)
	_bar.visible = false
	_dial = _drawn(_draw_dial)
	_law = _drawn(_draw_law)
	_law.visible = false


func _drawn(draw_it: Callable) -> Control:
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.draw.connect(draw_it)
	add_child(made)
	return made


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place(map, Vector2(0.0, 1.0), MAP_SIZE, Vector2(MARGIN, -MARGIN))
	_place(_street, Vector2(0.0, 1.0), Vector2(MAP_SIZE.x, 32.0), Vector2(MARGIN + 2.0, -MARGIN - MAP_SIZE.y - 24.0))
	_place(_area, Vector2(0.0, 1.0), Vector2(MAP_SIZE.x, 22.0), Vector2(MARGIN + 2.0, -MARGIN - MAP_SIZE.y - 6.0))
	_place(_dial, Vector2.ONE, _DIAL, Vector2(-MARGIN, -MARGIN))
	_place(_law, Vector2(1.0, 0.0), _LAW, Vector2(-MARGIN, MARGIN))
	_place(_bar, Vector2(0.5, 1.0), Vector2(280.0, 14.0), Vector2(0.0, -84.0))
	_task_box.position = Vector2(MARGIN, MARGIN - 6.0)
	_task_box.size = Vector2(350.0, 0.0)
	_notice_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice_box.offset_top = 96.0
	_notice_box.grow_horizontal = Control.GROW_DIRECTION_BOTH


# Puts a piece of a fixed size at a corner or the middle of an edge, `off` from it.
func _place(piece: Control, at: Vector2, wide: Vector2, off: Vector2) -> void:
	piece.anchor_left = at.x
	piece.anchor_right = at.x
	piece.anchor_top = at.y
	piece.anchor_bottom = at.y
	piece.offset_left = off.x - wide.x * at.x
	piece.offset_right = piece.offset_left + wide.x
	piece.offset_top = off.y - wide.y * at.y
	piece.offset_bottom = piece.offset_top + wide.y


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
	_notice_box.modulate.a = 1.0
	_notice_box.visible = true
	_notice_box.reset_size()


## What the player is doing now, kept in the corner of the screen. "" shows nothing.
func set_task(text: String) -> void:
	_task.text = text
	_task_box.visible = text != "" or waypoint != null


func task() -> String:
	return _task.text


## A bar low on the screen for something that takes a moment, filled to `share`. Nothing is shown at 0.
func show_bar(share: float, colour := Ui.LAMP) -> void:
	_bar.visible = share > 0.0
	_bar_share = clampf(share, 0.0, 1.0)
	_bar_colour = colour
	_bar.queue_redraw()


## The line on show, or "" when there is none.
func notice() -> String:
	return _notice.text if _notice_box.visible else ""


func _process(delta: float) -> void:
	if _notice_box.visible:
		_notice_left -= delta
		_notice_box.modulate.a = clampf(_notice_left / NOTICE_FADE_SECONDS, 0.0, 1.0)
		_notice_box.visible = _notice_left > 0.0
	follow(delta)


## Brings everything up to date with the world, `delta` seconds on.
func follow(delta: float) -> void:
	if _player == null:
		return
	_watch_for_police(delta)
	_find_the_way(delta)
	tell(map)
	var at := _player.state.location()
	_street.text = map.district.street_at(at)
	_area.text = map.district.area_at(at)
	_task_far.visible = route.size() > 1
	_task_far.text = "%s%s" % [Ui.distance(route_m), " to your pin" if waypoint != null else ""]
	_dial.queue_redraw()
	_law.visible = police_state() != &""
	_law.queue_redraw()


## What the police are doing about the player: &"pursuit" when they have them in sight, &"search", or &"".
func police_state() -> StringName:
	if _police == null or _police.dispatcher == null:
		return &""
	var state := _police.dispatcher.state()
	return state if state == &"pursuit" or state == &"search" else &""


func _find_the_way(delta: float) -> void:
	_route_in -= delta
	var at := _player.state.location()
	if waypoint != null and Vector2(at.x, at.z).distance_to(Vector2(waypoint.x, waypoint.z)) < ARRIVED_M:
		waypoint = null
		_route_in = 0.0
	var to: Variant = waypoint if waypoint != null else goal
	if to == null:
		route = PackedVector3Array()
		route_m = 0.0
		return
	if _route_in > 0.0 and not route.is_empty():
		return
	_route_in = ROUTE_EVERY_S
	route = way_to(to)
	route_m = 0.0
	for i in range(1, route.size()):
		route_m += route[i - 1].distance_to(route[i])


## The player's own choice of where to go, or null to go back to the job's.
func set_waypoint(place: Variant) -> void:
	waypoint = place
	_route_in = 0.0
	route = PackedVector3Array()
	follow(0.0)


## The way to a place from where the player is, by roads that what they are in fits down.
func way_to(place: Vector3) -> PackedVector3Array:
	var graph := map.district.graph
	var fits := Callable()
	if _player.state.mode == PlayerState.Mode.DRIVING:
		fits = func(edge: int) -> bool: return graph.edges[edge].width >= CAR_NEEDS_M
	return graph.way(_player.state.location(), place, fits)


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
	to.waypoint = waypoint
	to.route = route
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


# ---- drawing ----


func _draw_bar() -> void:
	_bar.draw_style_box(Ui.box(Ui.GLASS, 7), Rect2(Vector2.ZERO, _bar.size))
	var full := _bar.size - Vector2(6.0, 6.0)
	_bar.draw_style_box(Ui.box(_bar_colour, 4), Rect2(Vector2(3.0, 3.0), Vector2(maxf(full.x * _bar_share, 8.0), full.y)))


# Words drawn with their right-hand end at `at`. Returns where they start.
func _write_back(on: Control, at: Vector2, words: String, font: Font, font_size: int, colour: Color) -> float:
	var left := at.x - font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	on.draw_string_outline(font, Vector2(left, at.y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.0, 0.0, 0.0, 0.45))
	on.draw_string(font, Vector2(left, at.y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
	return left


func _draw_dial() -> void:
	if _player == null or _player.state.mode == PlayerState.Mode.DOWN:
		return
	var car := _player.state.car
	if _player.state.mode == PlayerState.Mode.DRIVING:
		if is_instance_valid(car):
			_draw_speed(car)
	else:
		_draw_arms()


func _draw_speed(car: Car) -> void:
	_dial.draw_style_box(Ui.box(Ui.GLASS, 14), Rect2(62.0, 0.0, 188.0, _DIAL.y))
	Sketch.car(_dial, Rect2(194.0, 10.0, 48.0, 84.0), car.damage)
	var flat := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z).length()
	_write_back(_dial, Vector2(180.0, 72.0), str(Ui.mph(flat)), Ui.HEAVY, 76, Ui.SIGN)
	_write_back(_dial, Vector2(179.0, 93.0), "mph", Ui.BODY, 17, Ui.QUIET)


func _draw_arms() -> void:
	_dial.draw_style_box(Ui.box(Ui.GLASS, 14), Rect2(Vector2.ZERO, _DIAL))
	var gun := _player.arms.current if _player.arms != null else null
	if gun == null:
		_dial.draw_string(Ui.NARROW, Vector2(16.0, 42.0), "No gun", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Ui.QUIET)
	else:
		var fitted := gun.attachments.map(func(part: AttachmentSpec) -> StringName: return part.id)
		Sketch.gun(_dial, gun.spec.id, Rect2(18.0, 14.0, 112.0, 38.0), fitted)
		_dial.draw_string(Ui.BODY, Vector2(16.0, 73.0), gun.spec.display_name, HORIZONTAL_ALIGNMENT_LEFT, 150.0, 16, Ui.QUIET)
		if _player.arms.is_reloading():
			_write_back(_dial, Vector2(234.0, 46.0), "Reloading", Ui.NARROW, 24, Ui.LAMP)
		else:
			var low: bool = gun.ammo_in_mag * 4 <= gun.effective().mag
			var start := _write_back(_dial, Vector2(234.0, 46.0), "/%d" % gun.effective().mag, Ui.NARROW, 22, Ui.QUIET)
			_write_back(_dial, Vector2(start - 2.0, 46.0), str(gun.ammo_in_mag), Ui.HEAVY, 46, Ui.ALARM if low else Ui.SIGN)
	var health := _player.foot.health
	var share := clampf(health.hp / health.max_hp, 0.0, 1.0)
	_dial.draw_style_box(Ui.box(Color(Ui.SIGN, 0.16), 3), Rect2(16.0, 84.0, 218.0, 8.0))
	if share > 0.0:
		_dial.draw_style_box(Ui.box(Ui.ALARM if share < 0.35 else Ui.SIGN, 3), Rect2(16.0, 84.0, maxf(218.0 * share, 6.0), 8.0))


# Red while they can see the player. Once they cannot, blue, and it runs down to the moment they give up.
func _draw_law() -> void:
	var state := police_state()
	if state == &"":
		return
	var dispatcher := _police.dispatcher
	var seen := state == &"pursuit"
	var colour := Ui.ALARM if seen else Ui.POLICE
	_law.draw_style_box(Ui.box(Ui.GLASS, 10), Rect2(Vector2.ZERO, _LAW))
	# One lamp of the light bar for each step of the response.
	for i in dispatcher.escalation.top_level():
		var lamp := Rect2(16.0 + i * 20.0, 17.0, 15.0, 15.0)
		_law.draw_style_box(Ui.box(colour if i < dispatcher.level() else Color(Ui.SIGN, 0.16), 4), lamp)
	_write_back(_law, Vector2(_LAW.x - 16.0, 32.0), "They can see you" if seen else "Searching for you", Ui.NARROW, 23, Ui.SIGN)
	var share := clampf(dispatcher.seconds_to_lose() / dispatcher.lose_time(), 0.0, 1.0)
	_law.draw_style_box(Ui.box(Color(Ui.SIGN, 0.16), 3), Rect2(16.0, 45.0, _LAW.x - 32.0, 7.0))
	_law.draw_style_box(Ui.box(colour, 3), Rect2(16.0, 45.0, maxf((_LAW.x - 32.0) * share, 6.0), 7.0))
