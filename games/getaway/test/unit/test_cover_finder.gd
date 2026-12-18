extends GutTest
## Finding a place behind cover that hides someone from a threat and still gives them a shot at it.

var _always := func(_origin: Vector3) -> bool: return true


func before_each():
	_add_box("TestPlane", Vector3(400.0, 2.0, 400.0), Vector3(0.0, -1.0, 0.0))


func _add_box(box_name: String, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _space() -> PhysicsDirectSpaceState3D:
	return get_tree().root.get_world_3d().direct_space_state


func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func test_finds_the_side_of_a_crate_away_from_the_threat():
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	await _settle()
	var spot := CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always)
	assert_ne(spot, Vector3.INF, "the crate is cover")
	assert_almost_eq(spot.z, -4.5 + Cover.STAND_OFF, 0.05, "on the near side, the crate between it and the threat")
	assert_between(spot.x, 3.0, 5.0)


func test_no_cover_on_open_ground():
	await _settle()
	assert_eq(CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always), Vector3.INF)


func test_cover_on_the_threats_side_is_no_cover():
	# The only face in view looks at the threat: standing against it hides nothing.
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(0.0, 0.5, 5.0))
	await _settle()
	assert_eq(CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always), Vector3.INF)


func test_a_place_with_no_shot_is_not_taken():
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	await _settle()
	var never := func(_origin: Vector3) -> bool: return false
	assert_eq(CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], never), Vector3.INF)


func test_the_shot_is_asked_for_from_where_the_gun_would_be():
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	await _settle()
	var asked: Array[Vector3] = []
	var note := func(origin: Vector3) -> bool:
		asked.append(origin)
		return true
	var spot := CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], note)
	assert_gt(asked.size(), 0)
	assert_almost_eq(asked[0].y, Cover.HEAD_HEIGHT, 0.01, "over the top of low cover")
	assert_almost_eq(asked[0].z, spot.z, 0.5)


func test_a_wall_too_long_to_lean_round_is_no_cover():
	_add_box("Wall", Vector3(30.0, 3.0, 0.5), Vector3(0.0, 1.5, -5.0))
	await _settle()
	assert_eq(CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always), Vector3.INF)


func test_a_place_someone_else_has_is_passed_over():
	_add_box("Crate", Vector3(2.0, 1.0, 1.0), Vector3(4.0, 0.5, -5.0))
	_add_box("FarCrate", Vector3(2.0, 1.0, 1.0), Vector3(-6.0, 0.5, -8.0))
	await _settle()
	var first := CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always)
	assert_gt(first.x, 0.0, "the nearer crate")
	var taken: Array[Vector3] = []
	for step in 20:
		taken.append(Vector3(2.5 + step * 0.15, 0.0, first.z))
	var second := CoverFinder.find(_space(), Vector3.ZERO, Vector3(0.0, 0.0, -20.0), [], _always, taken)
	assert_lt(second.x, 0.0, "with that one full, the other crate")


func test_shields_means_the_cover_is_between_the_spot_and_the_threat():
	assert_true(CoverFinder.shields(Vector3.BACK, Vector3.ZERO, Vector3(0.0, 0.0, -20.0)))
	assert_false(CoverFinder.shields(Vector3.BACK, Vector3.ZERO, Vector3(0.0, 0.0, 20.0)), "the threat is behind")
	assert_false(CoverFinder.shields(Vector3.BACK, Vector3.ZERO, Vector3(20.0, 0.0, -2.0)), "the threat is off to the side")
