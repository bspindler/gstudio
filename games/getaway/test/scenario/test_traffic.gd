extends GutTest
## Scenario tests for ambient traffic, pedestrians and the rail crossing, on a flat plane.
##
## Waits are counted in physics ticks of 1/60 s and the game clock is moved by hand, one tick at a time, so a
## run gives the same result on a fast or a slow machine. The ticks run faster than real time (see before_all).

const SALOON := "res://scenes/car_saloon.tscn"
const TICKS_PER_SECOND := 60
const STEP := 1.0 / TICKS_PER_SECOND
const SPEED_UP := 10
const STREET_WIDTH := 9.0
## Where the lane's middle is, right of the middle of a two-lane street.
const LANE_OFFSET := STREET_WIDTH / 4.0

var clock: Clock.ManualClock
var rng: Rng

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
	_saved_time_scale = Engine.time_scale
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_max_steps = Engine.max_physics_steps_per_frame
	Engine.time_scale = SPEED_UP
	Engine.physics_ticks_per_second = TICKS_PER_SECOND * SPEED_UP
	Engine.max_physics_steps_per_frame = 1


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


## A spot on a street in the thick of the city blocks.
func _a_city_street(district: DistrictGen.District) -> Vector3:
	return district.graph.nodes[district.graph.nearest_node(Vector3(0.0, 0.0, -150.0))]


# ---- the traffic car ----


func test_traffic_follows_its_path_within_1m_of_lane():
	# North up one street, then right at the corner and east along the next.
	var corner := Vector3(0.0, 0.0, -150.0)
	var points: Array[Vector3] = [Vector3.ZERO, corner, Vector3(150.0, 0.0, -150.0)]
	var graph := _streets(points, [[0, 1], [1, 2]])
	var car := _traffic_car(graph, 0, 1, 10.0)
	car.drive(PackedInt32Array([0, 1, 2]))

	# The two lane lines: x = LANE_OFFSET going north, then z = corner.z + LANE_OFFSET going east.
	var turn_at := Vector3(LANE_OFFSET, 0.0, corner.z + LANE_OFFSET)
	var worst := 0.0
	var top_speed := 0.0
	for i in 45 * TICKS_PER_SECOND:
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
	assert_lt(_flat_distance(car.global_position, Vector3(150.0, 0.0, turn_at.z)), 12.0, "it reaches the end of its route")
	assert_lt(car.linear_velocity.length(), 0.3, "and stops there")


func test_traffic_stops_at_red():
	var graph := _crossroads()
	clock.set_now(_time_when_red_for(graph, 0, 1, 16.0))
	var car := _traffic_car(graph, 1, 0, 70.0)
	car.drive(PackedInt32Array([1, 0, 2]))

	await _seconds(15.0)
	assert_true(TrafficCar.light_is_red(graph, 0, 1, clock.now()), "the light is still red")
	assert_lt(car.linear_velocity.length(), 0.3, "the car is standing")
	var nose := car.global_position.z - car.spec.length * 0.5
	assert_gt(nose, STREET_WIDTH * 0.5, "short of the cross street")
	assert_lt(nose, 12.0, "and up at the line, not back down the road")

	# Wait for green, then give it time to pull away and cross.
	while TrafficCar.light_is_red(graph, 0, 1, clock.now()):
		await _ticks(1)
	await _seconds(8.0)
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
		await _seconds(7.0)
		assert_almost_eq(car.global_position.x, case[2], 0.5, "%s from lane %d" % [case[3], case[0]])
		car.free()


func test_traffic_keeps_2s_headway():
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, -300.0)]
	var graph := _streets(points, [[0, 1]])
	# A slower car ahead in the same lane, driven at a steady 6 m/s.
	var leader := _plain_car(TrafficCar.lane_point(graph, 0, 1, 0, 60.0), Vector3.FORWARD)
	var follower := _traffic_car(graph, 0, 1, 10.0)
	follower.drive(PackedInt32Array([0, 1]))

	var least_headway := INF
	for i in 30 * TICKS_PER_SECOND:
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

	await _seconds(20.0)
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
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	# For each car as it appears: how far from the player, and whether the player could see it.
	var spawns: Array[Dictionary] = []
	spawner.car_spawned.connect(func(car: TrafficCar) -> void:
		spawns.append({
			"distance": _flat_distance(car.global_position, player.global_position),
			"in_view": spawner.in_view(car.global_position),
		})
	)

	# The player drives a lap of the blocks at 20 m/s, so cars are left behind and new ones are needed.
	var heading := Vector3.FORWARD
	for i in 40 * TICKS_PER_SECOND:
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
	assert_eq(seen, 0, "spawns the player could see")
	for car in spawner.cars():
		assert_lt(_flat_distance(car.global_position, player.global_position), TrafficSpawner.RADIUS * 1.5, "no car is left far behind")


func test_count_respects_preset():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	for preset: String in ["High", "Low"]:
		var player := _player_at(_a_city_street(district))
		var spawner := _spawner(district, preset, player)
		await _seconds(4.0)
		assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[preset], "%s: cars" % preset)
		assert_eq(spawner.pedestrians().size(), TrafficSpawner.PEDESTRIAN_COUNT[preset], "%s: pedestrians" % preset)
		for car in spawner.cars():
			assert_lt(_flat_distance(car.global_position, player.global_position), TrafficSpawner.RADIUS, "%s: a car's distance" % preset)
		await _seconds(2.0)
		assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[preset], "%s: and the count holds" % preset)
		spawner.free()
		player.free()
	assert_eq(TrafficSpawner.CAR_COUNT, {"High": 40, "Low": 15})
	assert_eq(TrafficSpawner.PEDESTRIAN_COUNT, {"High": 20, "Low": 8})


