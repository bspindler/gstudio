extends GutTest

const KEYS: Array[Dictionary] = [
	{"t": 0.0, "position": Vector3(0.0, 1.0, 0.0), "target": Vector3(0.0, 1.0, 10.0)},
	{"t": 2.0, "position": Vector3(0.0, 1.0, 20.0), "target": Vector3(0.0, 1.0, 30.0)},
	{"t": 6.0, "position": Vector3(10.0, 5.0, 40.0), "target": Vector3(20.0, 0.0, 60.0), "fov": 40.0},
]
const INPUTS: Array[Dictionary] = [
	{"t": 0.0, "action": "accelerate", "pressed": true},
	{"t": 1.5, "action": "steer_left", "pressed": true},
	{"t": 1.5, "action": "accelerate", "pressed": false},
	{"t": 4.0, "action": "steer_left", "pressed": false},
]

var district: DistrictGen.District


func before_all():
	district = DistrictGen.generate(Harbor.HARBOR_SEED)


func test_camera_passes_through_its_keys():
	for key in KEYS:
		var shot := DemoDriver.sample_camera(KEYS, key.t)
		assert_almost_eq(shot.position, key.position, Vector3.ONE * 0.001)
		assert_almost_eq(shot.target, key.target, Vector3.ONE * 0.001)
	assert_almost_eq(DemoDriver.sample_camera(KEYS, 6.0).fov, 40.0, 0.001)
	assert_almost_eq(DemoDriver.sample_camera(KEYS, 0.0).fov, DemoDriver.DEFAULT_FOV, 0.001, "a key with no fov uses the default")


func test_camera_holds_before_its_first_key_and_after_its_last():
	assert_eq(DemoDriver.sample_camera(KEYS, -3.0).position, KEYS[0].position)
	assert_eq(DemoDriver.sample_camera(KEYS, 99.0).position, KEYS[2].position)


func test_camera_moves_between_keys_without_jumps():
	var last: Vector3 = DemoDriver.sample_camera(KEYS, 0.0).position
	var longest_step := 0.0
	for frame in range(1, 361):
		var at: Vector3 = DemoDriver.sample_camera(KEYS, frame / 60.0).position
		longest_step = maxf(longest_step, at.distance_to(last))
		last = at
	assert_between(longest_step, 0.05, 0.5, "the fastest stretch is 10 m/s, a sixth of a metre a frame")


func test_no_keys_gives_no_shot():
	assert_eq(DemoDriver.sample_camera([] as Array[Dictionary], 1.0), {})


func test_demo_with_only_inputs_lasts_until_its_last_input():
	var demo := DemoDriver.Demo.new()
	demo.inputs = INPUTS
	assert_eq(demo.duration(), 4.0)


func test_inputs_between_gives_each_input_once():
	var sent: Array[Dictionary] = []
	var time := -1.0
	for frame in 400:
		var next := frame / 60.0
		sent.append_array(DemoDriver.inputs_between(INPUTS, time, next))
		time = next
	assert_eq(sent, INPUTS)


func test_inputs_between_is_empty_when_none_fall_due():
	assert_eq(DemoDriver.inputs_between(INPUTS, 1.5, 3.9), [] as Array[Dictionary])


func test_options_default_to_the_flythrough_on_high():
	var options := DemoDriver.parse_options(PackedStringArray())
	assert_eq(options.demo, "flythrough")
	assert_eq(options.preset, "High")
	assert_eq(options.warmup_frames, 0)


func test_options_are_read_from_the_command_line():
	var options := DemoDriver.parse_options(PackedStringArray(["--preset=Low", "chase", "--warmup-frames=90"]))
	assert_eq(options.demo, "chase")
	assert_eq(options.preset, "Low")
	assert_eq(options.warmup_frames, 90)


func test_unknown_demo_is_null():
	assert_null(DemoDriver.build("no_such_demo", district))
	assert_has(DemoDriver.names(), "flythrough")


func test_every_named_demo_can_be_built():
	for demo_name in DemoDriver.names():
		assert_not_null(DemoDriver.build(demo_name, district), demo_name)


