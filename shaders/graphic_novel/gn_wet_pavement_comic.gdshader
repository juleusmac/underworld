shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// THE UNDERWORLD — Stylized Graphic-Novel Wet Asphalt & Sidewalk Shader
// Bold ink-edged puddle pools, comic halftone shadow texture, fiery sunset / neon reflections,
// and crisp concentric raindrop ripple rings in Compatibility renderer.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(0.95, 0.95, 0.98, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.92;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.62;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float puddle_scale : hint_range(0.04, 0.35) = 0.14;

uniform vec3 sky_reflect_color : source_color = vec3(1.0, 0.56, 0.18);
uniform vec3 neon_reflect_color : source_color = vec3(0.96, 0.24, 0.32);
uniform float reflection_boost : hint_range(0.0, 2.0) = 1.15;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return 0.58 * vnoise(p) + 0.28 * vnoise(p * 2.1 + vec2(5.1, 3.3)) + 0.14 * vnoise(p * 4.3 + vec2(2.4, 8.2));
}

float comic_ripples(vec2 wp, float t) {
	float rings = 0.0;
	for (int k = 0; k < 2; k++) {
		float sc = (k == 0) ? 1.35 : 2.15;
		vec2 p = wp * sc + vec2(float(k) * 13.4, float(k) * 8.1);
		vec2 cell = floor(p);
		vec2 f = fract(p);
		float r1 = hash21(cell);
		float r2 = hash21(cell + vec2(27.1, 14.3));
		vec2 c = vec2(0.25 + 0.5 * r1, 0.25 + 0.5 * r2);
		float cyc = fract(t * (0.75 + 0.35 * r1) + r2);
		float d = length(f - c);
		float rad = cyc * 0.45;
		float ring = smoothstep(0.045, 0.01, abs(d - rad)) * (1.0 - cyc);
		rings += ring;
	}
	return clamp(rings, 0.0, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb * albedo_tint.rgb;
	vec3 norm = texture(normal_tex, UV).rgb;

	float n = fbm(v_world_pos.xz * puddle_scale);
	float thresh = mix(0.76, 0.38, puddle_coverage);
	// Crisp graphic-novel puddle edge + thin dark ink rim around puddle border!
	float puddle = smoothstep(thresh, thresh + 0.04, n) * wetness;
	float ink_rim = smoothstep(thresh - 0.025, thresh, n) * (1.0 - smoothstep(thresh, thresh + 0.03, n)) * wetness;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.0);
	float band = 0.5 + 0.5 * sin(v_world_pos.z * 0.16 + v_world_pos.x * 0.11);
	vec3 refl = mix(sky_reflect_color, neon_reflect_color, band * 0.52);

	// Quantize reflection slightly for graphic-novel painterly sheen
	float q_fres = floor(fresnel * 4.0 + 0.3) / 4.0;
	float rip = (rain_intensity > 0.01 && puddle > 0.1) ? comic_ripples(v_world_pos.xz, TIME) * rain_intensity * puddle : 0.0;

	vec3 dry_col = base * mix(1.0, 0.52, wetness);
	vec3 wet_col = mix(dry_col * 0.42, refl * 0.85, (0.28 + 0.60 * q_fres) * reflection_boost);
	vec3 col = mix(dry_col, wet_col, puddle);
	col = mix(col, vec3(0.04, 0.04, 0.06), ink_rim * 0.72);

	ALBEDO = col;
	NORMAL_MAP = mix(norm, vec3(0.5, 0.5, 1.0), puddle * 0.94);
	NORMAL_MAP_DEPTH = 0.55;
	ROUGHNESS = mix(0.68, 0.06, puddle);
	METALLIC = mix(0.05, 0.35, puddle);
	EMISSION = refl * (puddle * (0.14 + 0.38 * q_fres) * reflection_boost + rip * 0.85);
}
