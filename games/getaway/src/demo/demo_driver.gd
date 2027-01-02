class_name DemoDriver
extends Node
## Plays a scripted demo for the recorder (tools/record_demo.sh): it loads the game, takes over the camera,
## and plays the named demo's camera path and inputs. When the demo ends it quits, which ends the recording.
##
## The demo is chosen on the command line, after the `--` that ends Godot's own arguments:
##
##   <demo-name>          which demo to play; "flythrough" when none is given
##   --preset=High|Low    the quality preset to record with (High)
##   --warmup-frames=N    hold the first shot for N frames (physics ticks: a recording has one to a frame)
##                        before starting, so the lighting has settled. The recorder cuts these frames off.
##   --trace              print where a pilot's car is and how fast, four times a second
##
## A recording is drawn at the size project.godot gives for movies (the `.movie` window size settings),
## whatever size the window on screen turns out to be.
##
## A demo that drives with a pilot prints what happened to the log: each crash as it happens, and at the
## end the top speed and how long the tyres slid.
##
## To add a demo, write a function that returns its Demo and name it in names() and build().

const MAIN_SCENE := "res://scenes/main.tscn"
const DEFAULT_DEMO := "flythrough"
const DEFAULT_FOV := 60.0
## The speed readout's text size, as a share of the picture's height.
const SPEED_TEXT_SHARE := 0.04


## One demo: where the camera goes and what the player presses, by time in seconds from its start.
class Demo:
	extends RefCounted
	## Camera keys in time order, each { t, position, target } and, if the lens changes, fov in degrees.
	## The camera is at `position` looking at `target` at time `t`, and moves smoothly between keys.
	## Leave it empty to film with the game's own camera.
	var camera: Array[Dictionary] = []
	## What is pressed and let go, in time order: each { t, action, pressed }, `action` naming an input action.
	var inputs: Array[Dictionary] = []
	## Where the player's car is put, standing still, before the demo starts: a Transform3D. Left null, the
	## car starts where the game puts it.
	var car_start: Variant = null
	## Who drives the player's car, in place of the input actions: a Pilot. Left null, `inputs` drive it.
	var pilot: Pilot = null
	## The demo lasts at least this long, in seconds.
	var length := 0.0
	## Whether the streets have their traffic. A plain Pilot does not look out for other cars, so a demo
	## that drives flat out on one clears the streets; a StreetPilot does.
	var traffic := true
	## The demo's shots, in time order, when it is cut between cameras. Each is { t, kind } and what its
	## kind needs, and lasts until the next:
	##   chase   the game's own camera, behind the player's car
	##   fixed   { position }: a camera standing there, turning to keep the car in the picture
	##   ride    { from, to }: a camera carried along with the car, moving from one place to the other
	##           over the shot. A place is given from the car's middle: x to its right, y up, z behind.
	## A fixed or ride shot may give `fov` (and `fov_to`, to zoom over the shot) and `look`, the point on
	## the car it is aimed at, placed the same way. Leave `shots` empty to film with `camera`, or with the
	## game's own camera when that is empty too.
	var shots: Array[Dictionary] = []
	## Cuts to another place, in time order: each { t, car, kmh, pilot }. At `t` the player's car is put
	## at the Transform3D `car` (on the road below it), already moving at `kmh`, and `pilot` takes over.
	## A cut may give `clear`, a PackedVector3Array: the line the car is about to drive. The traffic cars
	## standing or driving within TrafficSpawner.KEEP_CLEAR_M of it at that moment are taken away. Nothing has shown the
	## place before the cut, so nobody sees them go.
	var cuts: Array[Dictionary] = []
	## Stretches of road cleared of traffic, in time order: each { t, line }. At `t` the traffic cars within
	## TrafficSpawner.KEEP_CLEAR_M of the PackedVector3Array `line` are taken away. Give it the time of a change of shot to
	## a camera that cannot see the stretch, so nobody sees them go.
	var clears: Array[Dictionary] = []
	## Roads the traffic spawner puts no car on for the whole demo (TrafficSpawner.keep_clear). A road that
	## is cleared stays clear only if it is also kept clear: the spawner fills the streets near the player.
	var keep_clear: Array[PackedVector3Array] = []
	## Whether the car's speed is shown in a corner of the picture.
	var speed_readout := false

	## When the demo ends, in seconds: at its last key or input, and no sooner than `length`.
	func duration() -> float:
		var end := length
		if not camera.is_empty():
			end = maxf(end, camera[-1].t)
		if not inputs.is_empty():
			end = maxf(end, inputs[-1].t)
		if not shots.is_empty():
			end = maxf(end, shots[-1].t)
		if not cuts.is_empty():
			end = maxf(end, cuts[-1].t)
		return end


