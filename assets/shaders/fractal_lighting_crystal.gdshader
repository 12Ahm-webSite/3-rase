shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Stylized Fractal Lighting caustic shimmer for Crystals, Waterfalls & Energy Rings.
uniform vec3 base_color : source_color = vec3(0.14, 0.72, 0.96);
uniform vec3 highlight_color : source_color = vec3(0.86, 0.98, 1.00);
uniform float time_scale : hint_range(0.1, 3.0) = 1.1;
uniform float pattern_scale : hint_range(0.02, 0.8) = 0.18;
uniform float emission_strength : hint_range(0.2, 4.0) = 1.85;

varying vec3 world_pos;

float fractal_energy(vec3 p, float t) {
	float acc = 0.0;
	float amp = 0.58;
	vec2 q = p.xz + p.y * 0.55;
	for (int i = 0; i < 4; i++) {
		vec2 w = q + vec2(sin(q.y * 1.8 + t), cos(q.x * 1.6 - t * 0.9)) * 0.62;
		float ridge = 1.0 - abs(sin(w.x * 1.7 + t * 0.4) * cos(w.y * 1.7 - t * 0.5));
		acc += pow(ridge, 3.5) * amp;
		q = q * 1.92 + vec2(2.7, -1.9);
		amp *= 0.5;
	}
	return clamp(acc, 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * time_scale;
	float e = fractal_energy(world_pos * pattern_scale, t);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float glow_mask = smoothstep(0.35, 0.96, e + fresnel * 0.35);

	ALBEDO = mix(base_color, highlight_color, glow_mask * 0.72);
	EMISSION = mix(base_color, highlight_color, glow_mask) * glow_mask * emission_strength;
	ROUGHNESS = 0.10;
	METALLIC = 0.18;
}
