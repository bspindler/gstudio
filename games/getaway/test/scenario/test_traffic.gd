extends GutTest
# test.sh: real time (waits for the walking map, which is baked in real time)
## Scenario tests for ambient traffic, pedestrians and the rail crossing, on a flat plane.
##
## Waits are counted in physics ticks of 1/60 s and the game clock is moved by hand, one tick at a time, so a
## run gives the same result on a fast or a slow machine. The ticks run faster than real time (see before_all).
## The Harbor district is generated once and shared: no test changes it.

const SALOON := "res://scenes/car_saloon.tscn"
const TICKS_PER_SECOND := 60
const STEP := 1.0 / TICKS_PER_SECOND
const SPEED_UP := 20
const STREET_WIDTH := 9.0
## Where the lane's middle is, right of the middle of a two-lane street.
const LANE_OFFSET := STREET_WIDTH / 4.0

var clock: Clock.ManualClock
var rng: Rng
var harbor_district: DistrictGen.District

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
	_saved_time_scale = Engine.time_scale
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_max_steps = Engine.max_physics_steps_per_frame
	Engine.time_scale = SPEED_UP
	Engine.physics_ticks_per_second = TICKS_PER_SECOND * SPEED_UP
	# Several ticks to a frame, so the run is not held to the frame rate. Each tick still wakes a test that
	# awaits physics_frame, so counting ticks stays exact.
	Engine.max_physics_steps_per_frame = SPEED_UP
	harbor_district = DistrictGen.generate(Harbor.HARBOR_SEED)


func after_all():
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


func before_each():
	clock = Clock.ManualClock.new()
	rng = Rng.new(Harbor.HARBOR_SEED)
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		clock.advance(STEP)


func _seconds(seconds: float) -> void:
	await _ticks(roundi(seconds * TICKS_PER_SECOND))


## A graph of two-lane streets joining the given points. `links` are pairs of indexes into `points`.
func _streets(points: Array[Vector3], links: Array) -> RoadGraph:
	var graph := RoadGraph.new()
	for point in points:
		graph.add_node(point)
	for link: Array in links:
		graph.add_edge(link[0], link[1], "street", 2, STREET_WIDTH)
	return graph


## A crossroads at the origin with four arms 150 m long: node 0 is the middle, then south, north, west, east.
func _crossroads() -> RoadGraph:
	var points: Array[Vector3] = [
		Vector3.ZERO, Vector3(0.0, 0.0, 150.0), Vector3(0.0, 0.0, -150.0), Vector3(-150.0, 0.0, 0.0), Vector3(150.0, 0.0, 0.0)
	]
	return _streets(points, [[0, 1], [0, 2], [0, 3], [0, 4]])


## A traffic car standing in its lane `along` metres down the road from node `from` toward node `to`.
func _traffic_car(graph: RoadGraph, from: int, to: int, along: float) -> TrafficCar:
	var car := TrafficSpawner.make_car(SALOON)
	car.graph = graph
	car.clock = clock
	car.rng = rng
	car.wander = false
	var heading := (graph.nodes[to] - graph.nodes[from]).normalized()
	car.transform = Transform3D(Basis.looking_at(heading), TrafficCar.lane_point(graph, from, to, 0, along))
	add_child_autofree(car)
	return car


func _plain_car(at: Vector3, heading: Vector3) -> Car:
	var car: Car = load(SALOON).instantiate()
	car.transform = Transform3D(Basis.looking_at(heading), at)
	add_child_autofree(car)
	return car


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A time at which the lights at `node` stay red for cars coming from `from` for at least `seconds`.
func _time_when_red_for(graph: RoadGraph, node: int, from: int, seconds: float) -> float:
	var time := 0.0
	while time < 120.0:
		var red_throughout := true
		var check := 0.0
		while check <= seconds:
			if not TrafficCar.light_is_red(graph, node, from, time + check):
				red_throughout = false
				break
			check += 0.25
		if red_throughout:
			return time
		time += 0.25
	fail_test("the lights are never red for %.0f s" % seconds)
	return 0.0


func _spawner(district: DistrictGen.District, preset: String, player: Node3D) -> TrafficSpawner:
	var spawner := TrafficSpawner.new()
	spawner.setup(district, clock, rng, preset)
	spawner.player = player
	add_child_autofree(spawner)
	return spawner


## A stand-in for the player: a bare node standing on a street, looking north.
func _player_at(position: Vector3) -> Node3D:
	var player := Node3D.new()
	player.position = position
	add_child_autofree(player)
	return player


## A camera at eye height on `player`, looking the way the player faces.
func _camera_on(player: Node3D) -> Camera3D:
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.5, 0.0)
	camera.fov = 75.0
	camera.far = 1000.0
	player.add_child(camera)
	return camera


## A wall on the sight-blocker layer.
func _sight_blocker(centre: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = Sight.SIGHT_BLOCKERS_MASK
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = centre
	add_child_autofree(wall)


## A spot on a street in the thick of the city blocks.
func _a_city_street(district: DistrictGen.District) -> Vector3:
	return district.graph.nodes[district.graph.nearest_node(Vector3(0.0, 0.0, -150.0))]


# ---- the traffic car ----


func test_traffic_follows_its_path_within_1m_of_lane():
	# North up one street, then right at the corner and east along the next.
	var corner := Vector3(0.0, 0.0, -100.0)
	var points: Array[Vector3] = [Vector3.ZERO, corner, Vector3(100.0, 0.0, -100.0)]
	var graph := _streets(points, [[0, 1], [1, 2]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1, 2]))

	# The two lane lines: x = LANE_OFFSET going north, then z = corner.z + LANE_OFFSET going east.
	var turn_at := Vector3(LANE_OFFSET, 0.0, corner.z + LANE_OFFSET)
	var worst := 0.0
	var top_speed := 0.0
	for i in 28 * TICKS_PER_SECOND:
		await _ticks(1)
		var at := car.global_position
		top_speed = maxf(top_speed, car.linear_velocity.length())
		if _flat_distance(at, turn_at) < 10.0:
			continue
		var off_first := absf(at.x - LANE_OFFSET) if at.z > turn_at.z else INF
		var off_second := absf(at.z - turn_at.z) if at.x > turn_at.x else INF
		worst = maxf(worst, minf(off_first, off_second))
	assert_lt(worst, 1.0, "metres off the lane's middle, away from the corner")
	assert_gt(top_speed, 8.0, "it drives at street speed")
	assert_lt(top_speed, 14.0, "and no faster")
	assert_lt(_flat_distance(car.global_position, Vector3(100.0, 0.0, turn_at.z)), 12.0, "it reaches the end of its route")
	assert_lt(car.linear_velocity.length(), 0.3, "and stops there")


func test_traffic_stops_at_red():
	var graph := _crossroads()
	clock.set_now(_time_when_red_for(graph, 0, 1, 16.0))
	var car := _traffic_car(graph, 1, 0, 70.0)
	car.drive(PackedInt32Array([1, 0, 2]))

	await _seconds(13.0)
	assert_true(TrafficCar.light_is_red(graph, 0, 1, clock.now()), "the light is still red")
	assert_lt(car.linear_velocity.length(), 0.3, "the car is standing")
	var nose := car.global_position.z - car.spec.length * 0.5
	assert_gt(nose, STREET_WIDTH * 0.5, "short of the cross street")
	assert_lt(nose, 12.0, "and up at the line, not back down the road")

	# Wait for green, then give it time to pull away and cross.
	while TrafficCar.light_is_red(graph, 0, 1, clock.now()):
		await _ticks(1)
	await _seconds(6.0)
	assert_lt(car.global_position.z, -STREET_WIDTH * 0.5, "on green it drives across")


