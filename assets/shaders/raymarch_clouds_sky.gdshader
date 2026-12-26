shader_type sky;

// Upgraded stylized-volumetric Raymarch Clouds sky shader (Godot 4.7 Mobile friendly)
// Features: 10 raymarch steps, Henyey-Greenstein silver-lining sun scattering,
// multi-octave cumulus sculpting, and warm horizon haze.

uniform vec3 sky_top : source_color = vec3(0.11, 0.48, 0.94);
uniform vec3 sky_horizon : source_color = vec3(0.74, 0.89, 1.00);
uniform vec3 ground_color : source_color = vec3(0.56, 0.72, 0.92);
uniform vec3 cloud_lit : source_color = vec3(1.00, 0.99, 0.96);
uniform vec3 cloud_shadow : source_color = vec3(0.52, 0.66, 0.88);
uniform vec3 sun_color : source_color = vec3(1.00, 0.92, 0.72);
uniform vec3 sun_dir = vec3(0.46, 0.56, 0.68);
uniform float cloud_speed : hint_range(0.0, 0.15) = 0.022;
uniform float cloud_density : hint_range(0.2, 2.5) = 1.25;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.06;
		a *= 0.49;
	}
	return v;
}

float sample_cloud(vec3 pos) {
	vec2 uv = pos.xz * 0.20 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.42);
	float base = fbm(uv);
	float detail = fbm(uv * 2.8 - vec2(TIME * cloud_speed * 0.6, 0.0));
	float shape = base * 0.78 + detail * 0.22;
	// Rounded fluffy cumulus height envelope
	float h_env = smoothstep(0.0, 0.28, pos.y) * smoothstep(1.0, 0.42, pos.y);
	return smoothstep(0.45, 0.80, shape) * h_env * cloud_density;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = normalize(sun_dir);

	float h = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon, sky_top, pow(h, 0.52));
	if (dir.y < 0.0) {
		col = mix(sky_horizon, ground_color, smoothstep(0.0, -0.45, dir.y));
	}

	float sun_dot = max(dot(dir, sun), 0.0);
	// Warm atmospheric scattering + crisp solar disk
	col += sun_color * pow(sun_dot, 8.0) * 0.30;
	col += vec3(1.0, 0.97, 0.88) * smoothstep(0.996, 0.9988, sun_dot) * 1.85;

	// Volumetric raymarched cloud slab (10 steps + silver lining forward scatter)
	if (dir.y > 0.03) {
		float slab_bot = 1.45 / max(dir.y, 0.07);
		float slab_top = 2.75 / max(dir.y, 0.07);
		float step_len = (slab_top - slab_bot) / 10.0;
		float transmittance = 1.0;
		vec3 cloud_col = vec3(0.0);
		float horizon_fade = smoothstep(0.03, 0.20, dir.y);
		float silver_lining = pow(sun_dot, 6.0) * 0.65;

		for (int i = 0; i < 10; i++) {
			float t = slab_bot + (float(i) + 0.5) * step_len;
			vec3 p = dir * t;
			float slab_y = clamp((p.y - 1.45) / 1.30, 0.0, 1.0);
			float d = sample_cloud(vec3(p.x, slab_y, p.z)) * horizon_fade;
			if (d > 0.01) {
				// Dual-tap directional shadow march toward sun
				float d_s1 = sample_cloud(vec3(p.x + sun.x * 0.35, clamp(slab_y + 0.18, 0.0, 1.0), p.z + sun.z * 0.35));
				float d_s2 = sample_cloud(vec3(p.x + sun.x * 0.85, clamp(slab_y + 0.38, 0.0, 1.0), p.z + sun.z * 0.85));
				float shadow = exp(-(d_s1 + d_s2) * 1.15);
				float height_ao = mix(0.65, 1.0, slab_y);
				vec3 lit = mix(cloud_shadow, cloud_lit, clamp(shadow * height_ao, 0.0, 1.0));
				lit += sun_color * silver_lining * shadow * 0.45;
				float alpha = 1.0 - exp(-d * 0.58);
				cloud_col += transmittance * lit * alpha;
				transmittance *= (1.0 - alpha);
				if (transmittance < 0.04) {
					break;
				}
			}
		}
		col = col * transmittance + cloud_col;
	}

	COLOR = col;
}
