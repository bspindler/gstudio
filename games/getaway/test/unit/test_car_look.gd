extends GutTest
## What the saloon and the van look like: bodywork that fits the collision box, wheels that turn, lamps that
## answer the pedals, and side windows that break.

const CARS := {"saloon": "res://scenes/car_saloon.tscn", "van": "res://scenes/car_van.tscn"}
const DISTRICT := "harbor"

var clock: Clock.ManualClock
var heat: HeatState
var debris: Breakable.Debris
var context: Breakable.Context


func before_each():
	var ground := StaticBody3D.new()
	ground.name = "TestPlane"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(shape)
	add_child_autofree(ground)
	clock = Clock.ManualClock.new()
	heat = HeatState.new()
	debris = Breakable.Debris.new(clock)
	add_child_autofree(debris)
	context = Breakable.Context.new(debris, heat, DISTRICT)


func _car(kind: String, at := Vector3.ZERO) -> Car:
	var car: Car = load(CARS[kind]).instantiate()
	car.position = at
	add_child_autofree(car)
	return car


func _look(car: Car) -> CarLook:
	return car.get_node("Look")


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _broken(look: CarLook) -> Array[bool]:
	var broken: Array[bool] = []
	for window in look.windows():
		broken.append(window.is_broken())
	return broken


# --- the body ---


func test_each_car_has_a_body_with_paint_glass_and_trim():
	for kind: String in CARS:
		var body: MeshInstance3D = _look(_car(kind)).get_node("Body")
		assert_gt(body.mesh.get_surface_count(), 2, "%s: more than one material" % kind)
		var paints := 0
		for i in body.mesh.get_surface_count():
			var material: StandardMaterial3D = body.mesh.surface_get_material(i)
			assert_not_null(material, "%s: surface %d has a material" % [kind, i])
			if material.clearcoat_enabled:
				paints += 1
				assert_gt(material.clearcoat, 0.9, "%s: the paint is lacquered" % kind)
				assert_lt(material.clearcoat_roughness, 0.1, "%s: and the lacquer is glossy, for the wet look" % kind)
		assert_eq(paints, 1, "%s: one painted surface" % kind)


func test_the_glass_is_smooth_and_reflects_the_street():
	for kind: String in CARS:
		var body: MeshInstance3D = _look(_car(kind)).get_node("Body")
		var glass: StandardMaterial3D = CarLook._material("glass")
		var used := false
		for i in body.mesh.get_surface_count():
			used = used or body.mesh.surface_get_material(i) == glass
		assert_true(used, "%s: the body is glazed with the shared glass" % kind)
		assert_lt(glass.roughness, 0.15, "%s: smooth" % kind)
		assert_gt(glass.metallic, 0.7, "%s: mirrors the street" % kind)
		# A metal reflects in proportion to its albedo: too dark and it reads as a hole.
		assert_between(glass.albedo_color.get_luminance(), 0.2, 0.3, "%s: reflective, and still dark" % kind)
		assert_gt(glass.albedo_color.b, glass.albedo_color.r, "%s: a cool tint" % kind)
		assert_eq(glass.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "%s: opaque" % kind)


func test_the_body_fits_the_collision_box():
	for kind: String in CARS:
		var car := _car(kind)
		var bounds: AABB = _look(car).get_node("Body").mesh.get_aabb()
		var spec := car.spec
		# The bumpers, plates and door mirrors stand a little proud, as they do on a car.
		assert_almost_eq(bounds.size.z, spec.length, 0.1, "%s is as long as its spec" % kind)
		assert_between(bounds.size.x, spec.width - 0.05, spec.width + 0.35, "%s is as wide, plus mirrors" % kind)
		assert_almost_eq(bounds.end.y, spec.height, 0.03, "%s is as tall" % kind)
		assert_gt(bounds.position.y, 0.1, "%s clears the road" % kind)
		assert_almost_eq(bounds.get_center().x, 0.0, 0.01, "%s is the same both sides" % kind)


