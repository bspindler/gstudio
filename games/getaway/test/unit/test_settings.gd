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
