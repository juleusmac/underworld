shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// THE UNDERWORLD — Cinematic Graphic Novel Cel-Shading + Comic Shadow Hatching Shader
// Built for Godot 4.7.2 OpenGL 3.3 Compatibility (fast, crisp, mature comic-book look).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_tex = false;
uniform vec4 albedo_color : source_color = vec4(0.85, 0.82, 0.78, 1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);

uniform float roughness_val : hint_range(0.05, 1.0) = 0.72;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.05;

// Mature graphic-novel shading parameters
uniform vec3 shadow_tint : source_color = vec3(0.14, 0.16, 0.28);
uniform float cel_cuts : hint_range(2.0, 5.0) = 3.0;
uniform float cel_smoothness : hint_range(0.005, 0.15) = 0.035;
uniform float hatch_strength : hint_range(0.0, 0.65) = 0.24;
uniform float hatch_scale : hint_range(20.0, 220.0) = 110.0;

// Stylized rim light & optional emission
uniform vec3 rim_color : source_color = vec3(1.0, 0.74, 0.42);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.48;
uniform float rim_power : hint_range(1.5, 6.0) = 3.2;

uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 0.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_albedo_tex) {
		base *= texture(albedo_tex, UV * uv_scale).rgb;
	}
	ALBEDO = base;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	EMISSION = emission_color * emission_energy;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float att = clamp(ATTENUATION, 0.0, 1.0);
	float lit_raw = max(ndotl, 0.0) * att;

	// Controlled multi-step graphic-novel cel quantization (sharp ink shadow edge, never muddy)
	float stepped = floor(lit_raw * cel_cuts + 0.35) / cel_cuts;
	float band = smoothstep(0.04, 0.04 + cel_smoothness, lit_raw);
	float cel = mix(0.0, mix(stepped, lit_raw, 0.22), band);

	// Subtle screen/world diagonal comic-book ink hatching inside deep shadows
	float diag = sin((SCREEN_UV.x * 1.77 + SCREEN_UV.y) * hatch_scale * 6.2831);
	float hatch = smoothstep(0.25, 0.65, diag);
	float in_shadow = 1.0 - smoothstep(0.05, 0.32, lit_raw);
	vec3 shadow_col = mix(ALBEDO * shadow_tint, ALBEDO * shadow_tint * (1.0 - hatch_strength), hatch * in_shadow);

	// Crisp graphic rim highlight on backlit edges (Spider-Verse / Wolf Among Us punch)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_mask = smoothstep(0.32, 0.62, fresnel) * smoothstep(-0.1, 0.35, ndotl + 0.25) * att;

	// Stylized hard-edged specular highlight
	vec3 h_vec = normalize(LIGHT + VIEW);
	float spec_dot = max(dot(NORMAL, h_vec), 0.0);
	float spec = smoothstep(0.92, 0.96, spec_dot) * (1.0 - roughness_val) * 0.55 * att;

	vec3 lit_col = ALBEDO * LIGHT_COLOR * cel;
	DIFFUSE_LIGHT += mix(shadow_col * LIGHT_COLOR * 0.45, lit_col, band) + rim_color * rim_mask * rim_strength * 0.45;
	SPECULAR_LIGHT += LIGHT_COLOR * spec;
}