func test_pull_away_presses_real_input_actions_and_keeps_the_games_camera():
	var demo := DemoDriver.build("pull_away", district)
	assert_true(demo.camera.is_empty(), "the chase camera films it")
	assert_almost_eq(demo.duration(), 6.0, 0.001, "long enough to see the car move off")
	for input in demo.inputs:
		assert_true(InputMap.has_action(input.action), input.action)


func test_demo_with_a_length_lasts_at_least_that_long():
	var demo := DemoDriver.Demo.new()
	demo.inputs = INPUTS
	demo.length = 30.0
	assert_eq(demo.duration(), 30.0)
	demo.length = 1.0
	assert_gt(demo.duration(), 1.0, "its last input still counts")


func test_fast_drive_starts_on_the_avenue_and_takes_two_handbrake_turns():
	var demo := DemoDriver.build("fast_drive", district)
	assert_true(demo.camera.is_empty(), "the chase camera films it")
	assert_between(demo.duration(), 20.0, 30.0)
	assert_eq(demo.pilot.turns.size(), 2)
	assert_false(demo.traffic, "the pilot does not look out for other cars, so the streets are cleared")
	assert_true(DemoDriver.build("pull_away", district).traffic, "the other demos keep their traffic")
	var start: Transform3D = demo.car_start
	var first := demo.pilot.turns[0]
	var second := demo.pilot.turns[1]
	assert_almost_eq(-start.basis.z.dot(first.way_in), 1.0, 0.001, "the car faces down the avenue")
	assert_gt((first.centre - start.origin).dot(first.way_in), 500.0, "with room to reach 200 km/h and brake")
	assert_almost_eq(first.way_out.dot(second.way_in), 1.0, 0.001, "the second turn is along the road out of the first")
	assert_gt((second.centre - first.centre).dot(first.way_out), 50.0)
	for turn in demo.pilot.turns:
		assert_has(district.graph.nodes, turn.centre, "each turn is at a junction")
		assert_almost_eq(turn.way_in.dot(turn.way_out), 0.0, 0.001, "and is a right angle")


func test_pilot_moves_on_to_the_next_turn_once_out_of_the_first():
	var pilot := DemoDriver.Pilot.new()
	var first := HandbrakeTurn.new(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT)
	var second := HandbrakeTurn.new(Vector3(200.0, 0.0, 0.0), Vector3.RIGHT, Vector3.BACK)
	pilot.turns = [first, second]
	var car := Car.new()
	car.spec = load("res://data/cars/saloon.tres")
	add_child_autofree(car)
	car.global_position = Vector3(10.0, 0.0, 0.0)
	first.phase = HandbrakeTurn.Phase.OUT
	pilot.drive(car, 1.0 / 60.0)
	assert_eq(second.phase, HandbrakeTurn.Phase.APPROACH)
	car.global_position = Vector3(DemoDriver.Pilot.NEXT_AFTER + 1.0, 0.0, 0.0)
	pilot.drive(car, 1.0 / 60.0)
	# The next call is the second turn's: its driver heads for the outside of the road into it.
	second.outside = 3.0
	car.global_position = Vector3(40.0, 0.0, 0.0)
	car.global_basis = Basis.looking_at(Vector3.RIGHT)
	assert_lt(pilot.drive(car, 1.0 / 60.0).steer, 0.0, "it steers left, to the outside of a right turn")


func test_flythrough_is_the_length_of_a_demo_video():
	var demo := DemoDriver.build("flythrough", district)
	assert_between(demo.duration(), 30.0, 60.0)