func test_the_skin_faces_outward():
	for kind: String in CARS:
		var car := _car(kind)
		var mesh: ArrayMesh = _look(car).get_node("Body").mesh
		var centre := Vector3(0.0, car.spec.height * 0.5, 0.0)
		var outward := 0
		var total := 0
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			assert_eq(normals.size(), vertices.size(), "%s: every corner has a normal" % kind)
			for i in vertices.size():
				total += 1
				var out := vertices[i] - centre
				out.z *= 0.2  # a long body: the sides face sideways, not along it
				if normals[i].dot(out) > 0.0:
					outward += 1
		assert_gt(float(outward) / total, 0.85, "%s: lit from outside, not inside out" % kind)


func test_the_bonnet_and_roof_are_not_inside_out():
	# A face is drawn from the side its corners run clockwise on. The van's bonnet is all below half the
	# van's height, and was once wound as if it were the underside: the wheels showed through it.
	for kind: String in CARS:
		var car := _car(kind)
		var mesh: ArrayMesh = _look(car).get_node("Body").mesh
		var against_normals := 0
		var paint_facing_down := 0
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices := PackedInt32Array(range(vertices.size()))
			if arrays[Mesh.ARRAY_INDEX] != null:
				indices = arrays[Mesh.ARRAY_INDEX]
			var is_paint: bool = mesh.surface_get_material(surface).clearcoat_enabled
			for corner in range(0, indices.size(), 3):
				var a := vertices[indices[corner]]
				var b := vertices[indices[corner + 1]]
				var c := vertices[indices[corner + 2]]
				var face := (c - a).cross(b - a).normalized()
				if face.dot(normals[indices[corner]] + normals[indices[corner + 1]] + normals[indices[corner + 2]]) < 0.0:
					against_normals += 1
				var middle := (a + b + c) / 3.0
				if is_paint and face.y < -0.5 and middle.y > car.spec.height * 0.3 and absf(middle.x) < car.spec.width * 0.3:
					paint_facing_down += 1
		assert_eq(against_normals, 0, "%s: every face is drawn from the side it is lit from" % kind)
		assert_eq(paint_facing_down, 0, "%s: no paint on the bonnet, roof or boot faces down" % kind)


func test_the_arches_show_the_wheels():
	for kind: String in CARS:
		var spec: CarSpec = load("res://data/cars/%s.tres" % kind)
		var look: Dictionary = CarBody.STYLES[StringName(kind)]
		for axle: float in [-CarBody.axle_offset(spec), CarBody.axle_offset(spec)]:
			var over_wheel := CarBody._ring(look, spec, axle)
			assert_gt(over_wheel[0].y, spec.wheel_radius * 2.0, "%s: the sill rises over the tyre" % kind)
			var between := CarBody._ring(look, spec, 0.0)
			assert_lt(between[0].y, spec.wheel_radius, "%s: and sits low between the wheels" % kind)


func test_an_unknown_style_falls_back_to_the_saloon_with_a_warning():
	var car: Car = load(CARS.saloon).instantiate()
	_look(car).style = &"hovercraft"
	add_child_autofree(car)
	assert_push_warning("no body style")
	assert_eq(_look(car).style, &"saloon")
	assert_not_null(_look(car).get_node_or_null("Body"))


# --- the wheels ---


func test_every_wheel_is_drawn_with_a_tyre_a_rim_and_spokes():
	for kind: String in CARS:
		var car := _car(kind)
		for corner: String in ["FL", "FR", "RL", "RR"]:
			var spin: Node3D = car.get_node("Wheels/%s/Spin" % corner)
			for part: String in ["Tyre", "Rim", "Spokes"]:
				assert_not_null(spin.get_node_or_null(part), "%s %s has its %s" % [kind, corner, part])
			var tyre: MeshInstance3D = spin.get_node("Tyre")
			assert_almost_eq(tyre.mesh.get_aabb().size.x, car.spec.wheel_radius * 2.0, 0.001)
			# The tyre is a cylinder turned onto the axle: across the car.
			assert_almost_eq(absf((tyre.basis * Vector3.UP).x), 1.0, 0.001, "%s %s lies on its axle" % [kind, corner])


