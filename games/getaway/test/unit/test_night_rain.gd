extends GutTest
## The night-rain look as scenes: the environment, the rain, the wet ground and the main scene that holds them.

const ENV_SCENE := "res://scenes/env_night_rain.tscn"
const RAIN_SCENE := "res://scenes/fx/rain.tscn"

var harbor: Harbor


func before_all():
	harbor = Harbor.new()
	harbor.bake_navmesh = false
	add_child(harbor)


func after_all():
	harbor.free()


# Without the fetched assets AssetLib warns once for each; those warnings are its own tests' business.
func _accept_missing_asset_warnings() -> void:
	for err in get_errors():
		if err.contains_text("AssetLib"):
			err.handled = true


func _night() -> NightRain:
	var night: NightRain = load(ENV_SCENE).instantiate()
	add_child_autofree(night)
	_accept_missing_asset_warnings()
	return night


func _shadowed_streetlights() -> int:
	return get_tree().get_nodes_in_group(Streetlights.GROUP).filter(func(light: Light3D) -> bool: return light.shadow_enabled).size()


func test_night_is_a_dark_sky_with_glow():
	var night := _night()
	var env: Environment = night.get_node("WorldEnvironment").environment
	assert_eq(env.background_mode, Environment.BG_SKY)
	assert_not_null(env.sky.sky_material, "a sky is drawn with or without the fetched one")
	assert_true(env.glow_enabled, "lamps bloom")
	assert_true(env.fog_enabled)


func test_fetched_night_sky_is_used_at_low_energy():
	if not AssetLib.has("night_sky"):
		pending("assets_cache/ is missing; run tools/fetch_assets.sh to cover this test")
		return
	var night := _night()
	var sky := night.get_node("WorldEnvironment").environment.sky.sky_material as PanoramaSkyMaterial
	assert_not_null(sky, "the sky is the fetched panorama")
	if sky != null:
		assert_not_null(sky.panorama)
		assert_lt(sky.energy_multiplier, 0.5)
	assert_push_warning_count(0)


func test_set_preset_switches_the_look():
	var night := _night()
	var env: Environment = night.get_node("WorldEnvironment").environment
	# Whatever this machine's settings file says, the preset's own scale is what is under test.
	night.render_scale = Settings.RENDER_SCALE_AUTO
	night.set_preset("High")
	assert_eq(night.preset, "High")
	assert_true(env.volumetric_fog_enabled)
	assert_false(night.get_node("Moon").shadow_enabled, "too faint for its shadows to show")
	assert_almost_eq(night.get_viewport().scaling_3d_scale, LookPresets.render_scale_for("High"), 0.0001)
	assert_eq(night.get_node("Rain").amount_ratio, 1.0)
	night.set_preset("Low")
	assert_eq(night.preset, "Low")
	assert_false(env.volumetric_fog_enabled)
	assert_false(night.get_node("Moon").shadow_enabled)
	assert_almost_eq(night.get_node("Rain").amount_ratio, 0.3, 0.001)
	assert_eq(night.get_viewport().scaling_3d_scale, 1.0)


func test_the_players_render_scale_outlasts_a_change_of_preset():
	var night := _night()
	night.set_render_scale(0.8)
	assert_almost_eq(night.get_viewport().scaling_3d_scale, 0.8, 0.0001)
	night.set_preset("Low")
	assert_almost_eq(night.get_viewport().scaling_3d_scale, 0.8, 0.0001)
	night.set_render_scale(Settings.RENDER_SCALE_AUTO)
	assert_eq(night.get_viewport().scaling_3d_scale, 1.0)


func test_unknown_preset_is_low():
	var night := _night()
	night.set_preset("Cinematic")
	assert_eq(night.preset, "Low")
	assert_push_warning("Cinematic")


