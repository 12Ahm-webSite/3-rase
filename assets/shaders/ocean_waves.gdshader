shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Realistic-Stylized Ocean Waves synced 1:1 with SeaVehicle.get_wave_height(x, z, wave_time)!
// - Big slow ocean swells + medium cross swell + 2 small choppy ripples
// - Depth-based Beer-Lambert darkening (bright turquoise shallows -> deep ocean blue)
// - Animated sunlit caustic light streaks visible on sandy seabed beneath shallow water
// - Strong horizon Fresnel sky reflection + restrained highlights so FOAM stays razor-sharp!

uniform float wave_time = 0.0;
uniform vec3 shallow_color : source_color = vec3(0.08, 0.72, 0.80);
uniform vec3 deep_color : source_color = vec3(0.015, 0.16, 0.36);
uniform vec3 sky_reflect_color : source_color = vec3(0.62, 0.84, 1.00);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform vec3 sand_caustic_color : source_color = vec3(0.86, 0.92, 0.78);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_pos;
varying float wave_h;

float calc_wave(vec2 p, float t) {
	// 2 big swells + 2 small choppy ripples (EXACT match with SeaVehicle.get_wave_height!)
	float big1 = sin(p.x * 0.048 + t * 1.25) * 0.92;
	float big2 = cos(p.y * 0.042 - t * 1.08) * 0.68;
	float sm1 = sin((p.x + p.y) * 0.135 + t * 2.55) * 0.24;
	float sm2 = cos((p.x * 0.18 - p.y * 0.15) - t * 2.90) * 0.14;
	return big1 + big2 + sm1 + sm2;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = calc_wave(wp.xz, wave_time);
	VERTEX.y += h;
	wave_h = h;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	float e = 0.85;
	float hx = calc_wave(wp.xz + vec2(e, 0.0), wave_time);
	float hz = calc_wave(wp.xz + vec2(0.0, e), wave_time);
	NORMAL = normalize(vec3(h - hx, e, h - hz));
}

float fractal_caustic(vec2 p, float t) {
	float acc = 0.0;
	float amp = 0.54;
	for (int i = 0; i < 3; i++) {
		vec2 q = p + vec2(sin(p.y * 1.8 + t), cos(p.x * 1.6 - t * 0.9)) * 0.55;
		float cell = abs(sin(q.x * 2.1 + t * 0.6) * cos(q.y * 2.1 - t * 0.5));
		acc += pow(1.0 - cell, 4.0) * amp;
		p = p * 1.92 + vec2(2.9, -1.5);
		amp *= 0.48;
	}
	return clamp(acc, 0.0, 1.0);
}

void fragment() {
	// Measure approximate radial/depth darkening from harbor shallows out to deep open sea
	float radial_dist = length(world_pos.xz - vec2(-40.0, 20.0));
	float depth_factor = clamp((radial_dist - 32.0) / 155.0, 0.0, 1.0);

	// Also incorporate real depth buffer when underwater seabed/islands are visible!
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	view_pos.xyz /= view_pos.w;
	float water_thickness = max(0.0, -view_pos.z + VERTEX.z);
	float real_depth = clamp(water_thickness / 14.0, 0.0, 1.0);
	float final_depth = max(depth_factor * 0.72, real_depth);

	// Animated sun caustic streaks over shallow sand
	float caustic = fractal_caustic(world_pos.xz * 0.11, wave_time * 0.72);
	float caustic_mask = (1.0 - final_depth) * 0.85;

	// Sky reflection intensifies smoothly toward the horizon (Fresnel)
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);

	vec3 water = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, final_depth));
	// Sunlit caustic lines on submerged sand
	water = mix(water, sand_caustic_color, caustic * caustic_mask * 0.42);
	// Horizon sky reflection
	water = mix(water, sky_reflect_color, fresnel * 0.72);

	// Crisp toned-down foam crests (zero blown-out bloom so foam texture reads clearly!)
	float fine_foam = fractal_caustic(world_pos.xz * 0.32 + vec2(wave_time * 0.18, 0.0), wave_time * 0.4);
	float crest_foam = smoothstep(0.88, 1.55, wave_h) * (0.45 + fine_foam * 0.55);
	float shore_foam = (1.0 - smoothstep(0.0, 1.6, water_thickness)) * 0.62;
	float total_foam = clamp(max(crest_foam, shore_foam), 0.0, 0.92);

	ALBEDO = mix(water, foam_color, total_foam);
	// Subtle restrained roughness & specular so foam detail stays crisp and never washes out!
	ROUGHNESS = mix(0.14, 0.78, total_foam);
	SPECULAR = mix(0.42, 0.10, total_foam);
	METALLIC = 0.08 * (1.0 - total_foam);
	ALPHA = mix(0.82, 0.96, max(final_depth, total_foam));
}
