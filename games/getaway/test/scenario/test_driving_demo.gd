extends GutTest
## The driving demo's three takes, driven by their own pilots in the game itself: the real Harbor, its kerbs,
## the rain on the road. The streets are empty here, so that the run is the same every time; what the pilot
## does about traffic is in test_street_pilot, and the recording's own log says whether the filmed run, with
## traffic, touched anything.
##
## Waits are counted in physics ticks of 1/60 s and run faster than real time.

const TICKS_PER_SECOND := 60
const STEP := 1.0 / TICKS_PER_SECOND
const SPEED_UP := 10

var game: Game
var demo: DemoDriver.Demo
var car: Car
var crashes: Array[String] = []

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int


func before_all():
	_saved_time_scale = Engine.time_scale
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_max_steps = Engine.max_physics_steps_per_frame
	Engine.time_scale = SPEED_UP
	Engine.physics_ticks_per_second = TICKS_PER_SECOND * SPEED_UP
	Engine.max_physics_steps_per_frame = SPEED_UP * 4
	game = load("res://scenes/main.tscn").instantiate()
	# The navigation mesh takes most of the build time and nothing here walks on it.
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	game.traffic_enabled = false
	game.police_enabled = false
	add_child(game)
	# As DemoDriver does.
	game.player.drive_on_spec()
	demo = DemoDriver.build("driving", game.harbor.district)
	car = game.player.car
	car.crashed.connect(func(impulse: float, other: Node) -> void:
		crashes.append("%s, impulse %.0f, at %.0f km/h" % [other.get_path() if is_instance_valid(other) else "something", impulse, car.speed_kmh()]))
	await wait_physics_frames(60)


func after_all():
	game.free()
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


func before_each():
	crashes.clear()


## How far outside the two roads of `turn` the car's body reaches, in metres: 0 when all of it is between the
## kerbs of the road in (`first` wide) or the road out (`second` wide).
func _outside_road(turn: HandbrakeTurn, first: float, second: float) -> float:
	var worst := 0.0
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			var corner := car.to_global(Vector3(x * car.spec.width, 0.0, z * car.spec.length)) - turn.centre
			var along := corner.dot(turn.way_in)
			var across := corner.dot(turn.way_out)
			var off_first := maxf(absf(across) - first * 0.5, maxf(along - second * 0.5, 0.0))
			var off_second := maxf(absf(along) - second * 0.5, maxf(-first * 0.5 - across, 0.0))
			worst = maxf(worst, minf(off_first, off_second))
	return worst


## Puts the car where a cut of the demo puts it, moving, as the demo driver does.
func _cut_to(cut: Dictionary) -> StreetPilot:
	car.teleport(cut.car)
	car.linear_velocity = -(cut.car as Transform3D).basis.z * float(cut.kmh) / 3.6
	return cut.pilot


## Drives `pilot` for up to `seconds`, or until `until` says to stop, calling `each_tick` after every tick.
func _drive(pilot: StreetPilot, seconds: float, each_tick: Callable, until: Callable) -> void:
	for tick in int(seconds * TICKS_PER_SECOND):
		pilot.drive(car, STEP).apply_to(car)
		await get_tree().physics_frame
		each_tick.call()
		if until.call():
			return


func _rear_tyres_smoke() -> bool:
	var smoke: TyreSmoke = car.get_node("TyreSmoke")
	return smoke.is_smoking(2) or smoke.is_smoking(3)


