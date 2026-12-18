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
