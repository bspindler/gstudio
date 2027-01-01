extends GutTest
## Scenario tests for the police on the street: cruisers that go where dispatch sends them, chase what they
## see, search round what they cannot reach, and the roadblocks and spike strips of a cordon. All on a flat
## plane, with small road graphs made for each test.
##
## Waits are counted in physics ticks of 1/60 s and the game clock is moved by hand, one tick at a time, so a
## run gives the same result on a fast or a slow machine. The dispatcher is ticked on the same beat.

const HARBOR := "harbor"
const SALOON := "res://scenes/car_saloon.tscn"
const CRUISER_SPEC := "res://data/cars/cruiser.tres"
const TICKS_PER_SECOND := 60
const STEP := 1.0 / TICKS_PER_SECOND
const SPEED_UP := 20
const STREET_WIDTH := 9.0
## Wheel order in CarDamage.wheels.
const FL := 0
const FR := 1
const RL := 2
const RR := 3

var clock: Clock.ManualClock
var rng: Rng
var heat: HeatState
var sight: Sight
var dispatcher: Dispatcher
var squad: Array[PoliceUnit]
## Called once a tick, after the clock has moved: what a test wants done on every tick.
var each_tick := Callable()

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
	_saved_time_scale = Engine.time_scale
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_max_steps = Engine.max_physics_steps_per_frame
	Engine.time_scale = SPEED_UP
	Engine.physics_ticks_per_second = TICKS_PER_SECOND * SPEED_UP
	Engine.max_physics_steps_per_frame = SPEED_UP


func after_all():
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


func before_each():
	clock = Clock.ManualClock.new()
	rng = Rng.new(Harbor.HARBOR_SEED)
	heat = HeatState.new()
	squad = []
	dispatcher = null
	each_tick = Callable()
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)
	sight = Sight.new(clock, ground.get_world_3d())


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		clock.advance(STEP)
		if dispatcher != null:
			dispatcher.tick(STEP)
		if each_tick.is_valid():
			each_tick.call()


func _seconds(seconds: float) -> void:
	await _ticks(roundi(seconds * TICKS_PER_SECOND))


## Runs until `done` returns true, for at most `seconds`. Returns the seconds it took, or -1 when it never did.
func _until(done: Callable, seconds: float) -> float:
	for tick in roundi(seconds * TICKS_PER_SECOND):
		if done.call():
			return tick * STEP
		await _ticks(1)
	return -1.0


## A graph of two-lane streets joining the given points. `links` are pairs of indexes into `points`.
func _streets(points: Array[Vector3], links: Array) -> RoadGraph:
	var graph := RoadGraph.new()
	for point in points:
		graph.add_node(point)
	for link: Array in links:
		graph.add_edge(link[0], link[1], "street", 2, STREET_WIDTH)
	return graph


## A square grid of streets, `side` junctions each way and `spacing` metres apart. Node ids run west to east,
## then north to south: node (column, row) is row * side + column, at (column * spacing, 0, row * spacing).
func _grid(side: int, spacing: float) -> RoadGraph:
	var points: Array[Vector3] = []
	var links := []
	for row in side:
		for column in side:
			points.append(Vector3(column * spacing, 0.0, row * spacing))
			if column > 0:
				links.append([row * side + column - 1, row * side + column])
			if row > 0:
				links.append([(row - 1) * side + column, row * side + column])
	return _streets(points, links)


func _dispatch(graph: RoadGraph) -> Dispatcher:
	dispatcher = Dispatcher.new(clock, rng, graph, heat, HabitMemory.new(), HARBOR)
	return dispatcher


## A cruiser standing in its lane `along` metres down the road from node `from` toward node `to`. It takes its
## orders from `dispatcher` as unit `id`.
func _unit(graph: RoadGraph, from: int, to: int, along: float, id: int) -> PoliceUnit:
	var unit: PoliceUnit = load(PoliceUnit.SCENE).instantiate()
	unit.graph = graph
	unit.clock = clock
	unit.rng = rng
	unit.dispatcher = dispatcher
	unit.unit_id = id
	unit.sight = sight
	unit.heat = heat
	unit.district = HARBOR
	unit.squad = squad
	var heading := (graph.nodes[to] - graph.nodes[from]).normalized()
	unit.transform = Transform3D(Basis.looking_at(heading), TrafficCar.lane_point(graph, from, to, 0, along))
	add_child_autofree(unit)
	squad.append(unit)
	return unit


func _plain_car(at: Vector3, heading: Vector3) -> Car:
	var car: Car = load(SALOON).instantiate()
	car.transform = Transform3D(Basis.looking_at(heading), at)
	add_child_autofree(car)
	return car


