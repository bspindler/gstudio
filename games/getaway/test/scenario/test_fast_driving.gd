extends GutTest
## Scenario tests for chase driving: how fast the cars are, and how they take a junction and hold a slide.
##
## The cars drive on a flat plane. The junction is two roads that cross at the origin, drawn on the plane
## only as numbers: the car comes north (-Z) up the first and leaves east (+X) along the second, and "inside
## the road" means every corner of its body is between the kerbs of one road or the other. The roads are the
## district's own widths: the avenue (DistrictGen.AVENUE_WIDTH) and a street (DistrictGen.STREET_WIDTH).
## Each driver here is a rule a player could follow, written out, and reads only what a player sees: where
## the car is, where it points and where it is going. The handbrake turn's driver is HandbrakeTurn, which
## also drives the fast_drive demo.
##
## Waits are counted in physics ticks of 1/60 s and run faster than real time, as in test_car_physics.

const SALOON := "res://scenes/car_saloon.tscn"
const VAN := "res://scenes/car_van.tscn"
const CRUISER_SPEC := "res://data/cars/cruiser.tres"
const TICKS_PER_SECOND := 60
const SPEED_UP := 10
const KMH := 1.0 / 3.6
## The street, kerb to kerb.
const ROAD := DistrictGen.STREET_WIDTH
const AVENUE := DistrictGen.AVENUE_WIDTH
## The longest straight in the district, in metres: the avenue from the north edge to the quay.
const LONG_STRAIGHT_M := 770.0
## How close to the kerb the drivers put the middle of the car.
const KERB_ROOM := 1.2
## The handbrake turns start this far before the turn-in point, at a speed the driver has to brake from.
const APPROACH_M := 30.0

## The widths of the road into the junction and the road out of it.
var _first := AVENUE
var _second := ROAD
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
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000.0, 2.0, 6000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## A car at rest on its wheels at `at`, facing -Z.
func _settled(car: Car, at: Vector3, wet: bool) -> Car:
	car.position = at
	car.surface_wet = wet
	add_child_autofree(car)
	await _ticks(TICKS_PER_SECOND)
	return car


func _saloon(at: Vector3, wet: bool) -> Car:
	return await _settled(load(SALOON).instantiate(), at, wet)


func _van(at: Vector3, wet: bool) -> Car:
	return await _settled(load(VAN).instantiate(), at, wet)


## A plain car with the cruiser's spec: what a police unit has to drive with.
func _cruiser(at: Vector3, wet: bool) -> Car:
	var car := Car.new()
	car.spec = load(CRUISER_SPEC)
	return await _settled(car, at, wet)


func _set_forward_speed(car: Car, kmh: float) -> void:
	car.linear_velocity = -car.global_basis.z * kmh * KMH


## Degrees between where the nose points and where the car is going, positive when the nose points to the
## right of its travel: the tail is out in a right turn.
func _drift_deg(car: Car) -> float:
	return -rad_to_deg(DriveInput.slide_angle(car.global_basis, car.linear_velocity))


## A flat-out run from rest along -Z: { to_100: seconds to 100 km/h, top: the fastest it went in km/h within
## `metres`, top_at: where it first went `top_wanted` km/h, in metres (-1 if never) }.
func _flat_out(car: Car, metres: float, top_wanted: float) -> Dictionary:
	var start := car.global_position
	var run := {"to_100": -1.0, "top": 0.0, "top_at": -1.0}
	car.set_input(1.0, 0.0, 0.0, false)
	for tick in 60 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		var gone := start.distance_to(car.global_position)
		if gone > metres:
			break
		var kmh := car.speed_kmh()
		if run.to_100 < 0.0 and kmh >= 100.0:
			run.to_100 = float(tick + 1) / TICKS_PER_SECOND
		if run.top_at < 0.0 and kmh >= top_wanted:
			run.top_at = gone
		run.top = maxf(run.top, kmh)
	return run


# ---- the junction ----


