extends SceneTree
## Hal's look at the running game: pictures, real key presses, and frame times. scripts/hal/getaway.ts copies this
## file into a throwaway copy of the project and runs it there; it is Hal's, not part of the game.
##
##   godot --path <copy> --fixed-fps 60 -s hal_judge.gd -- op=screens out=<dir> token=<word>
##   op=screens    one PNG for each place in PLACES, in `out`
##   op=shoot      one JPEG, `out`, of the opening street after two seconds of driving
##   op=controls   presses the keys the project binds and reports what the car and the person did
##   op=frames     frame times while driving with traffic (run it without --fixed-fps)
##
## The answer is one line, `GETAWAY-JUDGE <token> <json>`. The word is new each run, so the game cannot print one.

const SIZE := Vector2i(960, 540)
const SETTLE_FRAMES := 75
const MAX_LOAD_FRAMES := 600

var _options := {"op": "", "out": "", "token": ""}
var _game: Game


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		_options[argument.get_slice("=", 0)] = argument.substr(argument.find("=") + 1)
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = SIZE
	_game = load("res://scenes/main.tscn").instantiate()
	_game.save_path = ""
	# The walking map takes most of the load time, and only guards and police on foot use it.
	_game.get_node("Harbor").bake_navmesh = false
	root.add_child(_game)
	# Without the upscaler, which cannot start inside Hal's sandbox.
	_game.night.render_scale = 1.0
	_game.set_preset("High")
	await _frames(SETTLE_FRAMES)
	match _options.op:
		"screens": await _screens()
		"shoot": await _shoot()
		"controls": await _controls()
		"frames": await _time_frames()
		_: _answer({"error": "unknown op"})
	quit()


func _answer(result: Dictionary) -> void:
	print("GETAWAY-JUDGE %s %s" % [_options.token, JSON.stringify(result)])


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _picture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# ---- pictures ----


func _shoot() -> void:
	_put_on_street()
	_key("throttle", true)
	await _ticks(120)
	_key("throttle", false)
	var image := await _picture()
	_answer({"ok": image.save_jpg(_options.out, 0.8) == OK})


func _screens() -> void:
	var shots: Array[String] = []
	var features: Dictionary = _game.harbor.district.features
	await _save("hideout", shots)
	for station: StringName in [&"dealer", &"workbench", &"map"]:
		_game.hideout.use_station(station)
		await _frames(3)
		await _save(station, shots)
	_game.hideout.close_panel()
	_put_on_street()
	_key("throttle", true)
	await _ticks(150)
	await _save("driving", shots)
	_key("throttle", false)
	for place: String in ["dock_office", "tunnel", "narrow_alley", "garage"]:
		var node := _node_of(features.get(place, {}))
		if node < 0:
			continue
		_put_at(node)
		await _frames(SETTLE_FRAMES)
		await _save(place, shots)
	_put_on_street()
	await _ticks(30)
	await _tap("enter_exit")
	await _frames(SETTLE_FRAMES)
	await _save("on-foot", shots)
	if await _stand_before_a_pedestrian():
		await _save("pedestrian", shots)
	_answer({"shots": shots})


func _save(label: String, shots: Array[String]) -> void:
	var path: String = _options.out.path_join("%d-%s.png" % [shots.size() + 1, label.replace("_", "-")])
	var image := await _picture()
	if image.save_png(path) == OK:
		shots.append(path)


# Puts a camera a few metres in front of someone walking. False when nobody is out.
func _stand_before_a_pedestrian() -> bool:
	if _game.traffic == null or _game.traffic.pedestrians().is_empty():
		return false
	var near := _game.player.state.location()
	var walkers := _game.traffic.pedestrians()
	walkers.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(near) < b.global_position.distance_squared_to(near))
	var who: Node3D = walkers[0]
	var camera := Camera3D.new()
	camera.fov = 45.0
	_game.add_child(camera)
	camera.global_position = who.global_position - who.global_basis.z * 4.2 + who.global_basis.x * 1.2 + Vector3.UP * 1.5
	camera.look_at(who.global_position + Vector3.UP * 1.0)
	camera.make_current()
	await _frames(4)
	return true