func test_only_the_nearest_streetlights_are_shadowed():
	var night := _night()
	var lights := get_tree().get_nodes_in_group(Streetlights.GROUP)
	assert_gt(lights.size(), 64, "the district has more lamps than any preset shadows")
	var from := Vector3(9.5, 1.7, -100.0)
	for preset: String in ["High", "Low"]:
		night.set_preset(preset)
		night.share_out_shadows(from)
		var limit := LookPresets.shadowed_light_limit(preset)
		assert_eq(_shadowed_streetlights(), limit, preset)
		var farthest_shadowed := 0.0
		var nearest_unshadowed := INF
		for light: Light3D in lights:
			var distance := light.global_position.distance_to(from)
			if light.shadow_enabled:
				farthest_shadowed = maxf(farthest_shadowed, distance)
			else:
				nearest_unshadowed = minf(nearest_unshadowed, distance)
		assert_lte(farthest_shadowed, nearest_unshadowed, "%s shadows the nearest" % preset)


func test_sharing_out_shadows_touches_only_lights_that_change():
	var night := _night()
	night.set_preset("High")
	var from := Vector3(9.5, 1.7, -100.0)
	night.share_out_shadows(from)
	var lights := get_tree().get_nodes_in_group(Streetlights.GROUP)
	# A light the look has settled is left alone: flip one behind its back and share out again from the same
	# place. Nothing has changed as far as the look knows, so it writes nothing and the flip stays.
	var far_light: Light3D = lights[0]
	for light: Light3D in lights:
		if light.global_position.distance_to(from) > far_light.global_position.distance_to(from):
			far_light = light
	assert_false(far_light.shadow_enabled)
	far_light.shadow_enabled = true
	night.share_out_shadows(from)
	assert_true(far_light.shadow_enabled, "an unchanged light is not written again")
	far_light.shadow_enabled = false


func test_lights_fade_by_the_preset():
	var night := _night()
	for preset: String in ["High", "Low"]:
		night.set_preset(preset)
		night.share_out_shadows(Vector3.ZERO)
		for light: Light3D in get_tree().get_nodes_in_group(Streetlights.GROUP):
			assert_true(light.distance_fade_enabled)
			assert_eq(light.distance_fade_begin, LookPresets.light_fade_begin_m(preset), preset)
			if is_failing():
				return


func test_new_lamps_are_picked_up_when_the_harbor_is_built_again():
	var night := _night()
	night.set_preset("Low")
	night.share_out_shadows(Vector3.ZERO)
	harbor.build(DistrictGen.generate(Harbor.HARBOR_SEED))
	_accept_missing_asset_warnings()
	await wait_process_frames(2)
	night.share_out_shadows(Vector3.ZERO)
	assert_eq(_shadowed_streetlights(), LookPresets.shadowed_light_limit("Low"))


func test_soak_wets_the_road_and_leaves_the_walls():
	var soaked := WetSurface.soak(harbor)
	_accept_missing_asset_warnings()
	assert_gt(soaked, 0)
	var ground: MeshInstance3D = harbor.get_node("District/Ground/Mesh")
	var road := BuildingKit.material("wet_asphalt")
	var paint := BuildingKit.material("lane_paint")
	var seen_road := false
	var seen_paint := false
	for surface in ground.mesh.get_surface_count():
		var material := ground.mesh.surface_get_material(surface)
		var override := ground.get_surface_override_material(surface)
		if material == road:
			seen_road = true
			var wet := override as ShaderMaterial
			assert_not_null(wet, "the road is drawn wet")
			if wet != null:
				assert_same(wet.shader, WetSurface.SHADER)
				assert_same(wet.get_shader_parameter("rain_mask"), WetSurface.rain_mask(), "puddles follow the rain mask")
				# Null for both when the textures are not fetched.
				assert_eq(wet.get_shader_parameter("albedo_texture"), (road as BaseMaterial3D).albedo_texture)
				assert_eq(wet.get_shader_parameter("roughness_texture"), (road as BaseMaterial3D).roughness_texture)
		elif material == paint:
			seen_paint = true
			assert_null(override, "lane paint is left as it is")
	assert_true(seen_road, "the ground has road surface")
	assert_true(seen_paint, "the ground has lane paint")


