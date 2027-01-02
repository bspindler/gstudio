extends GutTest
## The fronts on the buildings (Facades): they change what a street looks like and nothing about how it plays.

const _LOT := Rect2(0.0, 0.0, 60.0, 20.0)


func after_each():
	Facades._available = -1


func _lot(kind := "shops_flats", seed_value := 3) -> BuildingKit.Batch:
	var batch := BuildingKit.Batch.new()
	BuildingKit.fill_lot(batch, _LOT, kind, Rng.new(seed_value))
	return batch


func _missing() -> bool:
	if Facades.available():
		return false
	pending("the street models are not fetched")
	return true


func _fronts(batch: BuildingKit.Batch, seed_value := 3) -> Node3D:
	var parent := Node3D.new()
	add_child_autofree(parent)
	Facades.dress(parent, batch.fronts, seed_value)
	return parent


func test_every_building_says_which_sides_face_a_street():
	var batch := _lot()
	assert_gt(batch.fronts.size(), 1)
	var length := 0.0
	for front in batch.fronts:
		assert_has(front.sides, 0)
		assert_has(front.sides, 2)
		length += front.plot.size.x
	assert_almost_eq(length, _LOT.size.x, 0.01)


func test_without_the_models_there_are_no_fronts_and_the_plain_city_is_whole():
	Facades._available = 0
	var batch := _lot()
	assert_eq(_fronts(batch).get_child_count(), 0)
	assert_true(batch._surfaces.has("windows"))


func test_what_is_solid_is_the_same_with_and_without_the_models():
	if _missing():
		return
	for kind: String in ["shops_flats", "warehouse", "backdrop"]:
		Facades._available = 1
		var with_fronts := _lot(kind)
		Facades._available = 0
		var plain := _lot(kind)
		assert_eq(with_fronts.boxes, plain.boxes, kind)
		assert_eq(with_fronts.hulls, plain.hulls, kind)
		assert_eq(with_fronts.fronts, plain.fronts, kind)


func test_the_fronts_add_nothing_solid():
	if _missing():
		return
	var parent := _fronts(_lot())
	assert_gt(parent.find_children("*", "MultiMeshInstance3D", true, false).size(), 5)
	assert_eq(parent.find_children("*", "CollisionObject3D", true, false).size(), 0)


func test_panels_cover_every_side_from_the_pavement_to_the_roof():
	if _missing():
		return
	var batch := _lot()
	var high := 0.0
	for front in batch.fronts:
		high = maxf(high, front.height)
	var all := AABB(Vector3(30.0, 2.0, 10.0), Vector3.ZERO)
	for node in _fronts(batch).find_children("*", "MultiMeshInstance3D", true, false):
		var many := node as MultiMeshInstance3D
		if many.visibility_range_end == Facades.REACH_M:
			all = all.merge(many.transform * many.multimesh.get_aabb())
	assert_almost_eq(all.position.x, 0.0, 0.5)
	assert_almost_eq(all.end.x, 60.0, 0.5)
	assert_between(all.position.y, 0.0, 0.3)
	assert_between(all.end.y, high, high + 1.0)


func test_the_same_seed_gives_the_same_fronts():
	if _missing():
		return
	var batch := _lot()
	var counts: Array = []
	for i in 2:
		var found: Array[int] = []
		for node in _fronts(batch, 8).find_children("*", "MultiMeshInstance3D", true, false):
			found.append((node as MultiMeshInstance3D).multimesh.instance_count)
		counts.append(found)
	assert_eq(counts[0], counts[1])


func test_the_hideouts_ground_floor_is_left_as_it_is():
	if _missing():
		return
	var batch := BuildingKit.Batch.new()
	BuildingKit.landmark(batch, Rect2(0.0, 0.0, 20.0, 20.0), "brick", Vector3(20.0, 0.0, 10.0), Vector3.RIGHT, 5.0, Rng.new(1))
	for node in _fronts(batch).find_children("*", "MultiMeshInstance3D", true, false):
		var many := node as MultiMeshInstance3D
		assert_gt((many.transform * many.multimesh.get_aabb()).position.y, BuildingKit.GROUND_FLOOR_M - 0.6)
