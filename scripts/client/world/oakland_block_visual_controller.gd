class_name OaklandBlockVisualController
extends Node
## Client-only atmospheric lighting and time-of-day controller for M3 Oakland blocks.
## Switches shared PBR emissive levels, streetlight OmniLight3D pools, sky gradient,
## and DirectionalLight3D key/fill rig cleanly between Daytime and Nighttime presets
## without per-frame allocations or server collision side effects.

const MAT_DIR := "res://assets/materials/oakland"

@export_enum("day", "night") var initial_time_of_day: String = "day"

var _current_mode: String = "day"
var _mat_cache: Dictionary = {}
var _prewarm_frames_left: int = 2


func _ready() -> void:
	set_time_of_day(initial_time_of_day)
	var vp := get_viewport()
	if vp != null:
		# Keep occlusion culling OFF for 2 startup frames so gl_compatibility compiles all shaders upfront.
		vp.use_occlusion_culling = false
	_prewarm_frames_left = 2
	set_process(true)


func _process(_delta: float) -> void:
	if _prewarm_frames_left > 0:
		_prewarm_frames_left -= 1
		return
	var vp := get_viewport()
	if vp != null:
		vp.use_occlusion_culling = true
	set_process(false)


func get_time_of_day() -> String:
	return _current_mode


func toggle_time_of_day() -> String:
	var nxt := "night" if _current_mode == "day" else "day"
	set_time_of_day(nxt)
	return nxt


func set_time_of_day(mode: String) -> void:
	var clean := mode.strip_edges().to_lower()
	if clean != "day" and clean != "night":
		clean = "day"
	_current_mode = clean
	var is_night := (clean == "night")

	var world_root := get_parent()
	if world_root == null:
		return

	var we := world_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var key_light := world_root.get_node_or_null("DuskKeyLight") as DirectionalLight3D
	var fill_light := world_root.get_node_or_null("SkyFillLight") as DirectionalLight3D

	if we != null and we.environment != null:
		var env := we.environment
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.98 if not is_night else 1.08
		env.tonemap_white = 1.15
		env.glow_enabled = is_night
		env.glow_intensity = 0.52 if is_night else 0.0
		env.glow_bloom = 0.14 if is_night else 0.0
		env.glow_hdr_threshold = 0.92
		env.fog_enabled = true
		env.fog_density = 0.0020 if not is_night else 0.0034

		var sky := env.sky
		var psky := sky.sky_material as ProceduralSkyMaterial if sky != null else null
		if is_night:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.82
			env.ambient_light_energy = 0.42
			env.fog_light_color = Color(0.08, 0.10, 0.16)
			if psky != null:
				psky.sky_top_color = Color(0.032, 0.048, 0.096)
				psky.sky_horizon_color = Color(0.095, 0.120, 0.185)
				psky.ground_bottom_color = Color(0.024, 0.030, 0.042)
				psky.ground_horizon_color = Color(0.065, 0.075, 0.105)
				psky.sun_angle_max = 12.0
		else:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.90
			env.ambient_light_energy = 0.58
			env.fog_light_color = Color(0.68, 0.74, 0.82)
			if psky != null:
				psky.sky_top_color = Color(0.24, 0.44, 0.72)
				psky.sky_horizon_color = Color(0.68, 0.76, 0.86)
				psky.ground_bottom_color = Color(0.14, 0.15, 0.17)
				psky.ground_horizon_color = Color(0.42, 0.46, 0.52)
				psky.sun_angle_max = 22.0

	if key_light != null:
		key_light.shadow_enabled = (not is_night)
		key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key_light.directional_shadow_max_distance = 105.0
		key_light.shadow_bias = 0.06
		key_light.shadow_normal_bias = 1.4
		if is_night:
			key_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
			key_light.light_color = Color(0.56, 0.68, 0.96)
			key_light.light_energy = 0.34
		else:
			key_light.rotation_degrees = Vector3(-40.0, 34.0, 0.0)
			key_light.light_color = Color(1.0, 0.94, 0.84)
			key_light.light_energy = 1.24

	if fill_light != null:
		fill_light.visible = false
		fill_light.shadow_enabled = false

	_apply_shared_emissive("window_warm", 0.0 if not is_night else 2.15)
	_apply_shared_emissive("storefront_lit", 0.22 if not is_night else 2.25)
	_apply_shared_emissive("lamp_bulb", 0.12 if not is_night else 3.20)
	_apply_shared_emissive("gold_sign_emissive", 0.25 if not is_night else 1.85)
	_apply_shared_emissive("car_headlight_led", 0.35 if not is_night else 2.30)
	_apply_shared_emissive("car_taillight_red", 0.20 if not is_night else 1.75)

	var block0 := world_root.get_node_or_null("CityGridBlocks/Block_0_0") as Node3D
	if block0 != null:
		_toggle_block_lights(block0, is_night)


func _apply_shared_emissive(mat_key: String, energy: float) -> void:
	var mat := _get_shared_mat(mat_key)
	if mat == null:
		return
	mat.emission_enabled = energy > 0.001
	mat.emission_energy_multiplier = energy


func _get_shared_mat(mat_key: String) -> StandardMaterial3D:
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key] as StandardMaterial3D
	var path := "%s/%s.tres" % [MAT_DIR, mat_key]
	if not ResourceLoader.exists(path):
		return null
	var m := load(path) as StandardMaterial3D
	if m != null:
		_mat_cache[mat_key] = m
	return m


func _toggle_block_lights(block_root: Node, is_night: bool) -> void:
	for l_node: Node in block_root.find_children("*", "OmniLight3D", true, false):
		var omni := l_node as OmniLight3D
		if omni == null:
			continue
		var holder := omni.get_parent()
		var allow_night := bool(holder.get_meta("lit_at_night", true)) if holder != null else true
		omni.visible = is_night and allow_night
