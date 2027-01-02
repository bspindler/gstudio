shader_type canvas_item;
// What is behind a menu: the picture of the game, blurred, darkened and cooled, darker still on the side the words are.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 3.2;
uniform vec4 tint : source_color = vec4(0.035, 0.05, 0.062, 1.0);
uniform float near = 0.94;
uniform float far = 0.5;

void fragment() {
	vec3 behind = vec3(0.0);
	// Nine looks at a small copy, so that its pixels do not show.
	vec2 step_uv = SCREEN_PIXEL_SIZE * exp2(blur) * 0.7;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			behind += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step_uv, blur).rgb;
		}
	}
	float shade = mix(near, far, smoothstep(0.1, 0.85, UV.x));
	COLOR = vec4(mix(behind / 9.0, tint.rgb, shade), 1.0);
}