# A road node of a district feature: its own, or an end of the road it lies on.
func _node_of(feature: Dictionary) -> int:
	if feature.has("node"):
		return feature.node
	if feature.has("edge"):
		return _game.harbor.district.graph.edges[feature.edge].a
	return -1


# The longest street in the district: always room to drive.
func _put_on_street() -> void:
	var graph := _game.harbor.district.graph
	var best := -1
	var length := 0.0
	for i in graph.edges.size():
		var edge: Variant = graph.edges[i]
		var metres := graph.nodes[edge.a].distance_to(graph.nodes[edge.b])
		if edge.kind == "street" and metres > length:
			best = i
			length = metres
	_put_between(graph.edges[best].a, graph.edges[best].b, 4.0)


func _put_at(node: int) -> void:
	var graph := _game.harbor.district.graph
	for edge: Variant in graph.edges:
		if edge.a == node:
			_put_between(edge.b, node, maxf(graph.nodes[edge.a].distance_to(graph.nodes[edge.b]) - 14.0, 1.0))
			return
		if edge.b == node:
			_put_between(edge.a, node, maxf(graph.nodes[edge.a].distance_to(graph.nodes[edge.b]) - 14.0, 1.0))
			return


func _put_between(from: int, to: int, along: float) -> void:
	var graph := _game.harbor.district.graph
	var at := TrafficCar.lane_point(graph, from, to, 0, along) + Vector3.UP * 0.3
	var car := _game.player.car
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.teleport(Transform3D(Basis.looking_at(graph.nodes[from].direction_to(graph.nodes[to])), at))


# ---- controls ----


# Presses or lets go of the first key the project binds to an action, as the keyboard would.
func _key(action: StringName, down: bool) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var press: InputEventKey = event.duplicate()
			press.pressed = down
			Input.parse_input_event(press)
			return
	push_error("no key is bound to %s" % action)


func _tap(action: StringName) -> void:
	_key(action, true)
	await _ticks(4)
	_key(action, false)
	await _ticks(20)


func _controls() -> void:
	if _game.traffic != null:
		_game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	var player := _game.player
	var car := player.car
	var checks: Array[Dictionary] = []
	_put_on_street()
	await _ticks(60)
	var from := car.global_position
	var heading := -car.global_basis.z
	_key("throttle", true)
	await _ticks(150)
	var driven := (car.global_position - from).dot(heading)
	checks.append(_check("throttle drives the car forward", driven > 5.0, "%.1f m in 2.5 s" % driven))
	_key("steer_left", true)
	await _ticks(45)
	_key("steer_left", false)
	var turned := rad_to_deg(heading.signed_angle_to(-car.global_basis.z, Vector3.UP))
	checks.append(_check("steering left turns the car left", turned > 2.0, "%.1f degrees" % turned))
	_key("throttle", false)
	var speed := car.speed_kmh()
	_key("brake", true)
	await _ticks(60)
	_key("brake", false)
	checks.append(_check("the brake slows the car", car.speed_kmh() < speed * 0.8, "%.0f to %.0f km/h" % [speed, car.speed_kmh()]))
	car.linear_velocity = Vector3.ZERO
	_put_on_street()
	await _ticks(60)
	await _tap("enter_exit")
	checks.append(_check("the player gets out", player.state.mode == PlayerState.Mode.ON_FOOT, ""))
	var stood := player.foot.global_position
	# On the keyboard, W is both the throttle and a step forward (move_forward is the gamepad's stick).
	_key("throttle", true)
	await _ticks(60)
	_key("throttle", false)
	var walked := player.foot.global_position.distance_to(stood)
	checks.append(_check("the player walks", walked > 1.0, "%.1f m in 1 s" % walked))
	_answer({"checks": checks})


func _check(what: String, ok: bool, detail: String) -> Dictionary:
	return {"check": what, "ok": ok, "detail": detail}


# ---- frame times ----


func _time_frames() -> void:
	root.size = Vector2i(1280, 720)
	_put_on_street()
	_key("throttle", true)
	await _frames(240)
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var until := last + 6_000_000
	while last < until:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	_key("throttle", false)
	times.sort()
	var total := 0.0
	for time in times:
		total += time
	_answer({"meanMs": total / times.size(), "p99Ms": times[floori(times.size() * 0.99)]})