## Drives a car round a list of handbrake turns, one after the other: flat out up to each, and flat out away
## from the last.
class Pilot:
	extends RefCounted
	## Metres down the road out of one turn at which the driver starts on the next.
	const NEXT_AFTER := 15.0

	var turns: Array[HandbrakeTurn] = []
	var _at := 0

	## What the driver does now with `car`. Call it once every physics tick, `delta` seconds apart.
	func drive(car: Car, delta: float) -> DriveInput.Command:
		if turns.is_empty():
			return DriveInput.Command.new()
		var turn := turns[_at]
		var command := turn.drive(car, delta)
		if _at + 1 < turns.size() and turn.phase == HandbrakeTurn.Phase.OUT and turn.gone_out(car) >= NEXT_AFTER:
			_at += 1
		return command


var _demo: Demo
var _camera: Camera3D
var _player: PlayerController
var _game: Game
var _speed_label: Label
var _shot_on := -1
var _cut := 0
var _clear := 0
var _top_kmh := 0.0
var _slid_for := 0.0
var _crashes := 0
var _trace := false
var _warmup_frames := 0
var _time := 0.0
var _started := false
var _sent_up_to := -1.0
var _demo_name := DEFAULT_DEMO
var _unknown_actions: Dictionary[String, bool] = {}


## The demos that can be played.
static func names() -> Array[String]:
	return ["flythrough", "pull_away", "fast_drive", "driving"]


## The named demo, laid out on a district, or null when there is no demo of that name.
static func build(demo_name: String, district: DistrictGen.District) -> Demo:
	match demo_name:
		"flythrough":
			return _flythrough(district)
		"pull_away":
			return _pull_away()
		"fast_drive":
			return _fast_drive(district)
		"driving":
			return _driving(district)
	return null


## What the command line asks for: { demo, preset, warmup_frames, trace }.
static func parse_options(args: PackedStringArray) -> Dictionary:
	var options := {"demo": DEFAULT_DEMO, "preset": Settings.DEFAULT_PRESET, "warmup_frames": 0, "trace": false}
	for arg in args:
		if arg.begins_with("--preset="):
			options.preset = arg.trim_prefix("--preset=")
		elif arg.begins_with("--warmup-frames="):
			options.warmup_frames = maxi(int(arg.trim_prefix("--warmup-frames=")), 0)
		elif arg == "--trace":
			options.trace = true
		elif not arg.begins_with("--"):
			options.demo = arg
	return options


## Where the camera is at a time: { position, target, fov }. Before the first key it holds the first key,
## and after the last it holds the last. Empty when there are no keys.
static func sample_camera(keys: Array[Dictionary], time: float) -> Dictionary:
	if keys.is_empty():
		return {}
	var last := keys.size() - 1
	var i := 0
	while i < last - 1 and time >= keys[i + 1].t:
		i += 1
	if last == 0 or time <= keys[0].t:
		return _shot(keys[0])
	if time >= keys[last].t:
		return _shot(keys[last])
	var from := keys[i]
	var to := keys[i + 1]
	var before := keys[maxi(i - 1, 0)]
	var after := keys[mini(i + 2, last)]
	var span: float = to.t - from.t
	var weight: float = (time - from.t) / span
	# At either end of the path there is no key beyond; stand one in at the same pace.
	var before_t: float = before.t - from.t if i > 0 else -span
	var after_t: float = after.t - from.t if i + 2 <= last else span * 2.0
	var shot := {}
	for part: String in ["position", "target"]:
		var a: Vector3 = from[part]
		var b: Vector3 = to[part]
		shot[part] = a.cubic_interpolate_in_time(b, before[part], after[part], weight, span, before_t, after_t)
	shot.fov = lerpf(from.get("fov", DEFAULT_FOV), to.get("fov", DEFAULT_FOV), smoothstep(0.0, 1.0, weight))
	return shot


