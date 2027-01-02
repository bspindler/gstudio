extends GutTest
## The street's detailed cars (StreetModel): each fits the car it is put on, its wheels turn, its lamps and windows answer,
## and without the download the traffic and the police have their plain bodies.

const SALOON := "res://scenes/car_saloon.tscn"
const VAN := "res://scenes/car_van.tscn"


func _car(kind: StringName) -> Car:
	var path := SALOON
	if kind in StreetModel.KINDS[&"van"]:
		path = VAN
	elif kind == &"police":
		path = PoliceUnit.SCENE
	var car: Car = load(path).instantiate()
	if kind != &"police":
		(car.get_node("Look") as CarLook).street_model = kind
	add_child_autofree(car)
	return car


func _all() -> Array:
	return StreetModel._MODELS.keys().filter(StreetModel.available)


func _missing() -> bool:
	if _all().size() == StreetModel._MODELS.size():
		return false
	pending("the street's cars are not fetched")
	return true


func test_a_car_asked_for_a_model_is_always_a_whole_car():
	for kind: StringName in [&"saloon", &"step_van", &"no_such_car"]:
		var car := _car(kind)
		var look: CarLook = car.get_node("Look")
		assert_gt(look.windows().size(), 0, "%s has windows" % kind)
		assert_eq(look.headlights.size(), 2)
		for corner: String in ["FL", "FR", "RL", "RR"]:
			assert_gt(car.get_node("Wheels/%s/Spin" % corner).get_child_count(), 0, "%s %s" % [kind, corner])


func test_every_model_fits_its_car():
	if _missing():
		return
	for kind: StringName in _all():
		var car := _car(kind)
		var parts := StreetModel.parts(kind)
		var box := (parts.body as Mesh).get_aabb()
		assert_almost_eq(box.size.z, car.spec.length, 0.3, "%s: length" % kind)
		assert_lt(box.size.x, car.spec.width + 0.55, "%s: width, with its mirrors" % kind)
		assert_between(box.end.y, car.spec.height - 0.1, car.spec.height + 0.4, "%s: height" % kind)
		assert_gt(box.position.y, 0.05, "%s: clear of the road" % kind)


func test_the_wheels_are_cut_out_whole_and_stand_on_the_road():
	if _missing():
		return
	for kind: StringName in _all():
		var parts := StreetModel.parts(kind)
		for i in 4:
			var box := (parts.wheels[i] as Mesh).get_aabb()
			var across: float = parts.wheel_radius / parts.wheel_scale * 2.0
			assert_almost_eq(box.size.y, across, 0.06, "%s wheel %d is as tall as it is round" % [kind, i])
			assert_almost_eq(box.size.z, across, 0.06, "%s wheel %d" % [kind, i])
			var centre: Vector3 = parts.wheel_centres[i]
			assert_almost_eq(centre.y, parts.wheel_radius, 0.001)
			assert_eq(signf(centre.x), -1.0 if i % 2 == 0 else 1.0, "%s: left, then right" % kind)
			assert_eq(signf(centre.z), -1.0 if i < 2 else 1.0, "%s: front, then rear" % kind)


func test_the_front_lamps_are_at_the_front():
	if _missing():
		return
	for kind: StringName in _all():
		assert_lt((StreetModel.parts(kind).head as Vector3).z, -2.0)
		assert_gt((StreetModel.parts(kind).tail as Vector3).z, 2.0)


func test_the_brake_lights_that_car_only():
	if _missing():
		return
	var car := _car(&"taxi")
	var other := _car(&"taxi")
	car.set_input(0.0, 1.0, 0.0, false)
	await wait_process_frames(3)
	var lamps := func(of: Car) -> Vector3:
		return (of.find_child("StreetModel", true, false).get_node("Body") as MeshInstance3D).get_instance_shader_parameter(&"lamps")
	assert_almost_eq(lamps.call(car).y, CarLook.BRAKE_EMISSION, 0.01)
	assert_almost_eq(lamps.call(other).y, CarLook.TAIL_EMISSION, 0.01)


func test_a_broken_window_shows():
	if _missing():
		return
	var look: CarLook = _car(&"saloon").get_node("Look")
	assert_eq(look.windows().size(), 4)
	var window := look.windows()[2]
	assert_gt(window.position.x, 0.5, "the front one on the right")
	window.hit(50.0, window.global_position, Vector3.LEFT)
	var body := look.get_node("StreetModel/Body") as MeshInstance3D
	assert_eq(body.get_instance_shader_parameter(&"broken"), Vector4(0.0, 0.0, 1.0, 0.0))


func test_the_cruisers_lightbar_still_flashes():
	var car: PoliceUnit = _car(&"police")
	car.parked = true
	await wait_physics_frames(3)
	assert_true(car.get_node("Lightbar/Red").visible or car.get_node("Lightbar/Blue").visible)
	if StreetModel.available(&"police"):
		assert_true(car.has_node("StreetModel"))
		assert_false((car.get_node("Wheels/FL/Tyre") as Node3D).visible, "the plain tyres are put away")


func test_the_spawner_gives_the_models_turns():
	if _missing():
		return
	var spawner: TrafficSpawner = autofree(TrafficSpawner.new())
	var seen := {}
	for i in 5:
		var car: TrafficCar = autofree(TrafficSpawner.make_car(SALOON))
		spawner._choose_model(car)
		seen[(car.get_node("Look") as CarLook).street_model] = true
	assert_eq(seen.size(), 5, "five saloons, five different cars")
