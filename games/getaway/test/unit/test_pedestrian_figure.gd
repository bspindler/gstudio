extends GutTest
## What someone in the street looks like, and that the figure does what the pedestrian is doing.


func _walker(seed_value: int, beat := PackedVector3Array()) -> Pedestrian:
	var walker := Pedestrian.new()
	walker.setup(beat, 0, 1, Rng.new(seed_value))
	add_child_autofree(walker)
	return walker


func _figure(walker: Pedestrian) -> Humanoid:
	return walker.get_node("Figure")


func test_a_pedestrian_is_a_dressed_person_with_no_gun():
	var figure := _figure(_walker(1))
	assert_eq(figure.look, Humanoid.Look.CIVILIAN)
	assert_null(figure.find_child("Gun", true, false))
	if not figure.has_model():
		pending("the model is not fetched")
		return
	for part: String in ["Coat", "Collar", "HeadCover"]:
		assert_not_null(figure.find_child(part, true, false), part)


func test_the_plain_figure_has_no_gun_either():
	var figure := Humanoid.new()
	figure.look = Humanoid.Look.CIVILIAN
	figure.plain_only = true
	add_child_autofree(figure)
	assert_null(figure.find_child("Gun", true, false))
	assert_not_null(figure.find_child("ArmLeft", true, false))


func test_people_differ_and_some_carry_umbrellas():
	var outfits := {}
	var umbrellas := 0
	for i in 40:
		var figure := _figure(_walker(i))
		outfits[posmod(figure.outfit, Humanoid._OUTFITS.size())] = true
		umbrellas += int(figure.umbrella >= 0)
	assert_gt(outfits.size(), 3)
	assert_between(umbrellas, 6, 28)


func test_the_figure_walks_runs_falls_and_gets_up():
	var walker := _walker(3, PackedVector3Array([Vector3(0.0, 0.0, -50.0), Vector3(50.0, 0.0, -50.0)]))
	var figure := _figure(walker)
	await wait_physics_frames(3)
	assert_eq(figure.current_pose(), &"walk")
	walker.scatter(Vector3(0.0, 0.0, 5.0))
	await wait_physics_frames(2)
	assert_eq(figure.current_pose(), &"run")
	walker.hit_by_gunfire(Vector3.RIGHT)
	await wait_physics_frames(2)
	assert_eq(figure.current_pose(), &"down")
	await wait_physics_frames(ceili((Pedestrian.DOWN_SECONDS + 0.2) * 60.0))
	assert_ne(figure.current_pose(), &"down")


func test_an_umbrella_is_dropped_by_someone_running():
	var figure := Humanoid.new()
	figure.look = Humanoid.Look.CIVILIAN
	figure.umbrella = 0
	add_child_autofree(figure)
	if not figure.has_model():
		pending("the model is not fetched")
		return
	var umbrella: Node3D = figure.get_node("Umbrella")
	assert_true(umbrella.visible)
	figure.hold_umbrella(false)
	assert_false(umbrella.visible)


const _COAT_FRONT: Array[String] = ["Front", "FrontSkirt", "LapelL", "LapelR", "Belt", "Zip", "ZipSkirt"]


func _model_is_fetched() -> bool:
	return ResourceLoader.exists("res://assets_cache/quaternius/AnimationLibrary_Godot_Standard.gltf", "PackedScene")


func _dressed(look: Humanoid.Look, outfit := 0) -> Humanoid:
	var figure := Humanoid.new()
	figure.look = look
	figure.outfit = outfit
	add_child_autofree(figure)
	return figure


func _part_of(figure: Humanoid, part: String) -> MeshInstance3D:
	return figure.find_child(part, true, false) as MeshInstance3D