func test_the_wheels_turn_as_the_car_rolls_and_stop_when_locked():
	var car := _car("saloon")
	await _ticks(30)
	var spin: Node3D = car.get_node("Wheels/RL/Spin")
	var front_spin: Node3D = car.get_node("Wheels/FL/Spin")
	assert_almost_eq(spin.basis.get_euler().x, 0.0, 0.05, "still while parked")
	car.set_input(1.0, 0.0, 0.0, false)
	await _ticks(60)
	assert_gt(car.linear_velocity.dot(Vector3.FORWARD), 2.0, "it pulled away")
	var before := spin.basis
	var front_before := front_spin.basis
	await _ticks(3)
	var turned := (before.inverse() * spin.basis).get_euler().x
	# Rolling toward -Z, the top of the wheel goes forward: a turn backward about +X.
	assert_lt(turned, -0.05, "the rear wheel turns the way the car rolls")
	assert_lt((front_before.inverse() * front_spin.basis).get_euler().x, -0.05, "and so does the front")
	assert_almost_eq(spin.basis.x, Vector3.RIGHT, Vector3.ONE * 0.001, "about its axle")

	car.set_input(0.0, 0.0, 0.0, true)
	await _ticks(2)
	before = spin.basis
	await _ticks(3)
	assert_gt(car.linear_velocity.length(), 1.0, "still sliding")
	assert_almost_eq((before.inverse() * spin.basis).get_euler().x, 0.0, 0.001, "a handbraked rear wheel is locked")


func test_the_front_wheels_steer_with_the_physics_wheels():
	var car := _car("saloon")
	await _ticks(20)
	car.set_input(0.0, 0.0, 1.0, false)
	await _ticks(30)
	var front: Node3D = car.get_node("Wheels/FL")
	var rear: Node3D = car.get_node("Wheels/RL")
	assert_lt(front.rotation.y, -0.3, "full right lock turns the front wheel right")
	assert_almost_eq(rear.rotation.y, 0.0, 0.001, "the rear wheels do not steer")


# --- the lamps ---


func test_two_head_lamps_point_ahead_and_are_dipped():
	for kind: String in CARS:
		var car := _car(kind)
		var look := _look(car)
		assert_eq(look.headlights.size(), 2, kind)
		for lamp in look.headlights:
			assert_true(lamp is SpotLight3D)
			assert_true(lamp.visible, "%s: lit" % kind)
			assert_gt(lamp.light_energy, 1.0)
			var beam := -lamp.global_basis.z
			assert_gt(beam.dot(-car.global_basis.z), 0.99, "%s: along the car" % kind)
			assert_lt(beam.y, 0.0, "%s: dipped toward the road" % kind)
			assert_lt(lamp.position.z, -car.spec.length * 0.5 + 0.01, "%s: at the nose" % kind)
			assert_false(lamp.shadow_enabled, "%s: no shadow until the preset allows it" % kind)
			assert_true(lamp.is_in_group(LookPresets.HEADLIGHT_GROUP))
			assert_eq(lamp.light_cull_mask & (1 << (Rain.RENDER_LAYER - 1)), 0, "%s: the rain is left out" % kind)
		assert_lt(look.headlights[0].position.x, 0.0)
		assert_gt(look.headlights[1].position.x, 0.0)


func test_traffic_gets_one_unshadowed_beam_that_reaches_less_far():
	var car := _car("saloon")
	var look := _look(car)
	look.keep_headlights_unshadowed()
	look.use_one_beam()
	look.set_light_reach(45.0, 15.0)
	assert_true(look.headlights[0].visible)
	assert_false(look.headlights[1].visible, "one beam lights the road")
	assert_almost_eq(look.headlights[0].position.x, 0.0, 0.001, "from the middle of the nose")
	assert_eq(look.headlights[0].light_volumetric_fog_energy, 0.0, "and not the mist")
	var lens: StandardMaterial3D = look.get_node("HeadLampR").mesh.material
	assert_gt(lens.emission_energy_multiplier, 1.0, "both lenses still glow")
	for light: Light3D in [look.headlights[0], look.tail_glow, look.reverse_glow]:
		assert_true(light.distance_fade_enabled)
		assert_eq(light.distance_fade_begin, 45.0)
		assert_eq(light.distance_fade_length, 15.0)
	var env := Environment.new()
	var viewport := get_viewport()
	var msaa := viewport.msaa_3d
	var atlas := viewport.positional_shadow_atlas_size
	var scale := viewport.scaling_3d_scale
	var upscaler := viewport.scaling_3d_mode
	LookPresets.apply(env, viewport, "High")
	assert_false(look.headlights[0].shadow_enabled, "High does not shadow a lamp taken out of the preset's hands")
	viewport.msaa_3d = msaa
	viewport.positional_shadow_atlas_size = atlas
	viewport.scaling_3d_scale = scale
	viewport.scaling_3d_mode = upscaler
	# Switching the lamps off and on keeps it at one beam.
	look.headlights_on = false
	look.headlights_on = true
	assert_false(look.headlights[1].visible)


