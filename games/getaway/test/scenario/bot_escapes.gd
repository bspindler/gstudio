extends GutTest
## A tuning tool, not a pass/fail test: seeded bot escapes from the dock office through the real Harbor
## district, with the police force and traffic running, written to build/tuning/escapes.csv.
##
## It is left out of the default test run by its file name. Run it with:
##     tools/test.sh -gprefix=bot_
## In the environment, for a quick look: ESCAPE_RUNS sets the runs per route (default 20), ESCAPE_FIRST the
## number of the first (default 0), ESCAPE_ONLY names the one route to run, ESCAPE_OUT the file to write, and
## ESCAPE_TRACE prints where each run stands every two seconds.
##
## Each run: the job at the dock office goes loud, so dispatch knows where the car is at once. The bot drives
## one of four escapes:
##   tunnel   to the tunnel, and stops under its roof
##   garage   into the parking garage, and stops inside
##   alley    through the narrow alley no cruiser fits down, and keeps driving
##   traffic  drives off at the pace of traffic, obeying the lights
## Runs alternate between a cold district (level 1) and one at heat 55 (level 2: roadblocks and spikes).
##
## Columns: route, seed, start_heat, seconds_to_lose (from the alarm to the police giving up; empty when they
## never did), caught (the car stood still in a unit's sight for CAUGHT_SECONDS, or was wrecked), units_active (the
## most units on the street at once), heat (the district's heat at the end), level, flat_tyres.

const HARBOR := "harbor"
const HARBOR_SCENE := "res://scenes/harbor.tscn"
const SALOON := "res://scenes/car_saloon.tscn"
const OUT_DIR := "res://build/tuning"
const OUT_FILE := "escapes.csv"
const ROUTES: Array[String] = ["tunnel", "garage", "alley", "traffic"]
const DEFAULT_RUNS := 20
const TICKS_PER_SECOND := 60
const STEP := 1.0 / TICKS_PER_SECOND
const SPEED_UP := 20
## The street is given this long to fill with traffic and patrols before the alarm.
const SETTLE_SECONDS := 6.0
## A run is given up as never lost after this long.
const RUN_SECONDS := 240.0
const LEVEL_2_START_HEAT := 55.0
## Caught: standing still in a unit's sight for this long. There is no arrest in the slice; a car that cannot
## get away from a unit that has it in view is as good as taken.
const CAUGHT_SECONDS := 8.0
## Standing still: slower than this, in m/s. A boxed-in car still shuffles.
const CAUGHT_SPEED := 2.0

var _harbor: Harbor
## ESCAPE_TRACE in the environment prints where each run stands every two seconds.
var _trace := OS.has_environment("ESCAPE_TRACE")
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
	_harbor = load(HARBOR_SCENE).instantiate()
	# Nobody is on foot here, and the bake is most of the build time.
	_harbor.bake_navmesh = false
	add_child(_harbor)


func after_all():
	_harbor.free()
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


func test_escapes():
	var runs := DEFAULT_RUNS
	if OS.has_environment("ESCAPE_RUNS"):
		runs = maxi(OS.get_environment("ESCAPE_RUNS").to_int(), 1)
	var first := OS.get_environment("ESCAPE_FIRST").to_int()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := OUT_DIR.path_join(OUT_FILE)
	if OS.has_environment("ESCAPE_OUT"):
		path = OS.get_environment("ESCAPE_OUT")
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "could not write %s" % path)
	if file == null:
		return
	file.store_line("route,seed,start_heat,seconds_to_lose,caught,units_active,heat,level,flat_tyres")
	for route in ROUTES:
		if OS.has_environment("ESCAPE_ONLY") and OS.get_environment("ESCAPE_ONLY") != route:
			continue
		for run in range(first, first + runs):
			var row: Array = await _escape(route, Harbor.HARBOR_SEED + run, LEVEL_2_START_HEAT if run % 2 == 1 else 0.0)
			file.store_line(",".join(row))
			# Keep what is done if the run is stopped early.
			file.flush()
			gut.p("escape %s" % " ".join(row))
	file.close()
	pass_test("wrote %d escapes to %s" % [runs * ROUTES.size(), path])


