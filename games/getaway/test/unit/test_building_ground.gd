extends GutTest

const _LOT := Rect2(10.0, 20.0, 60.0, 40.0)
# In the lot's north-west corner, so only its north and west sides face the street.
const _PLOT := Rect2(10.0, 20.0, 20.0, 14.0)


func before_each():
	# The plain city's ground floors: what is seen when the street models are not fetched. See test_facades.gd for theirs.
	Facades._available = 0


func after_each():
	Facades._available = -1


func test_a_building_with_no_shop_has_doors_on_its_street_sides_only():
	var batch := BuildingKit.Batch.new()
	BuildingKit.building(batch, _PLOT, _LOT, BuildingKit.STYLES["warehouse"], Rng.new(3))
	var leaves: PackedVector3Array = batch._surfaces["rail"].vertices
	# One door on each street side, 20 m and 14 m long.
	assert_eq(leaves.size(), 2 * 4)
	var north := 0
	var west := 0
	for corner in leaves:
		if absf(corner.z - _PLOT.position.y) < 0.1:
			north += 1
		elif absf(corner.x - _PLOT.position.x) < 0.1:
			west += 1
		assert_lt(corner.y, BuildingKit.GROUND_FLOOR_M, "on the ground floor")
	assert_eq(north, 4)
	assert_eq(west, 4)
	assert_eq(batch.boxes.size(), 1, "only the walls are solid")
	assert_eq(batch.hulls.size(), 0)