func test_the_garage_ceiling_stays_dry_while_street_concrete_gets_soaked():
	var batch := BuildingKit.Batch.new()
	var doors: Array[Vector3] = []
	BuildingKit.garage(batch, Rect2(0.0, 0.0, 40.0, 40.0), doors)
	var drawn := MeshInstance3D.new()
	drawn.mesh = batch.build_mesh()
	var root: Node3D = add_child_autofree(Node3D.new())
	root.add_child(drawn)
	WetSurface.soak(root)
	_accept_missing_asset_warnings()
	var dry := BuildingKit.material("dry_concrete")
	var street := BuildingKit.material("concrete")
	var seen_dry := false
	var seen_street := false
	for surface in drawn.mesh.get_surface_count():
		var material := drawn.mesh.surface_get_material(surface)
		var override := drawn.get_surface_override_material(surface)
		if material == dry:
			seen_dry = true
			assert_null(override, "the ceiling and pillars are out of the rain")
		elif material == street:
			seen_street = true
			assert_not_null(override, "the outside concrete is still wet")
	assert_true(seen_dry, "the garage has dry concrete")
	assert_true(seen_street, "the garage has street concrete outside")


func test_wet_version_is_made_once():
	var dry := StandardMaterial3D.new()
	dry.roughness = 0.8
	var wet := WetSurface.wet_version(dry)
	assert_same(WetSurface.wet_version(dry), wet)
	assert_almost_eq(wet.get_shader_parameter("roughness"), 0.8, 0.0001)


func test_daylight_is_a_dry_sunny_day_and_night_comes_back_as_it_was():
	var night := _night()
	night.set_preset("High")
	var env: Environment = night.get_node("WorldEnvironment").environment
	var moon: DirectionalLight3D = night.get_node("Moon")
	var sky := env.sky.sky_material
	var was := [env.ambient_light_energy, env.fog_density, env.fog_light_color, moon.light_energy, moon.light_color]
	watch_signals(night)
	night.daylight = true
	assert_false(night.raining)
	assert_signal_emitted(night, "rain_changed")
	assert_true(env.sky.sky_material is ProceduralSkyMaterial)
	assert_ne(env.sky.sky_material, sky)
	assert_gt(moon.light_energy, 1.0, "the sun")
	assert_true(moon.shadow_enabled)
	assert_gt(env.ambient_light_energy, was[0])
	assert_lt(env.fog_density, was[1])
	assert_false(night.get_node("Rain").visible)
	night.daylight = false
	assert_true(night.raining)
	assert_same(env.sky.sky_material, sky)
	assert_eq([env.ambient_light_energy, env.fog_density, env.fog_light_color, moon.light_energy, moon.light_color], was)
	assert_false(moon.shadow_enabled)
	assert_true(night.get_node("Rain").visible)


func test_a_change_of_preset_keeps_the_day():
	var night := _night()
	night.daylight = true
	var env: Environment = night.get_node("WorldEnvironment").environment
	for preset: String in ["High", "Low"]:
		night.set_preset(preset)
		assert_true(env.sky.sky_material is ProceduralSkyMaterial, preset)
		assert_true(night.get_node("Moon").shadow_enabled, preset)
		assert_lt(env.fog_density, 0.004, preset)
	night.daylight = false
	assert_almost_eq(env.fog_density, 0.014, 0.0001, "the preset in use")


func test_the_streetlights_are_off_by_day():
	var night := _night()
	var lamps := get_tree().get_nodes_in_group(Streetlights.GROUP)
	var heads: MultiMeshInstance3D = harbor.get_node("District/Streetlights/Heads_street")
	var glow := (heads.multimesh.mesh as BoxMesh).material as StandardMaterial3D
	night.daylight = true
	night.share_out_shadows(Vector3.ZERO)
	assert_true(lamps.all(func(light: Light3D) -> bool: return not light.visible))
	assert_false(glow.emission_enabled)
	night.daylight = false
	assert_true(lamps.all(func(light: Light3D) -> bool: return light.visible))
	assert_true(glow.emission_enabled)