# The camera never dips under the road, hits the tunnel roof or flies through a building.
func test_flythrough_keeps_clear_of_the_district():
	var demo := DemoDriver.build("flythrough", district)
	var roof: Rect2 = district.features.tunnel.rect
	var bad: Array[String] = []
	for frame in int(demo.duration() * 60.0) + 1:
		var time := frame / 60.0
		var at: Vector3 = DemoDriver.sample_camera(demo.camera, time).position
		var plan := Vector2(at.x, at.z)
		if at.y < 0.8:
			bad.append("%.2fs: %.2f m off the ground" % [time, at.y])
		if roof.has_point(plan) and at.y > Harbor.TUNNEL_CLEARANCE - 0.8 and at.y < Harbor.YARD_HEIGHT + 1.0:
			bad.append("%.2fs: in the tunnel roof" % time)
		for lot in district.lots:
			if lot.kind in DistrictGen.OPEN_LOT_KINDS or not lot.rect.has_point(plan):
				continue
			var top := 12.0 if lot.kind == "rail_yard" else 36.0
			# The tunnel runs under the rail yard.
			if at.y < top and not roof.has_point(plan):
				bad.append("%.2fs: inside lot %d (%s)" % [time, lot.id, lot.kind])
	assert_eq(bad, [] as Array[String])


# --- shots and cuts ---


func test_trace_is_off_unless_asked_for():
	assert_false(DemoDriver.parse_options(PackedStringArray(["driving"])).trace)
	assert_true(DemoDriver.parse_options(PackedStringArray(["driving", "--trace"])).trace)


func test_the_shot_that_is_on_is_the_last_one_begun():
	var shots: Array[Dictionary] = [{"t": 0.0, "kind": "chase"}, {"t": 4.0, "kind": "fixed"}, {"t": 9.0, "kind": "chase"}]
	assert_eq(DemoDriver.shot_at(shots, 0.0), 0)
	assert_eq(DemoDriver.shot_at(shots, 3.99), 0)
	assert_eq(DemoDriver.shot_at(shots, 4.0), 1)
	assert_eq(DemoDriver.shot_at(shots, 8.0), 1)
	assert_eq(DemoDriver.shot_at(shots, 60.0), 2)
	assert_eq(DemoDriver.shot_at(shots, -1.0), 0, "before the first shot begins it is the first")
	assert_eq(DemoDriver.shot_at([] as Array[Dictionary], 1.0), -1)


func test_a_fixed_shot_stands_still_and_turns_to_the_car():
	var shot := {"t": 0.0, "kind": "fixed", "position": Vector3(10.0, 2.0, 0.0), "fov": 60.0, "fov_to": 40.0}
	var car := Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(50.0, 0.0, -30.0))
	var first := DemoDriver.frame_shot(shot, 0.0, 4.0, car)
	var half := DemoDriver.frame_shot(shot, 2.0, 4.0, Transform3D(car.basis, Vector3(80.0, 0.0, -30.0)))
	assert_eq(first.position, Vector3(10.0, 2.0, 0.0))
	assert_eq(half.position, Vector3(10.0, 2.0, 0.0), "the camera does not move")
	assert_almost_eq(first.target, Vector3(50.0, 0.7, -30.0), Vector3.ONE * 0.001, "aimed at the car's body")
	assert_almost_eq(half.target, Vector3(80.0, 0.7, -30.0), Vector3.ONE * 0.001, "wherever the car has got to")
	assert_eq(first.fov, 60.0)
	assert_almost_eq(half.fov, 50.0, 0.001, "half way through the zoom")
	assert_eq(DemoDriver.frame_shot(shot, 9.0, 4.0, car).fov, 40.0, "the zoom ends with the shot")


func test_a_ride_shot_is_carried_with_the_car_the_way_it_faces():
	var shot := {"t": 0.0, "kind": "ride", "from": Vector3(2.0, 1.0, 6.0), "to": Vector3(-2.0, 3.0, 6.0), "look": Vector3(0.0, 0.5, -10.0)}
	# The car faces east: its right is south, behind it is west.
	var car := Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(100.0, 0.0, 0.0))
	var start := DemoDriver.frame_shot(shot, 0.0, 2.0, car)
	assert_almost_eq(start.position, Vector3(94.0, 1.0, 2.0), Vector3.ONE * 0.001, "6 m behind, 2 m to its right, 1 m up")
	assert_almost_eq(start.target, Vector3(110.0, 0.5, 0.0), Vector3.ONE * 0.001, "looking 10 m ahead of the car")
	var end := DemoDriver.frame_shot(shot, 2.0, 2.0, car)
	assert_almost_eq(end.position, Vector3(94.0, 3.0, -2.0), Vector3.ONE * 0.001, "it has moved across to the other side and up")
	assert_eq(start.fov, DemoDriver.DEFAULT_FOV)


