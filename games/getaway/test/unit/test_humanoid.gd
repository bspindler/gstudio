extends GutTest
## The figure of someone on foot: the fetched, animated model with its head covered, and the plain figure that
## stands in when the model has not been fetched.


func _model_is_fetched() -> bool:
	return ResourceLoader.exists("res://assets_cache/quaternius/AnimationLibrary_Godot_Standard.gltf", "PackedScene")


func _figure(look := Humanoid.Look.ROBBER, plain := false) -> Humanoid:
	var figure := Humanoid.new()
	figure.look = look
	figure.plain_only = plain
	add_child_autofree(figure)
	return figure


func _animations(figure: Humanoid) -> AnimationPlayer:
	return figure.find_child("AnimationPlayer", true, false)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


# --- the plain figure ---


func test_plain_figure_stands_in_without_the_model():
	var figure := _figure(Humanoid.Look.ROBBER, true)
	assert_false(figure.has_model())
	var plain: Node3D = figure.get_node("Plain")
	assert_not_null(plain.get_node_or_null("Head"), "it has a head")
	assert_not_null(plain.get_node_or_null("Visor"), "with the face covered")
	assert_not_null(plain.get_node_or_null("Gun"))
	assert_eq(
		plain.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF,
		"it is posed on drawn frames, so it is not interpolated"
	)


func test_plain_figure_crouches_and_falls():
	var figure := _figure(Humanoid.Look.GUARD, true)
	var plain: Node3D = figure.get_node("Plain")
	figure.pose(&"crouch")
	await _frames(60)
	assert_almost_eq(plain.scale.y, Humanoid.CROUCH_SCALE, 0.05, "crouched")
	figure.pose(&"down")
	await _frames(60)
	assert_almost_eq(plain.rotation.x, PI * 0.5, 0.05, "on its back")
	assert_almost_eq(plain.scale.y, 1.0, 0.05)
	figure.pose(&"idle")
	await _frames(60)
	assert_almost_eq(plain.rotation.x, 0.0, 0.05, "up again")


func test_plain_figure_takes_every_pose_and_act():
	var figure := _figure(Humanoid.Look.POLICE, true)
	for pose: StringName in Humanoid.POSES:
		figure.pose(pose)
		assert_eq(figure.current_pose(), pose)
	for act: StringName in Humanoid.ACTS:
		figure.act(act)
	assert_eq(figure.current_act(), &"", "an act shows nothing on the plain figure")


func test_unknown_pose_is_refused():
	var figure := _figure(Humanoid.Look.ROBBER, true)
	figure.pose(&"moonwalk")
	assert_push_error("moonwalk")
	assert_eq(figure.current_pose(), &"idle", "the pose stays as it was")
	figure.act(&"juggle")
	assert_push_error("juggle")


# --- the model ---


func test_model_has_every_animation_the_poses_name():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var figure := _figure()
	assert_true(figure.has_model())
	var animations := _animations(figure)
	for pose: StringName in Humanoid.POSES:
		assert_true(animations.has_animation(Humanoid.POSES[pose]), "pose %s" % pose)
		figure.pose(pose)
		assert_eq(animations.assigned_animation, String(Humanoid.POSES[pose]), "pose %s plays its animation" % pose)
	for act: StringName in Humanoid.ACTS:
		assert_true(animations.has_animation(Humanoid.ACTS[act]), "act %s" % act)


func test_model_moving_poses_loop_and_falling_does_not():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var animations := _animations(_figure())
	for pose: StringName in [&"idle", &"armed", &"walk", &"run", &"sprint", &"crouch", &"crouch_walk"]:
		assert_eq(animations.get_animation(Humanoid.POSES[pose]).loop_mode, Animation.LOOP_LINEAR, "%s loops" % pose)
	assert_eq(animations.get_animation(Humanoid.POSES[&"down"]).loop_mode, Animation.LOOP_NONE, "falling plays once")


func test_model_faces_the_way_bodies_face():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var figure := _figure()
	figure.pose(&"aim")
	await _frames(30)
	var gun: Node3D = figure.find_child("Gun", true, false)
	assert_lt(gun.global_position.z, -0.25, "the gun is held out along -Z, the way a body faces")


