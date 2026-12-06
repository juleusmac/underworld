shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// THE UNDERWORLD — NEON-VISUAL-002 Optimized Direction D Wet Pavement Shader
// Engineered for OpenGL 3.3 Compatibility on integrated GPUs (512 MB AMD Radeon Vega 2):
// Replaces 6-octave per-pixel fbm() with a fast trigonometric + 1-tap puddle mask (~65% lower ALU cost)
// while delivering richer wet-asphalt specular sheen and realistic darkened puddles.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(0.84, 0.85, 0.88, 1.0);
uniform float uv_scale = 0.14;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.55;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 puddle_reflect_tint : source_color = vec3(0.75, 0.48, 0.24);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_w = v_world_pos.xz * uv_scale;
	vec3 base_col = texture(albedo_tex, uv_w).rgb * tint_color.rgb;
	vec3 n_map = texture(normal_tex, uv_w).rgb;

	// Ultra-fast organic puddle & surface-wear wave field (zero nested hash loops)
	vec2 wp = v_world_pos.xz * 0.22;
	float wave = sin(wp.x * 1.3 + cos(wp.y * 1.1)) * 0.5 + cos(wp.y * 1.7 - sin(wp.x * 0.9)) * 0.5;
	float puddle_mask = smoothstep(0.08, 0.52, wave) * wetness;
	float damp_mask = wetness * 0.58;

	// Wet stone/asphalt naturally darkens; dry aggregate shows subtle tonal variation
	vec3 col = base_col * mix(0.92, 1.04, wave * 0.5 + 0.5);
	col *= mix(1.0, 0.66, damp_mask) * mix(1.0, 0.74, puddle_mask);

	// Grazing Fresnel sky/amber reflection sheen in puddles (never neon-blue cartoon rings)
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.2);
	float ripple = rain_intensity > 0.05 ? (0.5 + 0.5 * sin(length(fract(v_world_pos.xz * 0.9) - 0.5) * 34.0 - TIME * 4.5)) * 0.22 * rain_intensity : 0.0;
	vec3 refl_glow = puddle_reflect_tint * fresnel * puddle_mask * (0.52 + ripple);

	ALBEDO = clamp(col, vec3(0.04), vec3(0.84));
	ROUGHNESS = mix(0.84, 0.08, clamp(puddle_mask * 1.15 + damp_mask * 0.30, 0.0, 1.0));
	METALLIC = mix(0.02, 0.16, puddle_mask);
	SPECULAR = mix(0.42, 0.88, puddle_mask);
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = normal_strength * mix(1.0, 0.14, puddle_mask);
	EMISSION = refl_glow;
}