func test_a_ride_shot_stays_level_when_the_car_rolls_and_pitches():
	var shot := {"t": 0.0, "kind": "ride", "from": Vector3(0.0, 2.0, 8.0)}
	var tilted := Basis.looking_at(Vector3.FORWARD).rotated(Vector3.FORWARD, 0.2).rotated(Vector3.RIGHT, 0.1)
	var framed := DemoDriver.frame_shot(shot, 0.0, 1.0, Transform3D(tilted, Vector3.ZERO))
	assert_almost_eq(framed.position, Vector3(0.0, 2.0, 8.0), Vector3.ONE * 0.001)


func test_a_demo_lasts_until_its_last_shot_and_its_last_cut():
	var demo := DemoDriver.Demo.new()
	demo.shots = [{"t": 0.0, "kind": "chase"}, {"t": 12.0, "kind": "chase"}]
	assert_eq(demo.duration(), 12.0)
	demo.cuts = [{"t": 20.0}]
	assert_eq(demo.duration(), 20.0)


# --- the driving demo ---


func test_driving_is_three_takes_with_traffic_and_a_speed_readout():
	var demo := DemoDriver.build("driving", district)
	assert_true(demo.traffic, "the streets keep their traffic")
	assert_true(demo.speed_readout, "the speed is on screen")
	assert_true(demo.pilot is StreetPilot, "driven by a pilot that looks out for traffic")
	assert_between(demo.duration(), 40.0, 55.0, "about 45 seconds")
	assert_eq(demo.cuts.size(), 2)
	var last := 0.0
	for cut in demo.cuts:
		assert_gt(float(cut.t), last, "cuts are in time order")
		last = cut.t
		assert_true(cut.pilot is StreetPilot)
		assert_gt(float(cut.kmh), 0.0, "each later take is joined already moving")


func test_driving_goes_from_the_hideout_by_the_tunnel_the_elevated_road_and_the_narrow_alley():
	var demo := DemoDriver.build("driving", district)
	var graph := district.graph
	var first := demo.pilot as StreetPilot
	# Take 1 starts where the game puts the player's car: in the alley by the hideout.
	assert_eq(first.steps[0].kind, StreetPilot.Kind.CRAWL)
	assert_eq(first.steps[0].points[0], district.features.hideout.position)
	assert_eq(first.steps[1].kind, StreetPilot.Kind.TURN)
	assert_has(graph.nodes, first.steps[1].handbrake.centre, "the handbrake turn is at a junction")
	# Its run is down the avenue and through the whole tunnel.
	var run := first.steps[2]
	assert_eq(run.kind, StreetPilot.Kind.RUN)
	var tunnel: Rect2 = district.features.tunnel.rect
	assert_almost_eq(run.from.x, tunnel.get_center().x, 0.01)
	assert_gt(run.from.z + run.length, tunnel.end.y, "out of the far mouth")
	# Take 2 is put on the level deck of the elevated road.
	var deck: Vector3 = demo.cuts[0].car.origin
	assert_almost_eq(deck.y, DistrictGen.DECK_HEIGHT, 0.01)
	var deck_run := (demo.cuts[0].pilot as StreetPilot).steps[0]
	assert_eq(deck_run.kind, StreetPilot.Kind.RUN)
	assert_gt(deck_run.length, 400.0, "room to pass 200 km/h")
	# Take 3 ends with a handbrake turn onto the avenue and a stop at the narrow alley's mouth.
	var third := demo.cuts[1].pilot as StreetPilot
	assert_eq(third.steps[0].kind, StreetPilot.Kind.TURN)
	assert_has(graph.nodes, third.steps[0].handbrake.centre)
	var halt := third.steps[1]
	assert_eq(halt.kind, StreetPilot.Kind.HALT)
	var stop := halt.from + halt.along * halt.length + halt.along.cross(Vector3.UP) * halt.side
	var alley_mouth: Vector3 = graph.nodes[district.features.narrow_alley.b]
	assert_lt(Vector2(stop.x - alley_mouth.x, stop.z - alley_mouth.z).length(), 6.0, "beside the alley's east mouth")
	assert_lt(stop.x, alley_mouth.x, "on the alley's side of the avenue")
	assert_true(demo.cuts[1].has("clear"), "the way to the last turn is cleared of traffic at the cut")


