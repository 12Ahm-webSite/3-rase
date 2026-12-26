shader_type canvas_item;

// Radial Speed Motion Blur driven smoothly by vehicle speed & boost (fast & Mobile-friendly).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength : hint_range(0.0, 0.025) = 0.0;

void fragment() {
	vec2 center = vec2(0.5);
	vec2 dir = UV - center;
	float dist = length(dir);
	// Keep the car center razor-sharp; blur ramps up toward the viewport edges!
	float mask = smoothstep(0.20, 0.68, dist) * blur_strength;
	vec4 col = vec4(0.0);
	if (mask < 0.0004) {
		col = texture(screen_tex, UV);
	} else {
		float total = 0.0;
		for (int i = 0; i < 6; i++) {
			float f = float(i) / 5.0;
			float w = 1.0 - f * 0.5;
			vec2 suv = clamp(UV - dir * mask * f, vec2(0.002), vec2(0.998));
			col += texture(screen_tex, suv) * w;
			total += w;
		}
		col /= total;
	}
	COLOR = col;
}
