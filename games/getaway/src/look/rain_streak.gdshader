shader_type spatial;
// One raindrop, drawn as a streak along the way it is falling and turned about that line to face the camera.
// It is lit, so the rain shows in the streetlights and all but vanishes in the dark between them.
render_mode skip_vertex_transform, cull_disabled, shadows_disabled, depth_draw_never, specular_disabled;

uniform vec4 tint : source_color = vec4(0.75, 0.82, 0.9, 0.3);
// The light a drop gives back with no lamp near it, so the rain never drops out altogether.
uniform float floor_glow = 0.012;

// How much of a lamp's light a drop throws at the camera.
uniform float lamp_catch = 0.35;

varying float nearness;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	// The particle material turns each drop's y axis along its velocity.
	vec3 fall = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - centre;
	float distance_away = length(to_camera);
	to_camera /= max(distance_away, 0.0001);
	vec3 side = normalize(cross(fall, to_camera));
	vec3 world = centre + side * VERTEX.x + fall * VERTEX.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_camera, 0.0)).xyz);
	// Drops right in front of the lens would be huge smears; fade them out.
	nearness = smoothstep(1.0, 4.0, distance_away);
}

// A drop scatters light whichever side the lamp is on, so its lighting ignores the way the streak faces.
void light() {
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * lamp_catch;
}

void fragment() {
	// Soft at the two ends and along the edges.
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * floor_glow;
	ROUGHNESS = 1.0;
	ALPHA = tint.a * along * across * nearness * COLOR.a;
}
