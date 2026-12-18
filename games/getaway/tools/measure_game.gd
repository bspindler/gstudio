extends SceneTree
## Measures what the running game costs: plays scenes/main.tscn in a window, drives the player's car round
## the streets on an autopilot, and prints frame times and physics tick times.
##
##   tools/godot.sh --path . -s tools/measure_game.gd -- [seconds=30] [warmup=8] [traffic=on|off]
##       [preset=High|Low] [size=2560x1440] [still=<file.png>@<second>] [lamps=on|unshadowed|off]
##       [scale=<render scale>] [at=x,y,z,yaw|start] [vsync=on]
##
## `scale` is a render scale to use in place of the preset's (1 draws every pixel). `at` parks the car at
## a place, facing `yaw` degrees, and leaves it there: for a still of the same view twice.
##
## `without` and `atlas` are for finding what a part of the look costs. `without` is a comma list of parts to
## switch off after the preset is applied: fog (volumetric), ssr, gi, ssao, glow, shadows (every lamp's),
## rain. `atlas` is a shadow atlas size to use in place of the preset's.
##
## `lamps` is for telling what the player's own head lamps cost: as the game has them, casting no shadows,
## or switched off.
##
## It needs a real graphics driver, so it cannot run headless. Vertical sync is turned off, so a frame time
## is what the frame cost and not the display's refresh; `vsync=on` leaves it on, to see the frames a player
## would: each then lasts a whole number of the display's refreshes. Nothing is saved to the player's save file.
##
## What it prints, each as mean / 99th percentile / worst, in milliseconds:
##   frame            from one drawn frame to the next
##   frame spread     the share of frames in each 2 ms band
##   frames over 25 ms  each one with the second it came at, listed among the traffic cars and people made
##                    and taken away, to see what a slow frame follows
##   render, CPU      the renderer's own work on the processor for the frame: culling and draw calls
##                    (the engine's own figure for the graphics card's time reads zero on Metal, so what a
##                    part of the look costs there is found by running with and `without` it)
##   traffic scripts  one physics tick's worth of everything under the Traffic node: the spawner, each
##                    traffic car's driving and tyre model, the pedestrians, the signals
##   physics tick     the engine's own figure for a whole physics tick, scripts and physics server
##                    together. The engine reports the worst tick of each second, so these are the mean,
##                    99th percentile and worst of those.

const CRUISE_KMH := 45.0
const CORNER_KMH := 18.0
const AHEAD_M := 7.0
## A frame longer than this is listed by itself, with what else was going on.
const SLOW_FRAME_MS := 25.0


class Probe:
	extends Node
	## Calls `mark` in every physics tick, at its place in the tree order.
	var mark: Callable

	func _physics_process(_delta: float) -> void:
		mark.call()


var _options := {"seconds": 30.0, "warmup": 8.0, "traffic": "on", "preset": "High", "size": "2560x1440", "still": "", "lamps": "on", "scale": 0.0, "at": "", "without": "", "atlas": 0.0, "vsync": "off"}
var _game: Game
var _frames := 0
var _elapsed := 0.0
var _last_usec := 0
var _frame_ms := PackedFloat32Array()
var _traffic_ms := PackedFloat32Array()
var _tick_ms := PackedFloat32Array()
var _render_cpu_ms := PackedFloat32Array()
var _tick_started := 0
var _last_tick_monitor := -1.0
var _route := PackedInt32Array()
var _held_up := 0.0
var _backing := 0.0
var _route_at := 0
var _rng := Rng.new(7)
var _car_counts := PackedInt32Array()
var _far_counts := PackedInt32Array()
var _still_done := false
var _skip_frame := false
var _events := PackedStringArray()
var _last_nodes := 0
var _parked := false
var _travelled := 0.0
var _was_at := Vector3.INF


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=")
		if pair.size() == 2 and _options.has(pair[0]):
			_options[pair[0]] = float(pair[1]) if _options[pair[0]] is float else pair[1]


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_start()
	if _frames <= 2:
		return false
	var now := Time.get_ticks_usec()
	_elapsed += delta
	_drive(delta)
	if _skip_frame:
		_skip_frame = false
	elif _elapsed > _options.warmup:
		var frame_ms := (now - _last_usec) / 1000.0
		_frame_ms.append(frame_ms)
		var nodes := root.get_tree().get_node_count()
		if frame_ms > SLOW_FRAME_MS and _events.size() < 200:
			_events.append("    at %6.2f s  %6.1f ms   nodes %+d   render CPU %.1f ms   objects drawn %d   at (%.0f, %.0f)" % [
				_elapsed, frame_ms, nodes - _last_nodes,
				RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu(),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				_game.player.car.global_position.x, _game.player.car.global_position.z,
			])
		_last_nodes = nodes
		_render_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
		var tick := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		if tick != _last_tick_monitor:
			_last_tick_monitor = tick
			_tick_ms.append(tick)
		if _game.traffic != null:
			var cars := _game.traffic.cars()
			_car_counts.append(cars.size())
			_far_counts.append(cars.filter(func(car: TrafficCar) -> bool: return car.is_far()).size())
	_last_usec = now
	var still: String = _options.still
	if not _still_done and still != "" and _elapsed > float(still.get_slice("@", 1)):
		_still_done = true
		root.get_texture().get_image().save_png(still.get_slice("@", 0))
		# Writing the picture takes most of a second, which is no part of the game's cost.
		_skip_frame = true
	if _elapsed > _options.warmup + _options.seconds:
		_report()
		return true
	return false