## Which shot is on at a time: the last whose `t` has come, the first before then. -1 when there are none.
static func shot_at(shots: Array[Dictionary], time: float) -> int:
	var on := -1
	for i in shots.size():
		if i == 0 or time >= shots[i].t:
			on = i
	return on


## Where a fixed or ride shot's camera is, `into` seconds into a shot that lasts `lasts`, filming a car at
## `car` (its basis is used only for the way it faces along the ground): { position, target, fov }.
static func frame_shot(shot: Dictionary, into: float, lasts: float, car: Transform3D) -> Dictionary:
	var weight := clampf(into / lasts, 0.0, 1.0) if lasts > 0.0 else 0.0
	var forward := -car.basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	# The car's own frame laid flat: a camera carried with it does not roll or pitch as the body does.
	var flat := Transform3D(Basis(forward.cross(Vector3.UP), Vector3.UP, -forward), car.origin)
	var framed := {}
	if shot.kind == "ride":
		var from: Vector3 = shot.from
		framed.position = flat * from.lerp(shot.get("to", from), weight)
	else:
		framed.position = shot.position
	framed.target = flat * (shot.get("look", Vector3(0.0, 0.7, 0.0)) as Vector3)
	var fov: float = shot.get("fov", DEFAULT_FOV)
	framed.fov = lerpf(fov, shot.get("fov_to", fov), weight)
	return framed


## The inputs that fall due after `after` and no later than `up_to`, in order.
static func inputs_between(inputs: Array[Dictionary], after: float, up_to: float) -> Array[Dictionary]:
	return inputs.filter(func(input: Dictionary) -> bool: return input.t > after and input.t <= up_to)


func _ready() -> void:
	var options := parse_options(OS.get_cmdline_user_args())
	var main: Game = load(MAIN_SCENE).instantiate()
	# A demo plays a new game and leaves the player's save alone.
	main.save_path = ""
	# The demos are scripted drives with nothing to be hunted for: no patrol car gets in the way.
	main.police_enabled = false
	add_child(main)
	_game = main
	var harbor: Harbor = main.get_node("Harbor")
	_demo_name = options.demo
	_demo = build(options.demo, harbor.district)
	if _demo == null:
		push_error('DemoDriver: no demo "%s". The demos are: %s.' % [options.demo, ", ".join(names())])
		get_tree().quit(1)
		set_process(false)
		set_physics_process(false)
		return
	main.set_preset(options.preset)
	if OS.has_feature("movie"):
		# Draw at the movie's size and scale that to the window, which a small screen may have made smaller:
		# the recording is of the drawing, not of the window.
		var window := get_window()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		window.content_scale_size = Vector2i(
			ProjectSettings.get_setting_with_override("display/window/size/viewport_width"),
			ProjectSettings.get_setting_with_override("display/window/size/viewport_height"),
		)
	if not _demo.traffic and main.traffic != null:
		main.traffic.free()
		main.traffic = null
	if main.traffic != null:
		main.traffic.keep_clear = _demo.keep_clear
	_player = main.get_node("Player")
	if _demo.car_start != null:
		_player.car.teleport(_demo.car_start)
		_player.camera_rig.snap()
	# Before the cars on each physics tick, so that what a pilot asks of the car is what the car gets and
	# not the released controls the player's own node read that frame.
	process_physics_priority = -100
	_warmup_frames = options.warmup_frames
	_trace = options.trace
	# A demo's lines are worked out for the car on its spec alone, and have to be the same whoever's settings are here.
	_player.drive_on_spec()
	_take_the_wheel(_demo.pilot)
	if _demo.pilot != null:
		# A pilot's demo takes nothing from the keyboard, mouse or pad. A recording at full size covers the
		# screen for most of an hour, and a stray click there would fire the gun, turn the view or open the
		# car's door, and the traffic would answer it.
		_player.controls_enabled = false
		_player.foot.controls_enabled = false
		_player.camera_rig.pointer_free = true
	if _demo.pilot != null and is_instance_valid(_player.car):
		_player.car.crashed.connect(_on_crashed)
	if _demo.speed_readout:
		_add_speed_readout()
	# A demo with no camera keys and no shots is filmed by the game's own camera: the one that follows
	# the player.
	if not _demo.camera.is_empty() or not _demo.shots.is_empty():
		_camera = Camera3D.new()
		_camera.name = "DemoCamera"
		_camera.far = 1500.0
		# It is moved on drawn frames, so it must not be interpolated between physics ticks as well.
		_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_camera)
		_camera.make_current()
		_aim(0.0)


