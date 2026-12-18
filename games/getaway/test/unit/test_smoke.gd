extends GutTest


func test_physics_engine_is_jolt():
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")


func test_main_scene_loads():
	assert_not_null(load("res://scenes/main.tscn"))