## How far outside the two streets the car's body reaches, in metres: 0 when all of it is on the road.
func _outside_road(car: Car) -> float:
	var worst := 0.0
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			var corner := car.to_global(Vector3(x * car.spec.width, 0.0, z * car.spec.length))
			# The street it comes up runs south from the junction; the one it leaves by runs east from it.
			var off_first := maxf(absf(corner.x) - _first * 0.5, maxf(-_second * 0.5 - corner.z, 0.0))
			var off_second := maxf(absf(corner.z) - _second * 0.5, maxf(-_first * 0.5 - corner.x, 0.0))
			worst = maxf(worst, minf(off_first, off_second))
	return worst


## The share of full lock that steers the car round to `point`, for a car that is not sliding.
func _steer_at(car: Car, point: Vector3) -> float:
	var to := car.to_local(point)
	var reach := maxf(Vector2(to.x, to.z).length(), 0.1)
	var wheelbase := car.spec.length * Car.WHEELBASE_SHARE
	var angle := atan(2.0 * wheelbase * to.x / (reach * reach))
	return clampf(angle / car.steer_lock(car.linear_velocity.length()), -1.0, 1.0)


## The line round the corner that a driver who does not slide takes: up the left of the first street, round
## the widest arc that fits, and out along the left of the second. Points 0.5 m apart.
func _grip_line() -> PackedVector3Array:
	var from_corner := (ROAD - 2.0 * KERB_ROOM) / (sqrt(2.0) - 1.0)
	var radius := ROAD - KERB_ROOM + from_corner
	var middle := Vector3(ROAD * 0.5 + from_corner, 0.0, ROAD * 0.5 + from_corner)
	var line := PackedVector3Array()
	var z := 80.0
	while z > middle.z:
		line.append(Vector3(middle.x - radius, 0.0, z))
		z -= 0.5
	var steps := ceili(radius * PI * 0.5 / 0.5)
	for i in steps + 1:
		var angle := PI * 0.5 * i / steps
		line.append(middle + Vector3(-cos(angle), 0.0, -sin(angle)) * radius)
	for i in range(1, 160):
		line.append(Vector3(middle.x + i * 0.5, 0.0, middle.z - radius))
	return line


## The saloon taking the junction on grip at `kmh`: { outside: the furthest it left the road, in metres,
## drift: its largest slide in degrees, slowest: in km/h, through: whether it came out along the second street }.
func _grip_turn(wet: bool, kmh: float) -> Dictionary:
	var line := _grip_line()
	var car := await _saloon(Vector3(line[0].x, 0.0, 60.0), wet)
	_set_forward_speed(car, kmh)
	var run := {"outside": 0.0, "drift": 0.0, "slowest": kmh, "through": false}
	var nearest := 0
	for tick in 12 * TICKS_PER_SECOND:
		while nearest < line.size() - 1 and car.global_position.distance_to(line[nearest + 1]) <= car.global_position.distance_to(line[nearest]):
			nearest += 1
		# Look 7 m up the line and steer for that point; hold the speed with the throttle.
		var aim := line[mini(nearest + 14, line.size() - 1)]
		var throttle := clampf((kmh - car.speed_kmh()) * 0.3 + 0.2, 0.0, 1.0)
		car.set_input(throttle, 0.0, _steer_at(car, aim), false)
		await get_tree().physics_frame
		run.outside = maxf(run.outside, _outside_road(car))
		run.drift = maxf(run.drift, absf(_drift_deg(car)))
		run.slowest = minf(run.slowest, car.speed_kmh())
		if car.global_position.x > 30.0:
			run.through = true
			break
	car.free()
	return run