func _wall(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	add_child_autofree(body)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- going where dispatch sends it ----


func test_unit_routes_to_assignment():
	# Three junctions each way, 150 m apart. The unit stands at the north-west corner, heading east; the car
	# was seen at the south-east corner, two roads east and two south.
	var graph := _grid(3, 150.0)
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var seen_at := graph.nodes[8]
	# A traffic camera keeps the car in sight, so the order stands: head for where it is.
	each_tick = func() -> void: dispatcher.report_sighting(seen_at, {})
	await _ticks(2)
	assert_eq(dispatcher.assignments()[0], seen_at, "dispatch sent unit 0 to the sighting")
	assert_eq(unit.mode(), &"respond")
	var route := unit.route_nodes()
	assert_eq(route[-1], 8, "its route ends at the junction it was sent to")
	for i in route.size() - 1:
		assert_ne(graph.edge_between(route[i], route[i + 1]), -1, "the route follows roads")

	var took := await _until(func() -> bool: return _flat_distance(unit.global_position, seen_at) < 15.0, 40.0)
	assert_gt(took, 0.0, "the unit reached the junction it was sent to")
	# 580 m by road with one corner. Traffic, at 11 m/s, needs 53 s for it.
	assert_lt(took, 40.0, "and went there quicker than traffic drives")


func test_unit_with_no_orders_patrols():
	var graph := _grid(3, 150.0)
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var start := unit.global_position
	await _seconds(20.0)
	assert_eq(unit.mode(), &"patrol")
	assert_gt(_flat_distance(unit.global_position, start), 60.0, "a patrol keeps moving")
	assert_lt(unit.speed_kmh(), 60.0, "at the pace of traffic")


# ---- the chase ----


func test_pursuing_unit_closes_distance_on_straight():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var car := _plain_car(unit.global_position + Vector3(0.0, 0.0, -60.0), Vector3.FORWARD)
	unit.target = car
	unit.target_desc = {"wanted": true}
	var spec_before: CarSpec = load(CRUISER_SPEC)
	var most_push := spec_before.engine_force / spec_before.mass

	# The car drives away down the road at a steady 15 m/s (54 km/h). No catch-up boost: over every half
	# second, the cruiser gains no more speed than its own engine could give it.
	var speeds: Array[float] = []
	var most_gain := [0.0]
	each_tick = func() -> void:
		var car_speed := car.linear_velocity.dot(Vector3.FORWARD)
		car.set_input(clampf((15.0 - car_speed) * 0.5, 0.0, 1.0), 0.0, 0.0, false)
		speeds.append(unit.linear_velocity.length())
		if speeds.size() > 30:
			most_gain[0] = maxf(most_gain[0], speeds[-1] - speeds[-31])
	await _seconds(1.0)
	assert_eq(unit.mode(), &"pursue", "the unit saw the wanted car and gave chase")
	assert_eq(dispatcher.state(), &"pursuit", "and reported it")
	var gap_at_start := _flat_distance(unit.global_position, car.global_position)

	var took := await _until(func() -> bool: return _flat_distance(unit.global_position, car.global_position) < 15.0, 30.0)
	assert_gt(took, 0.0, "the cruiser closed from %.0f m to 15 m" % gap_at_start)
	assert_gt(unit.linear_velocity.length(), 15.0, "by driving faster than the car")
	assert_eq(unit.spec.engine_force, spec_before.engine_force, "on the engine its spec gives it")
	assert_lt(most_gain[0], most_push * 0.5 * 1.05, "and never gained speed faster than that engine can push")


## A chase down one street, round a right-angled corner between buildings and away up the next. The car ahead
## is driven as a skilled player drives it: flat out, braking late, and round on the handbrake at 75 km/h. The
## cruiser starts `lead` metres behind it. Returns { made: whether the car drove 150 m on from the corner,
## lost: whether the cruiser ever gave up the chase, round: whether it came round the corner too, gap_in: how
## far behind it was when the car turned in, most_gap: the furthest behind after that, slowest: the cruiser's
## lowest speed through the junction, in km/h }.
func _chase_round_a_corner(lead: float) -> Dictionary:
	var start := 220.0
	var graph := _streets([Vector3(0.0, 0.0, start + lead + 20.0), Vector3.ZERO, Vector3(400.0, 0.0, 0.0)], [[0, 1], [1, 2]])
	_dispatch(graph)
	var half := STREET_WIDTH * 0.5
	# Buildings stand a sidewalk back from the kerbs, as they do in the district.
	var to_wall := half + DistrictGen.SIDEWALK
	_wall(Vector3(to_wall + 100.0, 3.0, to_wall + 100.0), Vector3(200.0, 6.0, 200.0))
	_wall(Vector3(-to_wall - 100.0, 3.0, 0.0), Vector3(200.0, 6.0, 800.0))
	_wall(Vector3(200.0, 3.0, -to_wall - 100.0), Vector3(800.0, 6.0, 200.0))
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var turn := HandbrakeTurn.new(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT)
	turn.entry_kmh = 75.0
	turn.outside = half - 1.2
	var car := _plain_car(Vector3(-turn.outside, 0.0, start), Vector3.FORWARD)
	unit.target = car
	unit.target_desc = {"wanted": true}

	var run := {"made": false, "lost": false, "round": false, "gap_in": 0.0, "most_gap": 0.0, "slowest": INF}
	for tick in 40 * TICKS_PER_SECOND:
		turn.drive(car, STEP).apply_to(car)
		await _ticks(1)
		var gap := _flat_distance(unit.global_position, car.global_position)
		if turn.phase == HandbrakeTurn.Phase.APPROACH:
			run.gap_in = gap
			continue
		run.most_gap = maxf(run.most_gap, gap)
		run.lost = run.lost or unit.mode() != &"pursue"
		if absf(unit.global_position.z) < 30.0 and unit.global_position.x < 30.0:
			run.slowest = minf(run.slowest, unit.linear_velocity.length() * 3.6)
		if turn.gone_out(car) > 150.0:
			run.made = true
			break
	run.round = unit.global_position.x > 30.0
	gut.p("%.0f m behind into the corner, %.0f m at the most after it; the cruiser's slowest through the junction %.0f km/h" % [run.gap_in, run.most_gap, run.slowest])
	return run


func test_pursuing_unit_on_the_cars_tail_stays_there_through_a_corner():
	var run := await _chase_round_a_corner(40.0)
	assert_true(run.made, "the car made the corner and drove 150 m on")
	assert_false(run.lost, "the cruiser kept up the chase all the way")
	assert_true(run.round, "and came round the corner after it")
	assert_lt(run.gap_in, 25.0, "it was on the car's tail into the corner")
	assert_lt(run.most_gap, 30.0, "and never more than a few car lengths behind after it")
	assert_gt(run.slowest, 40.0, "taking the junction at a speed near the car's own")


func test_pursuing_unit_a_few_lengths_back_takes_the_corner_at_speed():
	# Further back, the cruiser reaches the junction after the car has left it, and takes the corner for itself.
	var run := await _chase_round_a_corner(60.0)
	assert_true(run.made, "the car made the corner and drove 150 m on")
	assert_false(run.lost, "the cruiser kept up the chase all the way")
	assert_true(run.round, "and came round the corner after it")
	assert_gt(run.gap_in, 18.0, "it was a few lengths back into the corner")
	assert_lt(run.most_gap, run.gap_in + 10.0, "and lost little ground through it")
	assert_gt(run.slowest, 40.0, "taking the junction at a speed near the car's own")


func test_unit_attempts_pit_alongside_slow_car():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var car := _plain_car(unit.global_position + Vector3(0.0, 0.0, -30.0), Vector3.FORWARD)
	unit.target = car
	unit.target_desc = {"wanted": true}
	var heading_before := -car.global_basis.z
	var tried := [false]
	# 10 m/s is 36 km/h: well under the 70 km/h a PIT is tried below.
	each_tick = func() -> void:
		var car_speed := car.linear_velocity.dot(-car.global_basis.z)
		car.set_input(clampf((10.0 - car_speed) * 0.5, 0.0, 1.0), 0.0, 0.0, false)
		tried[0] = tried[0] or unit.is_attempting_pit()
	var turned := func() -> bool: return heading_before.angle_to(-car.global_basis.z) > deg_to_rad(20.0)
	var took := await _until(turned, 30.0)
	assert_true(tried[0], "the unit came alongside and turned in")
	assert_gt(took, 0.0, "and the car was turned off its line")


func test_known_car_seen_at_heat_30_starts_pursuit_without_crime():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	# Each case: the district's heat, whether the car parked in plain view is one the police know, and
	# whether seeing it starts a pursuit. Nobody has done anything.
	var cases := [[HeatState.KNOWN_CARS_HEAT, true, true], [HeatState.KNOWN_CARS_HEAT - 1.0, true, false], [HeatState.KNOWN_CARS_HEAT, false, false]]
	for case: Array in cases:
		heat = HeatState.from_dict({HARBOR: case[0]})
		assert_eq(heat.flags_known_cars(HARBOR), case[0] >= HeatState.KNOWN_CARS_HEAT)
		_dispatch(graph)
		squad = []
		var unit := _unit(graph, 0, 1, 20.0, 0)
		var car := _plain_car(unit.global_position + Vector3(0.0, 0.0, -40.0), Vector3.FORWARD)
		unit.target = car
		unit.target_desc = {"model": "saloon", "known": case[1]}
		await _seconds(3.0)
		var label := "heat %.0f, known car %s" % [case[0], case[1]]
		assert_true(unit.sees_target(), "the unit has the car in view (%s)" % label)
		if case[2]:
			assert_eq(dispatcher.state(), &"pursuit", "a known car on sight starts a pursuit (%s)" % label)
			assert_eq(unit.mode(), &"pursue", label)
			assert_true(dispatcher.car_description().get("known", false), "the sighting carries the description")
		else:
			assert_eq(dispatcher.state(), &"idle", "nothing to report (%s)" % label)
			assert_eq(unit.mode(), &"patrol", label)
		unit.free()
		car.free()
		await _ticks(1)


# ---- the alley ----


func test_cruiser_cannot_enter_narrow_alley():
	var cruiser: CarSpec = load(CRUISER_SPEC)
	assert_eq(cruiser.width, Harbor.CRUISER_WIDTH)
	assert_gt(cruiser.width, Harbor.NARROW_ALLEY_WIDTH)

	# A street runs east past the alley's south mouth (node 1). The alley runs 120 m north to node 4; the way
	# round by street is 320 m. Piers at the south mouth leave the alley's 1.9 m.
	var points: Array[Vector3] = [
		Vector3(-150.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0), Vector3(100.0, 0.0, -120.0), Vector3(0.0, 0.0, -120.0)
	]
	var graph := _streets(points, [[0, 1], [1, 2], [2, 3], [3, 4]])
	var alley := graph.add_edge(1, 4, "alley", 1, Harbor.NARROW_ALLEY_WIDTH)
	var mouth_z := -STREET_WIDTH * 0.5 - 2.0
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(side * (Harbor.NARROW_ALLEY_WIDTH * 0.5 + 2.0), 1.5, mouth_z), Vector3(4.0, 3.0, 3.0))
	assert_eq(Array(graph.path(0, 4)), [0, 1, 4], "the short way is through the alley")

	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	var seen_at := graph.nodes[4]
	var in_alley := [false]
	each_tick = func() -> void:
		dispatcher.report_sighting(seen_at, {})
		var at := unit.global_position
		in_alley[0] = in_alley[0] or (absf(at.x) < 3.0 and at.z < mouth_z and at.z > -110.0)
	await _ticks(2)
	assert_eq(Array(unit.route_nodes()), [0, 1, 2, 3, 4], "the unit plans the way round")
	assert_false(unit.can_drive(alley), "because the alley is too narrow for it")
	var took := await _until(func() -> bool: return _flat_distance(unit.global_position, seen_at) < 15.0, 50.0)
	assert_gt(took, 0.0, "it got to the far end of the alley")
	assert_false(in_alley[0], "without ever being in the alley")

	# And a cruiser driven straight at the mouth does not fit through it.
	each_tick = Callable()
	var rammer := Car.new()
	rammer.spec = cruiser
	rammer.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
	add_child_autofree(rammer)
	rammer.set_input(0.6, 0.0, 0.0, false)
	await _seconds(6.0)
	assert_gt(rammer.global_position.z, mouth_z, "the piers stop a cruiser")
	# A saloon, 1.85 m wide, does fit.
	var saloon := _plain_car(Vector3(0.0, 0.0, 30.0), Vector3.FORWARD)
	saloon.set_input(0.4, 0.0, 0.0, false)
	rammer.free()
	await _seconds(10.0)
	assert_lt(saloon.global_position.z, mouth_z - 5.0, "the alley lets a saloon through")


