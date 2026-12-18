extends GutTest
# Review Focus 1: a corrupt, empty or older-version save loads defaults or migrates, with a notice, and never crashes.

var _dir: String
var _path: String


func before_each():
	_dir = "user://test_save_game_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_dir)
	_path = _dir + "/save.json"


func after_each():
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _played_data() -> Dictionary:
	return {
		"cash": 8450,
		"reputation": 12,
		"heat": {"harbor": 37.5, "old_town": 0.0},
		"habits": {"harbor": [{"kind": "escape_route", "feature_id": "tunnel_east", "day": 3.0}]},
		"cars": [{"id": "saloon", "impounded": false}],
		"arsenal": ["p9_service", "smoke"],
		"earned_weapons": ["harbor_marksman"],
		"job_runs": {"dock_office": 2},
		"day": 4,
	}


func test_defaults_have_every_key():
	assert_eq(SaveGame.defaults(), {
		"cash": 0,
		"reputation": 0,
		"heat": {},
		"habits": {},
		"cars": [],
		"arsenal": [],
		"earned_weapons": [],
		"job_runs": {},
		"day": 0,
	})


func test_new_save_game_holds_defaults():
	var sg := SaveGame.new()
	assert_eq(sg.data, SaveGame.defaults())
	assert_eq(sg.last_load_notice, "")


func test_defaults_are_a_fresh_copy_each_time():
	var first := SaveGame.defaults()
	first["cars"].append("saloon")
	first["heat"]["harbor"] = 50.0
	assert_eq(SaveGame.defaults()["cars"], [])
	assert_eq(SaveGame.defaults()["heat"], {})


func test_round_trip():
	var sg := SaveGame.new()
	sg.data = _played_data()
	assert_eq(sg.save_to(_path), OK)
	var loaded := SaveGame.load_from(_path)
	assert_eq(loaded.data, _played_data())
	assert_eq(loaded.last_load_notice, "")


func test_round_trip_keeps_whole_numbers_as_ints():
	var sg := SaveGame.new()
	sg.data = _played_data()
	sg.save_to(_path)
	var loaded := SaveGame.load_from(_path)
	assert_typeof(loaded.data["cash"], TYPE_INT)
	assert_typeof(loaded.data["reputation"], TYPE_INT)
	assert_typeof(loaded.data["day"], TYPE_INT)
	assert_typeof(loaded.data["job_runs"]["dock_office"], TYPE_INT)
	assert_typeof(loaded.data["heat"]["old_town"], TYPE_FLOAT)


func test_missing_file_gives_defaults():
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data, SaveGame.defaults())
	assert_eq(sg.last_load_notice, "", "a first run is not a problem to report")


func test_corrupt_file_gives_defaults_and_notice():
	_write(_path, "{{{")
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data, SaveGame.defaults())
	assert_ne(sg.last_load_notice, "")


func test_empty_file_gives_defaults_and_notice():
	_write(_path, "")
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data, SaveGame.defaults())
	assert_ne(sg.last_load_notice, "")


func test_file_that_is_not_a_json_object_gives_defaults_and_notice():
	for text in ["[1, 2, 3]", "42", '"cash"', "null", "   \n"]:
		_write(_path, text)
		var sg := SaveGame.load_from(_path)
		assert_eq(sg.data, SaveGame.defaults(), "text: %s" % text)
		assert_ne(sg.last_load_notice, "", "text: %s" % text)


func test_truncated_file_gives_defaults_and_notice():
	var sg := SaveGame.new()
	sg.data = _played_data()
	sg.save_to(_path)
	var text := _read(_path)
	_write(_path, text.substr(0, text.length() / 2))
	var loaded := SaveGame.load_from(_path)
	assert_eq(loaded.data, SaveGame.defaults())
	assert_ne(loaded.last_load_notice, "")


func test_unreadable_file_is_kept_aside_so_the_next_save_does_not_destroy_it():
	_write(_path, "{{{")
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.save_to(_path), OK)
	assert_eq(_read(_path + ".unreadable"), "{{{")


func test_older_version_is_migrated():
	# A version 0 file: written before earned weapons existed.
	_write(_path, JSON.stringify({
		"version": 0,
		"cash": 300,
		"reputation": 2,
		"cars": [{"id": "saloon"}],
		"arsenal": ["p9_service"],
		"job_runs": {"dock_office": 1},
		"day": 1,
	}))
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data["earned_weapons"], [])
	assert_eq(sg.data["cash"], 300)
	assert_eq(sg.data["arsenal"], ["p9_service"])
	assert_eq(sg.data["job_runs"], {"dock_office": 1})
	assert_ne(sg.last_load_notice, "", "a migrated save says so")