## The saloon taking the junction with a handbrake turn (see HandbrakeTurn), braking to `kmh` by the turn-in
## point: { entry: its speed there in km/h, outside: the furthest its body left the road, in metres, at:
## where that was, exit: its speed in km/h 10 m down the second road (0 if it never got there), drift: its
## largest slide in degrees, slowest: in km/h }. The run goes on 40 m down the second road, so a car that
## leaves the junction on the road and then runs wide is caught.
func _handbrake_turn(wet: bool, kmh: float, turn_in: float) -> Dictionary:
	var turn := HandbrakeTurn.new(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT)
	turn.entry_kmh = kmh
	turn.turn_in = turn_in
	turn.outside = _first * 0.5 - KERB_ROOM
	var car := await _saloon(Vector3(-turn.outside, 0.0, turn_in + APPROACH_M), wet)
	# Fast enough that the driver has to brake all the way to the turn-in point.
	var entry := kmh * KMH
	_set_forward_speed(car, sqrt(entry * entry + 2.0 * (HandbrakeTurn.BRAKE_DECEL + 0.5) * APPROACH_M) / KMH)
	var run := {"outside": 0.0, "exit": 0.0, "drift": 0.0, "slowest": kmh, "at": "", "entry": 0.0}
	for tick in 12 * TICKS_PER_SECOND:
		var before := turn.phase
		turn.drive(car, 1.0 / TICKS_PER_SECOND).apply_to(car)
		if before == HandbrakeTurn.Phase.APPROACH and turn.phase != before:
			run.entry = car.speed_kmh()
		await get_tree().physics_frame
		if _outside_road(car) > run.outside:
			run.at = "%.0f,%.0f" % [car.global_position.x, car.global_position.z]
		run.outside = maxf(run.outside, _outside_road(car))
		run.drift = maxf(run.drift, absf(_drift_deg(car)))
		run.slowest = minf(run.slowest, car.speed_kmh())
		if run.exit == 0.0 and turn.gone_out(car) >= _first * 0.5 + 10.0:
			run.exit = car.speed_kmh()
		if turn.gone_out(car) >= _first * 0.5 + 40.0:
			break
	car.free()
	return run


## A held power slide to the right on open ground: a handbrake entry from 90 km/h, then the driver steers to
## hold `wanted` degrees of slide and feeds the throttle to hold 80 km/h. After `hold` seconds they lift off
## and let go of the wheel. { held: the longest unbroken time, in seconds, with the slide between 25 and 40
## degrees and the speed above 70 km/h, largest: the largest slide in degrees, after_lift: the largest slide
## from two seconds after lifting, lift_largest: the largest after the lift }.
func _power_slide(wet: bool, wanted: float, hold: float) -> Dictionary:
	var car := await _saloon(Vector3.ZERO, wet)
	_set_forward_speed(car, 90.0)
	var run := {"held": 0.0, "largest": 0.0, "after_lift": 0.0, "lift_largest": 0.0}
	var entered := false
	var held_for := 0.0
	var last_drift := 0.0
	var lift_tick := roundi(hold * TICKS_PER_SECOND)
	for tick in lift_tick + 4 * TICKS_PER_SECOND:
		var drift := _drift_deg(car)
		var growth := (drift - last_drift) * TICKS_PER_SECOND
		last_drift = drift
		if tick >= lift_tick:
			car.set_input(0.0, 0.0, 0.0, false)
		elif not entered:
			car.set_input(0.0, 0.0, 1.0, true)
			entered = drift >= 12.0
		else:
			var throttle := clampf(0.7 + (82.0 - car.speed_kmh()) * 0.06 + (wanted - drift) / 25.0, 0.0, 1.0)
			car.set_input(throttle, 0.0, clampf((wanted - drift) / 15.0 - growth / 60.0, -1.0, 1.0), false)
		await get_tree().physics_frame
		drift = _drift_deg(car)
		if tick < lift_tick:
			held_for = held_for + 1.0 / TICKS_PER_SECOND if drift >= 25.0 and drift <= 40.0 and car.speed_kmh() >= 70.0 else 0.0
			run.held = maxf(run.held, held_for)
			run.largest = maxf(run.largest, absf(drift))
		else:
			run.lift_largest = maxf(run.lift_largest, absf(drift))
			if tick >= lift_tick + 2 * TICKS_PER_SECOND:
				run.after_lift = maxf(run.after_lift, absf(drift))
	car.free()
	return run


## The saloon at 200 km/h, flat out, given `steer` for `seconds` and then nothing; with `keys` the steering goes
## through DriveInput as a key press. { largest: the largest slide in degrees, settled: the largest from two
## seconds after letting go, turned: how far its travel turned, in degrees }.
func _steer_at_200(wet: bool, steer: float, seconds: float, keys: bool) -> Dictionary:
	var car := await _saloon(Vector3.ZERO, wet)
	_set_forward_speed(car, 200.0)
	var run := {"largest": 0.0, "settled": 0.0, "turned": 0.0}
	var ticks := roundi(seconds * TICKS_PER_SECOND)
	for tick in ticks + 4 * TICKS_PER_SECOND:
		var asked := steer if tick < ticks else 0.0
		if keys:
			DriveInput.command(1.0, 0.0, asked, false, true, car.global_basis, car.linear_velocity).apply_to(car)
		else:
			car.set_input(1.0, 0.0, asked, false)
		await get_tree().physics_frame
		var drift := absf(_drift_deg(car))
		run.largest = maxf(run.largest, drift)
		if tick >= ticks + 2 * TICKS_PER_SECOND:
			run.settled = maxf(run.settled, drift)
	run.turned = absf(rad_to_deg(atan2(car.linear_velocity.x, -car.linear_velocity.z)))
	car.free()
	return run