# ---- a target no road reaches ----


func test_unreachable_target_keeps_searching_without_pileup():
	# Review Focus 4. The player is on a rooftop in the middle of a block: no road goes there.
	var graph := _grid(4, 120.0)
	_dispatch(graph)
	var units: Array[PoliceUnit] = [_unit(graph, 0, 1, 30.0, 0), _unit(graph, 15, 14, 30.0, 1), _unit(graph, 3, 7, 30.0, 2)]
	var rooftop := Vector3(180.0, 20.0, 180.0)
	var corners := [5, 6, 9, 10]
	for unit in units:
		unit.target = null

	# For each junction, how long two or more units have been at it without a break; and for each unit, how
	# long it has been standing still.
	var hold_radius := 12.0
	var shared_for := {}
	var longest_shared := [0.0]
	var still_for := [0.0, 0.0, 0.0]
	var longest_still := [0.0]
	var visited: Array[Dictionary] = [{}, {}, {}]
	var furthest := [0.0]
	var reporting := [true]
	each_tick = func() -> void:
		if reporting[0]:
			# A camera on the roof opposite keeps the player in sight; no unit can.
			dispatcher.report_sighting(rooftop, {})
		for node in graph.nodes.size():
			var here := 0
			for i in units.size():
				if _flat_distance(units[i].global_position, graph.nodes[node]) < hold_radius:
					here += 1
					visited[i][node] = true
			shared_for[node] = shared_for.get(node, 0.0) + STEP if here >= 2 else 0.0
			longest_shared[0] = maxf(longest_shared[0], shared_for[node])
		for i in units.size():
			still_for[i] = still_for[i] + STEP if units[i].linear_velocity.length() < 0.5 else 0.0
			longest_still[0] = maxf(longest_still[0], still_for[i])
			furthest[0] = maxf(furthest[0], _flat_distance(units[i].global_position, rooftop))

	# Thirty seconds to arrive, then they are judged.
	await _seconds(30.0)
	furthest[0] = 0.0
	for i in units.size():
		visited[i].clear()
	await _seconds(50.0)
	assert_eq(dispatcher.state(), &"pursuit")
	for i in units.size():
		var rounds := 0
		for corner: int in corners:
			rounds += int(visited[i].has(corner))
		assert_gt(rounds, 1, "unit %d went round the junctions nearest the rooftop (it passed %s)" % [i, visited[i].keys()])
		assert_ne(units[i].mode(), &"patrol")
	assert_lt(furthest[0], 260.0, "every unit stayed round the last known position")
	assert_lt(longest_shared[0], 10.0, "no two units held the same junction for 10 s")
	assert_lt(longest_still[0], 5.0, "nothing froze")
	var goals := {}
	for unit in units:
		goals[unit.goal_node()] = true
	assert_eq(goals.size(), units.size(), "each unit is heading for a junction of its own")

	# The camera loses the player too: the search goes on the same way until the police give up.
	reporting[0] = false
	await _seconds(30.0)
	assert_eq(dispatcher.state(), &"search")
	for unit in units:
		assert_eq(unit.mode(), &"search")
	assert_lt(longest_shared[0], 10.0, "no pile-up during the search either")
	assert_lt(longest_still[0], 5.0, "and nothing froze")
	await _seconds(20.0)
	assert_eq(dispatcher.state(), &"gave_up")
	await _seconds(1.0)
	for unit in units:
		assert_eq(unit.mode(), &"patrol", "stood down, the units go back to patrolling")


