extends GutTest
## The warm bulb that marks the hideout's door: a glowing mesh under the awning, and no real light.


func _built() -> Hideout:
	var hideout: Hideout = load("res://scenes/hideout.tscn").instantiate()
	add_child_autofree(hideout)
	return hideout


func test_a_glowing_bulb_hangs_over_the_door_under_the_awning():
	var hideout := _built()
	hideout.build(DistrictGen.HIDEOUT_SIZE)
	var bulb := hideout.get_node("Shell/Bulb") as MeshInstance3D
	assert_not_null(bulb)
	var glass := bulb.mesh.surface_get_material(0) as StandardMaterial3D
	assert_true(glass.emission_enabled, "it glows")
	assert_gt(glass.emission.r, glass.emission.b, "warm")
	var box := bulb.transform * bulb.mesh.get_aabb()
	assert_gt(box.position.x, DistrictGen.HIDEOUT_SIZE.x * 0.5, "on the street side of the door")
	assert_gte(box.position.y, Hideout.CEILING_HEIGHT, "clear of the opening")
	assert_lt(box.end.y, Hideout.CEILING_HEIGHT + 0.24, "below the awning")
	assert_eq(bulb.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_the_bulb_adds_no_light():
	var hideout := _built()
	var before := hideout.find_children("*", "Light3D", true, false).size()
	hideout.build(DistrictGen.HIDEOUT_SIZE)
	assert_eq(hideout.find_children("*", "Light3D", true, false).size(), before)
	var pool := hideout.get_node("Shell/LampPool") as MeshInstance3D
	var wash := pool.mesh.surface_get_material(0) as StandardMaterial3D
	assert_eq(wash.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED)
	assert_eq(wash.blend_mode, BaseMaterial3D.BLEND_MODE_ADD)
	assert_eq(pool.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_a_warm_lantern_glows_on_each_side_of_the_door_and_adds_no_light():
	var hideout := _built()
	var before := hideout.find_children("*", "Light3D", true, false).size()
	hideout.build(DistrictGen.HIDEOUT_SIZE)
	assert_eq(hideout.find_children("*", "Light3D", true, false).size(), before)
	var wall_x := DistrictGen.HIDEOUT_SIZE.x * 0.5
	var sides: Array[float] = []
	for which: String in ["Left", "Right"]:
		var lantern := hideout.get_node("Shell/Lantern" + which) as MeshInstance3D
		var glass := lantern.mesh.surface_get_material(0) as StandardMaterial3D
		assert_true(glass.emission_enabled, "it glows")
		assert_gt(glass.emission.r, glass.emission.b, "warm")
		var box := lantern.transform * lantern.mesh.get_aabb()
		assert_gt(box.position.x, wall_x, "on the street face")
		assert_gt(minf(absf(box.position.z), absf(box.end.z)), Hideout.DOOR_WIDTH * 0.5, "outside the opening")
		assert_almost_eq(box.get_center().y, Hideout.LANTERN_HEIGHT, 0.01)
		sides.append(signf(box.get_center().z))
		var pool := hideout.get_node("Shell/LanternWash" + which) as MeshInstance3D
		var wash := pool.mesh.surface_get_material(0) as StandardMaterial3D
		assert_eq(wash.blend_mode, BaseMaterial3D.BLEND_MODE_ADD)
		var spread := pool.transform * pool.mesh.get_aabb()
		assert_gte(minf(absf(spread.position.z), absf(spread.end.z)), Hideout.DOOR_WIDTH * 0.5 - 0.001, "the wash stays on the brick")
	assert_ne(sides[0], sides[1], "one on each side")