func test_cars_share_their_meshes_and_wear_their_own_paint():
	var red: Car = load(CARS.saloon).instantiate()
	var blue: Car = load(CARS.saloon).instantiate()
	_look(blue).paint = Color(0.07, 0.11, 0.2)
	blue.position = Vector3(6.0, 0.0, 0.0)
	add_child_autofree(red)
	add_child_autofree(blue)
	var red_body: MeshInstance3D = _look(red).get_node("Body")
	var blue_body: MeshInstance3D = _look(blue).get_node("Body")
	assert_same(red_body.mesh, blue_body.mesh, "one mesh for every saloon: a new car is not built from nothing")
	assert_same(red.get_node("Wheels/FL/Spin/Tyre").mesh, blue.get_node("Wheels/RR/Spin/Tyre").mesh)
	var van_body: MeshInstance3D = _look(_car("van", Vector3(12.0, 0.0, 0.0))).get_node("Body")
	assert_ne(van_body.mesh, red_body.mesh, "the van has its own")
	var painted := 0
	for surface in blue_body.mesh.get_surface_count():
		var worn: StandardMaterial3D = blue_body.get_active_material(surface)
		if worn.clearcoat_enabled:
			painted += 1
			assert_eq(worn.albedo_color, Color(0.07, 0.11, 0.2), "the blue car is blue")
			assert_eq((red_body.get_active_material(surface) as StandardMaterial3D).albedo_color, CarLook.DEFAULT_PAINT, "and the red one still red")
	assert_eq(painted, 1)


func test_head_lamps_cast_shadows_only_on_high():
	var look := _look(_car("saloon"))
	var env := Environment.new()
	var viewport := get_viewport()
	var msaa := viewport.msaa_3d
	var atlas := viewport.positional_shadow_atlas_size
	var scale := viewport.scaling_3d_scale
	var upscaler := viewport.scaling_3d_mode
	LookPresets.apply(env, viewport, "High")
	for lamp in look.headlights:
		assert_true(lamp.shadow_enabled, "High")
	LookPresets.apply(env, viewport, "Low")
	for lamp in look.headlights:
		assert_false(lamp.shadow_enabled, "Low")
	assert_true(LookPresets.headlight_shadows("High"))
	assert_false(LookPresets.headlight_shadows("Low"))
	viewport.msaa_3d = msaa
	viewport.positional_shadow_atlas_size = atlas
	viewport.scaling_3d_scale = scale
	viewport.scaling_3d_mode = upscaler


