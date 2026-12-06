shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Godot 4.7.2 OpenGL 3.3 Compatibility Wet Pavement, Puddles & Animated Raindrop Ripples Shader
// Zero SSR cost: combines real ReflectionProbe/sky IBL + Fresnel puddle sheen + animated concentric ripples.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.35, 1.38, 1.44, 1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 0.55;
uniform float dry_roughness : hint_range(0.1, 1.0) = 0.78;
uniform float damp_roughness : hint_range(0.1, 1.0) = 0.44;
uniform float puddle_roughness : hint_range(0.01, 0.25) = 0.04;

// Weather controls
uniform float wetness : hint_range(0.0, 1.0) = 0.85;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.52;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float puddle_scale : hint_range(0.02, 0.5) = 0.085;

// Sky & neon reflection tint inside glossy puddles (enhances Compatibility ReflectionProbe)
uniform vec3 sky_reflect_color : source_color = vec3(0.95, 0.72, 0.46);
uniform vec3 neon_reflect_color : source_color = vec3(0.32, 0.68, 0.92);
uniform float reflection_boost : hint_range(0.0, 2.0) = 0.75;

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
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.58 * vnoise(p);
	v += 0.28 * vnoise(p * 2.13 + vec2(7.3, 2.9));
	v += 0.14 * vnoise(p * 4.41 + vec2(1.7, 9.1));
	return v;
}

// Concentric expanding raindrop ripple rings in world XZ
vec2 rain_ripples(vec2 wp, float t) {
	vec2 total = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = (layer == 0) ? 1.45 : 2.35;
		vec2 p = wp * scale + vec2(float(layer) * 19.7, float(layer) * 7.3);
		vec2 cell = floor(p);
		vec2 f = fract(p);
		float rnd = hash21(cell);
		float rnd2 = hash21(cell + vec2(31.1, 17.4));
		vec2 center = vec2(0.25 + 0.5 * rnd, 0.25 + 0.5 * rnd2);
		float cycle = fract(t * (0.75 + 0.35 * rnd) + rnd2);
		vec2 d = f - center;
		float dist = length(d);
		float radius = cycle * 0.48;
		float ring = exp(-pow((dist - radius) * 26.0, 2.0)) * sin((dist - radius) * 52.0);
		float fade = (1.0 - cycle) * smoothstep(0.0, 0.08, cycle);
		vec2 dir = d / max(dist, 0.001);
		total += dir * ring * fade;
	}
	return total;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 base_tex = texture(albedo_tex, UV) * albedo_tint;
	vec3 base_norm = texture(normal_tex, UV).rgb;

	// Smooth organic puddle mask in world XZ
	float n = fbm(v_world_pos.xz * puddle_scale);
	float thresh = mix(0.78, 0.38, puddle_coverage);
	float puddle = smoothstep(thresh, thresh + 0.09, n) * wetness;
	// Subtle damp halo around puddle edges
	float damp = clamp(wetness * 0.85 + smoothstep(thresh - 0.14, thresh + 0.04, n) * wetness * 0.35, 0.0, 1.0);

	// Wet surfaces darken realistically via internal light scattering
	float darken = mix(1.0, 0.58, damp);
	darken = mix(darken, 0.34, puddle);
	vec3 col = base_tex.rgb * darken;

	// Fresnel reflection inside standing puddles (fiery golden sunset / cool night + storefront red/amber bounce)
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);
	float street_band = 0.5 + 0.5 * sin(v_world_pos.z * 0.14 + v_world_pos.x * 0.09);
	// Directional horizon sun-glint band along wet street (recreates concept sunset river on wet asphalt!)
	float sun_glint = pow(clamp(1.0 - abs(fract(v_world_pos.x * 0.025 + 0.35) - 0.5) * 2.0, 0.0, 1.0), 3.0) * fresnel;
	vec3 refl_tint = mix(sky_reflect_color, neon_reflect_color, street_band * 0.48);

	// Animated concentric raindrop ripples inside puddles
	vec2 rip = (rain_intensity > 0.01 && puddle > 0.05) ? rain_ripples(v_world_pos.xz, TIME) * rain_intensity * puddle : vec2(0.0);

	// Flatten asphalt micro-grain under standing water and inject ripple normals
	vec3 water_n = normalize(vec3(rip.x * 0.85, rip.y * 0.85, 1.0)) * 0.5 + 0.5;
	vec3 final_n = mix(base_norm, water_n, puddle * 0.96);

	ALBEDO = mix(col, refl_tint * 0.78, puddle * (0.30 + 0.65 * fresnel) * reflection_boost);
	NORMAL_MAP = final_n;
	NORMAL_MAP_DEPTH = mix(normal_strength, 1.45, puddle * rain_intensity);
	ROUGHNESS = mix(mix(dry_roughness, damp_roughness, damp), puddle_roughness, puddle);
	METALLIC = mix(0.04, 0.46, puddle);
	SPECULAR = mix(0.45, 0.98, puddle);
	// Warm golden sunset / red-amber neon reflections in wet puddles + crisp concentric ripple catchlights
	float ripple_glint = clamp(length(rip) * 2.6, 0.0, 1.0) * puddle * rain_intensity;
	EMISSION = refl_tint * (puddle * (0.16 + 0.44 * fresnel) * reflection_boost + sun_glint * puddle * 0.42 * reflection_boost + ripple_glint * 0.55);
}
