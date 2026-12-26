shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Stylized Fractal Lighting water caustics + animated multi-octave fBM shimmer for the Oasis Lagoon.
uniform vec3 deep_color : source_color = vec3(0.06, 0.52, 0.74);
uniform vec3 shallow_color : source_color = vec3(0.14, 0.84, 0.90);
uniform vec3 caustic_color : source_color = vec3(0.85, 0.98, 1.00);
uniform float time_scale : hint_range(0.1, 2.0) = 0.65;
uniform float pattern_scale : hint_range(0.01, 0.5) = 0.14;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float fractal_caustic(vec2 p, float t) {
	// Iterative fractal domain warping produces intricate shimmering light webs
	float acc = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		vec2 q = p + vec2(sin(p.y * 1.7 + t), cos(p.x * 1.5 - t * 0.8)) * 0.65;
		float cell = abs(sin(q.x * 1.9 + t * 0.5) * cos(q.y * 1.9 - t * 0.4));
		acc += pow(1.0 - cell, 3.0) * amp;
		p = p * 1.85 + vec2(3.1, -1.7);
		amp *= 0.52;
	}
	return clamp(acc, 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * time_scale;
	vec2 uv = world_pos.xz * pattern_scale;
	float c1 = fractal_caustic(uv, t);
	float c2 = fractal_caustic(uv * 1.4 + vec2(4.2, 1.9), -t * 0.75);
	float shimmer = clamp(c1 * 0.65 + c2 * 0.55, 0.0, 1.0);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 base = mix(deep_color, shallow_color, clamp(shimmer * 0.85 + fresnel * 0.45, 0.0, 1.0));
	ALBEDO = base;
	EMISSION = caustic_color * smoothstep(0.48, 0.95, shimmer) * 0.62;
	ROUGHNESS = 0.09;
	METALLIC = 0.14;
	ALPHA = 0.91;
}
