extends GutTest
## The player's detailed car (CarModel): it fits the game's car, its lamps, wheels and windows work like the built
## one's, it carries no logos, and without the download the car is the built saloon.

const SALOON := "res://scenes/car_saloon.tscn"


func _car(wear: bool) -> Car:
	var car: Car = load(SALOON).instantiate()
	(car.get_node("Look") as CarLook).wear_model = wear
	add_child_autofree(car)
	return car


func _look(car: Car) -> CarLook:
	return car.get_node("Look")


func _missing() -> bool:
	if CarModel.available():
		return false
	pending("the detailed car is not fetched")
	return true


func test_without_asking_a_car_is_the_built_one():
	var look := _look(_car(false))
	assert_not_null(look.get_node_or_null("HeadLampL"))
	assert_eq(look.windows().size(), 4)


func test_asked_for_the_model_there_is_always_a_whole_car():
	# Holds with and without the download: this is what CI checks.
	var car := _car(true)
	var look := _look(car)
	assert_not_null(look.get_node_or_null("Body"))
	assert_eq(look.headlights.size(), 2)
	assert_gt(look.windows().size(), 1)
	for corner: String in ["FL", "FR", "RL", "RR"]:
		assert_gt(car.get_node("Wheels/%s/Spin" % corner).get_child_count(), 0, corner)


func test_the_player_controller_asks_for_the_model():
	var controller := PlayerController.new()
	controller.car_scene = load(SALOON)
	add_child_autofree(controller)
	var car := controller._spawn_car(Vector3.ZERO, Vector3.FORWARD, null)
	assert_true(_look(car).wear_model)


func test_the_body_fits_the_cars_box():
	if _missing():
		return
	var car := _car(true)
	var box := (_look(car).get_node("Body") as MeshInstance3D).mesh.get_aabb()
	assert_between(box.size.z, car.spec.length - 0.5, car.spec.length + 0.05)
	# The bodywork is a little wider than the box it crashes with, and the mirrors a little more.
	assert_between(box.size.x, car.spec.width, car.spec.width + 0.3)
	assert_between(box.end.y, 0.9, car.spec.height)
	assert_gt(box.position.y, 0.05, "clear of the road")
	assert_almost_eq(box.get_center().x, 0.0, 0.03)


func test_a_simple_car_casts_the_shadow():
	if _missing():
		return
	var look := _look(_car(true))
	assert_eq((look.get_node("Body") as MeshInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var shadow: MeshInstance3D = look.get_node("Shadow")
	assert_eq(shadow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	var model := (look.get_node("Body") as MeshInstance3D).mesh.get_aabb()
	assert_almost_eq((shadow.transform * shadow.mesh.get_aabb()).end.y, model.end.y, 0.02)


func test_the_tyres_stand_on_the_road_and_turn_about_their_axles():
	if _missing():
		return
	var car := _car(true)
	for corner: String in ["FL", "FR", "RL", "RR"]:
		var spin: Node3D = car.get_node("Wheels/%s/Spin" % corner)
		var tyre: MeshInstance3D = spin.get_node("Wheel")
		var radius := CarModel.parts().wheel_radius as float
		var foot := (spin.get_parent() as Node3D).position.y + spin.position.y - radius
		assert_almost_eq(foot, 0.0, 0.01, corner)
		assert_almost_eq(tyre.mesh.get_aabb().get_center().y, 0.0, 0.01, "centred on the axle")


func test_lenses_light_with_the_pedals():
	if _missing():
		return
	var look := _look(_car(true))
	var body: MeshInstance3D = look.get_node("Body")
	var roles: Array = CarModel.parts().body_roles
	for role: String in ["head", "tail"]:
		assert_has(roles, role)
	var tail := body.get_surface_override_material(roles.find("tail")) as StandardMaterial3D
	var resting := tail.emission_energy_multiplier
	look._braking = true
	look._show_lights()
	assert_gt(tail.emission_energy_multiplier, resting)


func test_no_surface_draws_a_logo():
	if _missing():
		return
	for mesh: Mesh in [CarModel.parts().body, CarModel.parts().wheels[0], CarModel.parts().wheels[1], CarModel.parts().calipers[0]]:
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as StandardMaterial3D
			assert_null(material.albedo_texture, material.resource_name)
			assert_null(material.emission_texture, material.resource_name)


func test_a_door_window_breaks():
	if _missing():
		return
	var look := _look(_car(true))
	assert_eq(look.windows().size(), 2)
	look.windows()[0].hit(50.0, look.windows()[0].global_position, Vector3.RIGHT)
	assert_true(look.windows()[0].is_broken())
	assert_false(look.windows()[1].is_broken())


func test_repainting_changes_this_car_only():
	if _missing():
		return
	var one := _look(_car(true))
	var two := _look(_car(true))
	one.repaint(Color.BLUE)
	var surface: int = CarModel.parts().body_roles.find("paint")
	var a := (one.get_node("Body") as MeshInstance3D).get_surface_override_material(surface) as StandardMaterial3D
	var b := (two.get_node("Body") as MeshInstance3D).get_surface_override_material(surface) as StandardMaterial3D
	assert_eq(a.albedo_color, Color.BLUE)
	assert_ne(b.albedo_color, Color.BLUE)