func test_lights_give_each_road_its_turn():
	var graph := _crossroads()
	var green_steps := {1: 0, 2: 0, 3: 0, 4: 0}
	var most_green_together := 0
	var cycle := 4.0 * (TrafficCar.LIGHT_GREEN + TrafficCar.LIGHT_CLEARING)
	var time := 0.0
	while time < cycle:
		var green_now := 0
		for from: int in green_steps:
			if not TrafficCar.light_is_red(graph, 0, from, time):
				green_steps[from] += 1
				green_now += 1
		most_green_together = maxi(most_green_together, green_now)
		time += 0.5
	assert_eq(most_green_together, 1, "only one road has green at a time")
	for from: int in green_steps:
		assert_eq(green_steps[from] * 0.5, TrafficCar.LIGHT_GREEN, "seconds of green each cycle for the road from node %d" % from)
	assert_true(TrafficCar.has_light(graph, 0))
	assert_false(TrafficCar.has_light(graph, 1), "a dead end has no lights")
	assert_false(TrafficCar.light_is_red(graph, 1, 0, 0.0), "and is never red")


func test_traffic_takes_the_inside_lane_to_turn_left_and_the_outside_to_turn_right():
	# A four-lane avenue north to a crossroads of two-lane streets.
	var graph := _crossroads()
	graph.edges[graph.edge_between(1, 0)].lanes = 4
	graph.edges[graph.edge_between(1, 0)].width = 13.0
	var inside := TrafficCar.lane_offset(graph.edges[graph.edge_between(1, 0)], 0)
	var outside := TrafficCar.lane_offset(graph.edges[graph.edge_between(1, 0)], 1)
	assert_almost_eq(inside, 1.625, 0.001)
	assert_almost_eq(outside, 4.875, 0.001)
	# Each case: the lane the car likes, where it goes after the junction, and the lane it should take.
	for case: Array in [[1, 3, inside, "left"], [0, 4, outside, "right"], [0, 2, inside, "straight on"], [1, 2, outside, "straight on"]]:
		var car := _traffic_car(graph, 1, 0, 20.0)
		car.lane = case[0]
		car.drive(PackedInt32Array([1, 0, case[1]]))
		await _seconds(6.0)
		assert_almost_eq(car.global_position.x, case[2], 0.5, "%s from lane %d" % [case[3], case[0]])
		car.free()


func test_signal_heads_show_what_the_timetable_says():
	var graph := _crossroads()
	var signals := TrafficSignals.new()
	signals.setup(graph, clock, "High")
	add_child_autofree(signals)
	var heads := signals.heads()
	assert_eq(heads.size(), 4, "one head for each road into the crossroads")
	if heads.size() != 4:
		return

	# Every half second of a full cycle, every head: its lit lamp is the timetable's light for its road.
	var cycle := 4.0 * (TrafficCar.LIGHT_GREEN + TrafficCar.LIGHT_CLEARING)
	var wrong := 0
	var wrong_glow := 0
	var seen := {}
	var time := 0.0
	while time < cycle:
		clock.set_now(time)
		signals.refresh()
		for head in heads:
			var light := TrafficCar.light_state(graph, head.node, head.from_node, time)
			seen[light] = true
			wrong += int(head.lit_lamp() != light)
			wrong += int((head.lit_lamp() != TrafficCar.Light.GREEN) != TrafficCar.light_is_red(graph, head.node, head.from_node, time))
			wrong_glow += int(not head.glow().light_color.is_equal_approx(TrafficSignals.LAMP_COLORS[light]))
		time += 0.5
	assert_eq(wrong, 0, "times a head showed something other than its road's light")
	assert_eq(wrong_glow, 0, "times a head's glow was the wrong colour")
	assert_eq(seen.size(), 3, "red, amber and green were all shown")

	# Left alone, the heads keep up with the clock.
	clock.set_now(0.0)
	await _seconds(TrafficCar.LIGHT_GREEN + 0.5)
	for head in heads:
		assert_eq(head.lit_lamp(), TrafficCar.light_state(graph, head.node, head.from_node, clock.now()), "a head, with the clock running")

	# The head for cars coming up from the south stands on their right, behind their stop line, facing them.
	for head in heads:
		if head.from_node == 1:
			var foot := head.transform.origin
			assert_almost_eq(foot.x, STREET_WIDTH * 0.5 + TrafficSignals.KERB_OUTSET, 0.01)
			assert_almost_eq(foot.z, TrafficCar.JUNCTION_SETBACK + TrafficSignals.BEHIND_LINE, 0.01)
			assert_gt((-head.transform.basis.z).dot(Vector3.BACK), 0.99, "it faces south")
			var red := head.lamp_position(TrafficCar.Light.RED)
			var green := head.lamp_position(TrafficCar.Light.GREEN)
			assert_gt(red.y, green.y, "red on top, green below")
			assert_between(green.y, 2.0, TrafficSignals.POLE_HEIGHT, "up on the pole")
			assert_gt(red.z, foot.z, "lamps on the face toward the cars")
			assert_almost_eq(red.x, foot.x, 0.01)


func test_signal_heads_glow_only_on_high_and_only_near_the_player():
	var graph := harbor_district.graph
	var low := TrafficSignals.new()
	low.setup(graph, clock, "Low")
	add_child_autofree(low)
	for head in low.heads():
		assert_null(head.glow(), "Low: no head casts light")
		if head.glow() != null:
			return

	var high := TrafficSignals.new()
	high.glow_focus = _a_city_street(harbor_district)
	high.setup(graph, clock, "High")
	add_child_autofree(high)
	for focus: Vector3 in [high.glow_focus, Vector3(200.0, 0.0, 100.0)]:
		high.glow_focus = focus
		high.refresh()
		var lit_heads: Array[TrafficSignals.Head] = []
		var furthest_lit := 0.0
		var nearest_unlit := INF
		for head in high.heads():
			var distance := head.transform.origin.distance_to(focus)
			if head.glow() == null:
				nearest_unlit = minf(nearest_unlit, distance)
				continue
			lit_heads.append(head)
			furthest_lit = maxf(furthest_lit, distance)
			assert_true(head.glow().light_color.is_equal_approx(TrafficSignals.LAMP_COLORS[head.lit_lamp()]), "a glow has its head's colour")
			assert_lt(head.glow().global_position.distance_to(head.lamp_position(head.lit_lamp())), 0.5, "and sits at its lit lamp")
		assert_eq(lit_heads.size(), TrafficSignals.GLOW_LIGHTS, "High: this many heads cast light")
		assert_lte(furthest_lit, nearest_unlit, "and they are the nearest ones")


func test_traffic_brakes_for_a_pedestrian_in_the_road():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var stood_at := TrafficCar.lane_point(graph, 0, 1, 0, 80.0)
	var walker := _pedestrian(stood_at, PackedVector3Array())
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1]))
	watch_signals(walker)

	var top_speed := 0.0
	for i in 13 * TICKS_PER_SECOND:
		await _ticks(1)
		top_speed = maxf(top_speed, car.linear_velocity.length())
	var gap := car.global_position.z - car.spec.length * 0.5 - walker.global_position.z
	assert_gt(top_speed, 8.0, "it was driving at street speed")
	assert_lt(car.linear_velocity.length(), 0.3, "it has stopped")
	assert_between(gap, 1.0, 8.0, "metres short of the pedestrian")
	assert_signal_not_emitted(walker, "knocked_down")
	assert_lt(walker.global_position.distance_to(stood_at), 0.1, "who did not have to move")


