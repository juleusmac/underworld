shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Lightweight Fresnel Architectural Glass for Godot 4.7.2 GL Compatibility.
// Straight-on: transparent so warmly lit recessed interiors read clearly.
// Oblique angles: crisp sky/sunset/streetlight reflection without expensive SSR.

uniform vec3 glass_tint : source_color = vec3(0.06, 0.09, 0.12);
uniform vec3 reflect_sky_top : source_color = vec3(0.24, 0.36, 0.58);
uniform vec3 reflect_horizon : source_color = vec3(0.92, 0.62, 0.40);
uniform float base_alpha : hint_range(0.05, 0.9) = 0.24;
uniform float fresnel_alpha : hint_range(0.1, 0.95) = 0.78;
uniform float reflection_strength : hint_range(0.0, 2.5) = 1.15;
uniform float glass_roughness : hint_range(0.02, 0.4) = 0.05;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndotv = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	// World-space reflection vector approximation for crisp sky/horizon reflection gradient
	vec3 world_r = reflect(-v, n);
	world_r = (INV_VIEW_MATRIX * vec4(world_r, 0.0)).xyz;
	float r_up = clamp(world_r.y * 0.5 + 0.5, 0.0, 1.0);
	// Subtle horizontal urban horizon band reflection
	float horizon_band = exp(-pow((world_r.y - 0.08) * 4.5, 2.0));
	vec3 env_refl = mix(reflect_horizon * 0.55, reflect_sky_top, smoothstep(0.45, 0.95, r_up));
	env_refl += reflect_horizon * horizon_band * 0.65;

	ALBEDO = mix(glass_tint, env_refl, clamp(fresnel * 0.85 + 0.15, 0.0, 1.0));
	EMISSION = env_refl * (0.14 + fresnel * 0.68) * reflection_strength;
	ROUGHNESS = glass_roughness;
	METALLIC = 0.25;
	SPECULAR = 0.9;
	ALPHA = clamp(mix(base_alpha, fresnel_alpha, fresnel), 0.14, 0.88);
}
