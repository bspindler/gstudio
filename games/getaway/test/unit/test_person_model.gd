extends GutTest
## The realistic people: that the fetched animations, made for another skeleton, move them as they should.


func _fetched() -> bool:
	if not PersonModel.available():
		pending("the people are not fetched; run tools/fetch_assets.sh to cover this test")
		return false
	return true


func _person(cast: Array[String] = PersonModel.DRIVER, which := 0) -> Node3D:
	var person := PersonModel.make(cast, which)
	add_child_autofree(person)
	return person


func _at(person: Node3D, bone: String) -> Vector3:
	var skeleton := PersonModel.skeleton_of(person)
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Bip01 " + bone)).origin


func _play(person: Node3D, animation: StringName, time := 0.0) -> void:
	var moves: AnimationPlayer = person.get_node("Moves")
	moves.play(animation)
	moves.seek(time, true)


func _everyone() -> Array[String]:
	return PersonModel.DRIVER + PersonModel.GUARDS + PersonModel.POLICE + PersonModel.STREET


func test_everyone_stands_upright_on_the_ground():
	if not _fetched():
		return
	for which in _everyone().size():
		var person := _person(_everyone(), which)
		_play(person, &"Idle")
		var who := _everyone()[which]
		assert_between(_at(person, "Head").y, 1.45, 1.75, who + ": head height")
		for side: String in ["L", "R"]:
			assert_between(_at(person, side + " Toe0").y, -0.05, 0.08, who + ": feet on the ground")
			assert_lt(_at(person, side + " Hand").y, _at(person, side + " UpperArm").y - 0.3, who + ": arms down")
			assert_gt(_at(person, side + " Toe0").z, _at(person, side + " Foot").z + 0.05, who + ": faces +Z")


func test_everyone_has_every_move():
	if not _fetched():
		return
	for which in _everyone().size():
		var moves: AnimationPlayer = _person(_everyone(), which).get_node("Moves")
		for animation: StringName in Humanoid.POSES.values() + Humanoid.ACTS.values():
			assert_true(moves.has_animation(animation), "%s: %s" % [_everyone()[which], animation])


func test_a_walk_swings_the_legs_and_keeps_a_foot_down():
	if not _fetched():
		return
	var person := _person()
	var length := (person.get_node("Moves") as AnimationPlayer).get_animation(&"Walk").length
	var furthest := 0.0
	for step in 12:
		_play(person, &"Walk", length * step / 12.0)
		furthest = maxf(furthest, absf(_at(person, "L Foot").z - _at(person, "R Foot").z))
		assert_between(minf(_at(person, "L Toe0").y, _at(person, "R Toe0").y), -0.07, 0.09, "step %d: on the ground" % step)
	assert_between(furthest, 0.3, 1.1, "a stride")


func test_aiming_puts_both_hands_out_ahead():
	if not _fetched():
		return
	for cast: Array[String] in [PersonModel.DRIVER, PersonModel.GUARDS, PersonModel.POLICE]:
		var person := _person(cast)
		_play(person, &"Pistol_Aim_Neutral")
		for side: String in ["L", "R"]:
			assert_gt(_at(person, side + " Hand").z, 0.3, cast[0] + " " + side)
			assert_between(_at(person, side + " Hand").y, 1.15, 1.6, cast[0] + " " + side)
		assert_lt(_at(person, "L Hand").distance_to(_at(person, "R Hand")), 0.25, cast[0] + ": hands together")


func test_falling_ends_on_the_ground():
	if not _fetched():
		return
	var person := _person()
	_play(person, &"Death01", 100.0)
	assert_lt(_at(person, "Head").y, 0.45)
	assert_lt(_at(person, "Pelvis").y, 0.4)


func test_what_is_held_is_turned_as_the_librarys_own_bone_is():
	if not _fetched():
		return
	var person := _person()
	var hand := PersonModel.frame(PersonModel.skeleton_of(person), "DEF-hand.R", "Held")
	_play(person, &"Pistol_Aim_Neutral")
	await wait_process_frames(2)
	assert_gt(hand.global_basis.y.z, 0.8, "along the fingers, which point ahead")


func test_people_of_one_build_share_their_animations():
	if not _fetched():
		return
	var first: AnimationPlayer = _person(PersonModel.STREET, 0).get_node("Moves")
	var second: AnimationPlayer = _person(PersonModel.STREET, 0).get_node("Moves")
	assert_same(first.get_animation_library(&""), second.get_animation_library(&""))
	assert_lt(PersonModel._builds.size(), 5, "men and women, not one each")


func test_nobody_is_a_child():
	# The set the people come from has children in it. They have no place in this game.
	var lock := FileAccess.get_file_as_string("res://assets.lock.json")
	assert_false(lock.contains("/Children/"))
	assert_false(lock.contains("_Child_"))
