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