# ---- the tunnel ----


# A 200 m tunnel from node 1 to node 2, and a 600 m way round by street through nodes 3 and 4.
func _tunnel_and_way_round() -> RoadGraph:
	var points: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0), Vector3(100.0, 0.0, -200.0), Vector3(300.0, 0.0, 0.0), Vector3(300.0, 0.0, -200.0)
	]
	var graph := _streets(points, [[0, 1], [1, 3], [3, 4], [4, 2]])
	graph.add_edge(1, 2, "tunnel", 2, STREET_WIDTH)
	return graph


func test_level_1_search_keeps_out_of_the_tunnel_at_first_then_uses_it():
	var graph := _tunnel_and_way_round()
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	# Seen at the far mouth, then lost.
	dispatcher.report_sighting(graph.nodes[2], {})
	await _ticks(2)
	# The unit plans on past a short route, so only its start is compared.
	assert_eq(Array(unit.route_nodes()).slice(0, 3), [0, 1, 2], "in a pursuit it takes the tunnel")
	dispatcher.tick(Dispatcher.LOST_SIGHT_TIME)
	await _ticks(2)
	assert_eq(unit.mode(), &"search")
	assert_eq(Array(unit.route_nodes()), [0, 1, 3, 4, 2], "early in the search it goes round by the streets")
	dispatcher.tick(Dispatcher.TUNNEL_SHY_TIME - Dispatcher.LOST_SIGHT_TIME)
	await _ticks(2)
	assert_eq(dispatcher.state(), &"search")
	assert_eq(Array(unit.route_nodes()).slice(0, 3), [0, 1, 2], "later the tunnel is searched too")


