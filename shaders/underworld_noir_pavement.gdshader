shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// THE UNDERWORLD — Direction D ("Noir-Painted Urban Realism") Wet Pavement Shader
// OpenGL 3.3 Compatibility safe. Zero cartoon outlines, zero neon-blue puddle rings.
// Physically grounded roughness contrast + darkened wet stone/asphalt + subtle sky/amber Fresnel sheen.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(0.88, 0.88, 0.90, 1.0);
uniform float uv_scale = 0.14;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.55;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 puddle_reflect_tint : source_color = vec3(0.45, 0.34, 0.24);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * value_noise(p);
	v += 0.30 * value_noise(p * 2.13 + vec2(3.7, 1.9));
	v += 0.15 * value_noise(p * 4.37 + vec2(7.1, 5.3));
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_w = v_world_pos.xz * uv_scale;
	vec3 base_col = texture(albedo_tex, uv_w).rgb * tint_color.rgb;
	vec3 n_map = texture(normal_tex, uv_w).rgb;

	// World-space puddle patches (organic street depressions)
	float n_puddle = fbm(v_world_pos.xz * 0.095);
	float puddle_mask = smoothstep(0.46, 0.68, n_puddle) * wetness;
	float damp_mask = wetness * 0.65;

	// Wet asphalt naturally darkens via reduced diffuse scatter
	vec3 col = base_col * mix(1.0, 0.62, damp_mask) * mix(1.0, 0.72, puddle_mask);

	// Subtle painterly grime variation along curb/road
	float grime = fbm(v_world_pos.xz * 0.22);
	col *= mix(0.88, 1.06, grime);

	// Subtle translucent raindrop ripples only inside puddles when actively raining
	float ripple = 0.0;
	if (rain_intensity > 0.05 && puddle_mask > 0.15) {
		vec2 cell = floor(v_world_pos.xz * 1.35);
		vec2 local = fract(v_world_pos.xz * 1.35) - 0.5;
		float rnd = hash21(cell);
		float phase = fract(TIME * 0.85 + rnd);
		float dist = length(local);
		float ring = sin((dist - phase * 0.45) * 42.0) * exp(-dist * 7.0) * (1.0 - phase);
		ripple = ring * 0.18 * rain_intensity * puddle_mask;
	}

	// Grazing Fresnel reflection sheen in puddles (warm amber at sunset/night, cool sky at day)
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.6);
	vec3 refl_glow = puddle_reflect_tint * fresnel * puddle_mask * (0.48 + ripple * 0.6);

	ALBEDO = clamp(col, vec3(0.03), vec3(0.85));
	ROUGHNESS = mix(0.84, 0.07, clamp(puddle_mask * 1.15 + damp_mask * 0.35, 0.0, 1.0));
	METALLIC = mix(0.02, 0.18, puddle_mask);
	SPECULAR = mix(0.42, 0.88, puddle_mask);
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = normal_strength * mix(1.0, 0.12, puddle_mask);
	EMISSION = refl_glow;
}
