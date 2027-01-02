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


func test_each_upper_window_has_a_stone_sill_under_it():
	var batch := BuildingKit.Batch.new()
	BuildingKit.window_band(batch, _PLOT, 4.9, 1.5, Rng.new(1))
	var panes := _corners(batch)
	var stone: PackedVector3Array = batch._surfaces["concrete"].vertices
	# Five faces of four corners to a sill: the back is against the wall.
	var per_sill := 5 * 4
	var windows := panes.size() / 4
	assert_eq(stone.size(), windows * per_sill)
	for i in windows:
		var pane := AABB(panes[i * 4], Vector3.ZERO)
		for corner in 4:
			pane = pane.expand(panes[i * 4 + corner])
		var sill := AABB(stone[i * per_sill], Vector3.ZERO)
		for corner in per_sill:
			sill = sill.expand(stone[i * per_sill + corner])
		assert_almost_eq(sill.end.y, pane.position.y, 0.001, "sill sits under its window")
		# The pane is flat along one of x and z: that is the way out of the wall.
		var wide := 0 if pane.size.x > pane.size.z else 2
		var deep := 2 - wide
		assert_between(sill.size[wide] - pane.size[wide], 0.05, 0.3, "a little wider than the pane")
		assert_almost_eq(sill.get_center()[wide], pane.get_center()[wide], 0.001, "centred under it")
		assert_almost_eq(sill.size[deep], 0.1, 0.001, "proud of the wall")
		assert_false(_PLOT.has_point(Vector2(sill.get_center().x, sill.get_center().z)), "outside the wall")
	assert_eq(batch.boxes.size(), 0, "sills are not solid")


func test_display_panes_have_their_own_material_and_upper_floors_keep_theirs():
	var shop := BuildingKit.Batch.new()
	BuildingKit.shopfront(shop, _PLOT, _PLOT, Rng.new(1))
	assert_false(shop._surfaces.has("windows"))
	# 3 m bays on sides 18 m and 12 m long once the corners are left bare.
	assert_eq(shop._surfaces["shop_windows"].vertices.size(), (6 + 4 + 6 + 4) * 4)
	var upper := BuildingKit.Batch.new()
	BuildingKit.window_band(upper, _PLOT, 4.9, 1.5, Rng.new(1))
	assert_true(upper._surfaces.has("windows"))
	assert_false(upper._surfaces.has("shop_windows"))
	assert_ne(BuildingKit.material("shop_windows"), BuildingKit.material("windows"))


func test_a_shopfront_still_draws_the_same_numbers():
	var used := Rng.new(5)
	BuildingKit.shopfront(BuildingKit.Batch.new(), _PLOT, _PLOT, used)
	var expected := Rng.new(5)
	expected.randi_range(0, 2)
	for side in 4:
		expected.randi_range(0, 31)
		expected.randi_range(0, 15)
	assert_eq(used.randf(), expected.randf())


func test_a_display_pane_has_a_frame_mullions_and_a_glow_and_about_a_third_are_lit():
	var images := BuildingKit._shop_images()
	var glass: Image = images[0]
	var light: Image = images[1]
	var cell := BuildingKit._SHOP_CELL
	var lit := 0
	for row in BuildingKit._WINDOW_ROWS:
		for col in BuildingKit._WINDOW_COLS:
			var at := Vector2i(col, row) * cell
			# The top of the first of the three lights, above anything on the shelves.
			var glow := light.get_pixelv(at + Vector2i(8, 4)).get_luminance()
			assert_gt(glow, 0.02, "even an unlit shop has a faint glow inside")
			if glow > 0.2:
				lit += 1
			for x: int in BuildingKit._SHOP_MULLIONS:
				var mullion := at + Vector2i(x, 4)
				assert_lt(light.get_pixelv(mullion).get_luminance(), 0.01, "mullion gives no light")
				assert_gt(glass.get_pixelv(mullion).get_luminance(), glass.get_pixelv(at + Vector2i(8, 4)).get_luminance(), "frame stands out from the glass")
	assert_between(float(lit) / (BuildingKit._WINDOW_COLS * BuildingKit._WINDOW_ROWS), 0.25, 0.42)


func test_a_shopfront_has_no_sills():
	var batch := BuildingKit.Batch.new()
	BuildingKit.shopfront(batch, _PLOT, _PLOT, Rng.new(1))
	assert_false(batch._surfaces.has("concrete"))