func test_level_2_search_takes_the_tunnel_at_once():
	var graph := _tunnel_and_way_round()
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	dispatcher.report_sighting(graph.nodes[2], {})
	dispatcher.escalate_to(2)
	dispatcher.tick(Dispatcher.LOST_SIGHT_TIME + 1.0)
	await _ticks(2)
	assert_eq(unit.mode(), &"search")
	assert_eq(Array(unit.route_nodes()).slice(0, 3), [0, 1, 2])


func test_level_1_search_follows_a_car_it_sees_into_the_tunnel():
	var graph := _tunnel_and_way_round()
	_dispatch(graph)
	dispatcher.report_sighting(graph.nodes[2], {})
	dispatcher.tick(Dispatcher.LOST_SIGHT_TIME + 1.0)
	assert_true(dispatcher.shuns_tunnels())
	var unit := _unit(graph, 1, 2, 10.0, 0)
	var car := _plain_car(unit.global_position + Vector3(0.0, 0.0, -60.0), Vector3.FORWARD)
	unit.target = car
	var took := await _until(func() -> bool: return _flat_distance(unit.global_position, car.global_position) < 15.0, 20.0)
	assert_gt(took, 0.0, "it drove down the tunnel to the car")
	assert_eq(unit.mode(), &"pursue")
	assert_false(dispatcher.shuns_tunnels(), "a sighting ends the rule")


# ---- spikes and roadblocks ----


func test_spikes_flatten_tyres():
	# The strip lies across the left half of the car's path only.
	var strip: SpikeStrip = load(SpikeStrip.SCENE).instantiate()
	strip.length = 3.0
	strip.position = Vector3(-1.5, 0.0, -40.0)
	add_child_autofree(strip)
	var car := _plain_car(Vector3.ZERO, Vector3.FORWARD)
	car.set_input(0.6, 0.0, 0.0, false)
	await _until(func() -> bool: return car.global_position.z < -50.0, 12.0)
	assert_lt(car.global_position.z, -50.0, "the car drove over the strip")
	for wheel: int in [FL, RL]:
		assert_eq(car.damage.wheels[wheel], 1.0, "wheel %d ran over the spikes: wrecked" % wheel)
		assert_true(car.damage.flat[wheel])
		assert_eq(car.damage.tyre_grip_mult(wheel), 0.3, "and its tyre keeps 0.3 of its grip")
	for wheel: int in [FR, RR]:
		assert_eq(car.damage.wheels[wheel], 0.0, "wheel %d missed the strip" % wheel)
		assert_eq(car.damage.tyre_grip_mult(wheel), 1.0)


