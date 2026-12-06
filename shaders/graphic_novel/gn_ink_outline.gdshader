shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// THE UNDERWORLD — Distance-Faded Graphic Novel Ink Outline (Inverted-Hull next_pass)
// Crisp dark comic ink silhouette that fades smoothly with distance to prevent aliasing.

uniform vec4 outline_color : source_color = vec4(0.035, 0.032, 0.048, 1.0);
uniform float outline_width : hint_range(0.004, 0.08) = 0.018;
uniform float fade_start : hint_range(10.0, 120.0) = 45.0;
uniform float fade_end : hint_range(30.0, 220.0) = 135.0;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float fade = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	// Scale outline gently with distance so near objects stay crisp and mid-range stays readable
	float scaled_w = outline_width * clamp(cam_dist * 0.065, 0.65, 2.2) * fade;
	VERTEX += NORMAL * scaled_w;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