func _process(_delta: float) -> void:
	if not _started:
		return
	for input in inputs_between(_demo.inputs, _sent_up_to, _time):
		_send(input)
	_sent_up_to = _time
	_aim(_time)
	if _speed_label != null and is_instance_valid(_player.car):
		_speed_label.text = "%d km/h" % roundi(_player.car.speed_kmh())
	if _time >= _demo.duration():
		if _demo.pilot != null:
			print("DemoDriver: \"%s\" ended after %.1f s: top speed %.0f km/h, tyres sliding for %.1f s, %d crash(es)" % [
				_demo_name, _time, _top_kmh, _slid_for, _crashes,
			])
		get_tree().quit()


# The demo's clock runs on the physics tick, warm-up included, so that the same demo plays out the same way
# however the drawn frames fall: recorded, in a window or with no window at all. A pilot drives on the tick
# too, as the tests drive: what it asks for is what the car does next.
func _physics_process(delta: float) -> void:
	if _warmup_frames > 0:
		_warmup_frames -= 1
		return
	if _started:
		_time += delta
	_started = true
	if _demo.pilot == null or not is_instance_valid(_player.car):
		return
	var car := _player.car
	# A cut is made on the tick, so the car is never drawn half way between two places.
	while _cut < _demo.cuts.size() and _time >= _demo.cuts[_cut].t:
		_cut_to(_demo.cuts[_cut])
		_cut += 1
	while _clear < _demo.clears.size() and _time >= _demo.clears[_clear].t:
		_clear_the_road(_demo.clears[_clear].line)
		_clear += 1
	_demo.pilot.drive(car, delta).apply_to(car)
	_top_kmh = maxf(_top_kmh, car.speed_kmh())
	for wheel in car.wheel_count():
		if car.is_wheel_sliding(wheel):
			_slid_for += delta
			break
	if _trace and roundi(_time * 60.0) % 15 == 0:
		print("DemoDriver: %6.2f s  at (%7.1f, %4.1f, %7.1f)  %5.1f km/h%s" % [
			_time, car.global_position.x, car.global_position.y, car.global_position.z, car.speed_kmh(),
			"  step %d" % (_demo.pilot as StreetPilot).step_index() if _demo.pilot is StreetPilot else "",
		])


func _aim(time: float) -> void:
	if _camera == null:
		return
	if _demo.shots.is_empty():
		var keyed := sample_camera(_demo.camera, time)
		_camera.fov = keyed.fov
		_camera.look_at_from_position(keyed.position, keyed.target)
		return
	var on := shot_at(_demo.shots, time)
	var shot := _demo.shots[on]
	var chase: bool = shot.kind == "chase" or not is_instance_valid(_player.car)
	if on != _shot_on:
		_shot_on = on
		var through := _player.camera_rig.camera if chase else _camera
		through.make_current()
		# New cars are put on the road only where nobody can see it happen: neither the camera in use nor
		# the driver, who has to be able to avoid them.
		if _game.traffic != null:
			_game.traffic.also_watching = [] if chase else [_camera]
	if chase:
		return
	var ends: float = _demo.shots[on + 1].t if on + 1 < _demo.shots.size() else _demo.duration()
	# Where the car is drawn this frame, which is between where the last two physics ticks put it.
	var framed := frame_shot(shot, time - shot.t, ends - shot.t, _player.car.get_global_transform_interpolated())
	_camera.fov = framed.fov
	_camera.look_at_from_position(framed.position, framed.target)


# Puts the player's car where a cut says, on the road, moving, with the cut's pilot at the wheel.
func _cut_to(cut: Dictionary) -> void:
	var car := _player.car
	var place: Transform3D = cut.car
	var down := PhysicsRayQueryParameters3D.create(place.origin + Vector3.UP * 3.0, place.origin + Vector3.DOWN * 3.0, 1)
	down.exclude = [car.get_rid()]
	var ground := car.get_world_3d().direct_space_state.intersect_ray(down)
	if not ground.is_empty():
		place.origin = ground.position
	_clear_the_road(cut.get("clear", PackedVector3Array([place.origin, place.origin])))
	car.teleport(place)
	car.linear_velocity = -place.basis.z * (cut.get("kmh", 0.0) as float) / 3.6
	_demo.pilot = cut.pilot
	_take_the_wheel(_demo.pilot)
	_player.camera_rig.snap()
	# The cut is to a new shot as well: have it placed afresh.
	_shot_on = -1