func test_flat_tyres_lengthen_the_stop():
	var stops: Array[float] = []
	for flat: bool in [false, true]:
		var car := _plain_car(Vector3(20.0 if flat else 0.0, 0.0, 0.0), Vector3.FORWARD)
		if flat:
			for wheel in CarDamage.WHEEL_COUNT:
				car.damage.flat[wheel] = true
		car.set_input(1.0, 0.0, 0.0, false)
		await _until(func() -> bool: return car.linear_velocity.length() > 15.0, 20.0)
		var from := car.global_position
		car.set_input(0.0, 1.0, 0.0, false)
		await _until(func() -> bool: return car.linear_velocity.length() < 0.3, 30.0)
		stops.append(from.distance_to(car.global_position))
		car.free()
	assert_gt(stops[1], stops[0] * 2.0, "four flat tyres more than double the stopping distance")


func test_spikes_spare_police_tyres():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -600.0)], [[0, 1]])
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 10.0, 0)
	var strip: SpikeStrip = load(SpikeStrip.SCENE).instantiate()
	strip.length = STREET_WIDTH
	strip.position = Vector3(0.0, 0.0, -50.0)
	add_child_autofree(strip)
	await _until(func() -> bool: return unit.global_position.z < -60.0, 20.0)
	assert_lt(unit.global_position.z, -60.0, "the cruiser drove over the strip")
	assert_eq(unit.damage.wheels, [0.0, 0.0, 0.0, 0.0], "the strip is pulled for police")


func test_roadblock_spans_the_road():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -300.0)], [[0, 1]])
	_dispatch(graph)
	var block: Roadblock = load(Roadblock.SCENE).instantiate()
	add_child_autofree(block)
	# The search is to the south (node 0), so the spikes go on that side.
	block.place(graph, 0, graph.nodes[0], true)
	await _seconds(1.0)
	assert_almost_eq(block.global_position.z, -150.0, 0.01, "it stands in the middle of the road's length")
	var cars := block.cars()
	assert_eq(cars.size(), 2, "two cruisers span a 9 m street")
	var spanned := 0.0
	for car in cars:
		assert_true(car.parked)
		assert_lt(absf(car.global_basis.z.dot(Vector3.FORWARD)), 0.1, "each stands across the road")
		spanned += car.spec.length
	assert_gt(spanned - Roadblock.OVERLAP * (cars.size() - 1), STREET_WIDTH - 1.0, "lapping each other, they leave no way through")
	assert_not_null(block.spikes(), "with a spike strip")
	assert_gt(block.spikes().global_position.z, block.global_position.z, "on the side the search is on")

	# A car driven at it at 12 m/s (43 km/h) from the search side loses its tyres and is stopped by the
	# cruisers.
	var car := _plain_car(Vector3(0.0, 0.0, -60.0), Vector3.FORWARD)
	each_tick = func() -> void: car.set_input(clampf((12.0 - car.linear_velocity.length()) * 0.5, 0.0, 1.0), 0.0, 0.0, false)
	await _seconds(14.0)
	assert_gt(car.global_position.z, -150.0, "the car did not get through")
	assert_true(car.damage.flat[FL] and car.damage.flat[FR], "and ran over the spikes on the way")

	var plain: Roadblock = load(Roadblock.SCENE).instantiate()
	add_child_autofree(plain)
	plain.place(graph, 0, graph.nodes[0], false)
	assert_null(plain.spikes(), "a level without spikes gets none")


# ---- the force ----


func _force(graph: RoadGraph, preset: String) -> PoliceForce:
	var district := DistrictGen.District.new()
	district.graph = graph
	var force: PoliceForce = load(PoliceForce.SCENE).instantiate()
	add_child_autofree(force)
	force.setup(district, clock, rng, heat, HabitMemory.new(), sight, preset)
	# The force ticks its own dispatcher.
	dispatcher = null
	return force


func test_force_fields_the_units_the_level_calls_for():
	var graph := _grid(4, 150.0)
	var force := _force(graph, "High")
	await _seconds(2.0)
	assert_eq(force.units().size(), 3, "level 1: three patrol cars on the street before anything happens")
	for unit in force.units():
		assert_eq(unit.mode(), &"patrol")

	# Seen doing something, with the district hot enough for level 2.
	force.heat.add(HARBOR, &"killed")
	force.heat.add(HARBOR, &"killed")
	force.dispatcher.report_sighting(graph.nodes[5], {})
	await _seconds(2.0)
	assert_eq(force.dispatcher.level(), 2)
	assert_eq(force.units().size(), 6, "level 2 brings three more")
	var ids := {}
	for unit in force.units():
		ids[unit.unit_id] = true
		assert_ne(unit.mode(), &"patrol", "unit %d has its orders" % unit.unit_id)
	assert_eq(ids.size(), 6, "each with its own number")

	# Lost: after the search, the extra units are stood down again.
	await _seconds(Dispatcher.LOSE_TIME_L2 + 3.0)
	assert_eq(force.dispatcher.state(), &"gave_up")
	assert_eq(force.units().size(), 3, "back to the patrols")


func test_force_low_preset_fields_fewer_units():
	var force := _force(_grid(4, 150.0), "Low")
	await _seconds(2.0)
	assert_eq(force.units().size(), 2)