func _start() -> void:
	var size: PackedStringArray = _options.size.split("x")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _options.vsync == "on" else DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(int(size[0]), int(size[1]))
	Engine.max_fps = 0
	_game = load("res://scenes/main.tscn").instantiate()
	_game.save_path = ""
	_game.traffic_enabled = _options.traffic == "on"
	root.add_child(_game)
	_game.night.render_scale = _options.scale
	_game.set_preset(_options.preset)
	if _options.at == "start":
		_parked = true
	elif _options.at != "":
		var place: PackedStringArray = _options.at.split(",")
		_game.player.car.teleport(Transform3D(
			Basis(Vector3.UP, deg_to_rad(float(place[3]))), Vector3(float(place[0]), float(place[1]), float(place[2]))
		))
		_parked = true
	_strip()
	if not _game.harbor.is_navmesh_baked():
		_game.harbor.navmesh_baked.connect(func() -> void: _events.append("    at %6.2f s  the navigation mesh landed" % _elapsed))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var look: CarLook = _game.player.car.get_node("Look")
	if _options.lamps == "unshadowed":
		look.keep_headlights_unshadowed()
	elif _options.lamps == "off":
		look.headlights_on = false
	# The autopilot drives; the keyboard is not read.
	_game.player.controls_enabled = false
	if _game.traffic != null:
		_game.traffic.car_spawned.connect(func(_car: Car) -> void:
			if _elapsed > _options.warmup:
				_events.append("    at %6.2f s  a traffic car was put on the road" % _elapsed))
		_game.traffic.child_exiting_tree.connect(func(node: Node) -> void:
			if _elapsed > _options.warmup:
				_events.append("    at %6.2f s  %s left" % [_elapsed, node.name]))
		var before := Probe.new()
		before.mark = func() -> void: _tick_started = Time.get_ticks_usec()
		_game.add_child(before)
		_game.move_child(before, _game.traffic.get_index())
		var after := Probe.new()
		after.mark = func() -> void:
			if _elapsed > _options.warmup:
				_traffic_ms.append((Time.get_ticks_usec() - _tick_started) / 1000.0)
		_game.add_child(after)
	_last_usec = Time.get_ticks_usec()


func _strip() -> void:
	var env := _game.night.get_node("WorldEnvironment").environment as Environment
	for part: String in _options.without.split(",", false):
		match part:
			"fog":
				env.volumetric_fog_enabled = false
			"ssr":
				env.ssr_enabled = false
			"gi":
				env.sdfgi_enabled = false
			"ssao":
				env.ssao_enabled = false
			"glow":
				env.glow_enabled = false
			"shadows":
				root.positional_shadow_atlas_size = 0
			"rain":
				for rain in root.get_tree().get_nodes_in_group(LookPresets.RAIN_GROUP):
					rain.visible = false
			_:
				push_error("measure_game: nothing called \"%s\" to do without." % part)
	if _options.atlas > 0.0:
		root.positional_shadow_atlas_size = int(_options.atlas)


