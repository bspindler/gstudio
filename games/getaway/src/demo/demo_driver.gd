class_name DemoDriver
extends Node
## Plays a scripted demo for the recorder (tools/record_demo.sh): it loads the game, takes over the camera,
## and plays the named demo's camera path and inputs. When the demo ends it quits, which ends the recording.
##
## The demo is chosen on the command line, after the `--` that ends Godot's own arguments:
##
##   <demo-name>          which demo to play; "flythrough" when none is given
##   --preset=High|Low    the quality preset to record with (High)
##   --warmup-frames=N    hold the first shot for N frames before starting, so the lighting has settled.
##                        The recorder cuts these frames off.
##
## A recording is drawn at the size project.godot gives for movies (the `.movie` window size settings),
## whatever size the window on screen turns out to be.
##
## To add a demo, write a function that returns its Demo and name it in names() and build().

const MAIN_SCENE := "res://scenes/main.tscn"
const DEFAULT_DEMO := "flythrough"
const DEFAULT_FOV := 60.0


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
	## Whether the streets have their traffic. A pilot does not look out for other cars, so a demo that
	## drives flat out on one clears the streets.
	var traffic := true

	## When the demo ends, in seconds: at its last key or input, and no sooner than `length`.
	func duration() -> float:
		var end := length
		if not camera.is_empty():
			end = maxf(end, camera[-1].t)
		if not inputs.is_empty():
			end = maxf(end, inputs[-1].t)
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
var _warmup_frames := 0
var _time := 0.0
var _started := false
var _unknown_actions: Dictionary[String, bool] = {}


## The demos that can be played.
static func names() -> Array[String]:
	return ["flythrough", "pull_away", "fast_drive"]


## The named demo, laid out on a district, or null when there is no demo of that name.
static func build(demo_name: String, district: DistrictGen.District) -> Demo:
	match demo_name:
		"flythrough":
			return _flythrough(district)
		"pull_away":
			return _pull_away()
		"fast_drive":
			return _fast_drive(district)
	return null


## What the command line asks for: { demo, preset, warmup_frames }.
static func parse_options(args: PackedStringArray) -> Dictionary:
	var options := {"demo": DEFAULT_DEMO, "preset": Settings.DEFAULT_PRESET, "warmup_frames": 0}
	for arg in args:
		if arg.begins_with("--preset="):
			options.preset = arg.trim_prefix("--preset=")
		elif arg.begins_with("--warmup-frames="):
			options.warmup_frames = maxi(int(arg.trim_prefix("--warmup-frames=")), 0)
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


## The inputs that fall due after `after` and no later than `up_to`, in order.
static func inputs_between(inputs: Array[Dictionary], after: float, up_to: float) -> Array[Dictionary]:
	return inputs.filter(func(input: Dictionary) -> bool: return input.t > after and input.t <= up_to)


func _ready() -> void:
	var options := parse_options(OS.get_cmdline_user_args())
	var main: Game = load(MAIN_SCENE).instantiate()
	# A demo plays a new game and leaves the player's save alone.
	main.save_path = ""
	add_child(main)
	var harbor: Harbor = main.get_node("Harbor")
	_demo = build(options.demo, harbor.district)
	if _demo == null:
		push_error('DemoDriver: no demo "%s". The demos are: %s.' % [options.demo, ", ".join(names())])
		get_tree().quit(1)
		set_process(false)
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
	_player = main.get_node("Player")
	if _demo.car_start != null:
		_player.car.teleport(_demo.car_start)
		_player.camera_rig.snap()
	# Before the cars on each physics tick, so that what a pilot asks of the car is what the car gets and
	# not the released controls the player's own node read that frame.
	process_physics_priority = -100
	_warmup_frames = options.warmup_frames
	# A demo with no camera keys is filmed by the game's own camera: the one that follows the player.
	if not _demo.camera.is_empty():
		_camera = Camera3D.new()
		_camera.name = "DemoCamera"
		_camera.far = 1500.0
		# It is moved on drawn frames, so it must not be interpolated between physics ticks as well.
		_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_camera)
		_camera.make_current()
		_aim(0.0)


func _process(delta: float) -> void:
	if _warmup_frames > 0:
		_warmup_frames -= 1
		return
	var before := _time
	if _started:
		_time += delta
	else:
		# The first frame sends whatever is due at the very start.
		_started = true
		before = -1.0
	for input in inputs_between(_demo.inputs, before, _time):
		_send(input)
	_aim(_time)
	if _time >= _demo.duration():
		get_tree().quit()


# A pilot drives on the physics tick, as the tests drive: what it asks for is what the car does next.
func _physics_process(delta: float) -> void:
	if _demo.pilot != null and _started and is_instance_valid(_player.car):
		_demo.pilot.drive(_player.car, delta).apply_to(_player.car)


func _aim(time: float) -> void:
	if _camera == null:
		return
	var shot := sample_camera(_demo.camera, time)
	_camera.fov = shot.fov
	_camera.look_at_from_position(shot.position, shot.target)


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