func test_traffic_keeps_2s_headway():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	# A slower car ahead in the same lane, driven at a steady 6 m/s.
	var leader := _plain_car(TrafficCar.lane_point(graph, 0, 1, 0, 60.0), Vector3.FORWARD)
	var follower := _traffic_car(graph, 0, 1, 10.0)
	follower.drive(PackedInt32Array([0, 1]))

	var least_headway := INF
	for i in 20 * TICKS_PER_SECOND:
		var leader_speed := leader.linear_velocity.length()
		leader.set_input(0.5 if leader_speed < 6.0 else 0.0, 0.0, 0.0, false)
		await _ticks(1)
		var gap := follower.global_position.z - leader.global_position.z - follower.spec.length
		var speed := follower.linear_velocity.length()
		if speed > 3.0:
			least_headway = minf(least_headway, gap / speed)
	var final_gap := follower.global_position.z - leader.global_position.z - follower.spec.length
	assert_gt(least_headway, 1.6, "seconds behind the car in front, at the closest")
	assert_almost_eq(follower.linear_velocity.length(), leader.linear_velocity.length(), 1.0, "it settles to the leader's speed")
	assert_lt(final_gap, 30.0, "and it does catch up")


func test_traffic_stops_behind_a_stopped_car():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var parked := _plain_car(TrafficCar.lane_point(graph, 0, 1, 0, 90.0), Vector3.FORWARD)
	parked.set_input(0.0, 1.0, 0.0, true)
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1]))
	watch_signals(car)

	await _seconds(14.0)
	var gap := car.global_position.z - parked.global_position.z - car.spec.length
	assert_lt(car.linear_velocity.length(), 0.3, "it has stopped")
	assert_between(gap, 1.0, 8.0, "a few metres behind")
	assert_signal_not_emitted(car, "crashed")


func test_traffic_panics_when_hit():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 60.0)
	car.drive(PackedInt32Array([0, 1]))
	watch_signals(car)
	await _seconds(6.0)
	assert_gt(car.linear_velocity.length(), 8.0, "it is under way")

	# A car coming up the wrong side clips it from the left at speed.
	var rammer := _plain_car(car.global_position + Vector3(-12.0, 0.0, -6.0), Vector3.RIGHT)
	rammer.linear_velocity = Vector3(18.0, 0.0, 0.0)
	await _seconds(1.5)
	assert_signal_emitted(car, "panicked")
	assert_true(car.is_panicking())
	await _seconds(3.0)
	assert_lt(car.linear_velocity.length(), 0.5, "it brakes to a stop")


func test_traffic_swerves_and_stops_when_shot_near():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 60.0)
	car.drive(PackedInt32Array([0, 1]))
	await _seconds(6.0)
	var lane_x := car.global_position.x

	# A shot from the pavement on its right: it swerves left, away from it.
	car.panic(car.global_position + Vector3(8.0, 0.0, -4.0))
	var furthest_left := 0.0
	for i in 4 * TICKS_PER_SECOND:
		await _ticks(1)
		furthest_left = maxf(furthest_left, lane_x - car.global_position.x)
	assert_gt(furthest_left, 0.5, "metres it swerved away from the shot")
	assert_lt(car.linear_velocity.length(), 0.5, "then it stops")
	assert_true(car.is_panicking(), "and stays put for a while")

	await _seconds(TrafficCar.PANIC_SECONDS + 4.0)
	assert_false(car.is_panicking())
	assert_gt(car.linear_velocity.length(), 3.0, "then it drives on")


# ---- the spawner ----


func test_spawner_never_spawns_within_20m_or_in_view_of_player():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var camera := _camera_on(player)
	var spawner := _spawner(district, "Low", player)
	spawner.camera = camera
	# For each car as it appears: how far from the player, and whether it is on the player's screen. The
	# camera's own frustum is the judge, not the spawner. Nothing on this plane hides anything.
	var spawns: Array[Dictionary] = []
	spawner.car_spawned.connect(func(car: TrafficCar) -> void:
		var on_screen := false
		for along: float in [-2.3, 0.0, 2.3]:
			on_screen = on_screen or camera.is_position_in_frustum(car.to_global(Vector3(0.0, 0.7, along)))
		spawns.append({
			"distance": _flat_distance(car.global_position, player.global_position),
			"in_view": on_screen,
		})
	)

	# The player drives a lap of the blocks at 20 m/s, so cars are left behind and new ones are needed.
	var heading := Vector3.FORWARD
	for i in 24 * TICKS_PER_SECOND:
		if i % (5 * TICKS_PER_SECOND) == 0 and i > 0:
			heading = heading.rotated(Vector3.UP, -PI * 0.5)
		player.global_transform = Transform3D(Basis.looking_at(heading), player.global_position + heading * 20.0 * STEP)
		await _ticks(1)

	assert_gt(spawns.size(), TrafficSpawner.CAR_COUNT.Low, "cars kept arriving as the player moved")
	var nearest := INF
	var seen := 0
	for spawn in spawns:
		nearest = minf(nearest, spawn.distance)
		seen += int(spawn.in_view)
	assert_gt(nearest, TrafficSpawner.MIN_SPAWN_DISTANCE, "metres from the player to the nearest spawn")
	assert_eq(seen, 0, "spawns on the player's screen")
	for car in spawner.cars():
		assert_lt(_flat_distance(car.global_position, player.global_position), TrafficSpawner.RADIUS * 1.5, "no car is left far behind")


## A car that has driven off is replaced within a few ticks: waits for that, for half a second at most.
func _until_full(spawner: TrafficSpawner, preset: String) -> void:
	for i in 30:
		if spawner.cars().size() == TrafficSpawner.CAR_COUNT[preset]:
			return
		await _ticks(1)


func test_count_respects_preset():
	var district := harbor_district
	for preset: String in ["High", "Low"]:
		var player := _player_at(_a_city_street(district))
		var spawner := _spawner(district, preset, player)
		await _seconds(4.0)
		await _until_full(spawner, preset)
		assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[preset], "%s: cars" % preset)
		assert_eq(spawner.pedestrians().size(), TrafficSpawner.PEDESTRIAN_COUNT[preset], "%s: pedestrians" % preset)
		for car in spawner.cars():
			assert_lt(_flat_distance(car.global_position, player.global_position), TrafficSpawner.RADIUS + 1.0, "%s: a car's distance" % preset)
		await _seconds(2.0)
		assert_gt(spawner.cars().size(), TrafficSpawner.CAR_COUNT[preset] - 3, "%s: never many short" % preset)
		await _until_full(spawner, preset)
		assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[preset], "%s: and the count holds" % preset)
		spawner.free()
		player.free()
	assert_eq(TrafficSpawner.CAR_COUNT, {"High": 40, "Low": 15})
	assert_eq(TrafficSpawner.PEDESTRIAN_COUNT, {"High": 20, "Low": 8})


func test_unknown_preset_falls_back_to_the_default():
	var district := harbor_district
	var spawner := _spawner(district, "Ultra", _player_at(_a_city_street(district)))
	await _seconds(4.0)
	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[Settings.DEFAULT_PRESET])


func test_spawned_traffic_drives():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(8.0)
	var moving := 0
	for car in spawner.cars():
		moving += int(car.linear_velocity.length() > 2.0)
	assert_gt(moving, 4, "cars are driving; the rest wait at lights")


