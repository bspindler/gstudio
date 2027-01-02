## Writes the licenses of Godot and of everything inside it to the file named on the command line.
extends SceneTree

func _initialize() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string("This game uses Godot Engine.\n\n" + Engine.get_license_text() + "\n\nParts of the engine:\n")
	for part: Dictionary in Engine.get_copyright_info():
		file.store_string("\n" + part.name + "\n")
		for piece: Dictionary in part.parts:
			file.store_string("  (c) " + ", ".join(piece.copyright) + "\n  License: " + piece.license + "\n")
	var texts := Engine.get_license_info()
	for id: String in texts:
		file.store_string("\n\n" + id + "\n\n" + texts[id] + "\n")
	file.close()
	quit()