func test_coats_have_a_front_a_belt_and_lapels_or_a_zip():
	assert_eq(_dressed(Humanoid.Look.CIVILIAN).has_model(), _model_is_fetched())
	if not _model_is_fetched():
		return
	for outfit in Humanoid._OUTFITS.size():
		var figure := _dressed(Humanoid.Look.CIVILIAN, outfit)
		var hooded: bool = Humanoid._OUTFITS[outfit].hat == &"hood"
		var wants: Array = ["Belt", "Zip", "ZipSkirt"] if hooded else ["Belt", "Front", "FrontSkirt", "LapelL", "LapelR"]
		for part: String in _COAT_FRONT:
			assert_eq(_part_of(figure, part) != null, part in wants, "outfit %d: %s" % [outfit, part])
		for part: String in wants:
			var worn := _part_of(figure, part)
			if worn == null:
				continue
			if part != "Belt":
				assert_gt(worn.position.z, 0.1, "outfit %d: %s is on the front" % [outfit, part])
			var coat := (_part_of(figure, "Body").material_override as StandardMaterial3D).albedo_color
			var colour := (worn.material_override as StandardMaterial3D).albedo_color
			if part.begins_with("Zip"):
				assert_ne(colour, coat, "the zip stands out")
			else:
				assert_lt(colour.get_luminance(), coat.get_luminance(), "outfit %d: %s is darker" % [outfit, part])


func test_two_people_in_one_outfit_share_the_coat():
	assert_eq(_dressed(Humanoid.Look.CIVILIAN).has_model(), _model_is_fetched())
	if not _model_is_fetched():
		return
	for outfit: int in [0, 1]:
		var first := _dressed(Humanoid.Look.CIVILIAN, outfit)
		var second := _dressed(Humanoid.Look.CIVILIAN, outfit + Humanoid._OUTFITS.size())
		for part: String in _COAT_FRONT + ["Skirt"]:
			var one := _part_of(first, part)
			if one == null:
				continue
			assert_same(one.mesh, _part_of(second, part).mesh, part)
			assert_same(one.material_override, _part_of(second, part).material_override, part)


func test_only_people_in_the_street_wear_the_coat():
	for look: Humanoid.Look in [Humanoid.Look.ROBBER, Humanoid.Look.GUARD, Humanoid.Look.POLICE]:
		var figure := _dressed(look)
		for part: String in _COAT_FRONT + ["Skirt"]:
			assert_null(_part_of(figure, part), "look %d: %s" % [look, part])


func test_legs_stay_inside_the_coat_at_a_walk():
	var figure := _dressed(Humanoid.Look.CIVILIAN)
	assert_eq(figure.has_model(), _model_is_fetched())
	if not _model_is_fetched():
		return
	var skirt := _part_of(figure, "Skirt")
	var cone := skirt.mesh as CylinderMesh
	# The hem, measured in the skirt's own space, which leans and is deeper than it is wide.
	var hem := -cone.height * 0.5
	assert_lt(skirt.position.y + hem, -0.28, "the coat reaches down toward the knee")
	assert_gt(cone.bottom_radius, cone.top_radius + 0.05, "and flares")
	var into_skirt := skirt.transform.affine_inverse()
	var skeleton: Skeleton3D = figure.find_child("Skeleton3D", true, false)
	var animations: AnimationPlayer = figure.find_child("AnimationPlayer", true, false)
	figure.pose(&"walk")
	var length := animations.get_animation(Humanoid.POSES[&"walk"]).length
	var worst := 0.0
	for step in 24:
		animations.seek(length * step / 24.0, true)
		var hips := into_skirt * skeleton.get_bone_global_pose(skeleton.find_bone("DEF-hips")).affine_inverse()
		for side: String in ["L", "R"]:
			var top := hips * skeleton.get_bone_global_pose(skeleton.find_bone("DEF-thigh." + side)).origin
			var knee := hips * skeleton.get_bone_global_pose(skeleton.find_bone("DEF-shin." + side)).origin
			var leg := knee if knee.y >= hem else top.lerp(knee, (top.y - hem) / (top.y - knee.y))
			var radius := lerpf(cone.bottom_radius, cone.top_radius, (leg.y - hem) / cone.height)
			# The leg is about 5 cm thick each side of its bone there.
			worst = maxf(worst, Vector2(leg.x, leg.z).length() / radius + 0.05 / radius)
	assert_between(worst, 0.3, 1.0, "the furthest a leg reaches, as a share of the coat's width there")