func test_force_sets_roadblocks_on_the_dispatchers_edges():
	var graph := _grid(4, 150.0)
	var force := _force(graph, "High")
	force.heat.add(HARBOR, &"killed")
	force.heat.add(HARBOR, &"killed")
	force.dispatcher.report_sighting(graph.nodes[5], {})
	# Sight is lost after 2 s, and the cordon goes out.
	await _seconds(4.0)
	assert_eq(force.dispatcher.state(), &"search")
	var edges := force.dispatcher.roadblock_edges()
	assert_gt(edges.size(), 0)
	var blocked := {}
	for block in force.roadblocks():
		blocked[block.edge] = true
		assert_true(edges.has(block.edge), "a roadblock stands on edge %d, one of the ways out" % block.edge)
		assert_not_null(block.spikes(), "level 2 has spikes")
	assert_eq(blocked.size(), mini(edges.size(), PoliceForce.MAX_ROADBLOCKS["High"]))
	for unit in force.units():
		for edge: int in blocked:
			assert_false(unit.can_drive(edge), "units route round their own roadblocks")

	await _seconds(Dispatcher.LOSE_TIME_L2)
	assert_eq(force.dispatcher.state(), &"gave_up")
	assert_eq(force.roadblocks().size(), 0, "stood down, the roadblocks are lifted")


func test_force_marks_the_target_wanted_when_a_unit_sees_it_crash():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	var force := _force(graph, "Low")
	await _seconds(1.0)
	var unit := force.units()[0]
	# The player's car stands at the roadside ahead of a patrol car, then drives off the road into a wall.
	var right := unit.global_basis.x
	var ahead := unit.global_position - unit.global_basis.z * 70.0 + right * 5.0
	# On the road, however the patrol car's nose is pitched as it pulls away: a car dropped from above
	# lands hard enough to count as a crash.
	ahead.y = 0.0
	var car := _plain_car(ahead, right)
	_wall(ahead + right * 20.0, Vector3(6.0, 3.0, 6.0))
	force.set_target(car, {"model": "saloon"})
	await _seconds(1.0)
	assert_eq(force.dispatcher.state(), &"idle", "a car driving by is nobody's business")
	var heat_before := force.heat.get_heat(HARBOR)
	car.set_input(1.0, 0.0, 0.0, false)
	await _until(func() -> bool: return force.dispatcher.state() == &"pursuit", 8.0)
	assert_eq(force.dispatcher.state(), &"pursuit", "the patrol saw the crash and called it in")
	assert_gt(force.heat.get_heat(HARBOR), heat_before, "and the district is hotter for it")


# ---- getting away, and not ----


func _watched_car(ahead: float) -> Array:
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	_dispatch(graph)
	var unit := _unit(graph, 0, 1, 20.0, 0)
	unit.parked = true
	var car := _plain_car(unit.global_position + Vector3(0.0, 0.0, -ahead), Vector3.FORWARD)
	unit.target = car
	unit.target_desc = {"wanted": true}
	return [unit, car]


func _roof_over(at: Vector3) -> void:
	var batch := BuildingKit.Batch.new()
	batch.add_solid("concrete", at + Vector3.UP * 5.0, Vector3(12.0, 0.5, 12.0))
	var body := batch.build_body(1 | Sight.SIGHT_BLOCKERS_MASK)
	add_child_autofree(body)


func test_a_car_standing_under_a_roof_is_only_made_out_from_near():
	var far := _watched_car(40.0)
	_roof_over(far[1].global_position)
	await _seconds(0.5)
	assert_false(far[0].sees_target(), "40 m off, still, under a roof")
	far[1].linear_velocity = Vector3.FORWARD * 4.0
	await _ticks(2)
	assert_true(far[0].sees_target(), "moving, it is seen")


func test_a_car_standing_under_a_roof_is_seen_from_close_by():
	var near := _watched_car(24.0)
	_roof_over(near[1].global_position)
	await _seconds(0.5)
	assert_true(near[0].sees_target())


func test_in_a_search_a_car_at_the_pace_of_traffic_passes_for_traffic():
	var far := _watched_car(70.0)
	var unit: PoliceUnit = far[0]
	var car: Car = far[1]
	await _ticks(2)
	assert_eq(dispatcher.state(), &"pursuit", "wanted, and seen at 70 m")
	# Something in the way until it is a search.
	unit.sight = null
	await _seconds(Dispatcher.LOST_SIGHT_TIME + 0.5)
	assert_eq(dispatcher.state(), &"search")
	unit.sight = sight
	car.linear_velocity = Vector3.FORWARD * 10.0
	await _ticks(2)
	assert_false(unit.sees_target(), "36 km/h: one car among others")
	car.linear_velocity = Vector3.FORWARD * 20.0
	await _ticks(2)
	assert_true(unit.sees_target(), "72 km/h: that is them")