# Takes away the traffic cars within TrafficSpawner.KEEP_CLEAR_M of the path through `line`.
func _clear_the_road(line: PackedVector3Array) -> void:
	if _game.traffic == null:
		return
	for other in _game.traffic.cars():
		if TrafficSpawner.distance_to_line(other.global_position, line) < TrafficSpawner.KEEP_CLEAR_M:
			other.free()


# Shows a street pilot the traffic it has to look out for.
func _take_the_wheel(pilot: Pilot) -> void:
	if pilot is StreetPilot and _game.traffic != null:
		(pilot as StreetPilot).traffic = _game.traffic


func _on_crashed(impulse: float, other: Node) -> void:
	_crashes += 1
	var what := "something"
	if other is Car:
		var heading: Vector3 = -other.global_basis.z
		what = "a car at (%.1f, %.1f) heading (%.1f, %.1f) at %.0f km/h" % [
			other.global_position.x, other.global_position.z, heading.x, heading.z, other.speed_kmh(),
		]
	elif is_instance_valid(other):
		what = str(other.get_path())
	var at := _player.car.global_position
	print("DemoDriver: crash at %.2f s at (%.1f, %.1f) into %s, impulse %.0f, at %.0f km/h" % [_time, at.x, at.z, what, impulse, _player.car.speed_kmh()])


func _add_speed_readout() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SpeedReadout"
	add_child(layer)
	_speed_label = Label.new()
	_speed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_speed_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var height: int = get_window().content_scale_size.y if get_window().content_scale_size.y > 0 else get_window().size.y
	var text_size := maxi(roundi(height * SPEED_TEXT_SHARE), 12)
	_speed_label.offset_right = -text_size
	_speed_label.offset_bottom = -text_size * 0.6
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override(&"font_size", text_size)
	_speed_label.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.88))
	_speed_label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	_speed_label.add_theme_constant_override(&"shadow_offset_x", maxi(text_size / 16, 1))
	_speed_label.add_theme_constant_override(&"shadow_offset_y", maxi(text_size / 16, 1))
	layer.add_child(_speed_label)


func _send(input: Dictionary) -> void:
	var action: String = input.action
	if not InputMap.has_action(action):
		if not _unknown_actions.has(action):
			_unknown_actions[action] = true
			push_warning('DemoDriver: the demo presses "%s", which is not an input action.' % action)
		return
	if input.pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


static func _shot(key: Dictionary) -> Dictionary:
	return {"position": key.position, "target": key.target, "fov": key.get("fov", DEFAULT_FOV)}


static func _key(time: float, position: Vector3, target: Vector3, fov: float = DEFAULT_FOV) -> Dictionary:
	return {"t": time, "position": position, "target": target, "fov": fov}


# A look round the district with nothing happening in it: down the avenue past the garage at head height,
# up over the roofs to see the yard and the docks, down into the tunnel, and out to the quay.
static func _flythrough(district: DistrictGen.District) -> Demo:
	var graph := district.graph
	var tunnel: Dictionary = district.features.tunnel
	var roof: Rect2 = tunnel.rect
	var office: Vector3 = district.features.dock_office.position
	var garage: Vector3 = district.features.garage.position
	# The avenue runs north-south through the tunnel; x is its middle line.
	var x: float = graph.nodes[tunnel.a].x
	var mouth := roof.position.y
	var far_mouth := roof.end.y
	var demo := Demo.new()
	# The street along the landward side of the quay, where the avenue ends.
	var quay_street: float = graph.nodes[district.features.dock_office.node].z
	demo.camera = [
		_key(0.0, Vector3(x - 2.5, 1.4, garage.z - 110.0), Vector3(x, 2.0, garage.z - 50.0), 55.0),
		_key(6.0, Vector3(x - 0.5, 1.6, garage.z - 40.0), Vector3(x, 3.0, garage.z + 30.0), 55.0),
		_key(9.0, Vector3(x + 1.0, 4.5, garage.z - 2.0), Vector3(x, 5.0, garage.z + 70.0), 58.0),
		_key(14.0, Vector3(x, 38.0, mouth - 100.0), Vector3(x, 0.0, mouth + 40.0), 65.0),
		_key(20.0, Vector3(x, 9.0, mouth - 30.0), Vector3(x, 2.0, mouth + 40.0), 60.0),
		_key(22.5, Vector3(x, 3.4, mouth - 3.0), Vector3(x, 2.0, far_mouth), 60.0),
		_key(24.5, Vector3(x, 2.4, mouth + 24.0), Vector3(x, 2.0, far_mouth + 10.0), 60.0),
		_key(29.0, Vector3(x, 2.0, far_mouth - 6.0), Vector3(x - 2.0, 3.0, far_mouth + 60.0), 60.0),
		_key(33.0, Vector3(x - 0.5, 3.0, quay_street - 26.0), Vector3(x - 30.0, 5.0, quay_street + 20.0), 58.0),
		_key(35.5, Vector3(x - 4.0, 4.5, quay_street - 1.0), Vector3(office.x * 0.5, 6.0, office.z + 26.0), 56.0),
		_key(39.0, Vector3(x - 30.0, 6.5, quay_street + 2.0), Vector3(office.x, 6.0, office.z + 30.0), 55.0),
	]
	return demo


