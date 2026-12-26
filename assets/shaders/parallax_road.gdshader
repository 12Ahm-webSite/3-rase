shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// World-space Steep Parallax Road shader (works cleanly on procedural ribbons with or without UVs!).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable;
uniform float uv_scale : hint_range(0.01, 0.5) = 0.085;
uniform float parallax_depth : hint_range(0.0, 0.15) = 0.045;
uniform float normal_strength : hint_range(0.0, 2.5) = 1.25;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 base_uv = world_pos.xz * uv_scale;
	// Tangent-approximated view offset along road plane (XZ)
	vec3 view_dir_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 p_dir = view_dir_world.xz / max(abs(view_dir_world.y), 0.32) * parallax_depth;

	// 4-step steep parallax relief march for real 3D bumpy asphalt/dirt depth!
	const float layers = 4.0;
	float layer_depth = 1.0 / layers;
	float cur_depth = 0.0;
	vec2 cur_uv = base_uv;
	float h = 1.0 - texture(height_tex, cur_uv).r;
	for (int i = 0; i < 4; i++) {
		if (cur_depth >= h) {
			break;
		}
		cur_uv -= p_dir * layer_depth;
		h = 1.0 - texture(height_tex, cur_uv).r;
		cur_depth += layer_depth;
	}

	ALBEDO = texture(albedo_tex, cur_uv).rgb;
	NORMAL_MAP = texture(normal_tex, cur_uv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = texture(rough_tex, cur_uv).r;
	METALLIC = 0.02;
}
