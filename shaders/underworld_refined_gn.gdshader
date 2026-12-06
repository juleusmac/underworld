shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// THE UNDERWORLD — Gate 2 Refined Graphic Novel Comparison Shader (Godot 4.7.2 Compatibility)
// Mature illustrated tonal grouping (soft 3-band light ramp + cool slate shadow tint + subtle sky rim)
// Deliberately avoids thick cartoon black outlines and comic halftone dots.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(0.88, 0.85, 0.80, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.16, 0.21, 0.32);
uniform vec3 rim_color : source_color = vec3(0.95, 0.72, 0.45);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform float roughness_val : hint_range(0.1, 1.0) = 0.82;
uniform bool use_texture = true;

void fragment() {
	vec3 col = use_texture ? texture(albedo_tex, UV).rgb * albedo_tint.rgb : albedo_tint.rgb;
	ALBEDO = clamp(col, vec3(0.05), vec3(0.82));
	ROUGHNESS = roughness_val;
	METALLIC = 0.04;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Soft illustrated 3-step tonal ramp (smoothstep edges prevent harsh cartoon banding)
	float band1 = smoothstep(-0.08, 0.08, ndl);
	float band2 = smoothstep(0.38, 0.58, ndl);
	float toon_lit = mix(0.24, 0.68, band1) + 0.32 * band2;
	vec3 lit_col = mix(ALBEDO * shadow_tint * 1.4, ALBEDO * LIGHT_COLOR, toon_lit);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5) * rim_strength * band1;
	DIFFUSE_LIGHT += (lit_col + rim_color * rim) * ATTENUATION;
}
