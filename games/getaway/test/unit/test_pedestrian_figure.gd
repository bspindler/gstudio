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
	assert_eq(figure.has_model(), PersonModel.available())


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
		outfits[posmod(figure.outfit, PersonModel.STREET.size())] = true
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


func test_an_umbrella_is_in_the_hand():
	var figure := Humanoid.new()
	figure.look = Humanoid.Look.CIVILIAN
	figure.umbrella = 0
	add_child_autofree(figure)
	if not figure.has_model():
		pending("the people are not fetched")
		return
	figure.pose(&"walk")
	await wait_process_frames(20)
	var skeleton := PersonModel.skeleton_of(figure.get_node("Person"))
	# What a modifier has done to the bones is undone once they are drawn, so it is looked at as it happens.
	var hands: Array[Vector3] = []
	skeleton.skeleton_updated.connect(func() -> void:
		hands.append(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Bip01 R Finger2")).origin))
	await wait_process_frames(3)
	assert_gt(hands.size(), 0)
	if hands.is_empty():
		return
	var shaft: Node3D = figure.get_node("Umbrella")
	var along: Vector3 = shaft.global_basis.y.normalized()
	var off: Vector3 = hands.back() - shaft.global_position
	assert_lt((off - along * off.dot(along)).length(), 0.07, "the hand is at the shaft")
	assert_between(off.dot(along), -0.1, 0.4, "near its foot")


func test_an_umbrella_is_dropped_by_someone_running():
	var figure := Humanoid.new()
	figure.look = Humanoid.Look.CIVILIAN
	figure.umbrella = 0
	add_child_autofree(figure)
	if not figure.has_model():
		pending("the people are not fetched")
		return
	var umbrella: Node3D = figure.get_node("Umbrella")
	assert_true(umbrella.visible)
	figure.hold_umbrella(false)
	assert_false(umbrella.visible)
