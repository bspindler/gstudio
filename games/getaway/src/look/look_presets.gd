class_name LookPresets
extends RefCounted
## The quality presets, which turn the costly parts of the night-rain look on and off.
##
## The presets are the ones Settings offers. High is the full look. Low drops the volumetric fog, the
## screen-space reflections and the global illumination, shadows fewer lights (and no head lamps), and thins the rain; its
## plain depth fog is thickened so the night still reads as wet and hazy.
##
## High draws the 3D view below the window's size and scales it up with a temporal upscaler (MetalFX on
## Metal, FSR 2.2 elsewhere), which is what lets the full look hold 60 frames a second at 1440p. The
## upscaler smooths edges itself, so multisampling is off whenever it is on. Low draws every pixel.

## Rain emitters join this group. apply() sets the share of their particles that are drawn.
const RAIN_GROUP := &"look_rain"
## Car head lamps join this group. apply() sets whether they cast shadows.
const HEADLIGHT_GROUP := &"look_headlights"
## The preset an unknown name falls back to.
const FALLBACK := "Low"

# How many slices deep the volumetric fog's grid is: the engine's usual.
const _FOG_VOLUME_DEPTH := 64

const _PRESETS := {
	"High": {
		"volumetric_fog": true,
		"ssr": true,
		"gi": true,
		"ssao": true,
		"shadowed_lights": 64,
		# The moon is far fainter than any streetlight, so its shadows do not show, and drawing them
		# over 160 m every frame cost most of a millisecond.
		"moon_shadows": false,
		"headlight_shadows": true,
		"rain_ratio": 1.0,
		# About 256 MB of video memory. Fine on the machines High is for; Low's is a sixteenth of it.
		"shadow_atlas_size": 8192,
		# Slots in the shadow atlas, by quarter: 4 + 16 + 16 + 64, room for the 64 shadowed lights.
		"shadow_atlas_quads": [
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64,
		],
		"msaa": Viewport.MSAA_2X,
		"render_scale": 0.67,
		# The global illumination is drawn at half size and takes 16 frames to catch up with a light that
		# moves, and lamp shadows are filtered one step below the engine's usual: together about 1.5 ms.
		"gi_half_size": true,
		"gi_light_update": RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		# A coarser grid for the volumetric fog, plainer smoothing of the glow as it is scaled up, and
		# ambient occlusion one step down: about 0.4 ms more, with no change that shows in a still.
		"fog_volume_size": 48,
		"glow_bicubic": false,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW,
		"ssao_blur_passes": 1,
		"anisotropy": Viewport.ANISOTROPY_16X,
		"light_fade_begin_m": 420.0,
		# The volumetric fog carries the haze near the camera; the depth fog only greys the distance.
		"depth_fog_density": 0.004,
	},
	"Low": {
		"volumetric_fog": false,
		"ssr": false,
		"gi": false,
		"ssao": false,
		"shadowed_lights": 16,
		"moon_shadows": false,
		"headlight_shadows": false,
		"rain_ratio": 0.3,
		"shadow_atlas_size": 2048,
		# 1 + 4 + 4 + 16: room for the 16 shadowed lights.
		"shadow_atlas_quads": [
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4,
			Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16,
		],
		"msaa": Viewport.MSAA_DISABLED,
		"render_scale": 1.0,
		# Low has no global illumination; these are the engine's usual values.
		"gi_half_size": false,
		"gi_light_update": RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"fog_volume_size": 64,
		"glow_bicubic": true,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		"ssao_blur_passes": 2,
		"anisotropy": Viewport.ANISOTROPY_4X,
		"light_fade_begin_m": 140.0,
		"depth_fog_density": 0.014,
	},
}