func test_take_one_leaves_the_alley_turns_onto_the_avenue_and_goes_through_the_tunnel():
	var pilot := demo.pilot as StreetPilot
	var turn := pilot.steps[1].handbrake
	var tunnel: Rect2 = game.harbor.district.features.tunnel.rect
	assert_true(car.surface_wet, "the road is wet, as in the game")
	var seen := {"outside": 0.0, "slid": 0, "smoked": 0, "top_before_turn": 0.0, "in_tunnel": 0.0, "on_street_at": -1.0, "ticks": 0}
	await _drive(pilot, 40.0, func() -> void:
		seen.ticks += 1
		if pilot.step_index() == 1 and seen.on_street_at < 0.0:
			seen.on_street_at = seen.ticks * STEP
		if pilot.step_index() == 1:
			if turn.phase == HandbrakeTurn.Phase.APPROACH:
				seen.top_before_turn = maxf(seen.top_before_turn, car.speed_kmh())
			else:
				seen.outside = maxf(seen.outside, _outside_road(turn, DistrictGen.STREET_WIDTH, DistrictGen.AVENUE_WIDTH))
			if turn.phase == HandbrakeTurn.Phase.SLIDE or turn.phase == HandbrakeTurn.Phase.POWER:
				seen.slid += 1
				if _rear_tyres_smoke():
					seen.smoked += 1
		if tunnel.has_point(Vector2(car.global_position.x, car.global_position.z)):
			seen.in_tunnel = maxf(seen.in_tunnel, car.speed_kmh()),
		func() -> bool: return car.global_position.z > tunnel.end.y + 5.0)
	gut.p("take 1: on the street after %.1f s, %.0f km/h before the turn, furthest outside the kerbs %.2f m, smoking for %d of %d ticks of the slide, %.0f km/h in the tunnel, out of it after %.1f s" % [
		seen.on_street_at, seen.top_before_turn, seen.outside, seen.smoked, seen.slid, seen.in_tunnel, seen.ticks * STEP,
	])
	assert_gt(car.global_position.z, tunnel.end.y, "the car came out of the far end of the tunnel")
	assert_eq(crashes, [] as Array[String], "and touched nothing on the way")
	assert_between(float(seen.on_street_at), 0.5, 8.0, "it is out of the alley and on the street in a few seconds")
	assert_gt(float(seen.top_before_turn), 130.0, "flat out along the street")
	assert_eq(seen.outside, 0.0, "every corner of the car stays between the kerbs through the handbrake turn")
	assert_gt(float(seen.smoked) / maxf(seen.slid, 1.0), 0.6, "the rear tyres smoke through most of the slide")
	assert_gt(float(seen.in_tunnel), 190.0, "and it is through the tunnel at speed")


func test_take_two_passes_200_on_the_elevated_road():
	var pilot := _cut_to(demo.cuts[0])
	var run := pilot.steps[0]
	var seen := {"top": 0.0, "lowest": INF, "widest": 0.0}
	await _drive(pilot, demo.cuts[1].t - demo.cuts[0].t, func() -> void:
		seen.top = maxf(seen.top, car.speed_kmh())
		seen.lowest = minf(seen.lowest, car.global_position.y)
		seen.widest = maxf(seen.widest, absf((car.global_position - run.from).dot(run.along.cross(Vector3.UP)))),
		func() -> bool: return false)
	gut.p("take 2: top speed %.0f km/h, lowest %.2f m, furthest from the deck's middle %.2f m" % [seen.top, seen.lowest, seen.widest])
	assert_eq(crashes, [] as Array[String], "it touches neither barrier")
	assert_gt(float(seen.top), 200.0)
	assert_gt(float(seen.lowest), DistrictGen.DECK_HEIGHT - 0.5, "it is on the deck for the whole take")
	assert_lt(float(seen.widest), Harbor.DECK_WIDTH * 0.5 - car.spec.width * 0.5, "between the barriers")


func test_take_three_turns_onto_the_avenue_and_stops_at_the_narrow_alley():
	var pilot := _cut_to(demo.cuts[1])
	var turn := pilot.steps[0].handbrake
	var halt := pilot.steps[1]
	var stop := halt.from + halt.along * halt.length + halt.along.cross(Vector3.UP) * halt.side
	var seen := {"outside": 0.0, "slid": 0, "smoked": 0, "slowest_in_turn": INF}
	await _drive(pilot, 14.0, func() -> void:
		if pilot.step_index() == 0 and turn.phase != HandbrakeTurn.Phase.APPROACH:
			seen.outside = maxf(seen.outside, _outside_road(turn, DistrictGen.STREET_WIDTH, DistrictGen.AVENUE_WIDTH))
			seen.slowest_in_turn = minf(seen.slowest_in_turn, car.speed_kmh())
			if turn.phase == HandbrakeTurn.Phase.SLIDE or turn.phase == HandbrakeTurn.Phase.POWER:
				seen.slid += 1
				if _rear_tyres_smoke():
					seen.smoked += 1,
		func() -> bool: return pilot.step_index() == 1 and car.speed_kmh() < 0.5)
	var off := Vector2(car.global_position.x - stop.x, car.global_position.z - stop.z).length()
	gut.p("take 3: in at %.0f km/h, slowest %.0f, furthest outside the kerbs %.2f m, smoking for %d of %d ticks of the slide, stopped %.2f m from the mark" % [
		turn.entry_kmh, seen.slowest_in_turn, seen.outside, seen.smoked, seen.slid, off,
	])
	assert_eq(crashes, [] as Array[String], "it touches nothing")
	assert_eq(seen.outside, 0.0, "every corner of the car stays between the kerbs through the handbrake turn")
	assert_gt(float(seen.slowest_in_turn), 30.0, "it keeps moving through the turn")
	assert_gt(float(seen.smoked) / maxf(seen.slid, 1.0), 0.6, "the rear tyres smoke through most of the slide")
	assert_lt(car.speed_kmh(), 0.5, "it has stopped")
	assert_lt(off, 2.0, "at the mouth of the narrow alley")