func test_saloon_reaches_100_kmh_within_5_s_and_220_on_the_long_straight():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var run := await _flat_out(await _saloon(Vector3.ZERO, wet), LONG_STRAIGHT_M, 220.0)
		gut.p("saloon, %s: 0-100 km/h in %.2f s, 220 km/h after %.0f m, %.0f km/h after %.0f m" % [road, run.to_100, run.top_at, run.top, LONG_STRAIGHT_M])
		assert_between(run.to_100, 0.0, 5.8 if wet else 5.0, road + ": 0-100 km/h")
		assert_gt(run.top_at, 0.0, road + ": it reaches 220 km/h within the long straight")


func test_van_reaches_100_kmh_within_8_s_and_165_on_the_long_straight():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var run := await _flat_out(await _van(Vector3.ZERO, wet), LONG_STRAIGHT_M, 165.0)
		gut.p("van, %s: 0-100 km/h in %.2f s, 165 km/h after %.0f m, %.0f km/h after %.0f m" % [road, run.to_100, run.top_at, run.top, LONG_STRAIGHT_M])
		assert_between(run.to_100, 0.0, 8.0, road + ": 0-100 km/h")
		assert_gt(run.top_at, 0.0, road + ": it reaches 165 km/h within the long straight")


func test_police_cruiser_matches_the_saloon_within_5_percent():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var saloon := await _flat_out(await _saloon(Vector3.ZERO, wet), LONG_STRAIGHT_M, 220.0)
		var cruiser := await _flat_out(await _cruiser(Vector3(40.0, 0.0, 0.0), wet), LONG_STRAIGHT_M, 220.0)
		gut.p("%s: 0-100 km/h saloon %.2f s, cruiser %.2f s; after %.0f m saloon %.0f km/h, cruiser %.0f km/h" % [road, saloon.to_100, cruiser.to_100, LONG_STRAIGHT_M, saloon.top, cruiser.top])
		assert_between(cruiser.to_100, saloon.to_100 * 0.95, saloon.to_100 * 1.05, road + ": the cruiser gets to 100 km/h as fast, and no faster")
		assert_between(cruiser.top, saloon.top * 0.95, saloon.top * 1.05, road + ": and is as fast at the end of the straight")
	var saloon_spec: CarSpec = load("res://data/cars/saloon.tres")
	var cruiser_spec: CarSpec = load(CRUISER_SPEC)
	assert_between(cruiser_spec.top_speed_kmh, saloon_spec.top_speed_kmh * 0.95, saloon_spec.top_speed_kmh * 1.05, "top speed")


func test_saloon_takes_the_junction_on_grip_at_50_kmh():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var run := await _grip_turn(wet, 50.0)
		gut.p("%s, no handbrake at 50 km/h: largest slide %.1f deg, slowest %.0f km/h" % [road, run.drift, run.slowest])
		assert_true(run.through, road + ": it comes out along the second street")
		assert_eq(run.outside, 0.0, road + ": it stays on the road")
		assert_lt(run.drift, 5.0, road + ": on grip, without sliding")
		assert_gt(run.slowest, 45.0, road + ": and keeps its speed")


