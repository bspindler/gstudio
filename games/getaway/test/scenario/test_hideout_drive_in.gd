extends GutTest
## Driving home: in the real game scene, the saloon comes down the alley, turns in through the hideout's door
## over the ramp at the kerb, and parks in the garage bay.
##
## Every wait is counted in physics ticks of 1/60 s and the ticks are run faster than real time.

const TICKS_PER_SECOND := 60
const SPEED_UP := 10
## The car comes down the alley from this far north of the door.
const RUN_UP_M := 16.0
## Walking pace, as anyone takes a garage door.
const CREEP_KMH := 9.0
## The wheel goes over when the rear axle is this far short of the door's middle.
const TURN_IN_M := 5.0
## The car hugs the far side of the alley to swing in: its middle is this far from the door wall.
const SWING_OUT_M := 2.9

var _saved_time_scale: float
var _saved_ticks: int
var _saved_max_steps: int
var game: Game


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
	game = load("res://scenes/main.tscn").instantiate()
	# The navigation mesh takes most of the build time and nobody here walks on it.
	game.get_node("Harbor").bake_navmesh = false
	game.save_path = ""
	# The drive is the thing under test; forty cars round it would only get in its way.
	game.traffic_enabled = false
	game.police_enabled = false
	add_child_autofree(game)
	# The test drives the car itself, so the keyboard is not read.
	game.player.controls_enabled = false


func _seconds(seconds: float) -> void:
	for i in roundi(seconds * TICKS_PER_SECOND):
		await get_tree().physics_frame


## Holds the car at walking pace with `steer` on the wheel, for one tick.
func _creep(car: Car, steer: float) -> void:
	var speed := car.speed_kmh()
	car.set_input(0.35 if speed < CREEP_KMH else 0.0, 0.3 if speed > CREEP_KMH + 4.0 else 0.0, clampf(steer, -1.0, 1.0), false)
	await get_tree().physics_frame


func test_the_saloon_drives_in_through_the_door_and_parks_in_the_bay():
	var feature: Dictionary = game.harbor.district.features.hideout
	var hideout := game.hideout
	var car := game.player.car
	var door: Vector3 = feature.door
	assert_eq(feature.facing, Vector3.RIGHT, "the door faces east, onto the alley")
	var hardest := [0.0]
	car.crashed.connect(func(impulse: float, _other: Node) -> void: hardest[0] = maxf(hardest[0], impulse))

	# In the alley north of the door, pointing south, over to the far side to make room for the swing.
	var start := Vector3(door.x + SWING_OUT_M, 0.0, door.z - RUN_UP_M)
	car.teleport(Transform3D(Basis(Vector3.UP, PI), start))
	await _seconds(1.0)
	assert_almost_eq(car.global_position.y, 0.0, 0.1, "standing in the alley")

	# Down the alley until the back wheels are at the turn-in point.
	var rear_axle := CarBody.axle_offset(car.spec)
	var ticks := 0
	while car.global_position.z - rear_axle < door.z - TURN_IN_M and ticks < 1200:
		var drift := car.global_position.x - start.x
		var heading := -car.global_basis.z
		await _creep(car, drift * 0.5 - heading.x * 2.0)
		ticks += 1
	assert_lt(ticks, 1200, "it reached the door")

	# Full right lock until the nose points in through the door.
	while (-car.global_basis.z).dot(Vector3.LEFT) < 0.97 and ticks < 2400:
		await _creep(car, 1.0)
		ticks += 1
	assert_lt(ticks, 2400, "it came round to face the door")

	# Straight in along the bay, which is in line with the door, until the car is at its middle.
	var bay := hideout.station_position(&"garage")
	while car.global_position.x > bay.x and ticks < 3600:
		var off_line := car.global_position.z - bay.z
		var heading := -car.global_basis.z
		await _creep(car, off_line * 0.6 + heading.z * 2.0)
		ticks += 1
	assert_lt(ticks, 3600, "it reached the bay")
	car.set_input(0.0, 1.0, 0.0, true)
	await _seconds(2.0)

	var inside := hideout.to_local(car.global_position)
	var half := DistrictGen.HIDEOUT_SIZE * 0.5
	assert_between(inside.x, -half.x + 2.5, half.x - 2.5, "the whole car is past the door wall")
	assert_between(inside.z, -Hideout.DOOR_WIDTH * 0.5, Hideout.DOOR_WIDTH * 0.5, "in line with the door")
	assert_almost_eq(car.global_position.y, Hideout.FLOOR_HEIGHT, 0.08, "standing on the hideout floor, up the ramp")
	assert_gt(car.global_basis.y.y, 0.995, "level")
	assert_lt(car.speed_kmh(), 1.0, "parked")
	assert_eq(hideout.station_near(car.global_position), &"garage", "in reach of the garage station")
	assert_eq(car.damage.repair_cost(), 0, "without a scratch")
	assert_lt(hardest[0] / car.spec.mass, 1.0, "nothing harder than the bump of the ramp")
	gut.p("drive-in: %d ticks, hardest knock %.2f m/s, parked at %s in the hideout" % [ticks, hardest[0] / car.spec.mass, inside])