# Steers the player's car along a route of street corners, in the lane traffic uses, and picks a new route
# when it runs out. Held up for a few seconds, it backs off and tries again.
func _drive(delta: float) -> void:
	var car := _game.player.car
	if not is_instance_valid(car) or _parked:
		return
	var at := car.global_position
	if _was_at != Vector3.INF and _elapsed > _options.warmup:
		_travelled += at.distance_to(_was_at)
	_was_at = at
	var graph := _game.harbor.district.graph
	if _route_at >= _route.size() - 1:
		var from := graph.nearest_node(at)
		for attempt in 20:
			var to := _rng.randi_range(0, graph.nodes.size() - 1)
			if graph.nodes[to].distance_to(at) < 200.0:
				continue
			var nodes := graph.path(from, to, func(edge: int) -> bool: return graph.edges[edge].kind in ["street", "alley", "tunnel", "elevated"])
			if nodes.size() > 2:
				_route = nodes
				_route_at = 0
				break
		if _route.size() < 2:
			return
	var from_node := _route[_route_at]
	var to_node := _route[_route_at + 1]
	var start := graph.nodes[from_node]
	var leg := graph.nodes[to_node] - start
	var along := clampf((at - start).dot(leg.normalized()), 0.0, leg.length())
	if leg.length() - along < AHEAD_M:
		_route_at += 1
		return
	var aim := TrafficCar.lane_point(graph, from_node, to_node, 0, minf(along + AHEAD_M * 1.5, leg.length()))
	var local := car.global_transform.affine_inverse() * aim
	var steer := clampf(atan2(local.x, -local.z) * 1.6, -1.0, 1.0)
	var wanted := CORNER_KMH if leg.length() - along < 25.0 or absf(steer) > 0.5 else CRUISE_KMH
	var speed := car.speed_kmh()
	_held_up = _held_up + delta if speed < 2.0 else 0.0
	if _held_up > 3.0:
		_backing = 1.5
		_held_up = 0.0
	if _backing > 0.0:
		_backing -= delta
		car.set_input(-0.6, 0.0, -steer, false)
		return
	car.set_input(0.6 if speed < wanted else 0.0, 0.5 if speed > wanted + 8.0 else 0.0, steer, false)


func _report() -> void:
	var viewport := root.get_visible_rect().size
	print("measure_game: %s preset, traffic %s, %dx%d at render scale %.2f, %.0f s after %.0f s of warm-up" % [
		_options.preset, _options.traffic, viewport.x, viewport.y, root.scaling_3d_scale, _options.seconds, _options.warmup,
	])
	print("  driven %.0f m; %d frames, %.0f a second" % [_travelled, _frame_ms.size(), _frame_ms.size() / _options.seconds])
	if not _car_counts.is_empty():
		var cars := 0
		var far := 0
		for i in _car_counts.size():
			cars += _car_counts[i]
			far += _far_counts[i]
		print("  traffic cars: %.1f on average, %.1f of them far off and on rails; %d pedestrians at the end" % [
			float(cars) / _car_counts.size(), float(far) / _car_counts.size(), _game.traffic.pedestrians().size(),
		])
	print("  frame            %s" % _summary(_frame_ms))
	var spread := PackedInt32Array()
	spread.resize(16)
	for frame in _frame_ms:
		spread[mini(int(frame / 2.0), 15)] += 1
	var shares := PackedStringArray()
	for bucket in spread.size():
		if spread[bucket] > 0:
			shares.append("%d-%d ms: %.1f%%" % [bucket * 2, bucket * 2 + 2, 100.0 * spread[bucket] / _frame_ms.size()])
	print("  frame spread     %s" % ", ".join(shares))
	print("  render, CPU      %s" % _summary(_render_cpu_ms))
	if not _events.is_empty():
		print("  frames over %.0f ms, among what happened:" % SLOW_FRAME_MS)
		for line in _events:
			print(line)
	if not _traffic_ms.is_empty():
		print("  traffic scripts  %s" % _summary(_traffic_ms))
	print("  physics tick     %s   (worst tick of each second)" % _summary(_tick_ms))


func _summary(samples: PackedFloat32Array) -> String:
	if samples.is_empty():
		return "no samples"
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for sample in sorted:
		total += sample
	return "mean %6.2f ms   p99 %6.2f ms   worst %6.2f ms" % [
		total / sorted.size(), sorted[mini(sorted.size() - 1, floori(sorted.size() * 0.99))], sorted[-1],
	]
