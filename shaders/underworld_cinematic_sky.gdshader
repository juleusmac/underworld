shader_type sky;

// Lightweight cinematic California coastal sky with layered wispy clouds (< 0.2 ms on 512 MB iGPU).
// Replaces flat peach/empty void when Sky3D volumetric clouds are disabled.

uniform vec3 zenith_color : source_color = vec3(0.14, 0.24, 0.44);
uniform vec3 horizon_color : source_color = vec3(0.88, 0.56, 0.36);
uniform vec3 ground_color : source_color = vec3(0.10, 0.11, 0.14);
uniform vec3 sun_color : source_color = vec3(1.0, 0.80, 0.52);
uniform vec3 cloud_lit_color : source_color = vec3(0.98, 0.76, 0.54);
uniform vec3 cloud_shadow_color : source_color = vec3(0.28, 0.32, 0.46);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float sun_glow_strength : hint_range(0.0, 3.0) = 1.35;
uniform float night_stars : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.12 + vec2(3.7, 1.9);
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = dir.y;

	// Sky dome vertical gradient (rich twilight/golden-hour curve)
	float h_curve = pow(1.0 - clamp(elev, 0.0, 1.0), 2.6);
	vec3 col = mix(zenith_color, horizon_color, h_curve);

	// Subtle ground hemisphere
	if (elev < 0.0) {
		col = mix(horizon_color * 0.55, ground_color, clamp(-elev * 4.5, 0.0, 1.0));
	}

	// Sun Mie glow + crisp disc
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie = pow(sun_dot, 8.0) * 0.35 + pow(sun_dot, 48.0) * 0.55;
	float disc = smoothstep(0.9988, 0.9996, sun_dot) * 2.2;
	col += sun_color * (mie * sun_glow_strength + disc * step(0.02, sun_dir.y + 0.08));

	// Fast planar projected wispy clouds (only above horizon)
	if (elev > 0.02 && cloud_coverage > 0.01) {
		vec2 uv = dir.xz / (elev + 0.22);
		float n1 = fbm3(uv * 0.62 + vec2(TIME * 0.004, 0.0));
		float n2 = fbm3(uv * 1.45 - vec2(TIME * 0.007, 1.2));
		float density = smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + 0.38, n1 * 0.72 + n2 * 0.28);
		// Fade clouds gently into horizon haze
		float horizon_fade = smoothstep(0.02, 0.20, elev);
		density *= horizon_fade;
		// Silver-lining / golden-edge lighting toward sun
		float light_t = clamp(pow(sun_dot, 3.0) * 0.75 + (1.0 - n2) * 0.45, 0.0, 1.0);
		vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, light_t);
		col = mix(col, c_col, density * 0.82);
	}

	// Subtle night stars when night_stars > 0
	if (night_stars > 0.01 && elev > 0.12) {
		vec2 suv = floor(dir.xz / (elev + 0.1) * 180.0);
		float st = step(0.9965, hash21(suv)) * night_stars * smoothstep(0.12, 0.45, elev);
		col += vec3(0.75, 0.85, 1.0) * st * 0.65;
	}

	COLOR = col;
}
