extends GutTest
## The fast_drive demo's two handbrake turns, driven by its own pilot in the game itself: the real Harbor, its
## kerbs, the rain on the road. The flat-plane tests in test_fast_driving say what the car can do; this says
## the demo's car stays on the road where it is filmed.
##
## Waits are counted in physics ticks of 1/60 s and run faster than real time.

const TICKS_PER_SECOND := 60
const SPEED_UP := 10
## The car joins the avenue this far before the first junction, at a speed the pilot has to brake from.
const RUN_UP_M := 200.0
const RUN_UP_KMH := 190.0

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


func after_all():
	Engine.time_scale = _saved_time_scale
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_max_steps


## How far outside the two roads of `turn` the car's body reaches, in metres: 0 when all of it is between the
## kerbs of the road in (`first` wide) or the road out (`second` wide).
func _outside_road(car: Car, turn: HandbrakeTurn, first: float, second: float) -> float:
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


func test_the_demo_car_stays_between_the_kerbs_through_both_turns():
	var game: Game = load("res://scenes/main.tscn").instantiate()
	# The navigation mesh takes most of the build time and nothing here walks on it.
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	game.traffic_enabled = false
	game.police_enabled = false
	add_child_autofree(game)
	# As DemoDriver does.
	game.player.drive_on_spec()
	var harbor: Harbor = game.get_node("Harbor")
	var demo := DemoDriver.build("fast_drive", harbor.district)
	var car := game.player.car
	var first := demo.pilot.turns[0]
	var second := demo.pilot.turns[1]
	var start: Transform3D = demo.car_start
	start.origin = first.centre - first.way_in * RUN_UP_M - first.way_out * first.outside
	car.teleport(start)
	await wait_physics_frames(60)
	assert_true(car.surface_wet, "the road is wet, as in the game")
	car.linear_velocity = first.way_in * RUN_UP_KMH / 3.6

	var widths := [[DistrictGen.AVENUE_WIDTH, DistrictGen.STREET_WIDTH], [DistrictGen.STREET_WIDTH, DistrictGen.STREET_WIDTH]]
	var outside := [0.0, 0.0]
	var slowest := [INF, INF]
	var smoked := [0, 0]
	var slid := [0, 0]
	var smoke: TyreSmoke = car.get_node("TyreSmoke")
	var done := false
	for tick in 30 * TICKS_PER_SECOND:
		demo.pilot.drive(car, 1.0 / TICKS_PER_SECOND).apply_to(car)
		await get_tree().physics_frame
		for i in 2:
			var turn := demo.pilot.turns[i]
			if turn.phase == HandbrakeTurn.Phase.APPROACH or turn.gone_out(car) > 60.0:
				continue
			outside[i] = maxf(outside[i], _outside_road(car, turn, widths[i][0], widths[i][1]))
			slowest[i] = minf(slowest[i], car.speed_kmh())
			if turn.phase == HandbrakeTurn.Phase.SLIDE or turn.phase == HandbrakeTurn.Phase.POWER:
				slid[i] += 1
				if smoke.is_smoking(2) or smoke.is_smoking(3):
					smoked[i] += 1
		if second.phase == HandbrakeTurn.Phase.OUT and second.gone_out(car) > 60.0:
			done = true
			break
	assert_true(done, "the car came out of the second turn and drove on")
	for i in 2:
		var which := "first turn" if i == 0 else "second turn"
		gut.p("%s: in at %.0f km/h, slowest %.0f, furthest outside the kerbs %.2f m, rear tyres smoking for %d of %d ticks of the slide" % [which, demo.pilot.turns[i].entry_kmh, slowest[i], outside[i], smoked[i], slid[i]])
		assert_eq(outside[i], 0.0, which + ": every corner of the car stays between the kerbs")
		assert_gt(slowest[i], 30.0, which + ": it keeps moving")
		assert_gt(float(smoked[i]) / maxf(slid[i], 1.0), 0.6, which + ": the rear tyres smoke through most of the slide")