## One escape. Returns its row of the table, as strings.
func _escape(route: String, seed_value: int, start_heat: float) -> Array:
	var district := _harbor.district
	var graph := district.graph
	var clock := Clock.ManualClock.new()
	var rng := Rng.new(seed_value)
	var heat := HeatState.from_dict({HARBOR: start_heat})
	var world := Node3D.new()
	add_child(world)

	var office: Dictionary = district.features.dock_office
	var spawner := TrafficSpawner.new()
	spawner.setup(district, clock, rng, "High")
	var plan := _plan(route, district, rng, spawner.crossing)
	var nodes: PackedInt32Array = plan.nodes
	var bot: Car = load(SALOON).instantiate()
	var spec := bot.spec
	bot.set_script(EscapeBot)
	bot.spec = spec
	var driver := bot as EscapeBot
	driver.graph = graph
	driver.clock = clock
	driver.rng = rng
	driver.wander = plan.wander
	driver.hurry = plan.hurry
	driver.hide_at = plan.hide_at
	var heading := graph.nodes[office.node].direction_to(graph.nodes[nodes[1]])
	driver.transform = Transform3D(Basis.looking_at(heading), TrafficCar.lane_point(graph, nodes[0], nodes[1], 0, 2.0) + Vector3.UP * 0.1)
	world.add_child(driver)
	# Parked until the alarm.
	driver.set_physics_process(false)
	driver.set_input(0.0, 1.0, 0.0, true)

	spawner.player = driver
	world.add_child(spawner)
	driver.crossing = spawner.crossing

	var force: PoliceForce = load(PoliceForce.SCENE).instantiate()
	world.add_child(force)
	force.setup(district, clock, rng, heat, HabitMemory.new(), Sight.new(clock, world.get_world_3d()), "High", HARBOR, spawner.crossing)
	var desc := {"model": "saloon", "wanted": true}
	force.set_target(driver, desc)

	for tick in roundi(SETTLE_SECONDS * TICKS_PER_SECOND):
		await get_tree().physics_frame
		clock.advance(STEP)

	# The alarm: dispatch is told where the car is, and the bot drives.
	var alarm_at := clock.now()
	force.dispatcher.report_sighting(driver.global_position, desc)
	driver.set_physics_process(true)
	driver.drive(nodes)
	var lost_after := -1.0
	var caught := false
	var held_for := 0.0
	var most_units := 0
	for tick in roundi(RUN_SECONDS * TICKS_PER_SECOND):
		await get_tree().physics_frame
		clock.advance(STEP)
		most_units = maxi(most_units, force.units().size())
		if _trace and tick % (2 * TICKS_PER_SECOND) == 0:
			_trace_line(route, clock.now() - alarm_at, driver, force)
		if force.dispatcher.state() == &"gave_up":
			lost_after = clock.now() - alarm_at
			break
		var held := false
		if driver.linear_velocity.length() < CAUGHT_SPEED:
			for block in force.roadblocks():
				for car in block.cars():
					held = held or _holds(car, driver)
			for unit in force.units():
				held = held or _holds(unit, driver)
		held_for = held_for + STEP if held else 0.0
		if held_for >= CAUGHT_SECONDS or driver.damage.stalled():
			caught = true
			break

	var flat := 0
	for wheel in CarDamage.WHEEL_COUNT:
		flat += int(driver.damage.flat[wheel])
	var row := [
		route, str(seed_value), "%.0f" % start_heat, "%.1f" % lost_after if lost_after >= 0.0 else "", str(caught),
		str(most_units), "%.0f" % heat.get_heat(HARBOR), str(force.dispatcher.level()), str(flat),
	]
	world.free()
	await get_tree().physics_frame
	return row


# One line on where the run stands, for ESCAPE_TRACE.
func _trace_line(route: String, time: float, driver: EscapeBot, force: PoliceForce) -> void:
	var units := ""
	for unit in force.units():
		units += " %d:%s@%.0fm/%.0fkmh%s" % [
			unit.unit_id, unit.mode(), unit.global_position.distance_to(driver.global_position), unit.speed_kmh(),
			"*" if unit.sees_target() else "",
		]
	gut.p("%s t=%.0f bot %.0f km/h at %.0v %s%s | %s L%d blocks %d |%s" % [
		route, time, driver.speed_kmh(), driver.global_position, "hiding " if driver.is_hiding() else "",
		"stuck %.0fs" % driver.seconds_stuck() if driver.seconds_stuck() > 1.0 else "",
		force.dispatcher.state(), force.dispatcher.level(), force.roadblocks().size(), units,
	])


func _holds(unit: PoliceUnit, car: Car) -> bool:
	return unit.sees_target() and is_instance_valid(car)


## The bot's drive for a route: { nodes, hide_at, hurry, wander }.
func _plan(route: String, district: DistrictGen.District, rng: Rng, crossing: CrossingTimer) -> Dictionary:
	var graph := district.graph
	var features := district.features
	var start: int = features.dock_office.node
	var plan := {"nodes": PackedInt32Array(), "hide_at": null, "hurry": true, "wander": false}
	# Not over the rail crossing: its gate may be down by the time the bot gets there.
	var open := func(edge_index: int) -> bool: return edge_index != crossing.edge
	match route:
		"tunnel":
			# In by whichever mouth is nearer by road, and stop in the middle.
			var by_a := graph.path(start, features.tunnel.a, open)
			var by_b := graph.path(start, features.tunnel.b, open)
			if by_a.size() <= by_b.size():
				by_a.append(features.tunnel.b)
				plan.nodes = by_a
			else:
				by_b.append(features.tunnel.a)
				plan.nodes = by_b
			plan.hide_at = features.tunnel.position
		"garage":
			plan.nodes = graph.path(start, features.garage.node, open)
			plan.hide_at = features.garage.position
		"alley":
			# To the alley's nearer mouth, through it, and on: after the alley the bot goes where the road takes it.
			var mouths := [features.narrow_alley.a, features.narrow_alley.b]
			if graph.path(start, mouths[1]).size() < graph.path(start, mouths[0]).size():
				mouths.reverse()
			var not_the_alley := func(edge_index: int) -> bool: return edge_index != features.narrow_alley.edge and open.call(edge_index)
			plan.nodes = graph.path(start, mouths[0], not_the_alley)
			plan.nodes.append(mouths[1])
			plan.wander = true
		"traffic":
			# Any road away from the office, then wherever traffic goes.
			var ways := graph.neighbours(start)
			plan.nodes = PackedInt32Array([start, ways[rng.randi_range(0, ways.size() - 1)]])
			plan.hurry = false
			plan.wander = true
	return plan
