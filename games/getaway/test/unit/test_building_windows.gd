extends GutTest

const _PLOT := Rect2(10.0, 20.0, 20.0, 14.0)


# The corners of every window drawn, four to a quad, side by side in the order they were added.
func _corners(batch: BuildingKit.Batch) -> PackedVector3Array:
	return batch._surfaces["windows"].vertices


func test_a_band_is_separate_windows_with_wall_between_them():
	var batch := BuildingKit.Batch.new()
	BuildingKit.window_band(batch, _PLOT, 4.9, 1.5, Rng.new(1))
	var corners := _corners(batch)
	# 2 m bays on sides 18 m and 12 m long once the corners are left bare.
	assert_eq(corners.size(), (9 + 6 + 9 + 6) * 4)
	for i in range(0, 8 * 4, 4):
		assert_between(corners[i].distance_to(corners[i + 1]), 0.5, 1.5, "window width")
		assert_gt(corners[i + 1].distance_to(corners[i + 4]), 0.5, "wall between windows")
	var allowed := _PLOT.grow(0.05)
	for corner in corners:
		assert_true(allowed.has_point(Vector2(corner.x, corner.z)), "window stays on its side of the plot")
	assert_eq(batch.boxes.size(), 0, "windows are not solid")


func test_each_strip_still_draws_two_numbers():
	var used := Rng.new(5)
	BuildingKit.window_band(BuildingKit.Batch.new(), _PLOT, 4.9, 1.5, used)
	var expected := Rng.new(5)
	for side in 4:
		expected.randi_range(0, 31)
		expected.randi_range(0, 15)
	assert_eq(used.randf(), expected.randf())
