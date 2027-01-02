class_name AssetLib
## Materials, textures, models and sounds built from the assets that tools/fetch_assets.sh downloads into
## assets_cache/.
##
## The game must run without those downloads, so an asset that isn't there gives a plain grey material
## and one warning, never an error. A missing texture or model gives null, and the caller draws something
## plain in its place. A sound that isn't there gives no stream and one warning, and whoever asked plays
## nothing.
##
## Asset ids are the `id` values in assets.lock.json. Materials are shared: every caller asking for the
## same id gets the same object, so duplicate() one before changing it for a single surface.

const LOCK_PATH := "res://assets.lock.json"

static var _materials: Dictionary[String, Material] = {}
# "<id><file suffix>" -> the texture, or null when it was asked for and is not there.
static var _textures: Dictionary[String, Texture2D] = {}
# Asset id -> the model, or null when it was asked for and is not there.
static var _scenes: Dictionary[String, PackedScene] = {}
# "<id>/<file>" -> the sound, or null when it was asked for and is not there.
static var _sounds: Dictionary[String, AudioStream] = {}
# The asset ids a missing sound has been reported for.
static var _silent: Dictionary[String, bool] = {}
static var _fallback: StandardMaterial3D
# Asset id -> where the fetch put it: a folder for an unpacked zip, a file for anything else.
static var _locations: Dictionary[String, String] = {}
static var _lock_is_read := false


## The PBR material for a fetched texture set, or the plain fallback material if the set isn't in the
## cache. The fallback warns once for each missing id.
static func material(id: String) -> Material:
	if _materials.has(id):
		return _materials[id]
	var built := _build_material(id)
	if built == null:
		push_warning(
			(
				'AssetLib: no fetched material "%s"; drawing it plain grey. '
				+ "Run games/getaway/tools/fetch_assets.sh, then open the editor once to import."
			)
			% id
		)
		built = _fallback_material()
	_materials[id] = built
	return built


## One texture file from a fetched asset, for assets that are not PBR sets: the sky is
## texture("night_sky", "_HDR.exr"). `file_suffix` is what follows the asset's folder name in the file's name.
## Null when the file isn't in the cache or isn't imported yet, with one warning for each missing file; the
## caller draws something plain in its place.
static func texture(id: String, file_suffix: String) -> Texture2D:
	var key := id + file_suffix
	if _textures.has(key):
		return _textures[key]
	var folder := _location(id)
	var found: Texture2D = null
	if not folder.is_empty():
		found = _texture(folder.path_join(folder.get_file()) + file_suffix)
	if found == null:
		push_warning(
			(
				'AssetLib: no fetched texture "%s" (%s). '
				+ "Run games/getaway/tools/fetch_assets.sh, then open the editor once to import."
			)
			% [id, file_suffix]
		)
	_textures[key] = found
	return found


## A fetched 3D model, as the scene Godot imports it to: the driver is scene("person_driver"). The id is the lock
## entry of the model's main file (.gltf, .glb). Null when the file isn't in the cache or isn't imported yet,
## with one warning for each missing id.
static func scene(id: String) -> PackedScene:
	if _scenes.has(id):
		return _scenes[id]
	var path := _location(id)
	var found: PackedScene = null
	if not path.is_empty() and ResourceLoader.exists(path, "PackedScene"):
		found = load(path) as PackedScene
	if found == null:
		push_warning(
			(
				'AssetLib: no fetched model "%s"; drawing a plain figure in its place. '
				+ "Run games/getaway/tools/fetch_assets.sh, then open the editor once to import."
			)
			% id
		)
	_scenes[id] = found
	return found


## One sound from a fetched asset. For an asset that is a zip of sounds, `file` is the sound's path inside the
## unpacked folder: audio("sfx_bangs", "shot_01.ogg"). For an asset that is one sound file, leave it empty.
## Null when the sound isn't in the cache or isn't imported yet; the caller then plays nothing. That is not an
## error: there is one warning for each asset with a sound missing, however many of its sounds are asked for.
## Every caller gets the same stream object.
static func audio(id: String, file: String = "") -> AudioStream:
	var key := id + "/" + file
	if _sounds.has(key):
		return _sounds[key]
	var location := _location(id)
	var found: AudioStream = null
	if not location.is_empty():
		var path := location if file.is_empty() else location.path_join(file)
		# As with textures: a file Godot has not imported cannot be loaded, and exists() is false for it.
		if ResourceLoader.exists(path, "AudioStream"):
			found = load(path) as AudioStream
	if found == null and not _silent.has(id):
		_silent[id] = true
		push_warning(
			(
				'AssetLib: no fetched sound "%s"; it will be silent. '
				+ "Run games/getaway/tools/fetch_assets.sh, then open the editor once to import."
			)
			% id
		)
	_sounds[key] = found
	return found


## True when the asset is pinned in assets.lock.json and has been fetched into the cache.
static func has(id: String) -> bool:
	var location := _location(id)
	if location.is_empty():
		return false
	return DirAccess.dir_exists_absolute(location) or FileAccess.file_exists(location)


static func _fallback_material() -> StandardMaterial3D:
	if _fallback == null:
		_fallback = StandardMaterial3D.new()
		_fallback.albedo_color = Color(0.5, 0.5, 0.5)
		_fallback.roughness = 0.9
	return _fallback


# Null when the albedo, normal or roughness map is missing or not yet imported.
static func _build_material(id: String) -> StandardMaterial3D:
	var folder := _location(id)
	if folder.is_empty():
		return null
	# ambientCG names every map after its zip: Asphalt025C_2K-JPG/Asphalt025C_2K-JPG_Color.jpg
	var stem := folder.path_join(folder.get_file())
	var albedo := _texture(stem + "_Color.jpg")
	var normal := _texture(stem + "_NormalGL.jpg")
	var roughness := _texture(stem + "_Roughness.jpg")
	if albedo == null or normal == null or roughness == null:
		return null

	var built := StandardMaterial3D.new()
	# The textures are imported with mipmaps (see [importer_defaults] in project.godot); this filter uses
	# them, and keeps a surface seen at a shallow angle, such as the road ahead, from blurring or shimmering.
	built.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	built.albedo_texture = albedo
	built.normal_enabled = true
	built.normal_texture = normal
	built.roughness_texture = roughness
	built.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	# Only the metal sets ship a metalness map.
	var metalness := _texture(stem + "_Metalness.jpg")
	if metalness != null:
		built.metallic = 1.0
		built.metallic_texture = metalness
		built.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	return built


# A file Godot has not imported cannot be loaded, and asking would log an error; exists() is false for it.
static func _texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	return load(path) as Texture2D


static func _location(id: String) -> String:
	if not _lock_is_read:
		_lock_is_read = true
		_read_lock()
	return _locations.get(id, "")


static func _read_lock() -> void:
	var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCK_PATH))
	if not entries is Array:
		push_warning("AssetLib: %s is missing or is not a JSON list; every material will be plain." % LOCK_PATH)
		return
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.get("id") is String or not entry.get("dest") is String:
			continue
		var dest: String = entry["dest"]
		_locations[entry["id"]] = "res://" + dest.trim_suffix(".zip")