func test_a_car_changed_into_unseen_is_nobodys_business_until_it_does_something():
	var pair := _watched_car(40.0)
	pair[0].target_desc = {"clean": true}
	dispatcher.report_sighting(Vector3(900.0, 0.0, 0.0), {})
	await _seconds(0.5)
	assert_true(pair[0].sees_target())
	assert_eq(dispatcher.last_known_pos(), Vector3(900.0, 0.0, 0.0), "seen, and not reported")
	pair[0].target_desc["wanted"] = true
	await _ticks(3)
	assert_lt(_flat_distance(dispatcher.last_known_pos(), pair[1].global_position), 2.0)


func test_two_cruisers_nose_to_nose_after_a_search_get_out_of_each_others_way():
	var graph := _grid(3, 100.0)
	_dispatch(graph)
	# One is half way round in the road, across the other's lane, as a search called off can leave it.
	var one := _unit(graph, 4, 3, 50.0, 0)
	var other := _unit(graph, 3, 4, 50.0, 1)
	other.global_transform = Transform3D(Basis.looking_at(Vector3(0.4, 0.0, -0.9)), one.global_position + Vector3(-7.3, 0.0, 0.4))
	var at := one.global_position
	await _seconds(45.0)
	assert_eq(one.mode(), &"patrol")
	assert_gt(_flat_distance(one.global_position, at), 15.0, "one has gone on")
	assert_gt(_flat_distance(other.global_position, at), 15.0, "and so has the other")


func test_a_cruiser_left_half_way_round_against_a_wall_finishes_its_turn():
	var graph := _grid(3, 100.0)
	_dispatch(graph)
	var unit := _unit(graph, 3, 4, 50.0, 0)
	# As a search called off left one: across the other lane, its back to its own, its nose at the houses.
	var middle := graph.nodes[3].lerp(graph.nodes[4], 0.5)
	_wall(middle + Vector3(0.0, 2.0, -6.0), Vector3(90.0, 4.0, 1.0))
	unit.global_transform = Transform3D(Basis.looking_at(Vector3(0.3, 0.0, -1.0)), middle + Vector3(0.0, 0.05, -2.1))
	var at := unit.global_position
	await _seconds(45.0)
	assert_eq(unit.mode(), &"patrol")
	assert_gt(_flat_distance(unit.global_position, at), 15.0)


func test_a_cruiser_on_patrol_waits_in_a_queue():
	var graph := _grid(3, 100.0)
	_dispatch(graph)
	var unit := _unit(graph, 3, 4, 40.0, 0)
	_plain_car(unit.global_position - unit.global_basis.z * 9.0, -unit.global_basis.z).set_input(0.0, 1.0, 0.0, true)
	await _seconds(4.0)
	var at := unit.global_position
	await _seconds(12.0)
	assert_lt(_flat_distance(unit.global_position, at), 1.0)


func test_someone_nobody_saw_is_only_picked_out_for_hurrying():
	var pair := _watched_car(40.0)
	pair[0].target_desc = {"unseen": true}
	dispatcher.report_sighting(Vector3(900.0, 0.0, 0.0), {})
	pair[1].linear_velocity = Vector3.FORWARD * 10.0
	await _ticks(3)
	assert_eq(dispatcher.last_known_pos(), Vector3(900.0, 0.0, 0.0), "36 km/h, like anyone")
	pair[1].linear_velocity = Vector3.FORWARD * 22.0
	await _ticks(3)
	assert_lt(_flat_distance(dispatcher.last_known_pos(), pair[1].global_position), 3.0, "79 km/h, away from a robbery")
	assert_false(pair[0].target_desc.has("unseen"), "and they know the car now")


func test_no_more_than_three_chase_at_once():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	_dispatch(graph)
	var car := _plain_car(Vector3(0.0, 0.0, -105.0), Vector3.FORWARD)
	for id in 5:
		var unit := _unit(graph, 0, 1, 20.0 + 16.0 * id, id)
		unit.target = car
		unit.target_desc = {"wanted": true}
	each_tick = func() -> void: car.linear_velocity = Vector3.FORWARD * 6.0
	await _seconds(1.5)
	var chasing := squad.filter(func(unit: PoliceUnit) -> bool: return unit.mode() == &"pursue")
	assert_eq(chasing.size(), PoliceUnit.MAX_CHASERS)
	assert_eq(dispatcher.state(), &"pursuit")


func test_a_target_held_still_beside_a_unit_is_caught_and_one_that_moves_is_not():
	var graph := _streets([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1500.0)], [[0, 1]])
	var force := _force(graph, "Low")
	await _seconds(1.0)
	watch_signals(force)
	var unit := force.units()[0]
	unit.parked = true
	await _seconds(3.0)
	var car := _plain_car(unit.global_position - unit.global_basis.z * 9.0, unit.global_basis.x)
	force.set_target(car, {"wanted": true})
	await _seconds(PoliceForce.ARREST_SECONDS - 1.0)
	assert_signal_not_emitted(force, "caught")
	assert_gt(force.held_share(), 0.5)
	car.linear_velocity = Vector3.UP.cross(unit.global_basis.z) * 3.0
	await _ticks(2)
	assert_eq(force.held_share(), 0.0, "moving again")
	car.linear_velocity = Vector3.ZERO
	await _seconds(PoliceForce.ARREST_SECONDS + 0.5)
	assert_signal_emit_count(force, "caught", 1)
