extends GutTest

# The PBR sets pinned in assets.lock.json. The night sky is pinned too, but it is not a material.
const MATERIAL_IDS: Array[String] = [
	"wet_asphalt", "concrete", "brick", "corrugated_metal", "painted_metal", "tarmac_lines",
]


func _cache_is_fetched() -> bool:
	return DirAccess.dir_exists_absolute("res://assets_cache")


func test_missing_asset_returns_fallback_and_warns_once():
	var first := AssetLib.material("no_such_asset")
	assert_not_null(first, "an unknown id still gives a material")
	assert_false(AssetLib.has("no_such_asset"))
	assert_push_warning("no_such_asset", "the first request warns and names the id")

	var second := AssetLib.material("no_such_asset")
	assert_same(second, first, "the same material comes back")
	assert_eq(get_errors().size(), 1, "the second request does not warn again")


func test_each_missing_id_warns_once():
	AssetLib.material("no_such_asset_a")
	AssetLib.material("no_such_asset_b")
	AssetLib.material("no_such_asset_a")
	assert_push_warning_count(2, "one warning for each missing id")


# Review Focus 5: with or without the fetched assets, every pinned material can be asked for and drawn.
func test_every_pinned_material_gives_a_material():
	for id in MATERIAL_IDS:
		assert_not_null(AssetLib.material(id), id)
	for err in get_errors():
		err.handled = true


func test_fetched_asset_loads():
	if not _cache_is_fetched():
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	for id in MATERIAL_IDS:
		assert_true(AssetLib.has(id), "%s is fetched" % id)
		var material := AssetLib.material(id) as StandardMaterial3D
		assert_not_null(material, "%s is a StandardMaterial3D" % id)
		if material == null:
			continue
		assert_not_null(material.albedo_texture, "%s albedo" % id)
		assert_not_null(material.normal_texture, "%s normal map" % id)
		assert_true(material.normal_enabled, "%s normal map is on" % id)
		assert_not_null(material.roughness_texture, "%s roughness" % id)
		assert_same(AssetLib.material(id), material, "%s is cached" % id)
	assert_push_warning_count(0, "fetched materials load without warnings")
	assert_true(AssetLib.has("night_sky"), "the night sky is fetched")


func test_fetched_metal_uses_its_metalness_map():
	if not _cache_is_fetched():
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	var steel := AssetLib.material("corrugated_metal") as StandardMaterial3D
	assert_not_null(steel.metallic_texture, "corrugated steel ships a metalness map")
	assert_eq(steel.metallic, 1.0)
	var concrete := AssetLib.material("concrete") as StandardMaterial3D
	assert_null(concrete.metallic_texture, "concrete ships none")
	assert_eq(concrete.metallic, 0.0)


func test_missing_texture_is_null_and_warns_once():
	assert_null(AssetLib.texture("no_such_sky", "_HDR.exr"), "an unknown id gives no texture")
	assert_push_warning("no_such_sky", "the first request warns and names the id")
	assert_null(AssetLib.texture("no_such_sky", "_HDR.exr"))
	assert_eq(get_errors().size(), 1, "the second request does not warn again")


func test_fetched_sky_texture_loads():
	if not _cache_is_fetched():
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	var sky := AssetLib.texture("night_sky", "_HDR.exr")
	assert_not_null(sky, "the night sky's EXR")
	assert_same(AssetLib.texture("night_sky", "_HDR.exr"), sky, "it is cached")
	assert_push_warning_count(0)


# Without mipmaps a tiled texture shimmers and makes moire patterns at a distance, and the anisotropic
# filter has nothing to work with.
func test_fetched_textures_have_mipmaps_and_are_filtered_with_them():
	if not _cache_is_fetched():
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	for id in MATERIAL_IDS:
		var material := AssetLib.material(id) as StandardMaterial3D
		assert_eq(material.texture_filter, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, id)
		for texture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
			assert_true(texture.get_image().has_mipmaps(), "%s: %s has mipmaps" % [id, texture.resource_path.get_file()])
	assert_true(AssetLib.texture("night_sky", "_HDR.exr").get_image().has_mipmaps(), "the night sky has mipmaps")


func test_missing_model_is_null_and_warns_once():
	assert_null(AssetLib.scene("no_such_model"))
	assert_push_warning("no_such_model", "the first request warns and names the id")
	assert_null(AssetLib.scene("no_such_model"))
	assert_eq(get_errors().size(), 1, "the second request does not warn again")


func test_fetched_model_loads():
	if not _cache_is_fetched():
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	assert_true(AssetLib.has("humanoid"), "the humanoid model is fetched")
	assert_true(AssetLib.has("humanoid_data"), "and so is the data file it reads")
	var model := AssetLib.scene("humanoid")
	assert_not_null(model, "it loads as a scene")
	assert_same(AssetLib.scene("humanoid"), model, "and is cached")
	assert_push_warning_count(0, "a fetched model loads without warnings")