# The player's car pulls out of the hideout, turns right onto the street and drives off along it, filmed by
# the game's own chase camera. Six seconds.
static func _pull_away() -> Demo:
	var demo := Demo.new()
	demo.inputs = [
		{"t": 0.5, "action": "throttle", "pressed": true},
		# Out of the door at a walk, then round to the right and away.
		{"t": 1.7, "action": "throttle", "pressed": false},
		{"t": 2.4, "action": "steer_right", "pressed": true},
		{"t": 3.0, "action": "throttle", "pressed": true},
		{"t": 4.6, "action": "steer_right", "pressed": false},
		{"t": 6.0, "action": "throttle", "pressed": false},
	]
	return demo


# The player's car at speed, filmed by the game's own chase camera: from a standstill at the north end of
# the avenue to over 200 km/h, hard on the brakes, a handbrake turn to the right into the street before the
# tunnel, flat out along it, and a second handbrake turn to the right at the next junction.
# The road is wet, as it always is in the game, so the turns are taken at the wet road's speeds: 75 km/h off
# the avenue and 60 km/h between the two streets, where the car comes out of the first turn with less room
# to set up for the second. The streets are cleared of traffic.
static func _fast_drive(district: DistrictGen.District) -> Demo:
	var graph := district.graph
	var tunnel: Dictionary = district.features.tunnel
	# The junction at the tunnel's north mouth, and the next one west along the street that crosses there.
	var first: Vector3 = graph.nodes[tunnel.a]
	var second := first
	var north := INF
	for node in graph.nodes:
		north = minf(north, node.z)
		if is_equal_approx(node.z, first.z) and node.x < first.x - 1.0 and (second == first or node.x > second.x):
			second = node
	var off_avenue := HandbrakeTurn.new(first, Vector3.BACK, Vector3.LEFT)
	off_avenue.entry_kmh = 75.0
	off_avenue.outside = DistrictGen.AVENUE_WIDTH * 0.5 - 1.2
	var off_street := HandbrakeTurn.new(second, Vector3.LEFT, Vector3.FORWARD)
	off_street.entry_kmh = 60.0
	off_street.outside = DistrictGen.STREET_WIDTH * 0.5 - 2.0
	var demo := Demo.new()
	# Facing south, on the side of the avenue away from the first turn.
	demo.car_start = Transform3D(Basis(Vector3.UP, PI), Vector3(first.x + off_avenue.outside, 0.0, north + 8.0))
	demo.traffic = false
	demo.pilot = Pilot.new()
	demo.pilot.turns = [off_avenue, off_street]
	demo.length = 26.0
	return demo


