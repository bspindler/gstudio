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


func test_a_lit_window_has_glazing_bars_across_it():
	var images := BuildingKit._window_images()
	var glass: Image = images[0]
	var light: Image = images[1]
	var cell := BuildingKit._WINDOW_PX
	var lit := Vector2i(-1, -1)
	for row in BuildingKit._WINDOW_ROWS:
		for col in BuildingKit._WINDOW_COLS:
			if lit.x < 0 and light.get_pixel(col * cell + 6, row * cell + 4).get_luminance() > 0.1:
				lit = Vector2i(col, row) * cell
	assert_gte(lit.x, 0, "some window is lit")
	# One pixel on the upright, one on the crossbar, then one in each of the four panes between them.
	for bar: Vector2i in [Vector2i(cell / 2, 8), Vector2i(8, cell / 2)]:
		assert_lt(light.get_pixelv(lit + bar).get_luminance(), 0.01, "bar gives no light")
		assert_lt(glass.get_pixelv(lit + bar).get_luminance(), 0.08, "bar is dark")
	for pane: Vector2i in [Vector2i(8, 8), Vector2i(24, 8), Vector2i(8, 24), Vector2i(24, 24)]:
		assert_gt(light.get_pixelv(lit + pane).get_luminance(), 0.1, "pane is lit")


func test_each_strip_still_draws_two_numbers():
	var used := Rng.new(5)
	BuildingKit.window_band(BuildingKit.Batch.new(), _PLOT, 4.9, 1.5, used)
	var expected := Rng.new(5)
	for side in 4:
		expected.randi_range(0, 31)
		expected.randi_range(0, 15)
	assert_eq(used.randf(), expected.randf())