func test_in_view_is_what_the_camera_can_see():
	var player := _player_at(Vector3.ZERO)
	var camera := _camera_on(player)
	var spawner := TrafficSpawner.new()
	spawner.player = player
	spawner.camera = camera
	add_child_autofree(spawner)
	var ahead := Vector3(0.0, 0.0, -50.0)
	var behind := Vector3(0.0, 0.0, 50.0)
	var far_left := Vector3(-100.0, 0.0, -10.0)
	var ahead_right := Vector3(40.0, 0.0, -50.0)
	await _ticks(2)

	assert_true(spawner.in_view(ahead), "straight ahead")
	assert_true(spawner.in_view(ahead_right), "ahead and to the right")
	assert_false(spawner.in_view(behind), "behind")
	assert_false(spawner.in_view(far_left), "out to the side, off the screen")
	# The spawner's idea of the view takes in everything the camera's frustum does.
	for point: Vector3 in [ahead, ahead_right, behind, far_left, Vector3(30.0, 0.0, -30.0), Vector3(-25.0, 0.0, -40.0)]:
		if camera.is_position_in_frustum(point + Vector3.UP):
			assert_true(spawner.in_view(point), "a point on screen: %s" % point)

	# A wall across the road ahead hides what is behind it, and nothing else.
	_sight_blocker(Vector3(0.0, 5.0, -30.0), Vector3(20.0, 10.0, 1.0))
	await _ticks(2)
	assert_false(spawner.in_view(ahead), "behind the wall")
	assert_true(spawner.in_view(ahead_right), "round the end of the wall")
	assert_true(spawner.in_view(Vector3(0.0, 0.0, -20.0)), "in front of the wall")

	# It is the camera that counts, not the way the player's body faces.
	camera.rotation.y = PI
	assert_true(spawner.in_view(behind), "camera turned round: what was behind")
	assert_false(spawner.in_view(ahead_right), "camera turned round: what was ahead")
	# With no camera, the player's own facing is used.
	spawner.camera = null
	assert_true(spawner.in_view(ahead_right), "no camera: ahead of the player")
	assert_false(spawner.in_view(behind), "no camera: behind the player")
	player.rotation.y = PI
	assert_true(spawner.in_view(behind), "no camera, player turned round")


func test_cars_left_far_behind_stay_while_the_player_can_see_them():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(3.0)
	var cars := spawner.cars()
	assert_eq(cars.size(), TrafficSpawner.CAR_COUNT.Low)

	# The player is suddenly two kilometres south, looking back north at the whole district.
	player.global_position = Vector3(0.0, 0.0, 2000.0)
	await _seconds(1.0)
	for car in cars:
		assert_true(is_instance_valid(car), "a car far away but in view is still there")
	if not cars.all(is_instance_valid):
		return
	# They turn their back on it.
	player.rotation.y = PI
	await _seconds(1.0)
	# Taken off the road: put away for another time, or freed.
	var on_the_road := spawner.cars()
	var left := 0
	for car in cars:
		left += int(car in on_the_road)
	assert_eq(left, 0, "cars still there once nobody is looking")
	for car in cars:
		if is_instance_valid(car):
			assert_false(car.visible, "a car put away is not drawn")
			assert_eq(car.process_mode, Node.PROCESS_MODE_DISABLED, "nor ticking, nor in the physics")


func test_a_car_put_away_comes_back_as_a_fresh_car():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(3.0)
	var first := spawner.cars()
	# Everything is left two kilometres behind and out of sight, then the player is back.
	var home := player.global_position
	player.global_position = Vector3(0.0, 0.0, 2000.0)
	player.rotation.y = PI
	await _seconds(1.0)
	assert_eq(spawner.cars().size(), 0)
	player.global_position = home
	player.rotation.y = 0.0
	watch_signals(spawner)
	await _seconds(3.0)
	var again := spawner.cars()
	assert_eq(again.size(), TrafficSpawner.CAR_COUNT.Low)
	var reused := again.filter(func(car: TrafficCar) -> bool: return car in first)
	assert_gt(reused.size(), 0, "the same cars are brought out again, not made anew")
	assert_signal_emit_count(spawner, "car_spawned", again.size(), "each is announced, new or not")
	for car: TrafficCar in reused:
		assert_true(car.visible)
		assert_eq(car.process_mode, Node.PROCESS_MODE_INHERIT)
		assert_eq(car.freeze, car.is_far(), "on its wheels, unless it has since gone on rails")
		assert_lt(car.seconds_stuck(), 1.0)
		assert_gt(car.global_position.y, -1.0, "on the road, not where it was put away")
	await _seconds(4.0)
	var moving := reused.filter(func(car: TrafficCar) -> bool: return car.linear_velocity.length() > 1.0 or car.is_far())
	assert_gt(moving.size(), 0, "and they drive")