func test_unknown_preset_falls_back_to_the_default():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var spawner := _spawner(district, "Ultra", _player_at(_a_city_street(district)))
	await _seconds(4.0)
	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT[Settings.DEFAULT_PRESET])


func test_spawned_traffic_drives():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "Low", player)
	await _seconds(10.0)
	var moving := 0
	for car in spawner.cars():
		moving += int(car.linear_velocity.length() > 2.0)
	assert_gt(moving, TrafficSpawner.CAR_COUNT.Low / 2, "most cars are driving, the rest wait at lights")


func test_spawner_does_nothing_without_a_player():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var spawner := _spawner(district, "Low", null)
	await _seconds(1.0)
	assert_eq(spawner.cars().size(), 0)
	assert_eq(spawner.pedestrians().size(), 0)


# ---- the rail crossing ----


func test_crossing_closes_25s_every_120s_and_blocks_police_routes_too():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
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
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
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
	await _ticks(2)
	assert_true(gate.is_down())
	var cruiser := _plain_car(track - along * 30.0, along)
	cruiser.set_input(1.0, 0.0, 0.0, false)
	await _seconds(8.0)
	assert_lt((cruiser.global_position - track).dot(along), 0.0, "it has not got over the track")

	# The gate lifts and the same car drives through.
	clock.set_now(CrossingTimer.PERIOD + 1.0)
	await _ticks(2)
	assert_false(gate.is_down())
	await _seconds(6.0)
	assert_gt((cruiser.global_position - track).dot(along), 10.0, "with the gate up it drives across")


func test_gate_waits_for_a_car_standing_under_it():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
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

	await _seconds(15.0)
	assert_true(crossing.is_closed())
	assert_lt(car.linear_velocity.length(), 0.3, "it waits")
	assert_lt(car.global_position.x + car.spec.length * 0.5, -6.0, "short of the crossing")
	await _seconds(CrossingTimer.CLOSED_SECONDS)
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
	var walker := _pedestrian(Vector3(-30.0, 0.0, 0.0), beat)
	await _seconds(10.0)
	# It heads for the first corner at walking pace, along the pavement.
	assert_almost_eq(walker.global_position.z, -10.0 * Pedestrian.WALK_SPEED, 0.5)
	assert_almost_eq(walker.global_position.x, -30.0, 0.1)
	assert_almost_eq(walker.global_position.y, 0.0, 0.05, "feet on the ground")
	await _seconds(20.0)
	assert_gt(walker.global_position.x, -29.0, "past the corner, it walks the next side")
	assert_almost_eq(walker.global_position.z, -30.0, 0.1)


func test_pedestrians_scatter_from_gunfire():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var player := _player_at(_a_city_street(district))
	var spawner := _spawner(district, "High", player)
	await _seconds(4.0)
	var walkers := spawner.pedestrians()
	assert_eq(walkers.size(), TrafficSpawner.PEDESTRIAN_COUNT.High)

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
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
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


# ---- in the real district ----


## What stands at a point of the district: "building" inside a lot's building ground, "road" on a road
## traffic drives, else "pavement" (which takes in alley mouths and open lots).
func _what_is_at(district: DistrictGen.District, point: Vector3) -> String:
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
		if Geometry2D.get_closest_point_to_segment(flat, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(flat) < edge.width * 0.5 - 0.2:
			return "road"
	return "pavement"


func test_pedestrians_keep_to_the_pavement_and_run_round_buildings():
	var harbor: Harbor = load("res://scenes/harbor.tscn").instantiate()
	add_child_autofree(harbor)
	var district := harbor.district
	var player := _player_at(_a_city_street(district) + Vector3(0.0, 0.2, 0.0))
	var spawner := _spawner(district, "High", player)
	await _seconds(3.0)
	var walkers := spawner.pedestrians()
	assert_eq(walkers.size(), TrafficSpawner.PEDESTRIAN_COUNT.High)

	# Everyone takes fright at a shot from the street side, which sends them toward the buildings.
	for walker in walkers:
		var to_block: Vector3 = walker.global_position.direction_to(walker.beat[0].lerp(walker.beat[2], 0.5))
		walker.scatter(walker.global_position - to_block * 5.0)
	var in_buildings := 0
	var ran := 0.0
	var starts := {}
	for walker in walkers:
		starts[walker] = walker.global_position
	for i in 5 * TICKS_PER_SECOND:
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
	watch_signals(spawner)
	await _seconds(20.0)

	assert_eq(spawner.cars().size(), TrafficSpawner.CAR_COUNT.Low)
	assert_eq(spawner.pedestrians().size(), TrafficSpawner.PEDESTRIAN_COUNT.Low)
	var driving := 0
	for car in spawner.cars():
		assert_gt(car.global_basis.y.dot(Vector3.UP), 0.9, "every car is on its wheels")
		assert_gt(car.global_position.y, -0.5, "and on the road")
		driving += int(car.linear_velocity.length() > 2.0)
	assert_gt(driving, 3, "cars are driving")
	for walker in spawner.pedestrians():
		assert_eq(_what_is_at(district, walker.global_position), "pavement", "where a pedestrian is")
		assert_between(walker.global_position.y, -0.05, Harbor.KERB_HEIGHT + 0.05, "with its feet on the ground")
	assert_not_null(spawner.crossing, "the spawner runs the crossing")
	assert_eq(spawner.crossing.edge, district.features.crossing.edge)
