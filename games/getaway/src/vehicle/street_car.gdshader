shader_type spatial;
// A street car whose whole look is one baked picture (StreetModel). Each car has its own paint and its own lamps, and
// shows its own broken windows, while every car of a kind shares one mesh and one material. Places on the car are found by
// where they are in its own space: metres, -Z ahead.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic;
// The colour of the paint in the picture.
uniform vec3 base_paint : source_color = vec3(0.5);
uniform bool repaints = false;
// Lamps, as the nearest and furthest from the middle line, then the lowest and highest.
uniform vec4 head_box;
uniform vec4 tail_box;
// How far ahead and behind the middle a lamp has to be.
uniform float lamp_from = 1.5;
// Side windows, front and back: z from, z to, y from, y to. Zero for none.
uniform vec4 front_window;
uniform vec4 back_window;

instance uniform vec3 paint : source_color = vec3(0.5);
// Head, tail, and how much of the tail is the white reversing lamp.
instance uniform vec3 lamps = vec3(0.0);
// 1 for a broken window: left front, left back, right front, right back.
instance uniform vec4 broken = vec4(0.0);

varying vec3 at;

void vertex() {
	at = VERTEX;
}

float inside(vec2 p, vec4 box, float soft) {
	vec2 near = smoothstep(box.xz - soft, box.xz + soft, p);
	vec2 far = 1.0 - smoothstep(box.yw - soft, box.yw + soft, p);
	return near.x * near.y * far.x * far.y;
}

void fragment() {
	vec3 colour = texture(albedo_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	float light = dot(colour, vec3(0.3, 0.6, 0.1));
	float high = max(colour.r, max(colour.g, colour.b));
	float vivid = (high - min(colour.r, min(colour.g, colour.b))) / max(high, 0.001);

	if (repaints) {
		float base_light = dot(base_paint, vec3(0.3, 0.6, 0.1));
		float same = dot(normalize(colour + 0.0001), normalize(base_paint));
		float is_paint = smoothstep(0.90, 0.97, same) * smoothstep(0.12, 0.3, vivid);
		colour = mix(colour, paint * clamp(light / base_light, 0.35, 1.5), is_paint);
	}

	float side = abs(at.x);
	float head = inside(vec2(side, at.y), head_box, 0.02) * step(at.z, -lamp_from);
	float tail = inside(vec2(side, at.y), tail_box, 0.03) * step(lamp_from, at.z);
	float reversing = tail * lamps.z * (1.0 - smoothstep(0.3, 0.45, (side - tail_box.x) / (tail_box.y - tail_box.x)));
	vec3 glow = vec3(1.0, 0.94, 0.82) * head * mix(0.15, 1.1, smoothstep(0.1, 0.5, light)) * lamps.x;
	glow += mix(vec3(1.0, 0.04, 0.02) * lamps.y, vec3(6.0), reversing) * tail;
	colour = mix(colour, vec3(0.25, 0.01, 0.01), tail * 0.7);

	vec2 along = vec2(at.z, at.y);
	vec2 hole = vec2(inside(along, front_window, 0.01), inside(along, back_window, 0.01));
	float gone = dot(hole, at.x < 0.0 ? broken.xy : broken.zw) * step(0.3, side);

	ALBEDO = mix(colour, vec3(0.004), gone);
	AO = orm.r;
	// Rain: everything is a little smoother than it was painted.
	ROUGHNESS = mix(max(orm.g * 0.8, 0.08), 1.0, gone);
	METALLIC = orm.b * (1.0 - gone) * 0.8;
	SPECULAR = mix(0.5, 0.0, gone);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	CLEARCOAT = 0.7 * (1.0 - gone);
	CLEARCOAT_ROUGHNESS = 0.06;
	EMISSION = glow * (1.0 - gone);
}