# The checkpoint video: the player's car at speed through the Harbor with its traffic, in three takes.
#   1  out of the hideout's alley onto the street, flat out along it, a handbrake turn onto the avenue, and
#      down the avenue under the elevated road and through the tunnel;
#   2  along the elevated road, joined already moving;
#   3  along the street north of the narrow alley, joined already moving, a handbrake turn onto the avenue,
#      and to a stop at the alley's mouth.
# Each take is driven as it is seen, by a StreetPilot that keeps clear of the traffic; between takes the car
# is put at the next place. The camera cuts between the game's own chase camera and cameras by the road or
# carried with the car.
static func _driving(district: DistrictGen.District) -> Demo:
	var graph := district.graph
	var hideout: Vector3 = district.features.hideout.position
	var street: Vector3 = graph.nodes[PlayerController.way_to_open_road(graph, district.features.hideout.node)]
	var tunnel: Dictionary = district.features.tunnel
	var avenue_x: float = graph.nodes[tunnel.a].x
	var alley_z: float = district.features.narrow_alley.position.z
	# The west and east ends of the level deck of the elevated road, and the junction where the street
	# north of the narrow alley meets the avenue.
	var deck_west := Vector3.INF
	var deck_east := -Vector3.INF
	var before_alley := Vector3(avenue_x, 0.0, -INF)
	for node in graph.nodes:
		if node.y > 1.0:
			deck_west = node if node.x < deck_west.x else deck_west
			deck_east = node if node.x > deck_east.x else deck_east
		elif is_equal_approx(node.x, avenue_x) and node.z < alley_z - 20.0 and node.z > before_alley.z:
			before_alley = node
	var street_half := DistrictGen.STREET_WIDTH * 0.5
	var avenue_half := DistrictGen.AVENUE_WIDTH * 0.5
	var lane := street_half * 0.5
	var onto_avenue := Vector3(avenue_x, 0.0, street.z)

	var demo := Demo.new()
	demo.speed_readout = true

	# Take 1. Down the alley, round to the left into the eastbound lane, and away.
	var first := StreetPilot.new()
	first.crawl(PackedVector3Array([
		hideout,
		Vector3(hideout.x, 0.0, street.z - street_half - 3.0),
		Vector3(hideout.x + 1.6, 0.0, street.z - 3.4),
		Vector3(hideout.x + 5.5, 0.0, street.z + 0.6),
		Vector3(hideout.x + 11.0, 0.0, street.z + lane - 0.2),
		Vector3(hideout.x + 15.0, 0.0, street.z + lane),
	]), 26.0)
	var first_turn := HandbrakeTurn.new(onto_avenue, Vector3.RIGHT, Vector3.BACK)
	first_turn.entry_kmh = 70.0
	first_turn.outside = street_half - 2.0
	first_turn.turn_in_late = 1.0
	first.turn(first_turn, street_half)
	# The slide comes out of this turn wide, over the lanes where traffic waits to come the other way. As
	# the picture goes back to the chase camera, with the corner still hidden behind its buildings, the road
	# through the turn is cleared: the last of the street, the junction, and the avenue for as far as a car
	# could come back up it before the driver is through.
	var through_first_turn := PackedVector3Array([
		onto_avenue + Vector3(-110.0, 0.0, 0.0), onto_avenue, onto_avenue + Vector3(0.0, 0.0, 200.0),
	])
	demo.clears = [{"t": 12.0, "line": through_first_turn}]
	var tunnel_end: float = (tunnel.rect as Rect2).end.y
	first.run(onto_avenue, Vector3.BACK, tunnel_end + 40.0 - onto_avenue.z, avenue_half * 0.25, avenue_half)
	first.halt(onto_avenue, Vector3.BACK, tunnel_end + 95.0 - onto_avenue.z, avenue_half * 0.25, avenue_half)
	demo.pilot = first

	# Take 2. On the deck, eastbound.
	var second := StreetPilot.new()
	second.run(deck_west, Vector3.RIGHT, deck_east.x - deck_west.x - 30.0, lane, street_half)
	second.halt(deck_west, Vector3.RIGHT, deck_east.x - deck_west.x + 90.0, lane, street_half)

	# Take 3. Westbound to the avenue, round to the left onto its near side, and to a stop by the alley's
	# mouth. A left turn is taken from the driver's own lane into their own side of the road out.
	var third := StreetPilot.new()
	var last_turn := HandbrakeTurn.new(before_alley, Vector3.LEFT, Vector3.BACK)
	last_turn.entry_kmh = 70.0
	last_turn.outside = street_half - 2.0
	last_turn.turn_in_late = 1.0
	third.turn(last_turn, street_half)
	third.halt(before_alley, Vector3.BACK, alley_z - before_alley.z - 1.5, avenue_half * 0.7, avenue_half)

	var on_deck := 31.9
	var to_alley := on_deck + 8.0
	# The street to the last junction, each way into it for as far as a car could come in the few seconds
	# the driver takes to reach it, and the avenue to the alley and far enough past it that nothing coming up
	# the avenue is at the junction when the driver is.
	var through_last_turn := PackedVector3Array([
		before_alley + Vector3(95.0, 0.0, -lane), before_alley,
		before_alley + Vector3(-45.0, 0.0, 0.0), before_alley,
		before_alley + Vector3(0.0, 0.0, -45.0), before_alley,
		Vector3(avenue_x, 0.0, alley_z + 80.0),
	])
	demo.keep_clear = [through_first_turn, through_last_turn]
	demo.cuts = [
		{
			"t": on_deck, "kmh": 140.0, "pilot": second,
			"car": Transform3D(Basis.looking_at(Vector3.RIGHT), deck_west + Vector3(10.0, 0.0, lane)),
		},
		{
			"t": to_alley, "kmh": 110.0, "pilot": third,
			"car": Transform3D(Basis.looking_at(Vector3.LEFT), before_alley + Vector3(95.0, 0.0, -lane)),
			# The street to the junction, each way into the junction for as far as a car could come in the
			# few seconds the driver takes to reach it, and the avenue down to the alley.
			"clear": through_last_turn,
		},
	]

	# Where the pavements are: a camera by the road stands on one.
	var street_kerb := street_half + 1.2
	var avenue_kerb := avenue_half + 1.8
	var mouth: float = (tunnel.rect as Rect2).position.y
	demo.shots = [
		# Take 1. Across the street from the alley: the head lamps come down it and the car turns out.
		{"t": 0.0, "kind": "fixed", "position": Vector3(hideout.x + 3.0, 0.9, street.z + street_kerb + 0.6), "fov": 52.0},
		{"t": 3.8, "kind": "chase"},
		# From the pavement as it goes by flat out.
		{"t": 9.6, "kind": "fixed", "position": Vector3(avenue_x - 160.0, 0.6, street.z + street_kerb), "fov": 50.0},
		{"t": 12.0, "kind": "chase"},
		# From the corner over the avenue: the handbrake turn onto it.
		{"t": 15.4, "kind": "fixed", "position": Vector3(avenue_x + avenue_kerb, 4.5, street.z + 24.0), "fov": 58.0, "fov_to": 50.0},
		{"t": 19.4, "kind": "chase"},
		# Carried ahead of the car, looking back at it.
		{"t": 24.0, "kind": "ride", "from": Vector3(2.4, 0.7, -8.0), "to": Vector3(-1.6, 1.0, -6.5), "fov": 55.0},
		{"t": 26.6, "kind": "chase"},
		# Inside the tunnel's mouth as it comes in.
		{"t": 29.3, "kind": "fixed", "position": Vector3(avenue_x - avenue_half + 1.2, 0.7, mouth + 12.0), "fov": 66.0},
		{"t": 30.7, "kind": "chase"},
		# Take 2. Carried above and behind, the city below the deck.
		{
			"t": on_deck, "kind": "ride", "from": Vector3(1.0, 3.0, 9.0), "to": Vector3(-3.4, 6.0, 4.0),
			"look": Vector3(0.0, 0.5, -16.0), "fov": 62.0,
		},
		{"t": on_deck + 2.8, "kind": "chase"},
		# From the deck's barrier as it goes by.
		{"t": on_deck + 5.0, "kind": "fixed", "position": Vector3(deck_west.x + 362.0, deck_west.y + 1.2, deck_west.z - 4.5), "fov": 60.0},
		{"t": on_deck + 6.5, "kind": "chase"},
		# Take 3. The way in on the chase camera, the handbrake turn from the corner it comes out past.
		{"t": to_alley, "kind": "chase"},
		{"t": to_alley + 1.8, "kind": "fixed", "position": Vector3(avenue_x - avenue_kerb, 4.5, before_alley.z + 24.0), "fov": 58.0, "fov_to": 50.0},
		{"t": to_alley + 4.6, "kind": "chase"},
		# From across the avenue: the car stopped at the mouth of the narrow alley.
		{"t": to_alley + 7.2, "kind": "fixed", "position": Vector3(avenue_x + 0.3, 1.3, alley_z - 9.0), "fov": 56.0, "fov_to": 44.0},
	]
	demo.length = to_alley + 10.6
	return demo