func test_a_damaged_car_is_not_kept_for_reuse():
	var graph := _streets([Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)] as Array[Vector3], [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	await _ticks(2)
	assert_true(car.is_fit_to_reuse())
	car.damage.apply_impact(Vector3.FORWARD, car.spec.mass * 12.0)
	assert_false(car.is_fit_to_reuse(), "dented")
	var frightened := _traffic_car(graph, 0, 1, 40.0)
	await _ticks(2)
	frightened.panic(frightened.global_position + Vector3.RIGHT * 5.0)
	assert_false(frightened.is_fit_to_reuse(), "its driver has had a fright")


func test_spawner_does_nothing_without_a_player():
	var district := harbor_district
	var spawner := _spawner(district, "Low", null)
	await _seconds(1.0)
	assert_eq(spawner.cars().size(), 0)
	assert_eq(spawner.pedestrians().size(), 0)


# ---- the rail crossing ----


func test_crossing_closes_25s_every_120s_and_blocks_police_routes_too():
	var district := harbor_district
	var graph := district.graph
	var feature: Dictionary = district.features.crossing
	var crossing := CrossingTimer.new(clock, feature.edge)

	# Three periods, in half-second steps: closed for 25 s of each 120 s, in one stretch.
	var closed_steps := 0
	var closings := 0
	var was_closed := false
	for i in 720:
		clock.set_now(i * 0.5)
		var closed := crossing.is_closed()
		closed_steps += int(closed)
		closings += int(closed and not was_closed)
		was_closed = closed
	assert_eq(closed_steps * 0.5, 3 * 25.0, "seconds closed in 360 s")
	assert_eq(closings, 3, "one closing each 120 s")

	# A police route is a RoadGraph.path with the crossing's `usable`: across when open, round when closed.
	clock.set_now(0.0)
	assert_false(crossing.is_closed())
	assert_eq(graph.path(feature.a, feature.b, crossing.usable), PackedInt32Array([feature.a, feature.b]))
	clock.set_now(CrossingTimer.PERIOD - 1.0)
	assert_true(crossing.is_closed())
	var detour := graph.path(feature.a, feature.b, crossing.usable)
	assert_gt(detour.size(), 2, "there is a way round")
	for i in detour.size() - 1:
		assert_ne(graph.edge_between(detour[i], detour[i + 1]), feature.edge, "and it does not use the crossing")
	assert_almost_eq(crossing.seconds_until_change(), 1.0, 0.001)
	clock.set_now(CrossingTimer.PERIOD)
	assert_false(crossing.is_closed(), "open again after 25 s")
	assert_almost_eq(crossing.seconds_until_change(), CrossingTimer.PERIOD - CrossingTimer.CLOSED_SECONDS, 0.001)


func test_closed_crossing_gate_stops_any_car():
	var district := harbor_district
	var graph := district.graph
	var feature: Dictionary = district.features.crossing
	var crossing := CrossingTimer.new(clock, feature.edge)
	var gate := CrossingTimer.Gate.new()
	gate.setup(crossing, graph, feature)
	add_child_autofree(gate)
	var track: Vector3 = feature.position
	var along: Vector3 = (graph.nodes[feature.b] - graph.nodes[feature.a]).normalized()

	# A car that is no part of traffic, as a police cruiser is, floors it at the closed gate.
	clock.set_now(CrossingTimer.PERIOD - CrossingTimer.CLOSED_SECONDS + 1.0)
	await _seconds(2.0)
	assert_true(gate.is_down())
	var cruiser := _plain_car(track - along * 30.0, along)
	cruiser.set_input(1.0, 0.0, 0.0, false)
	await _seconds(6.0)
	assert_lt((cruiser.global_position - track).dot(along), 0.0, "it has not got over the track")

	# The gate lifts and the same car drives through.
	clock.set_now(CrossingTimer.PERIOD + 1.0)
	await _ticks(2)
	assert_false(gate.is_down())
	await _seconds(5.0)
	assert_gt((cruiser.global_position - track).dot(along), 10.0, "with the gate up it drives across")


func test_gate_waits_for_a_car_standing_under_it():
	var district := harbor_district
	var feature: Dictionary = district.features.crossing
	var crossing := CrossingTimer.new(clock, feature.edge)
	var gate := CrossingTimer.Gate.new()
	gate.setup(crossing, district.graph, feature)
	add_child_autofree(gate)
	var along: Vector3 = (district.graph.nodes[feature.b] - district.graph.nodes[feature.a]).normalized()
	# A car stopped right where the west bar comes down.
	var car := _plain_car(feature.position - along * CrossingTimer.Gate.BAR_SETBACK, along)
	car.set_input(0.0, 1.0, 0.0, true)
	await _seconds(1.0)
	var stood_at := car.global_position

	clock.set_now(CrossingTimer.PERIOD - CrossingTimer.CLOSED_SECONDS + 1.0)
	await _seconds(2.0)
	assert_true(crossing.is_closed())
	assert_false(gate.is_down(), "one bar is held up by the car")
	assert_lt(car.global_position.distance_to(stood_at), 0.1, "and the car is not shoved")


func test_traffic_waits_at_the_closed_crossing():
	# One straight street with the crossing in the middle of it: nodes 0 - 1 = 2 - 3, where = is the crossing.
	var graph := RoadGraph.new()
	for x: float in [-200.0, -6.0, 6.0, 200.0]:
		graph.add_node(Vector3(x, 0.0, 0.0))
	graph.add_edge(0, 1, "street", 2, STREET_WIDTH)
	var crossing_edge := graph.add_edge(1, 2, "crossing", 2, STREET_WIDTH)
	graph.add_edge(2, 3, "street", 2, STREET_WIDTH)
	var crossing := CrossingTimer.new(clock, crossing_edge)
	clock.set_now(CrossingTimer.PERIOD - CrossingTimer.CLOSED_SECONDS)
	var car := _traffic_car(graph, 0, 1, 120.0)
	car.crossing = crossing
	car.drive(PackedInt32Array([0, 1, 2, 3]))

	await _seconds(11.0)
	assert_true(crossing.is_closed())
	assert_lt(car.linear_velocity.length(), 0.3, "it waits")
	assert_lt(car.global_position.x + car.spec.length * 0.5, -6.0, "short of the crossing")
	# Skip to a second before it opens.
	clock.set_now(CrossingTimer.PERIOD - 1.0)
	await _seconds(8.0)
	assert_gt(car.global_position.x, 6.0, "and crosses once it opens")


# ---- pedestrians ----


func _pedestrian(at: Vector3, beat: PackedVector3Array) -> Pedestrian:
	var walker := Pedestrian.new()
	walker.setup(beat, 0, 1, rng)
	walker.position = at
	add_child_autofree(walker)
	return walker


## The corners of a pavement round a block 60 m square, centred on the origin.
func _block_beat() -> PackedVector3Array:
	return PackedVector3Array([Vector3(-30.0, 0.0, -30.0), Vector3(30.0, 0.0, -30.0), Vector3(30.0, 0.0, 30.0), Vector3(-30.0, 0.0, 30.0)])


func test_pedestrian_walks_its_beat():
	var beat := _block_beat()
	var walker := _pedestrian(Vector3(-30.0, 0.0, -20.0), beat)
	await _seconds(5.0)
	# It heads for the first corner at walking pace, along the pavement.
	assert_almost_eq(walker.global_position.z, -20.0 - 5.0 * Pedestrian.WALK_SPEED, 0.3)
	assert_almost_eq(walker.global_position.x, -30.0, 0.1)
	assert_almost_eq(walker.global_position.y, 0.0, 0.05, "feet on the ground")
	await _seconds(5.0)
	assert_gt(walker.global_position.x, -29.0, "past the corner, it walks the next side")
	assert_almost_eq(walker.global_position.z, -30.0, 0.1)


func test_pedestrians_scatter_from_gunfire():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(4.0)
	var walkers := spawner.pedestrians()
	assert_eq(walkers.size(), TrafficSpawner.PEDESTRIAN_COUNT.Low)

	# A shot beside the one nearest the player. Everyone in earshot runs from it; the rest walk on.
	var nearest: Pedestrian = walkers[0]
	for walker in walkers:
		if _flat_distance(walker.global_position, player.global_position) < _flat_distance(nearest.global_position, player.global_position):
			nearest = walker
	var shot: Vector3 = nearest.global_position + Vector3(3.0, 0.0, 2.0)
	var before := {}
	for walker in walkers:
		before[walker] = _flat_distance(walker.global_position, shot)
	spawner.report_gunfire(shot)
	await _seconds(3.0)
	var ran := 0
	for walker in walkers:
		var now_at := _flat_distance(walker.global_position, shot)
		if before[walker] <= TrafficSpawner.GUNFIRE_SCATTER_RADIUS:
			ran += 1
			assert_true(walker.is_scattering(), "in earshot: scattering")
			assert_gt(now_at - before[walker], 2.0 * Pedestrian.RUN_SPEED, "in earshot: metres further from the shot after 3 s")
		else:
			assert_false(walker.is_scattering(), "out of earshot: walks on")
			assert_lt(absf(now_at - before[walker]), 3.0 * Pedestrian.WALK_SPEED + 0.5, "out of earshot: still at a walk")
	assert_gt(ran, 0)

	await _seconds(Pedestrian.SCATTER_SECONDS)
	assert_false(nearest.is_scattering(), "after a while they calm down")


func test_gunfire_panics_nearby_traffic_only():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(4.0)
	var cars := spawner.cars()
	var shot: Vector3 = cars[0].global_position + Vector3(4.0, 0.0, 0.0)
	spawner.report_gunfire(shot)
	for car in cars:
		var near := _flat_distance(car.global_position, shot) <= TrafficSpawner.GUNFIRE_PANIC_RADIUS
		assert_eq(car.is_panicking(), near, "a car %.0f m from the shot" % _flat_distance(car.global_position, shot))


func test_pedestrians_scatter_from_fast_cars():
	var beat := _block_beat()
	var walker := _pedestrian(Vector3(-30.0, 0.0, 0.0), beat)
	var bystander := _pedestrian(Vector3(30.0, 0.0, 0.0), beat)
	# A car at a crawl passes close by: nobody minds.
	var slow := _plain_car(Vector3(-33.0, 0.0, 12.0), Vector3.FORWARD)
	slow.linear_velocity = Vector3(0.0, 0.0, -4.0)
	await _seconds(1.5)
	assert_false(walker.is_scattering(), "a slow car is no threat")
	slow.free()

	# A car doing 90 km/h along the kerb.
	var fast := _plain_car(Vector3(-33.0, 0.0, 40.0), Vector3.FORWARD)
	fast.linear_velocity = Vector3(0.0, 0.0, -25.0)
	var start := walker.global_position
	await _seconds(2.0)
	assert_true(walker.is_scattering(), "a fast car close by sends it running")
	assert_gt(walker.global_position.x - start.x, 2.0, "away from the road the car is on")
	assert_false(bystander.is_scattering(), "one a block away walks on")


func test_a_pedestrian_struck_by_a_car_is_knocked_down_not_lifted():
	var walker := _pedestrian(Vector3.ZERO, PackedVector3Array())
	watch_signals(walker)
	await _ticks(2)
	# A car coming from close behind at 72 km/h: no time to get out of the way.
	var car := _plain_car(Vector3(0.0, 0.0, 6.5), Vector3.FORWARD)
	car.linear_velocity = Vector3(0.0, 0.0, -20.0)

	var highest := 0.0
	var went_down_at := -1
	for i in 2 * TICKS_PER_SECOND:
		await _ticks(1)
		highest = maxf(highest, walker.global_position.y)
		if went_down_at < 0 and walker.is_down():
			went_down_at = i
	assert_signal_emitted(walker, "knocked_down")
	assert_true(walker.is_down(), "it is on the ground")
	assert_between(went_down_at, 0, 30, "ticks until the car reached it")
	assert_lt(highest, 0.1, "its feet never left the ground: not carried on the bonnet")
	assert_gt(_flat_distance(walker.global_position, Vector3.ZERO), 1.5, "metres it was thrown")
	assert_lt(car.global_position.z, -10.0, "the car is not stopped dead by a person")
	var body: CollisionShape3D = walker.get_node("Body")
	assert_lt(absf(body.global_basis.y.y), 0.1, "its body lies flat")
	assert_lt(body.global_position.y, 0.4, "on the road")

	await _seconds(Pedestrian.DOWN_SECONDS + Pedestrian.RISE_SECONDS)
	assert_false(walker.is_down(), "after a few seconds it gets up")
	assert_gt(body.global_basis.y.y, 0.99, "and stands")
	assert_almost_eq(walker.global_position.y, 0.0, 0.05)


func test_a_pedestrian_does_not_climb_a_car_in_its_way():
	# A car parked across the pavement the pedestrian walks along.
	var car := _plain_car(Vector3(-30.0, 0.0, -10.0), Vector3.RIGHT)
	car.set_input(0.0, 1.0, 0.0, true)
	var walker := _pedestrian(Vector3(-30.0, 0.0, -4.0), _block_beat())
	var highest := 0.0
	for i in 6 * TICKS_PER_SECOND:
		await _ticks(1)
		highest = maxf(highest, walker.global_position.y)
	assert_lt(highest, 0.05, "metres off the ground at its highest")
	assert_false(walker.is_down(), "a standing car knocks nobody down")


func test_a_knocked_down_pedestrian_stops_the_traffic_car_that_hit_it():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(3.0)
	var driver: TrafficCar = spawner.cars()[0]
	var walker: Pedestrian = spawner.pedestrians()[0]
	walker.knock_down(driver.global_position, Vector3(0.0, 0.0, -8.0), driver)
	assert_true(walker.is_down())
	assert_true(driver.is_panicking(), "the driver takes fright")


# ---- in the real district ----


## What stands at a point of the district: "building" inside a lot's building ground, "road" on a road
## traffic drives, else "pavement" (which takes in alley mouths and open lots). The outer `kerb_margin`
## metres of a road do not count as road.
func _what_is_at(district: DistrictGen.District, point: Vector3, kerb_margin := 0.2) -> String:
	var flat := Vector2(point.x, point.z)
	for lot in district.lots:
		if lot.raised and (lot.rect as Rect2).has_point(flat):
			return "building"
	var graph := district.graph
	for edge_index in graph.edges.size():
		if not TrafficCar.is_drivable(graph, edge_index):
			continue
		var edge := graph.edges[edge_index]
		var a := graph.nodes[edge.a]
		var b := graph.nodes[edge.b]
		if absf(a.y - point.y) > 2.0 and absf(b.y - point.y) > 2.0:
			continue
		if Geometry2D.get_closest_point_to_segment(flat, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(flat) < edge.width * 0.5 - kerb_margin:
			return "road"
	return "pavement"


func test_pedestrians_keep_to_the_pavement_and_run_round_buildings():
	var harbor: Harbor = load("res://scenes/harbor.tscn").instantiate()
	add_child_autofree(harbor)
	# The navigation mesh is baked on another thread; a run for cover goes round buildings once it is in.
	await wait_for_signal(harbor.navmesh_baked, 30.0)
	assert_true(harbor.is_navmesh_baked())
	var district := harbor.district
	var player := _player_at(_a_city_street(district) + Vector3(0.0, 0.2, 0.0))
	var spawner := _spawner(district, "Low", player)
	await _seconds(3.0)
	var walkers := spawner.pedestrians()
	assert_eq(walkers.size(), TrafficSpawner.PEDESTRIAN_COUNT.Low)

	# Everyone takes fright at a shot from the street side, which sends them toward the buildings.
	for walker in walkers:
		var to_block: Vector3 = walker.global_position.direction_to(walker.beat[0].lerp(walker.beat[2], 0.5))
		walker.scatter(walker.global_position - to_block * 5.0)
	var in_buildings := 0
	var ran := 0.0
	var starts := {}
	for walker in walkers:
		starts[walker] = walker.global_position
	for i in 4 * TICKS_PER_SECOND:
		await _ticks(1)
		for walker in spawner.pedestrians():
			in_buildings += int(_what_is_at(district, walker.global_position) == "building")
	for walker in spawner.pedestrians():
		ran += walker.global_position.distance_to(starts[walker])
	assert_eq(in_buildings, 0, "ticks anyone spent inside a building")
	assert_gt(ran / walkers.size(), 5.0, "metres run, on average")


func test_traffic_drives_the_built_harbor():
	var harbor: Harbor = load("res://scenes/harbor.tscn").instantiate()
	harbor.bake_navmesh = false
	add_child_autofree(harbor)
	var district := harbor.district
	var player := _player_at(_a_city_street(district) + Vector3(0.0, 0.2, 0.0))
	var spawner := _spawner(district, "Low", player)
	# The fastest each car is seen going: at any one moment many are waiting at a red.
	var fastest := {}
	for i in 12:
		await _seconds(1.0)
		for car in spawner.cars():
			fastest[car] = maxf(fastest.get(car, 0.0), car.linear_velocity.length())

	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT.Low)
	assert_eq(spawner.pedestrians().size(), TrafficSpawner.PEDESTRIAN_COUNT.Low)
	var drove := 0
	for car in spawner.cars():
		assert_gt(car.global_basis.y.dot(Vector3.UP), 0.9, "every car is on its wheels")
		assert_gt(car.global_position.y, -0.5, "and on the road")
		drove += int(fastest.get(car, 0.0) > 5.0)
	assert_gt(drove, 7, "most of the 15 cars drove in those 12 s")
	for walker in spawner.pedestrians():
		assert_eq(_what_is_at(district, walker.global_position), "pavement", "where a pedestrian is")
		assert_between(walker.global_position.y, -0.05, Harbor.KERB_HEIGHT + 0.05, "with its feet on the ground")
	var heads := spawner.signals.heads()
	var expected_heads := 0
	for node in district.graph.nodes.size():
		if TrafficCar.has_light(district.graph, node):
			for edge_index in district.graph.edges_at(node):
				expected_heads += int(TrafficCar.is_drivable(district.graph, edge_index))
	assert_gt(heads.size(), 40, "Harbor has many signal heads")
	assert_eq(heads.size(), expected_heads, "one for each road into each junction with lights")
	var misplaced := 0
	for head in heads:
		# A pole may stand at the very edge of a road with no pavement (the tunnel), never out in a lane.
		misplaced += int(_what_is_at(district, head.transform.origin, 0.6) != "pavement")
		assert_null(head.glow(), "no glow lights on Low")
	assert_eq(misplaced, 0, "signal poles standing in a road or a building")
	assert_not_null(spawner.crossing, "the spawner runs the crossing")
	assert_eq(spawner.crossing.edge, district.features.crossing.edge)


# --- cars on rails: far from the player and out of sight ---


func test_a_far_car_drives_its_route_on_rails():
	# The same route as test_traffic_follows_its_path_within_1m_of_lane: north, then right and east.
	var corner := Vector3(0.0, 0.0, -100.0)
	var points: Array[Vector3] = [Vector3.ZERO, corner, Vector3(100.0, 0.0, -100.0)]
	var graph := _streets(points, [[0, 1], [1, 2]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1, 2]))
	await _ticks(2)
	car.set_far(true)
	assert_true(car.is_far())
	assert_true(car.freeze, "moved by hand, not by the physics")
	assert_false(car.is_physics_processing_internal(), "no suspension or tyres are run")

	var turn_at := Vector3(LANE_OFFSET, 0.0, corner.z + LANE_OFFSET)
	var worst := 0.0
	var top_speed := 0.0
	var before := car.global_position
	for i in 28 * TICKS_PER_SECOND:
		await _ticks(1)
		var at := car.global_position
		top_speed = maxf(top_speed, _flat_distance(at, before) / STEP)
		before = at
		if _flat_distance(at, turn_at) < 10.0:
			continue
		var off_first := absf(at.x - LANE_OFFSET) if at.z > turn_at.z else INF
		var off_second := absf(at.z - turn_at.z) if at.x > turn_at.x else INF
		worst = maxf(worst, minf(off_first, off_second))
	assert_lt(worst, 0.5, "metres off the lane's middle, away from the corner")
	assert_gt(top_speed, 8.0, "it drives at street speed, and is not left standing")
	assert_lt(top_speed, 14.0, "and no faster")
	assert_lt(_flat_distance(car.global_position, Vector3(100.0, 0.0, turn_at.z)), 12.0, "it reaches the end of its route")
	assert_gt((-car.global_basis.z).dot(Vector3.RIGHT), 0.95, "facing along the second street")
	assert_almost_eq(car.global_position.y, 0.0, 0.05, "on the road")