func test_file_without_a_version_is_read_as_version_0():
	_write(_path, JSON.stringify({"cash": 300}))
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data["cash"], 300)
	assert_eq(sg.data["earned_weapons"], [])
	assert_ne(sg.last_load_notice, "")


func test_migrated_save_is_written_back_at_the_current_version():
	_write(_path, JSON.stringify({"version": 0, "cash": 300}))
	var sg := SaveGame.load_from(_path)
	sg.save_to(_path)
	var again := SaveGame.load_from(_path)
	assert_eq(again.data, sg.data)
	assert_eq(again.last_load_notice, "")


func test_newer_version_gives_defaults_and_notice_and_keeps_the_file_aside():
	var text := JSON.stringify({"version": SaveGame.VERSION + 1, "cash": 999})
	_write(_path, text)
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data, SaveGame.defaults())
	assert_ne(sg.last_load_notice, "")
	assert_eq(_read(_path + ".unreadable"), text)


func test_bad_version_value_gives_defaults_and_notice():
	for version in ['"one"', "-1", "1.5", "null", "[]"]:
		_write(_path, '{"version": %s, "cash": 999}' % version)
		var sg := SaveGame.load_from(_path)
		assert_eq(sg.data, SaveGame.defaults(), "version: %s" % version)
		assert_ne(sg.last_load_notice, "", "version: %s" % version)


func test_value_of_the_wrong_type_falls_back_to_its_default_with_notice():
	_write(_path, JSON.stringify({
		"version": SaveGame.VERSION,
		"cash": "lots",
		"reputation": 7,
		"heat": [1, 2],
		"habits": {},
		"cars": "saloon",
		"arsenal": ["p9_service"],
		"earned_weapons": [],
		"job_runs": {"dock_office": "twice", "bank": 2},
		"day": 3,
	}))
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data["cash"], 0)
	assert_eq(sg.data["heat"], {})
	assert_eq(sg.data["cars"], [])
	assert_eq(sg.data["job_runs"], {"bank": 2})
	assert_eq(sg.data["reputation"], 7, "good values are kept")
	assert_eq(sg.data["arsenal"], ["p9_service"])
	assert_eq(sg.data["day"], 3)
	assert_ne(sg.last_load_notice, "")


func test_missing_key_in_a_current_version_file_gets_its_default_with_notice():
	_write(_path, JSON.stringify({"version": SaveGame.VERSION, "cash": 50}))
	var sg := SaveGame.load_from(_path)
	assert_eq(sg.data["cash"], 50)
	assert_eq(sg.data["cars"], [])
	assert_ne(sg.last_load_notice, "")


func test_keys_added_by_later_systems_survive_a_round_trip():
	var sg := SaveGame.new()
	sg.data["parts"] = 2
	sg.save_to(_path)
	assert_eq(SaveGame.load_from(_path).data["parts"], 2.0)


func test_save_is_atomic():
	# A save that crashed part-way leaves a half-written .tmp beside the real file. It must never be read.
	var sg := SaveGame.new()
	sg.data = _played_data()
	sg.save_to(_path)
	_write(_path + ".tmp", '{"version": 1, "cash": 99')
	var loaded := SaveGame.load_from(_path)
	assert_eq(loaded.data, _played_data())
	assert_eq(loaded.last_load_notice, "")


func test_leftover_tmp_alone_is_not_loaded():
	_write(_path + ".tmp", JSON.stringify({"version": SaveGame.VERSION, "cash": 99}))
	assert_eq(SaveGame.load_from(_path).data, SaveGame.defaults())


func test_save_replaces_the_old_file_and_leaves_no_tmp():
	_write(_path + ".tmp", "leftover from a crashed save")
	var sg := SaveGame.new()
	sg.data["cash"] = 100
	assert_eq(sg.save_to(_path), OK)
	sg.data["cash"] = 250
	assert_eq(sg.save_to(_path), OK)
	assert_false(FileAccess.file_exists(_path + ".tmp"))
	assert_eq(SaveGame.load_from(_path).data["cash"], 250)


func test_failed_save_returns_an_error_and_leaves_the_old_file():
	var sg := SaveGame.new()
	sg.data["cash"] = 100
	sg.save_to(_path)
	var before := _read(_path)
	assert_ne(sg.save_to(_dir + "/no_such_folder/save.json"), OK)
	assert_eq(_read(_path), before)

