shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Exhaust Heat Haze: subtle animated refractive air distortion behind tailpipes.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float distortion : hint_range(0.0, 0.04) = 0.011;
uniform float speed : hint_range(1.0, 12.0) = 6.2;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float mask = smoothstep(0.48, 0.12, length(centered));
	float n1 = vnoise(UV * 6.0 + vec2(0.0, -TIME * speed));
	float n2 = vnoise(UV * 11.0 + vec2(TIME * speed * 0.4, -TIME * speed * 1.2));
	vec2 offset = (vec2(n1, n2) - vec2(0.5)) * distortion * mask;
	vec3 col = texture(screen_tex, clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998))).rgb;
	ALBEDO = col;
	ALPHA = mask * 0.85;
}