func test_a_far_car_stops_at_red_and_goes_on_green():
	var graph := _crossroads()
	var car := _traffic_car(graph, 1, 0, 60.0)
	car.drive(PackedInt32Array([1, 0, 2]))
	clock.advance(_time_when_red_for(graph, 0, 1, 14.0))
	await _ticks(2)
	car.set_far(true)
	await _seconds(13.0)
	var stopped_at := car.global_position
	assert_gt(stopped_at.z, TrafficCar.JUNCTION_SETBACK, "short of the junction")
	assert_lt(stopped_at.z, 25.0, "and up at the line, not left where it was")
	await _seconds(0.5)
	assert_almost_eq(car.global_position, stopped_at, Vector3.ONE * 0.05, "standing at the red")
	await _seconds(40.0)
	assert_lt(car.global_position.z, -20.0, "through the junction once its green came")


func test_a_far_car_stops_behind_a_stopped_car():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var parked := _plain_car(TrafficCar.lane_point(graph, 0, 1, 0, 90.0), Vector3.FORWARD)
	parked.set_input(0.0, 1.0, 0.0, true)
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1]))
	await _ticks(2)
	car.set_far(true)
	await _seconds(14.0)
	var gap := car.global_position.z - parked.global_position.z - car.spec.length
	assert_between(gap, 0.5, 8.0, "a few metres behind, not through it")
	assert_lt(absf(parked.global_position.z - 210.0), 0.5, "the parked car was not shunted")
	assert_lt(car.seconds_stuck(), 3.0, "waiting behind a car is not being stuck, as for a car on its wheels")