func test_dry_takes_the_wet_off_again():
	WetSurface.soak(harbor)
	_accept_missing_asset_warnings()
	var ground: MeshInstance3D = harbor.get_node("District/Ground/Mesh")
	WetSurface.dry(harbor)
	for surface in ground.mesh.get_surface_count():
		assert_null(ground.get_surface_override_material(surface))
	assert_gt(WetSurface.soak(harbor), 0, "and it can be wetted again")


func test_rain_stays_over_the_camera():
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	var rain: Rain = load(RAIN_SCENE).instantiate()
	add_child_autofree(rain)
	assert_true(rain.is_in_group(LookPresets.RAIN_GROUP), "the presets can thin it")
	for at: Vector3 in [Vector3(40.0, 2.0, -300.0), Vector3(-120.0, 30.0, 80.0)]:
		camera.global_position = at
		await wait_process_frames(2)
		var offset := rain.global_position - at
		assert_almost_eq(offset.y, Rain.HEIGHT_ABOVE_CAMERA_M, 0.001, "the drops start overhead")
		assert_almost_eq(Vector2(offset.x, offset.z).length(), Rain.LEAD_M, 0.001, "and a little ahead")


func test_rain_stops_at_roofs():
	var rain: Rain = load(RAIN_SCENE).instantiate()
	autofree(rain)
	var process := rain.process_material as ParticleProcessMaterial
	assert_eq(process.collision_mode, ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT)
	assert_not_null(rain.get_node_or_null("Roofs") as GPUParticlesCollisionHeightField3D)


# A splash lands on whatever is under the drop: the road, the pavement or a roof.
func test_splashes_land_on_what_is_under_them_near_the_camera():
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	camera.global_position = Vector3(9.5, 1.7, -100.0)
	var rain: Rain = load(RAIN_SCENE).instantiate()
	add_child_autofree(rain)
	await wait_physics_frames(30)
	var landed := rain.get_children().filter(func(node: Node) -> bool: return node is Decal and node.visible)
	assert_gt(landed.size(), 0, "splashes are landing")
	var space := harbor.get_world_3d().direct_space_state
	for splash: Decal in landed:
		var at := splash.global_position
		var away := at - camera.global_position
		assert_lte(Vector2(away.x, away.z).length(), Rain.SPLASH_REACH_M + 0.001)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 100.0, 0.0), at + Vector3(0.0, -5.0, 0.0)))
		assert_false(hit.is_empty(), "something solid is under the splash")
		if not hit.is_empty():
			assert_almost_eq(at.y, hit.position.y, 0.01, "the splash is on top of it")


func test_main_scene_holds_the_harbor_the_player_the_night_and_a_free_camera():
	var main: Node = load("res://scenes/main.tscn").instantiate()
	autofree(main)
	var harbor_node := main.get_node_or_null("Harbor")
	assert_true(harbor_node is Harbor)
	var player := main.get_node_or_null("Player")
	assert_true(player is PlayerController)
	if harbor_node != null and player != null:
		assert_gt(player.get_index(), harbor_node.get_index(), "the player comes after the harbor it starts in")
	var night := main.get_node_or_null("NightRain") as NightRain
	assert_not_null(night)
	if night != null:
		assert_same(night.get_node_or_null(night.wet_root), harbor_node, "the night wets the harbor")
	var camera := main.get_node_or_null("FreeCamera") as FreeCamera
	assert_not_null(camera)
	if camera != null:
		assert_false(camera.current, "the free camera leaves the view to the player's camera")


func test_free_camera_takes_the_view_and_gives_it_back():
	var players := Camera3D.new()
	add_child_autofree(players)
	players.global_position = Vector3(3.0, 4.0, 5.0)
	players.make_current()
	var free := FreeCamera.new()
	add_child_autofree(free)
	assert_false(free.current, "it is off until asked for")
	assert_eq(free.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF)
	free.toggle()
	assert_true(free.current)
	assert_eq(free.global_position, players.global_position, "it starts from where the view was")
	free.toggle()
	assert_true(players.current, "the view goes back")


func test_rain_is_not_interpolated_between_physics_ticks():
	var rain: Rain = load(RAIN_SCENE).instantiate()
	add_child_autofree(rain)
	assert_eq(rain.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF)
