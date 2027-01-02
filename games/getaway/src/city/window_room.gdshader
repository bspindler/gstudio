shader_type spatial;
// Window glass with a room behind it. There is no room: for each pixel the line of sight is followed into an
// imaginary box behind the wall panel, and the wall, floor or ceiling it meets is drawn. It costs one surface and
// has the depth of a real room as the camera passes.
//
// Each panel's INSTANCE_CUSTOM: r how brightly the room is lit (0: dark), g the lamp's colour (0 warm to 1 cold),
// b a number of its own, a 1 for a shop.
render_mode cull_back;

varying vec3 at;
varying vec3 towards;
varying flat vec4 room;

const float ROOM_DEEP = 3.4;

void vertex() {
	room = INSTANCE_CUSTOM;
	at = VERTEX;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	towards = VERTEX - eye;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1)) + room.b * 97.0) * 43758.5);
}

void fragment() {
	vec3 ray = normalize(towards);
	// The box: one panel wide (x from -3 to 0), a storey high, ROOM_DEEP deep.
	vec3 low = vec3(-3.0, 0.0, -ROOM_DEEP);
	vec3 high = vec3(0.0, 2.9, 1.0);
	vec3 far = mix(low, high, step(vec3(0.0), ray));
	vec3 reach = (far - at) / (sign(ray) * max(abs(ray), vec3(1e-4)));
	float t = min(reach.x, min(reach.y, reach.z));
	vec3 hit = at + ray * t;

	vec3 lamp = mix(vec3(1.0, 0.68, 0.36), vec3(0.72, 0.86, 1.0), room.g);
	vec3 paint = mix(vec3(0.62, 0.52, 0.42), vec3(0.42, 0.5, 0.5), hash(vec2(1.0, 3.0)));
	vec3 tint;
	if (t == reach.y) {
		tint = ray.y > 0.0 ? vec3(0.75) : vec3(0.22, 0.15, 0.1);
	} else if (t == reach.z) {
		// Something against the back wall: shelves in a shop, a dresser and a picture at home.
		tint = paint;
		if (room.a > 0.5) {
			// Boxes and tins of different heights, in dull colours, with gaps between them.
			float row = hit.y * 1.9;
			vec2 cell = floor(vec2(hit.x * 6.5, row));
			vec3 goods = mix(vec3(0.42, 0.33, 0.24), vec3(hash(cell), hash(cell + 7.0), hash(cell + 13.0)), 0.35) * (0.3 + 0.7 * hash(cell + 3.0));
			float tall = 0.35 + 0.5 * hash(cell + 21.0);
			float there = step(0.1, fract(row)) * step(fract(row), tall) * step(0.08, fract(hit.x * 6.5));
			tint = mix(vec3(0.07, 0.06, 0.055), goods, there * step(0.2, hash(cell + 31.0)));
		} else {
			float middle = -2.4 + 1.8 * hash(vec2(5.0, 2.0));
			if (hit.y < 0.9 && abs(hit.x - middle) < 0.6) tint = vec3(0.13, 0.08, 0.05);
			if (abs(hit.y - 1.7) < 0.28 && abs(hit.x - middle) < 0.36) tint = vec3(0.16, 0.2, 0.24);
		}
	} else {
		tint = paint * 0.8;
	}
	// Brightest near the ceiling lamp in the middle of the room.
	float near = length((hit - vec3(-1.5, 2.6, -ROOM_DEEP * 0.5)) * vec3(0.8, 1.0, 0.8));
	vec3 inside = tint * lamp / (0.35 + near * near * 0.55);

	// Some homes have a blind down, and a lit one glows all over.
	float blind = step(0.62, hash(vec2(9.0, 4.0))) * (1.0 - room.a);
	float hem = 0.7 + 1.1 * hash(vec2(8.0, 8.0));
	if (blind > 0.5 && at.y > hem) {
		inside = lamp * vec3(0.55, 0.5, 0.42) * (0.75 + 0.25 * sin(at.y * 60.0));
	}
	ALBEDO = vec3(0.015, 0.02, 0.028);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	// A dark room still shows a little of itself by the light of the street.
	EMISSION = inside * (room.r + 0.012);
}