func test_a_far_car_queued_at_a_red_is_not_counted_as_stuck():
	var graph := _crossroads()
	var first := _traffic_car(graph, 1, 0, 125.0)
	first.drive(PackedInt32Array([1, 0, 2]))
	var second := _traffic_car(graph, 1, 0, 112.0)
	second.drive(PackedInt32Array([1, 0, 2]))
	var red_at := _time_when_red_for(graph, 0, 1, 26.0)
	clock.advance(red_at)
	await _ticks(2)
	first.set_far(true)
	second.set_far(true)
	var longest_stuck := 0.0
	var stood_for := 0.0
	for tick in roundi(30.0 * TICKS_PER_SECOND):
		var was := second.global_position
		await _ticks(1)
		longest_stuck = maxf(longest_stuck, second.seconds_stuck())
		if second.global_position.distance_to(was) < 0.001:
			stood_for += STEP
	assert_gt(stood_for, 15.0, "it waited in the queue for most of the red")
	assert_gt(second.global_position.z, first.global_position.z + first.spec.length, "behind the first car")
	assert_lt(longest_stuck, 3.0, "a spawner that takes stuck cars away leaves the queue alone")
	assert_lt(longest_stuck, TrafficSpawner.STUCK_SECONDS)


func test_a_far_car_comes_back_onto_its_wheels_at_speed():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1]))
	await _ticks(2)
	car.set_far(true)
	await _seconds(8.0)
	var speed_on_rails: float = car._far_speed
	assert_gt(speed_on_rails, 8.0)
	car.set_far(false)
	assert_false(car.is_far())
	assert_false(car.freeze)
	assert_true(car.is_physics_processing_internal())
	assert_almost_eq(car.linear_velocity.dot(Vector3.FORWARD), speed_on_rails, 0.01, "it keeps the speed it had")
	watch_signals(car)
	await _seconds(4.0)
	assert_gt(car.linear_velocity.dot(Vector3.FORWARD), 8.0, "and drives on")
	assert_lt(absf(car.global_position.x - LANE_OFFSET), 0.5, "in its lane")
	assert_gt(car.global_basis.y.y, 0.99, "upright")
	assert_signal_not_emitted(car, "crashed")


func test_a_frightened_car_is_never_on_rails():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1]))
	await _ticks(2)
	car.set_far(true)
	car.panic(car.global_position + Vector3(3.0, 0.0, 0.0))
	assert_false(car.is_far(), "a shot brings it back onto its wheels to swerve and stop")
	assert_true(car.is_panicking())
	car.set_far(true)
	assert_false(car.is_far(), "and it stays there until it has calmed down")


func test_the_spawner_puts_far_cars_out_of_sight_on_rails_and_keeps_them_moving():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "High", player)
	await _seconds(4.0)
	var cars := spawner.cars()
	assert_eq(cars.size(), TrafficSpawner.CAR_COUNT.High)
	var far := 0
	var were_at := {}
	for car in cars:
		var distance := _flat_distance(car.global_position, player.global_position)
		var seen := spawner.in_view(car.global_position)
		were_at[car] = car.global_position
		if car.is_far():
			far += 1
			assert_gt(distance, TrafficSpawner.FAR_DISTANCE - TrafficSpawner.FAR_MARGIN - 5.0, "no car near the player is on rails")
		elif distance > TrafficSpawner.FAR_DISTANCE + 5.0:
			assert_true(seen or car.is_panicking(), "a car left on its wheels far off is one the player can see")
		if is_failing():
			return
	assert_gt(far, cars.size() / 4, "a good share of the traffic is far off and on rails")

	# Half a minute on, the far cars have gone somewhere: none was left standing where it was.
	await _seconds(30.0)
	var moved := 0
	var counted := 0
	for car: Variant in cars:
		if is_instance_valid(car) and car.is_far():
			counted += 1
			moved += int(_flat_distance(car.global_position, were_at[car]) > 20.0)
	assert_gt(counted, 3)
	assert_gt(float(moved) / counted, 0.8, "of the cars on rails, the share that drove on (the rest wait at lights)")


func test_a_far_car_comes_off_the_rails_when_the_player_looks_at_it():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "High", player)
	await _seconds(4.0)
	var far_cars := spawner.cars().filter(func(car: TrafficCar) -> bool: return car.is_far())
	assert_gt(far_cars.size(), 0)
	if far_cars.is_empty():
		return
	# The player is suddenly beside one of them.
	var car: TrafficCar = far_cars[0]
	player.global_position = car.global_position + Vector3(6.0, 0.0, 0.0)
	await _ticks(12)
	assert_false(car.is_far(), "within a fifth of a second it is a real car again")