func test_the_tail_lamps_brighten_on_the_brake():
	var car := _car("saloon")
	var look := _look(car)
	var lens: StandardMaterial3D = look.get_node("TailLampL").mesh.material
	await _ticks(2)
	await get_tree().process_frame
	assert_false(look.brake_lights_lit())
	assert_almost_eq(lens.emission_energy_multiplier, CarLook.TAIL_EMISSION, 0.001, "tail lamps glow with the lights on")
	assert_almost_eq(look.tail_glow.light_energy, CarLook.TAIL_GLOW_ENERGY, 0.001)

	car.set_input(0.0, 0.6, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(look.brake_lights_lit())
	assert_almost_eq(lens.emission_energy_multiplier, CarLook.BRAKE_EMISSION, 0.001)
	assert_gt(CarLook.BRAKE_EMISSION, CarLook.TAIL_EMISSION * 3.0, "the brake is plainly brighter")
	assert_almost_eq(look.tail_glow.light_energy, CarLook.BRAKE_GLOW_ENERGY, 0.001)
	assert_same(look.get_node("TailLampR").mesh.material, lens, "both lamps")

	car.set_input(0.0, 0.0, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(look.brake_lights_lit())
	assert_almost_eq(lens.emission_energy_multiplier, CarLook.TAIL_EMISSION, 0.001)


func test_one_cars_brake_does_not_light_another():
	var first := _car("saloon")
	var second := _car("saloon", Vector3(6.0, 0.0, 0.0))
	first.set_input(0.0, 1.0, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(_look(first).brake_lights_lit())
	var other_lens: StandardMaterial3D = _look(second).get_node("TailLampL").mesh.material
	assert_almost_eq(other_lens.emission_energy_multiplier, CarLook.TAIL_EMISSION, 0.001)


func test_the_reverse_lamp_is_lit_only_in_reverse():
	var car := _car("van")
	var look := _look(car)
	var lens: StandardMaterial3D = look.get_node("ReverseLampL").mesh.material
	await get_tree().process_frame
	assert_false(look.reverse_glow.visible)
	assert_eq(lens.emission_energy_multiplier, 0.0)
	car.set_input(-1.0, 0.0, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(look.reverse_glow.visible)
	assert_almost_eq(lens.emission_energy_multiplier, CarLook.REVERSE_EMISSION, 0.001)
	assert_gt(look.reverse_glow.position.z, car.spec.length * 0.5, "behind the car")
	car.set_input(1.0, 0.0, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(look.reverse_glow.visible)


func test_lights_off_darkens_everything_but_the_brake():
	var car := _car("saloon")
	var look := _look(car)
	look.headlights_on = false
	for lamp in look.headlights:
		assert_false(lamp.visible)
	var lens: StandardMaterial3D = look.get_node("TailLampL").mesh.material
	assert_eq(lens.emission_energy_multiplier, 0.0)
	assert_false(look.tail_glow.visible)
	car.set_input(0.0, 1.0, 0.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_almost_eq(lens.emission_energy_multiplier, CarLook.BRAKE_EMISSION, 0.001, "a brake lamp works with the lights off")


# --- the windows ---


func test_side_windows_are_breakable_glass_inside_the_body():
	for kind: String in CARS:
		var car := _car(kind)
		var windows := _look(car).windows()
		assert_eq(windows.size(), 4 if kind == "saloon" else 2, kind)
		var left := 0
		for window in windows:
			assert_false(window.is_broken())
			var body: StaticBody3D = window.get_node("Whole")
			assert_eq(body.collision_layer, Breakable.GLASS_MASK, "%s: on the glass layer only" % kind)
			assert_eq(body.collision_mask, 0)
			assert_eq(car.collision_mask & Breakable.GLASS_MASK, 0, "%s: the car does not collide with its own glass" % kind)
			var at := car.to_local(window.global_position)
			assert_lt(absf(at.x), car.spec.width * 0.5, "%s: inside the body's width" % kind)
			assert_between(at.y, car.spec.height * 0.4, car.spec.height, "%s: in the upper half" % kind)
			# The pane's long side runs along the car.
			assert_almost_eq(absf((window.global_basis * Vector3.RIGHT).dot(car.global_basis.z)), 1.0, 0.001)
			if at.x < 0.0:
				left += 1
		assert_eq(left * 2, windows.size(), "%s: as many on each side" % kind)


func test_layer_3_is_named_for_breakable_glass():
	assert_eq(Breakable.LAYER_GLASS, 3)
	assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_3"), "breakable_glass")


func test_a_bullet_goes_through_the_door_and_reaches_the_windows():
	var car := _car("saloon")
	await _ticks(30)
	var look := _look(car)
	var window := look.windows()[0]
	var rifle := Weapon.new(load("res://data/weapons/kr_rifle.tres"))
	var ballistics := Ballistics.new(car.get_world_3d().direct_space_state)
	assert_eq(ballistics.collision_mask & Breakable.GLASS_MASK, Breakable.GLASS_MASK, "bullets hit the glass layer")
	var aim := window.global_position
	var hits := ballistics.trace(aim + Vector3.LEFT * 6.0, Vector3.RIGHT, 20.0, rifle)
	assert_gt(hits.size(), 1)
	assert_eq(hits[0].collider, car, "the bodywork is hit first")
	assert_eq(Ballistics.material_of(car), &"car_door", "and lets the bullet on at a door's cost")
	var struck: Array[Breakable] = []
	for hit in hits:
		if hit.collider.owner is Breakable:
			assert_eq(Ballistics.material_of(hit.collider), &"glass")
			struck.append(hit.collider.owner)
			hit.collider.owner.hit(hit.damage, hit.point, Vector3.RIGHT)
	assert_has(struck, window, "the window aimed at")
	assert_true(window.is_broken())


func test_a_frag_beside_the_car_breaks_its_windows():
	var car := _car("saloon")
	_look(car).setup_windows(context)
	await _ticks(30)
	var frag: Throwable = load("res://scenes/throwables/frag.tscn").instantiate()
	frag.freeze = true
	frag.position = Vector3(-3.0, 0.5, 0.0)
	add_child_autofree(frag)
	frag.arm(Throwable.Context.new(clock, null, null, DISTRICT))
	await _ticks(2)
	frag.detonate()
	assert_eq(_broken(_look(car)), [true, true, true, true] as Array[bool], "the blast query reaches the glass layer")
	assert_gt(debris.count(), 0, "the pieces went to the shared debris")
	assert_gt(heat.get_heat(DISTRICT), 0.0, "and breaking them counts")


func test_a_side_crash_breaks_that_sides_windows_on_the_next_frame():
	var car := _car("saloon")
	var look := _look(car)
	look.setup_windows(context)
	await _ticks(5)
	car.last_crash_from = Vector3.RIGHT
	car.crashed.emit(car.spec.mass * (CarLook.WINDOW_BREAK_SPEED_CHANGE + 1.0), null)
	assert_eq(_broken(look), [false, false, false, false] as Array[bool], "not inside the physics tick")
	await get_tree().process_frame
	# Left side first, then right.
	assert_eq(_broken(look), [false, false, true, true] as Array[bool], "the right-hand windows, and only those")
	assert_gt(debris.count(), 0)


func test_a_bump_breaks_no_glass():
	var car := _car("saloon")
	var look := _look(car)
	await _ticks(5)
	car.last_crash_from = Vector3.RIGHT
	car.crashed.emit(car.spec.mass * (CarLook.WINDOW_BREAK_SPEED_CHANGE - 1.0), null)
	await get_tree().process_frame
	assert_eq(_broken(look), [false, false, false, false] as Array[bool])


func test_a_hard_head_on_crash_breaks_every_window():
	var car := _car("saloon")
	var look := _look(car)
	await _ticks(5)
	car.last_crash_from = Vector3.FORWARD
	car.crashed.emit(car.spec.mass * (CarLook.WINDOW_BREAK_SPEED_CHANGE + 1.0), null)
	await get_tree().process_frame
	assert_eq(_broken(look), [false, false, false, false] as Array[bool], "not hard enough from the front")
	car.crashed.emit(car.spec.mass * CarLook.WINDOW_BREAK_SPEED_CHANGE / CarLook.WINDOW_FAR_SIDE_SHARE * 1.1, null)
	await get_tree().process_frame
	assert_eq(_broken(look), [true, true, true, true] as Array[bool])


func test_a_real_crash_says_where_it_came_from_and_breaks_the_glass():
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 4.0, 12.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(4.0, 2.0, 0.0)
	add_child_autofree(wall)
	var car := _car("saloon")
	var look := _look(car)
	look.setup_windows(context)
	await _ticks(40)
	watch_signals(car)
	# Thrown sideways, right side first, at the wall at 58 km/h: the tyres scrub off a good part of that
	# over the three metres to it.
	car.linear_velocity = Vector3.RIGHT * 16.0
	await _ticks(40)
	assert_signal_emitted(car, "crashed")
	assert_gt(car.last_crash_from.normalized().x, 0.8, "the hit came from the car's right")
	var broken := _broken(look)
	assert_true(broken[2] and broken[3], "the windows on the side that hit")
	assert_gt(debris.count(), 0)