func test_driving_cuts_between_the_chase_camera_and_cameras_of_its_own():
	var demo := DemoDriver.build("driving", district)
	assert_eq(float(demo.shots[0].t), 0.0)
	var kinds := {}
	var last := -1.0
	for i in demo.shots.size():
		var shot := demo.shots[i]
		assert_gt(float(shot.t), last, "shots are in time order")
		last = shot.t
		assert_has(["chase", "fixed", "ride"], shot.kind)
		kinds[shot.kind] = kinds.get(shot.kind, 0) + 1
		if i > 0:
			assert_true(shot.kind == "chase" or demo.shots[i - 1].kind == "chase", "chase and cinematic shots alternate")
		var ends: float = demo.shots[i + 1].t if i + 1 < demo.shots.size() else demo.duration()
		assert_gt(ends - float(shot.t), 1.0, "no shot is a flicker")
	assert_gt(int(kinds.chase), 5)
	assert_gt(int(kinds.fixed), 4)
	assert_gt(int(kinds.ride), 1)
	for cut in demo.cuts:
		assert_true(demo.shots.any(func(shot: Dictionary) -> bool: return is_equal_approx(shot.t, cut.t)), "a new shot starts at each cut")


# A camera by the road is above the ground, under the tunnel roof and outside every building.
func test_driving_cameras_by_the_road_stand_clear_of_the_district():
	var demo := DemoDriver.build("driving", district)
	var roof: Rect2 = district.features.tunnel.rect
	var bad: Array[String] = []
	for shot in demo.shots:
		if shot.kind != "fixed":
			continue
		var at: Vector3 = shot.position
		var plan := Vector2(at.x, at.z)
		if at.y < 0.5:
			bad.append("%.1fs: %.2f m off the ground" % [shot.t, at.y])
		if roof.has_point(plan) and at.y > Harbor.TUNNEL_CLEARANCE - 0.8:
			bad.append("%.1fs: in the tunnel roof" % shot.t)
		for lot in district.lots:
			if lot.kind in DistrictGen.OPEN_LOT_KINDS or not lot.rect.has_point(plan) or roof.has_point(plan):
				continue
			bad.append("%.1fs: inside lot %d (%s)" % [shot.t, lot.id, lot.kind])
	assert_eq(bad, [] as Array[String])


func test_driving_clears_the_way_through_its_first_turn_at_a_change_of_shot():
	var demo := DemoDriver.build("driving", district)
	assert_eq(demo.clears.size(), 1)
	var clear := demo.clears[0]
	assert_true(demo.shots.any(func(shot: Dictionary) -> bool: return is_equal_approx(shot.t, clear.t)), "the cars go as the picture changes, so nobody sees them go")
	var turn := (demo.pilot as StreetPilot).steps[1].handbrake
	var line: PackedVector3Array = clear.line
	assert_lt(TrafficSpawner.distance_to_line(turn.centre, line), 0.1, "through the junction of the turn")
	assert_lt(TrafficSpawner.distance_to_line(turn.centre - turn.way_in * 60.0, line), 0.1, "the road up to it")
	# The slide comes out wide, across the lanes of the traffic waiting to come the other way.
	assert_lt(TrafficSpawner.distance_to_line(turn.centre + turn.way_out * 100.0, line), 0.1, "and the road out of it")
	assert_gt(TrafficSpawner.distance_to_line(turn.centre + turn.way_out * 300.0, line), 50.0, "but not the whole avenue: the run meets its traffic")
	assert_has(demo.keep_clear, line, "no car is put back on it afterwards")
	assert_has(demo.keep_clear, demo.cuts[1].clear, "nor on the way through the last turn")
