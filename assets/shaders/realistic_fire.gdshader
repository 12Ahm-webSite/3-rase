shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Procedural realistic volumetric-style Fire & Jet Afterburner shader:
// Multi-octave upward-scrolling fBM turbulence + blackbody temperature ramp
// (white-hot core -> golden yellow -> roaring orange -> deep crimson -> transparent tips).

uniform float speed : hint_range(1.0, 12.0) = 6.5;
uniform float intensity : hint_range(0.5, 4.0) = 2.6;
uniform vec3 core_color : source_color = vec3(1.00, 0.96, 0.80);
uniform vec3 mid_color : source_color = vec3(1.00, 0.52, 0.08);
uniform vec3 outer_color : source_color = vec3(0.85, 0.12, 0.02);
uniform bool blue_plasma = false;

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
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.15 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	// Subtle high-frequency flame flicker along the cone sides
	float flicker = sin(TIME * 38.0 + VERTEX.y * 9.0) * 0.035;
	float tip_mask = clamp(1.0 - UV.y, 0.0, 1.0);
	VERTEX.xz += NORMAL.xz * flicker * tip_mask;
}

void fragment() {
	// UV.y = 0 at nozzle base (hottest), UV.y = 1 at flame tip (coolest/fading)
	float along = clamp(UV.y, 0.0, 1.0);
	vec2 turb_uv = vec2(UV.x * 4.5, along * 3.8 - TIME * speed);
	float n = fbm(turb_uv);
	float n2 = fbm(turb_uv * 1.9 + vec2(0.0, -TIME * speed * 0.55));
	float turb = n * 0.65 + n2 * 0.35;

	// Shape fades softly toward tip and edges (fresnel view-angle fade eliminates hard cone edges!)
	float edge_fade = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 0.75);
	float heat = clamp((1.0 - along) * 1.18 + (turb - 0.45) * 0.85, 0.0, 1.0);
	float alpha = smoothstep(0.18, 0.72, heat) * (1.0 - smoothstep(0.68, 1.0, along)) * edge_fade;

	vec3 c_outer = blue_plasma ? vec3(0.08, 0.34, 0.98) : outer_color;
	vec3 c_mid = blue_plasma ? vec3(0.18, 0.82, 1.00) : mid_color;
	vec3 c_core = blue_plasma ? vec3(0.92, 0.98, 1.00) : core_color;

	vec3 col = mix(c_outer, c_mid, smoothstep(0.15, 0.55, heat));
	col = mix(col, c_core, smoothstep(0.58, 0.95, heat));

	ALBEDO = col * intensity;
	ALPHA = alpha;
}