func test_handbrake_turn_off_the_avenue_keeps_its_speed():
	# Off the avenue into a street: in at 90 km/h on a dry road and out at 55 or more, in at 75 and out at 45
	# on a wet one.
	_first = AVENUE
	_second = ROAD
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var kmh := 75.0 if wet else 90.0
		var run := await _handbrake_turn(wet, kmh, 33.5 if wet else 36.5)
		gut.p("%s, avenue to street: in at %.0f km/h, out at %.0f, slowest %.0f, largest slide %.0f deg" % [road, run.entry, run.exit, run.slowest, run.drift])
		assert_eq(run.outside, 0.0, road + ": the car stays on the road (furthest out at %s)" % run.at)
		assert_almost_eq(run.entry, kmh, 1.5, road + ": speed at the turn-in point")
		assert_gt(run.exit, 45.0 if wet else 55.0, road + ": speed out of the junction")
		assert_between(run.drift, 25.0, 60.0, road + ": it slides round, and does not spin")


func test_handbrake_turn_between_two_streets_keeps_its_speed():
	# The tightest junction in the district, a street into a street, takes a lower speed in.
	_first = ROAD
	_second = ROAD
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var kmh := 65.0 if wet else 75.0
		var run := await _handbrake_turn(wet, kmh, 25.0 if wet else 25.3)
		gut.p("%s, street to street: in at %.0f km/h, out at %.0f, slowest %.0f, largest slide %.0f deg" % [road, run.entry, run.exit, run.slowest, run.drift])
		assert_eq(run.outside, 0.0, road + ": the car stays on the road (furthest out at %s)" % run.at)
		assert_almost_eq(run.entry, kmh, 1.5, road + ": speed at the turn-in point")
		assert_gt(run.exit, 42.0 if wet else 50.0, road + ": speed out of the junction")
		assert_between(run.drift, 25.0, 60.0, road + ": it slides round, and does not spin")


func test_power_slide_holds_for_3_s_and_ends_when_the_driver_lifts():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var run := await _power_slide(wet, 28.0, 8.0)
		gut.p("%s: slide held between 25 and 40 deg above 70 km/h for %.1f s; largest %.0f deg" % [road, run.held, run.largest])
		assert_gt(run.held, 3.0, road + ": the slide is held on the throttle and countersteer")
		assert_lt(run.largest, 50.0, road + ": without becoming a spin")
		assert_lt(run.lift_largest, run.largest + 5.0, road + ": lifting off does not throw the tail out further")
		assert_lt(run.after_lift, 3.0, road + ": off the power and hands off, the car is straight within 2 s")


func test_small_steering_at_200_kmh_does_not_spin_the_car():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var stick := await _steer_at_200(wet, 0.3, 0.5, false)
		var key := await _steer_at_200(wet, 1.0, 0.3, true)
		gut.p("%s at 200 km/h: a nudge of the stick slides it %.1f deg, a tap of the key %.1f deg" % [road, stick.largest, key.largest])
		for run: Dictionary in [stick, key]:
			assert_lt(run.largest, 5.0, road + ": the car barely slides")
			assert_lt(run.settled, 1.0, road + ": and runs straight again")
			assert_gt(run.turned, 0.5, road + ": but it does change direction")


func test_full_lock_held_at_200_kmh_does_not_spin_the_car():
	for wet in [false, true]:
		var road := "wet" if wet else "dry"
		var stick := await _steer_at_200(wet, 1.0, 1.0, false)
		var key := await _steer_at_200(wet, 1.0, 1.5, true)
		gut.p("%s at 200 km/h: full stick for 1 s slides it %.1f deg and turns it %.0f; the key held 1.5 s, %.1f deg and %.0f" % [road, stick.largest, stick.turned, key.largest, key.turned])
		for run: Dictionary in [stick, key]:
			assert_lt(run.largest, 10.0, road + ": no spin")
			assert_lt(run.settled, 1.0, road + ": and it runs straight again")
			assert_gt(run.turned, 5.0, road + ": the car still steers")


func test_steering_lock_shrinks_with_speed():
	var car := await _saloon(Vector3.ZERO, false)
	assert_almost_eq(car.steer_lock(0.0), deg_to_rad(car.spec.max_steer_deg), 0.0001, "all of it at a standstill")
	assert_gt(rad_to_deg(car.steer_lock(30.0 * KMH)), 20.0, "most of it in a car park")
	assert_between(rad_to_deg(car.steer_lock(100.0 * KMH)), 3.0, 8.0, "a few degrees at 100 km/h")
	assert_lt(rad_to_deg(car.steer_lock(200.0 * KMH)), 2.0, "under two degrees at 200 km/h")
