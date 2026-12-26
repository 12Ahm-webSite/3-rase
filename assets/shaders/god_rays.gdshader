shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Volumetric-style stylized God Rays (soft additive sunbeam shafts).
uniform vec3 ray_color : source_color = vec3(1.00, 0.94, 0.72);
uniform float intensity : hint_range(0.0, 0.6) = 0.14;

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float across = abs(UV.x - 0.5) * 2.0;
	float edge = smoothstep(1.0, 0.08, across);
	float fade = smoothstep(0.0, 0.25, along) * smoothstep(1.0, 0.15, along);
	float shimmer = 0.82 + 0.18 * sin(UV.x * 18.0 + TIME * 0.85);
	float view_fade = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 0.55);
	ALBEDO = ray_color * intensity * shimmer;
	ALPHA = edge * fade * view_fade;
}