func test_no_look_shows_a_face():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	for look: Humanoid.Look in [Humanoid.Look.ROBBER, Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		var figure := _figure(look)
		var cover: BoneAttachment3D = figure.find_child("HeadCover", true, false)
		assert_not_null(cover, "look %d has its head covered" % look)
		if cover == null:
			continue
		assert_eq(cover.bone_name, "DEF-head", "the cover rides on the head")
		assert_gt(cover.get_child_count(), 1, "a mask or helmet, and something over the eyes")
		assert_eq(
			cover.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF,
			"it moves with the animation, on drawn frames"
		)
		# Measured from the head bone, at the base of the skull: the mannequin's head reaches 0.26 m above it.
		var top := -INF
		var bottom := INF
		for part: MeshInstance3D in cover.get_children():
			var box := part.transform * part.get_aabb()
			top = maxf(top, box.end.y)
			bottom = minf(bottom, box.position.y)
		assert_gt(top, 0.265, "look %d: over the top of the head" % look)
		assert_lt(bottom, -0.05, "look %d: down round the neck" % look)


func test_model_is_dressed_for_its_look():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var police := _figure(Humanoid.Look.POLICE)
	var robber := _figure(Humanoid.Look.ROBBER)
	var police_body: MeshInstance3D = police.find_child("Mannequin", true, false)
	var robber_body: MeshInstance3D = robber.find_child("Mannequin", true, false)
	var police_cloth := police_body.get_surface_override_material(0) as StandardMaterial3D
	var robber_cloth := robber_body.get_surface_override_material(0) as StandardMaterial3D
	assert_not_null(police_cloth, "the mannequin's own colours are replaced")
	assert_not_null(robber_cloth)
	assert_ne(police_cloth.albedo_color, robber_cloth.albedo_color, "police and robbers dress differently")


const _JACKET: Array[String] = [
	"JacketBody", "JacketWaist", "JacketHem", "JacketCollar", "JacketZip", "JacketZipWaist",
	"JacketSleeveL", "JacketSleeveR", "JacketCuffL", "JacketCuffR",
]


func test_only_the_robber_wears_the_jacket():
	assert_eq(_figure().has_model(), _model_is_fetched())
	if not _model_is_fetched():
		return
	for look: Humanoid.Look in [Humanoid.Look.ROBBER, Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		var figure := _figure(look)
		for part: String in _JACKET:
			var worn := figure.find_child(part, true, false)
			assert_eq(worn != null, look == Humanoid.Look.ROBBER, "look %d: %s" % [look, part])


func test_the_jacket_is_darker_than_the_body_and_leaves_the_gun_clear():
	var figure := _figure()
	assert_eq(figure.has_model(), _model_is_fetched())
	if not _model_is_fetched():
		return
	var mannequin: MeshInstance3D = figure.find_child("Mannequin", true, false)
	var body := (mannequin.get_surface_override_material(0) as StandardMaterial3D).albedo_color
	var jacket: MeshInstance3D = figure.find_child("JacketBody", true, false)
	var cloth := (jacket.material_override as StandardMaterial3D).albedo_color
	assert_lt(cloth.get_luminance(), body.get_luminance() * 0.6, "clearly darker")
	figure.pose(&"aim")
	await _frames(30)
	var slide: MeshInstance3D = figure.find_child("Slide", true, false)
	var from_jacket := jacket.global_transform.affine_inverse() * slide.global_position
	assert_gt(Vector2(from_jacket.x, from_jacket.z).length(), 0.25, "the gun is well out of the jacket")


func test_an_act_plays_once_then_the_pose_carries_on():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var figure := _figure()
	var animations := _animations(figure)
	figure.pose(&"aim")
	figure.act(&"fire")
	assert_eq(figure.current_act(), &"fire")
	assert_eq(animations.assigned_animation, String(Humanoid.ACTS[&"fire"]))
	figure.pose(&"run")
	assert_eq(animations.assigned_animation, String(Humanoid.ACTS[&"fire"]), "a new pose waits for the act to finish")
	await wait_for_signal(animations.animation_finished, 3.0)
	assert_eq(figure.current_act(), &"")
	assert_eq(animations.assigned_animation, String(Humanoid.POSES[&"run"]), "then the latest pose plays")


func test_going_down_cuts_an_act_short():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var figure := _figure()
	var animations := _animations(figure)
	figure.act(&"reload")
	figure.pose(&"down")
	assert_eq(figure.current_act(), &"")
	assert_eq(animations.assigned_animation, String(Humanoid.POSES[&"down"]))
	figure.act(&"fire")
	assert_eq(animations.assigned_animation, String(Humanoid.POSES[&"down"]), "someone who is down does nothing")


func test_speed_plays_a_walk_faster():
	if not _model_is_fetched():
		pending("the humanoid model is not fetched; run tools/fetch_assets.sh to cover this test")
		return
	var figure := _figure()
	var animations := _animations(figure)
	figure.pose(&"walk", 1.5)
	assert_almost_eq(animations.speed_scale, 1.5, 0.001)
	figure.pose(&"walk", 0.8)
	assert_almost_eq(animations.speed_scale, 0.8, 0.001, "the same pose again changes only the speed")


func test_a_model_that_is_not_the_one_expected_warns_once_for_any_number_of_figures():
	var wrong := PackedScene.new()
	var stand_in := Node3D.new()
	wrong.pack(stand_in)
	stand_in.free()
	for i in 3:
		var figure := Humanoid.new()
		figure.plain_only = true
		add_child_autofree(figure)
		assert_false(figure._build_model(wrong), "figure %d refuses it" % i)
	assert_push_warning_count(1, "one warning, however many figures")


func test_police_wear_a_reflective_band_and_guards_carry_a_torch():
	var kits := {}
	for look: int in [Humanoid.Look.ROBBER, Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		for plain: bool in [true, false]:
			var figure := Humanoid.new()
			figure.look = look
			figure.plain_only = plain
			add_child_autofree(figure)
			if not plain and not figure.has_model():
				continue
			var band := figure.find_child("Band", true, false) as MeshInstance3D
			var torch := figure.find_child("Torch", true, false) as SpotLight3D
			kits[[look, plain]] = [band != null, torch != null]
			if band != null:
				var material := band.mesh.surface_get_material(0) as StandardMaterial3D
				assert_true(material.emission_enabled, "the band shows in the dark")
			if torch != null:
				assert_false(torch.shadow_enabled, "a torch on every guard casts no shadows: too dear")
	for key: Array in kits:
		var wants := [key[0] == Humanoid.Look.POLICE, key[0] == Humanoid.Look.GUARD]
		assert_eq(kits[key], wants, "look %d, plain %s: [band, torch]" % key)


func test_cloth_can_be_made_out_in_the_dark():
	var figure := Humanoid.new()
	figure.plain_only = true
	add_child_autofree(figure)
	var torso := figure.find_child("Torso", true, false) as MeshInstance3D
	var material := torso.mesh.surface_get_material(0) as StandardMaterial3D
	assert_true(material.emission_enabled)
	assert_between(material.emission_energy_multiplier, 0.02, 0.2, "a trace of light, not a glow")
	assert_true(material.rim_enabled)


# The plain figure is there with or without the fetched model, and is dressed from the same look.
func test_the_robber_catches_less_light_at_the_edges_than_the_police():
	var torsos: Array[StandardMaterial3D] = []
	for look: Humanoid.Look in [Humanoid.Look.ROBBER, Humanoid.Look.POLICE]:
		var torso := _figure(look, true).find_child("Torso", true, false) as MeshInstance3D
		torsos.append(torso.mesh.surface_get_material(0) as StandardMaterial3D)
	var robber := torsos[0]
	var police := torsos[1]
	assert_true(robber.rim_enabled, "still an edge to make the robber out by")
	assert_gt(robber.rim, 0.0)
	assert_lt(robber.rim, police.rim, "no pale outline over dark clothes")
	assert_gt(robber.rim_tint, police.rim_tint, "what edge there is takes the colour of the cloth")


func test_the_robber_wears_trousers_darker_than_the_jacket():
	var figure := _figure(Humanoid.Look.ROBBER, true)
	var torso := figure.find_child("Torso", true, false) as MeshInstance3D
	var leg := figure.find_child("LegLeft", true, false) as MeshInstance3D
	var jacket := (torso.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color
	var trousers := (leg.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color
	assert_gt(jacket.get_luminance(), trousers.get_luminance() * 3.0, "two garments, not one shape")
	assert_lt(jacket.get_luminance(), 0.15, "and both are dark")


func test_the_robber_gives_off_far_less_light_than_guards_and_police():
	var cloths := {}
	for look: Humanoid.Look in [Humanoid.Look.ROBBER, Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		var torso := _figure(look, true).find_child("Torso", true, false) as MeshInstance3D
		cloths[look] = torso.mesh.surface_get_material(0) as StandardMaterial3D
	var robber: StandardMaterial3D = cloths[Humanoid.Look.ROBBER]
	var guard: StandardMaterial3D = cloths[Humanoid.Look.GUARD]
	assert_lt(robber.emission_energy_multiplier, guard.emission_energy_multiplier * 0.5)
	assert_lt(
		robber.emission.get_luminance() * robber.emission_energy_multiplier,
		guard.emission.get_luminance() * guard.emission_energy_multiplier * 0.2,
		"dark clothes stay dark"
	)
	assert_true(robber.emission.is_equal_approx(robber.albedo_color), "the cloth's own colour, not lightened")
	for look: Humanoid.Look in [Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		var cloth: StandardMaterial3D = cloths[look]
		assert_almost_eq(cloth.emission_energy_multiplier, 0.1, 0.001, "look %d still reads at night" % look)
		assert_true(cloth.emission.is_equal_approx(cloth.albedo_color.lightened(0.25)), "look %d" % look)
