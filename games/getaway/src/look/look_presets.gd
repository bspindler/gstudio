class_name LookPresets
extends RefCounted
## The quality presets, which turn the costly parts of the night-rain look on and off.
##
## The presets are the ones Settings offers. High is the full look. Low drops the volumetric fog, the
## screen-space reflections and the global illumination, shadows fewer lights (and no head lamps), and thins the rain; its
## plain depth fog is thickened so the night still reads as wet and hazy.

## Rain emitters join this group. apply() sets the share of their particles that are drawn.
const RAIN_GROUP := &"look_rain"
## Car head lamps join this group. apply() sets whether they cast shadows.
const HEADLIGHT_GROUP := &"look_headlights"
## The preset an unknown name falls back to.
const FALLBACK := "Low"

const _PRESETS := {
	"High": {
		"volumetric_fog": true,
		"ssr": true,
		"gi": true,
		"ssao": true,
		"shadowed_lights": 64,
		"moon_shadows": true,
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
		"anisotropy": Viewport.ANISOTROPY_4X,
		"light_fade_begin_m": 140.0,
		"depth_fog_density": 0.014,
	},
}


## Sets the environment, the viewport, and every rain emitter and car head lamp inside that viewport to a
## preset: "High" or "Low".
## Any other name gives Low, with a warning.
static func apply(env: Environment, viewport: Viewport, preset: String) -> void:
	var look := _look(preset, true)

	env.volumetric_fog_enabled = look.volumetric_fog
	# The depth fog is cheap and always on. Without the volumetric fog it is thicker, and carries the haze.
	env.fog_enabled = true
	env.fog_density = look.depth_fog_density
	env.ssr_enabled = look.ssr
	env.sdfgi_enabled = look.gi
	env.ssao_enabled = look.ssao

	viewport.positional_shadow_atlas_size = look.shadow_atlas_size
	for quad in 4:
		viewport.set_positional_shadow_atlas_quadrant_subdiv(quad, look.shadow_atlas_quads[quad])
	viewport.msaa_3d = look.msaa
	viewport.anisotropic_filtering_level = look.anisotropy

	if viewport.is_inside_tree():
		for node in viewport.get_tree().get_nodes_in_group(RAIN_GROUP):
			if node is GPUParticles3D and viewport.is_ancestor_of(node):
				node.amount_ratio = look.rain_ratio
		for node in viewport.get_tree().get_nodes_in_group(HEADLIGHT_GROUP):
			if node is Light3D and viewport.is_ancestor_of(node):
				node.shadow_enabled = look.headlight_shadows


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


## Whether the moon casts shadows under a preset.
static func moon_shadows(preset: String) -> bool:
	return _look(preset, false).moon_shadows


static func _look(preset: String, warn: bool) -> Dictionary:
	if _PRESETS.has(preset):
		return _PRESETS[preset]
	if warn:
		push_warning('LookPresets: no preset "%s"; using %s.' % [preset, FALLBACK])
	return _PRESETS[FALLBACK]