## Sets the environment, the viewport, and every rain emitter and car head lamp inside that viewport to a
## preset: "High" or "Low".
## Any other name gives Low, with a warning. `render_scale` is Settings.render_scale: the player's own
## choice, or Settings.RENDER_SCALE_AUTO for the preset's.
static func apply(env: Environment, viewport: Viewport, preset: String, render_scale := Settings.RENDER_SCALE_AUTO) -> void:
	var look := _look(preset, true)

	env.volumetric_fog_enabled = look.volumetric_fog
	# The depth fog is cheap and always on. Without the volumetric fog it is thicker, and carries the haze.
	env.fog_enabled = true
	env.fog_density = look.depth_fog_density
	env.ssr_enabled = look.ssr
	env.sdfgi_enabled = look.gi
	env.ssao_enabled = look.ssao

	# These belong to the renderer and not to a viewport: one setting for the whole game.
	RenderingServer.environment_set_volumetric_fog_volume_size(look.fog_volume_size, _FOG_VOLUME_DEPTH)
	RenderingServer.environment_glow_set_use_bicubic_upscale(look.glow_bicubic)
	RenderingServer.environment_set_ssao_quality(look.ssao_quality, true, 0.5, look.ssao_blur_passes, 50.0, 300.0)
	RenderingServer.gi_set_use_half_resolution(look.gi_half_size)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(look.gi_light_update)
	RenderingServer.positional_soft_shadow_filter_set_quality(look.shadow_filter)

	viewport.positional_shadow_atlas_size = look.shadow_atlas_size
	for quad in 4:
		viewport.set_positional_shadow_atlas_quadrant_subdiv(quad, look.shadow_atlas_quads[quad])
	var scale := render_scale_for(preset, render_scale)
	var upscaled := scale < 1.0
	viewport.scaling_3d_mode = upscaler() if upscaled else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	viewport.msaa_3d = Viewport.MSAA_DISABLED if upscaled else look.msaa
	viewport.anisotropic_filtering_level = look.anisotropy

	if viewport.is_inside_tree():
		for node in viewport.get_tree().get_nodes_in_group(RAIN_GROUP):
			if node is GPUParticles3D and viewport.is_ancestor_of(node):
				node.amount_ratio = look.rain_ratio
		for node in viewport.get_tree().get_nodes_in_group(HEADLIGHT_GROUP):
			if node is Light3D and viewport.is_ancestor_of(node):
				node.shadow_enabled = look.headlight_shadows


## The render scale in use under a preset: the player's `chosen` one, or the preset's own when that is
## Settings.RENDER_SCALE_AUTO.
static func render_scale_for(preset: String, chosen := Settings.RENDER_SCALE_AUTO) -> float:
	return chosen if chosen > 0.0 else _look(preset, false).render_scale


## The temporal upscaler this machine has: MetalFX where the renderer is Metal, FSR 2.2 anywhere else.
static func upscaler() -> Viewport.Scaling3DMode:
	if RenderingServer.get_current_rendering_driver_name() == "metal":
		return Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	return Viewport.SCALING_3D_MODE_FSR2


## True when `preset` names a preset. Any other name is treated as FALLBACK.
static func has(preset: String) -> bool:
	return _PRESETS.has(preset)


## How many lights may cast shadows at once under a preset. Whoever owns the lights keeps to it.
static func shadowed_light_limit(preset: String) -> int:
	return _look(preset, false).shadowed_lights


## How far away a streetlight starts to fade out under a preset, in metres.
static func light_fade_begin_m(preset: String) -> float:
	return _look(preset, false).light_fade_begin_m


## Whether car head lamps cast shadows under a preset. A car made after apply() asks this for itself.
static func headlight_shadows(preset: String) -> bool:
	return _look(preset, false).headlight_shadows


## How lamp shadows are filtered under a preset.
static func shadow_filter(preset: String) -> RenderingServer.ShadowQuality:
	return _look(preset, false).shadow_filter


## Whether the moon casts shadows under a preset.
static func moon_shadows(preset: String) -> bool:
	return _look(preset, false).moon_shadows


static func _look(preset: String, warn: bool) -> Dictionary:
	if _PRESETS.has(preset):
		return _PRESETS[preset]
	if warn:
		push_warning('LookPresets: no preset "%s"; using %s.' % [preset, FALLBACK])
	return _PRESETS[FALLBACK]
