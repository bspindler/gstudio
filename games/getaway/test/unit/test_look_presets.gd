extends GutTest

var env: Environment
var viewport: SubViewport
var rain: GPUParticles3D


func before_each():
	env = Environment.new()
	viewport = SubViewport.new()
	add_child_autofree(viewport)
	rain = GPUParticles3D.new()
	rain.add_to_group(LookPresets.RAIN_GROUP)
	viewport.add_child(rain)


func test_high_enables_fog_and_ssr():
	LookPresets.apply(env, viewport, "High")
	assert_true(env.volumetric_fog_enabled, "volumetric fog")
	assert_true(env.ssr_enabled, "screen-space reflections")
	assert_true(env.sdfgi_enabled, "global illumination")
	assert_eq(LookPresets.shadowed_light_limit("High"), 64)
	assert_eq(rain.amount_ratio, 1.0, "full rain")
	assert_push_warning_count(0)


func test_low_disables_fog_ssr_and_cuts_rain():
	LookPresets.apply(env, viewport, "High")
	LookPresets.apply(env, viewport, "Low")
	assert_false(env.volumetric_fog_enabled, "volumetric fog")
	assert_false(env.ssr_enabled, "screen-space reflections")
	assert_false(env.sdfgi_enabled, "global illumination")
	assert_eq(LookPresets.shadowed_light_limit("Low"), 16)
	assert_almost_eq(rain.amount_ratio, 0.3, 0.001, "rain is cut to 0.3 of its count")
	assert_push_warning_count(0)


func test_low_thickens_the_depth_fog_so_the_night_still_reads():
	LookPresets.apply(env, viewport, "High")
	var high_density := env.fog_density
	LookPresets.apply(env, viewport, "Low")
	assert_true(env.fog_enabled, "depth fog stands in for the volumetric fog")
	assert_gt(env.fog_density, high_density)


func test_high_filters_textures_harder_than_low():
	LookPresets.apply(env, viewport, "High")
	assert_eq(viewport.anisotropic_filtering_level, Viewport.ANISOTROPY_16X)
	LookPresets.apply(env, viewport, "Low")
	assert_eq(viewport.anisotropic_filtering_level, Viewport.ANISOTROPY_4X)


func test_unknown_preset_falls_back_to_low_with_warning():
	LookPresets.apply(env, viewport, "High")
	LookPresets.apply(env, viewport, "Ultra")
	assert_false(env.volumetric_fog_enabled)
	assert_false(env.ssr_enabled)
	assert_almost_eq(rain.amount_ratio, 0.3, 0.001)
	assert_eq(LookPresets.shadowed_light_limit("Ultra"), 16)
	assert_push_warning("Ultra", "the warning names the preset")


func test_every_settings_preset_is_a_look_preset():
	for preset in Settings.PRESETS:
		LookPresets.apply(env, viewport, preset)
	assert_push_warning_count(0, "Settings offers no preset the look does not know")


func test_rain_outside_the_viewport_is_left_alone():
	var other := GPUParticles3D.new()
	other.add_to_group(LookPresets.RAIN_GROUP)
	add_child_autofree(other)
	LookPresets.apply(env, viewport, "Low")
	assert_eq(other.amount_ratio, 1.0)


func test_high_draws_below_the_windows_size_and_scales_up_over_time():
	LookPresets.apply(env, viewport, "High")
	assert_lt(viewport.scaling_3d_scale, 1.0)
	assert_gte(viewport.scaling_3d_scale, 0.6699, "no lower than two thirds")
	assert_almost_eq(viewport.scaling_3d_scale, LookPresets.render_scale_for("High"), 0.0001)
	assert_eq(viewport.scaling_3d_mode, LookPresets.upscaler())
	assert_has(
		[Viewport.SCALING_3D_MODE_FSR2, Viewport.SCALING_3D_MODE_METALFX_TEMPORAL], viewport.scaling_3d_mode,
		"a temporal upscaler"
	)
	assert_eq(viewport.msaa_3d, Viewport.MSAA_DISABLED, "the upscaler smooths the edges itself")


func test_low_draws_every_pixel():
	LookPresets.apply(env, viewport, "High")
	LookPresets.apply(env, viewport, "Low")
	assert_eq(viewport.scaling_3d_scale, 1.0)
	assert_eq(viewport.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)


func test_the_players_render_scale_takes_the_presets_place():
	LookPresets.apply(env, viewport, "High", 0.9)
	assert_almost_eq(viewport.scaling_3d_scale, 0.9, 0.0001)
	assert_eq(viewport.scaling_3d_mode, LookPresets.upscaler())
	LookPresets.apply(env, viewport, "Low", 0.6)
	assert_almost_eq(viewport.scaling_3d_scale, 0.6, 0.0001)
	assert_eq(viewport.scaling_3d_mode, LookPresets.upscaler(), "Low scales up too when it is asked to")


func test_high_at_full_size_gets_its_multisampling_back():
	LookPresets.apply(env, viewport, "High", 1.0)
	assert_eq(viewport.scaling_3d_scale, 1.0)
	assert_eq(viewport.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)
	assert_eq(viewport.msaa_3d, Viewport.MSAA_2X)


func test_only_high_takes_the_cheaper_shadow_filter():
	assert_eq(LookPresets.shadow_filter("High"), RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	assert_eq(LookPresets.shadow_filter("Low"), RenderingServer.SHADOW_QUALITY_SOFT_LOW, "as the engine has it")
