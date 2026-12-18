shader_type spatial;
// A rained-on surface: the material's own maps, darkened and made glossier by the wet, with puddles where the
// rain mask is high. Puddles lie only on faces that look up; walls are damp and nothing more; ceilings are dry.

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;

// World-space noise: where it is above puddle_level, water stands.
uniform sampler2D rain_mask : hint_default_black, filter_linear_mipmap, repeat_enable;
// How many times the mask repeats in a metre.
uniform float rain_mask_scale = 0.03;
uniform float puddle_level : hint_range(0.0, 1.0) = 0.5;
// 0 is dry, 1 is in the rain.
uniform float wetness : hint_range(0.0, 1.0) = 1.0;
// How much of its roughness a wet surface with no standing water keeps.
uniform float damp_roughness : hint_range(0.0, 1.0) = 0.45;
uniform float puddle_roughness : hint_range(0.0, 1.0) = 0.03;

varying vec3 world_position;
varying float faces_up;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	faces_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// The rings one raindrop leaves, as a push on the surface normal. Each cell of the grid holds one drop,
// which lands, spreads and fades, then lands again.
vec2 drop_rings(vec2 p, float time) {
	vec2 cell = floor(p);
	float life = fract(time * 1.4 + hash(cell));
	vec2 centre = vec2(hash(cell + 17.0), hash(cell + 31.0)) * 0.5 + 0.25;
	vec2 from_centre = fract(p) - centre;
	float distance_out = length(from_centre);
	float radius = life * 0.24;
	float ring = sin((distance_out - radius) * 70.0) * smoothstep(0.045, 0.0, abs(distance_out - radius));
	return from_centre / max(distance_out, 0.0001) * ring * (1.0 - life);
}

void fragment() {
	vec4 base = texture(albedo_texture, UV) * albedo_color;
	float dry_roughness = texture(roughness_texture, UV).r * roughness;
	vec3 surface_normal = texture(normal_texture, UV).rgb;

	float up = smoothstep(0.7, 0.95, faces_up);
	float mask = texture(rain_mask, world_position.xz * rain_mask_scale).r;
	// Low spots in the surface fill first, so the puddle's edge follows the grain of the road.
	float puddle = smoothstep(puddle_level, puddle_level + 0.12, mask + (0.5 - dry_roughness) * 0.1) * up * wetness;
	// Walls are damp. Faces that look down (ceilings, the underside of a deck) are out of the rain and dry.
	float damp = wetness * mix(0.4, 1.0, up) * smoothstep(-0.5, -0.1, faces_up);

	ALBEDO = base.rgb * mix(1.0, 0.6, damp) * mix(1.0, 0.7, puddle);
	ROUGHNESS = mix(mix(dry_roughness, dry_roughness * damp_roughness, damp), puddle_roughness, puddle);
	SPECULAR = 0.5;

	vec2 rings = drop_rings(world_position.xz * 3.0, TIME) + drop_rings(world_position.xz * 3.0 + 7.3, TIME * 1.13 + 0.5);
	// Standing water is flat, but for the rings.
	vec3 water_normal = vec3(0.5 + rings * 0.12, 1.0);
	NORMAL_MAP = mix(surface_normal, water_normal, puddle * 0.97);
}