func test_the_spawner_takes_a_new_presets_counts():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(3.0)
	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT.Low)
	spawner.set_preset("High")
	await _seconds(2.0)
	# A car that drives out of reach is taken off and another put on within the half second, so the count
	# may be one short at any one moment: it is read a few times.
	var most := spawner.cars().size()
	for sample in 4:
		await _seconds(0.5)
		most = maxi(most, spawner.cars().size())
	assert_eq(most, TrafficSpawner.CAR_COUNT.High)
	assert_eq(spawner.pedestrians().size(), TrafficSpawner.PEDESTRIAN_COUNT.High)
	spawner.set_preset("Low")
	await _seconds(1.0)
	assert_gt(spawner.cars().size(), TrafficSpawner.CAR_COUNT.High - 5, "the cars already out stay until they are left behind")
	spawner.set_preset("Ultra")
	assert_eq(spawner._car_target, TrafficSpawner.CAR_COUNT[Settings.DEFAULT_PRESET])


func test_signal_heads_cast_no_shadows():
	var signals := TrafficSignals.new()
	signals.setup(harbor_district.graph, clock, "High")
	add_child_autofree(signals)
	for part: String in ["Poles", "Lamps"]:
		var drawn: GeometryInstance3D = signals.get_node(part)
		assert_eq(drawn.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, part)


func test_a_car_the_spawner_did_not_make_is_never_put_on_rails_or_kept_as_a_spare():
	# A police unit is a TrafficCar with a tick of its own: rails and reuse are for the spawner's cars only.
	var graph := _streets([Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)] as Array[Vector3], [[0, 1]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.spawner_owned = false
	car.drive(PackedInt32Array([0, 1]))
	await _ticks(2)
	car.set_far(true)
	assert_false(car.is_far())
	assert_false(car.freeze)
	assert_true(car.is_physics_processing_internal())
	assert_false(car.is_fit_to_reuse())


func test_a_car_freed_by_something_else_is_forgotten_and_replaced():
	var district := harbor_district
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(4.0)
	var cars := spawner.cars()
	assert_eq(cars.size(), TrafficSpawner.CAR_COUNT.Low)
	var walkers := spawner.pedestrians()
	cars[0].free()
	walkers[0].free()
	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT.Low - 1, "the freed car is no longer counted")
	assert_eq(spawner.pedestrians().size(), walkers.size() - 1, "nor the freed pedestrian")
	await _seconds(4.0)
	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT.Low, "and another takes its place")


func test_what_a_second_camera_sees_is_in_view_too():
	var player := _player_at(Vector3.ZERO)
	var camera := _camera_on(player)
	var spawner := TrafficSpawner.new()
	spawner.player = player
	spawner.camera = camera
	add_child_autofree(spawner)
	# A camera up the road looking back at the player, as a demo films them.
	var second := Camera3D.new()
	add_child_autofree(second)
	second.global_transform = Transform3D(Basis.looking_at(Vector3.BACK), Vector3(0.0, 1.5, -80.0))
	var behind := Vector3(0.0, 0.0, 50.0)
	var ahead := Vector3(0.0, 0.0, -50.0)
	var beyond_the_second := Vector3(0.0, 0.0, -120.0)
	await _ticks(2)
	assert_false(spawner.in_view(behind), "with one camera, what is behind the player is out of view")
	assert_true(spawner.in_view(beyond_the_second), "and the road far ahead is in it")

	spawner.also_watching = [second]
	assert_true(spawner.in_view(behind), "the second camera looks back down the road past the player")
	assert_true(spawner.in_view(ahead), "what either sees is in view")
	assert_true(spawner.in_view(beyond_the_second), "the first camera still counts")
	assert_false(spawner.in_view(Vector3(-200.0, 0.0, -80.0)), "what neither sees is not")

	second.free()
	assert_false(spawner.in_view(behind), "a second camera that is gone sees nothing")


func test_a_car_waved_back_waits_at_the_end_of_its_lane_until_it_is_let_go():
	# One street with a bend in the middle: no lights to stop for.
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 150.0), Vector3.ZERO, Vector3(0.0, 0.0, -150.0)]
	var graph := _streets(points, [[0, 1], [1, 2]])
	var car := _traffic_car(graph, 0, 1, 90.0)
	car.drive(PackedInt32Array([0, 1, 2]))
	assert_false(car.is_waved_back())
	for tick in roundi(12.0 * TICKS_PER_SECOND):
		car.wave_back(1.0)
		await _ticks(1)
	assert_true(car.is_waved_back())
	assert_lt(car.linear_velocity.length(), 0.3, "it has stopped")
	assert_between(car.global_position.z, 3.0, 20.0, "at the end of its lane, short of the junction")
	await _seconds(12.0)
	assert_false(car.is_waved_back(), "the wave lasts only as long as it was asked for")
	assert_lt(car.global_position.z, -20.0, "let go, it drives on")


func test_a_car_waved_back_too_late_to_stop_drives_on():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 150.0), Vector3.ZERO, Vector3(0.0, 0.0, -150.0)]
	var graph := _streets(points, [[0, 1], [1, 2]])
	var car := _traffic_car(graph, 0, 1, 70.0)
	car.drive(PackedInt32Array([0, 1, 2]))
	while car.global_position.z > 12.0:
		await _ticks(1)
	assert_gt(car.linear_velocity.length(), 6.0, "it is at speed, a few metres from its line")
	for tick in roundi(4.0 * TICKS_PER_SECOND):
		car.wave_back(1.0)
		await _ticks(1)
	assert_lt(car.global_position.z, -5.0, "it went through, as it would a light that turned red too late")


func test_no_car_is_put_on_a_road_that_is_kept_clear():
	var district := harbor_district
	var at := _a_city_street(district)
	var player := _player_at(at)
	var spawner := TrafficSpawner.new()
	spawner.setup(district, clock, rng, "High")
	spawner.player = player
	# The avenue through the player's junction, end to end, and the street across it.
	var avenue := PackedVector3Array([Vector3(at.x, 0.0, -450.0), Vector3(at.x, 0.0, 450.0)])
	var street := PackedVector3Array([Vector3(-450.0, 0.0, at.z), Vector3(450.0, 0.0, at.z)])
	spawner.keep_clear = [avenue, street]
	var put_on_them: Array[Vector3] = []
	spawner.car_spawned.connect(func(car: TrafficCar) -> void:
		var where := car.global_position
		if absf(where.x - at.x) < TrafficSpawner.KEEP_CLEAR_M or absf(where.z - at.z) < TrafficSpawner.KEEP_CLEAR_M:
			put_on_them.append(where))
	add_child_autofree(spawner)
	await _seconds(6.0)
	assert_gt(spawner.cars().size(), 20, "the other streets fill up as ever")
	assert_eq(put_on_them, [] as Array[Vector3], "no car starts on a road kept clear")


func test_distance_to_a_line_is_measured_along_the_ground():
	var line := PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0), Vector3(100.0, 0.0, 50.0)])
	assert_almost_eq(TrafficSpawner.distance_to_line(Vector3(50.0, 7.0, 8.0), line), 8.0, 0.001, "beside the first leg, height ignored")
	assert_almost_eq(TrafficSpawner.distance_to_line(Vector3(103.0, 0.0, 25.0), line), 3.0, 0.001, "beside the second")
	assert_almost_eq(TrafficSpawner.distance_to_line(Vector3(-4.0, 0.0, 3.0), line), 5.0, 0.001, "past the end")
	assert_almost_eq(TrafficSpawner.distance_to_line(Vector3(3.0, 0.0, 4.0), PackedVector3Array([Vector3.ZERO, Vector3.ZERO])), 5.0, 0.001, "a line that is one point")
