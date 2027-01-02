extends GutTest

var _path: String


func before_each():
	_path = "user://test_settings_%d.cfg" % OS.get_process_id()


func after_each():
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


func test_default_preset_is_high():
	assert_eq(Settings.new().preset, "High")


func test_missing_file_gives_default():
	assert_eq(Settings.load_from(_path).preset, "High")


func test_round_trip():
	var settings := Settings.new()
	settings.preset = "Low"
	assert_eq(settings.save_to(_path), OK)
	assert_eq(Settings.load_from(_path).preset, "Low")


func test_unknown_preset_is_not_accepted():
	var settings := Settings.new()
	settings.preset = "Low"
	settings.preset = "Ultra"
	assert_eq(settings.preset, "Low")


func test_file_with_unknown_preset_gives_default():
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string('[graphics]\n\npreset="Ultra"\n')
	file.close()
	assert_eq(Settings.load_from(_path).preset, "High")


func test_corrupt_file_gives_default():
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string("[[[ not a config")
	file.close()
	assert_eq(Settings.load_from(_path).preset, "High")
	# Godot reports the unreadable file itself, once; that report is wanted, so it must not fail the test.
	assert_engine_error("ConfigFile parse error")


func test_default_path_is_in_the_user_folder():
	assert_eq(Settings.PATH, "user://settings.cfg")


func test_the_render_scale_is_left_to_the_preset_by_default():
	assert_eq(Settings.new().render_scale, Settings.RENDER_SCALE_AUTO)
	assert_eq(Settings.load_from(_path).render_scale, Settings.RENDER_SCALE_AUTO)


func test_the_render_scale_is_saved_beside_the_preset():
	var settings := Settings.new()
	settings.preset = "Low"
	settings.render_scale = 0.8
	assert_eq(settings.save_to(_path), OK)
	var loaded := Settings.load_from(_path)
	assert_almost_eq(loaded.render_scale, 0.8, 0.0001)
	assert_eq(loaded.preset, "Low")


func test_the_render_scale_keeps_within_its_limits():
	var settings := Settings.new()
	settings.render_scale = 0.1
	assert_eq(settings.render_scale, Settings.RENDER_SCALE_MIN)
	settings.render_scale = 3.0
	assert_eq(settings.render_scale, Settings.RENDER_SCALE_MAX)
	settings.render_scale = -1.0
	assert_eq(settings.render_scale, Settings.RENDER_SCALE_AUTO, "nothing below zero: back to the preset's")


func test_a_file_whose_render_scale_is_not_a_number_gives_the_presets():
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string('[graphics]\n\npreset="Low"\nrender_scale="tiny"\n')
	file.close()
	var loaded := Settings.load_from(_path)
	assert_eq(loaded.render_scale, Settings.RENDER_SCALE_AUTO)
	assert_eq(loaded.preset, "Low")


func test_how_the_car_handles_is_kept():
	var settings := Settings.new()
	assert_eq(settings.driving.feel(), &"Standard")
	settings.driving.handbrake = 0.6
	settings.driving.brakes = 9.0
	settings.save_to(_path)
	var loaded := Settings.load_from(_path).driving
	assert_almost_eq(loaded.handbrake, 0.6, 0.001)
	assert_almost_eq(loaded.brakes, DriveTuning.MAX, 0.001, "kept within its limits")
	assert_almost_eq(loaded.steering, 1.0, 0.001)
