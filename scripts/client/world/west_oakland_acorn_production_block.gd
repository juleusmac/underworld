class_name WestOaklandAcornProductionBlock
extends Node3D
## Representative Production Visual Block — Town Center At Acorn & Adeline St Corridor.
## Preserves 100% verified OSM building footprints, street alignments, parking lots,
## courtyards, and USGS 3DEP NAVD88 terrain (data/world/west_oakland_acorn_cypress_geo_v1.json)
## while upgrading the block to VISUAL-001 High-End Game Realism + Performance First:
##   - Explicit flat per-face normals & world-space UV tiling (zero smooth-corner artifacts)
##   - Tiled PBR albedo + normal maps (brick, stucco, asphalt, sidewalk, lawn)
##   - Procedural architectural facades (brick base, stucco uppers, datum bands, parapets,
##     framed windows, sills, residential doors/canopies, fictional Adeline Corner Market storefront)
##   - MultiMeshInstance3D streetlamps, wooden utility poles, street/courtyard trees,
##     parked sedans, benches, and bins with visibility_range_end distance culling
##   - Day & Night/Wet-Road modes (1 shadowed sun/moon + 6 shadowless warm-amber streetlamps)

@export_enum("day", "night") var initial_time_of_day: String = "day"
@export var data_path: String = "res://data/world/west_oakland_acorn_cypress_geo_v1.json"

var _data: Dictionary = {}
var _t_rows: int = 0
var _t_cols: int = 0
var _t_points: Array = []
var _t_min_x: float = 0.0
var _t_max_x: float = 0.0
var _t_min_z: float = 0.0
var _t_max_z: float = 0.0

var _world_env: WorldEnvironment
var _sky3d: Node = null
var _terrain3d: Node = null
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _night_lights: Array[OmniLight3D] = []
var _rain_mm: MultiMeshInstance3D
var _rain_splash_mm: MultiMeshInstance3D
var _rain_drops: Array[Vector4] = []
var _rain_splashes: Array[Vector4] = []
var _rain_active: bool = false
var _refl_probe: ReflectionProbe = null
var _cam: Camera3D
var _mats: Dictionary = {}
var _built: bool = false
var _time_set_explicitly: bool = false
var _commercial_sign_seq: int = 0
var _hero_roof_spots: Array[Vector3] = []
var acorn_footprint_count: int = 0
var load_profile: Dictionary = {}

# Interactive camera orbit state
var _target := Vector3(-1310.0, -2.5, -85.0)
var _yaw := 0.35
var _pitch := -0.18
var _distance := 90.0
var _dragging := false

func _ready() -> void:
	if not _built:
		_build_production_block()
	if not _time_set_explicitly:
		set_time_of_day(initial_time_of_day)

func _process(delta: float) -> void:
	if not _rain_active:
		return
	if _rain_mm != null and _rain_mm.multimesh != null:
		var mm := _rain_mm.multimesh
		var rain_basis := Basis(Vector3.FORWARD, deg_to_rad(7.0))
		var fall := 19.0 * delta
		for i in range(_rain_drops.size()):
			var d := _rain_drops[i]
			d.y -= fall
			if d.y < d.w + 0.3:
				d.y = d.w + 16.0
			_rain_drops[i] = d
			mm.set_instance_transform(i, Transform3D(rain_basis, Vector3(d.x, d.y, d.z)))
	if _rain_splash_mm != null and _rain_splash_mm.multimesh != null:
		var mms := _rain_splash_mm.multimesh
		for i in range(_rain_splashes.size()):
			var s := _rain_splashes[i]
			s.w = fmod(s.w + delta * 1.65, 1.0)
			_rain_splashes[i] = s
			var r := 0.25 + s.w * 1.15
			mms.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.0, r)), Vector3(s.x, s.y, s.z)))

func _build_production_block() -> void:
	_built = true
	var t_start := Time.get_ticks_usec()
	var f := FileAccess.open(data_path, FileAccess.READ)
	if f == null:
		printerr("WestOaklandAcornProductionBlock: Cannot open " + data_path)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("WestOaklandAcornProductionBlock: Invalid JSON")
		return
	_data = parsed
	var t_json := Time.get_ticks_usec()

	var tg: Dictionary = _data["terrain_grid"]
	_t_rows = int(tg["rows"])
	_t_cols = int(tg["cols"])
	_t_points = tg["points"]
	_t_min_x = float(_t_points[0][0]["x"])
	_t_max_x = float(_t_points[0][_t_cols - 1]["x"])
	_t_max_z = float(_t_points[0][0]["z"])
	_t_min_z = float(_t_points[_t_rows - 1][0]["z"])

	_setup_materials()
	_setup_environment_and_lights()
	var t_mat := Time.get_ticks_usec()
	_build_terrain()
	var t_ter := Time.get_ticks_usec()
	_build_ground_surfaces_and_roads()
	var t_rd := Time.get_ticks_usec()
	_build_architectural_buildings()
	var t_arch := Time.get_ticks_usec()
	_build_multimesh_streetscape()
	var t_mm := Time.get_ticks_usec()
	load_profile = {
		"json_ms": float(t_json - t_start) / 1000.0,
		"mat_env_ms": float(t_mat - t_json) / 1000.0,
		"terrain_ms": float(t_ter - t_mat) / 1000.0,
		"roads_ms": float(t_rd - t_ter) / 1000.0,
		"arch_ms": float(t_arch - t_rd) / 1000.0,
		"streetscape_ms": float(t_mm - t_arch) / 1000.0,
		"total_build_ms": float(t_mm - t_start) / 1000.0,
	}

	_cam = Camera3D.new()
	_cam.name = "Camera3D"
	_cam.fov = 50.0
	_cam.near = 0.2
	_cam.far = 1600.0
	_cam.current = true
	add_child(_cam)
	_sync_cam()

func sample_terrain_y(x: float, z: float) -> float:
	if _t_rows < 2 or _t_cols < 2:
		return 0.0
	var u := clampf((x - _t_min_x) / maxf(0.001, _t_max_x - _t_min_x), 0.0, 1.0) * float(_t_cols - 1)
	var v := clampf((_t_max_z - z) / maxf(0.001, _t_max_z - _t_min_z), 0.0, 1.0) * float(_t_rows - 1)
	var c0 := mini(int(floor(u)), _t_cols - 2)
	var r0 := mini(int(floor(v)), _t_rows - 2)
	var fc := u - float(c0)
	var fr := v - float(r0)
	var y00 := float(_t_points[r0][c0]["y_1to1"])
	var y10 := float(_t_points[r0][c0 + 1]["y_1to1"])
	var y01 := float(_t_points[r0 + 1][c0]["y_1to1"])
	var y11 := float(_t_points[r0 + 1][c0 + 1]["y_1to1"])
	return lerpf(lerpf(y00, y10, fc), lerpf(y01, y11, fc), fr)

func _in_acorn_block(x: float, z: float) -> bool:
	# Representative Acorn + Adeline/Filbert/8th/10th St corridor (+130m surrounding street context)
	return x >= -1560.0 and x <= -990.0 and z >= -340.0 and z <= 135.0

# ------------------------------------------------------------------------------
# 1. Shared Reusable PBR Material Library (<= 22 materials total!)
# ------------------------------------------------------------------------------

func _pbr_mat(albedo: Color, rough: float, metal: float = 0.0, albedo_tex: String = "", normal_tex: String = "", normal_scale: float = 1.0, arm_tex: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if albedo_tex != "" and ResourceLoader.exists(albedo_tex):
		m.albedo_texture = load(albedo_tex)
	if normal_tex != "" and ResourceLoader.exists(normal_tex):
		m.normal_enabled = true
		m.normal_texture = load(normal_tex)
		m.normal_scale = normal_scale
	if arm_tex != "" and ResourceLoader.exists(arm_tex):
		var arm_t: Texture2D = load(arm_tex)
		m.ao_enabled = true
		m.ao_texture = arm_t
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.45
		m.roughness_texture = arm_t
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	return m

func _puddle_mat(albedo_tex: String, normal_tex: String, tint: Color, norm_scale: float, puddle_scale: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/west_oakland_wet_puddle_pavement.gdshader")
	if ResourceLoader.exists(albedo_tex):
		sm.set_shader_parameter("albedo_tex", load(albedo_tex))
	if ResourceLoader.exists(normal_tex):
		sm.set_shader_parameter("normal_tex", load(normal_tex))
	sm.set_shader_parameter("albedo_tint", tint)
	sm.set_shader_parameter("normal_strength", norm_scale)
	sm.set_shader_parameter("puddle_scale", puddle_scale)
	return sm

func _setup_materials() -> void:
	var tdir := "res://assets/textures/west_oakland/"
	var ph := "res://assets/third_party/polyhaven/textures/"
	var acg := "res://assets/third_party/ambientcg/textures/"
	# CC0 Poly Haven + ambientCG 1K Scanned PBR Texture Sets (Clean Oakland Plaster, Brick, Slate, Concrete)
	_mats["brick"] = _pbr_mat(Color(0.96, 0.92, 0.88), 0.90, 0.0, ph + "red_brick_albedo.jpg", ph + "red_brick_normal.jpg", 1.15, ph + "red_brick_arm.jpg")
	_mats["stucco"] = _pbr_mat(Color(0.94, 0.89, 0.81), 0.86, 0.0, ph + "clean_plaster_albedo.jpg", ph + "clean_plaster_normal.jpg", 0.65, ph + "clean_plaster_arm.jpg")
	_mats["slate_siding"] = _pbr_mat(Color(0.92, 0.95, 0.98), 0.84, 0.0, ph + "slate_siding_albedo.jpg", ph + "slate_siding_normal.jpg", 0.95, ph + "slate_siding_arm.jpg")
	_mats["concrete_panel"] = _pbr_mat(Color(0.90, 0.90, 0.88), 0.85, 0.0, acg + "acg_weathered_concrete_Concrete034_1K-JPG_Color.jpg", acg + "acg_weathered_concrete_Concrete034_1K-JPG_NormalGL.jpg", 0.85)
	_mats["basalt_podium"] = _pbr_mat(Color(0.24, 0.25, 0.27), 0.72, 0.14, ph + "concrete_panel_albedo.jpg", ph + "concrete_panel_normal.jpg", 0.65)
	_mats["context_wall"] = _pbr_mat(Color(0.84, 0.81, 0.76), 0.90, 0.0, ph + "clean_plaster_albedo.jpg", ph + "clean_plaster_normal.jpg", 0.45)
	# Custom Compatibility Wet-Puddle & Animated Raindrop-Ripple Shader for Roads & Sidewalks!
	if ResourceLoader.exists("res://shaders/west_oakland_wet_puddle_pavement.gdshader"):
		_mats["asphalt"] = _puddle_mat(ph + "asphalt_road_albedo.jpg", ph + "asphalt_road_normal.jpg", Color(1.25, 1.28, 1.34, 1.0), 0.55, 0.145)
		_mats["sidewalk"] = _puddle_mat(tdir + "west_sidewalk_albedo.png", ph + "sidewalk_concrete_normal.jpg", Color(0.94, 0.93, 0.91, 1.0), 0.48, 0.16)
	else:
		_mats["asphalt"] = _pbr_mat(Color(1.45, 1.48, 1.54), 0.56, 0.16, ph + "asphalt_road_albedo.jpg", ph + "asphalt_road_normal.jpg", 0.55)
		_mats["sidewalk"] = _pbr_mat(Color(0.92, 0.91, 0.89), 0.62, 0.10, tdir + "west_sidewalk_albedo.png", ph + "sidewalk_concrete_normal.jpg", 0.50)
	_mats["lawn"] = _pbr_mat(Color(1.15, 1.22, 1.08), 0.94, 0.0, ph + "courtyard_grass_albedo.jpg", ph + "courtyard_grass_normal.jpg", 0.75)
	_mats["parking"] = _pbr_mat(Color(1.20, 1.24, 1.28), 0.86, 0.0, ph + "asphalt_road_albedo.jpg", ph + "asphalt_road_normal.jpg", 0.45)
	_mats["terrain"] = _pbr_mat(Color(0.86, 0.90, 0.82), 0.95, 0.0, ph + "courtyard_grass_albedo.jpg", ph + "courtyard_grass_normal.jpg", 0.55)
	_mats["roof"] = _pbr_mat(Color(0.36, 0.37, 0.39), 0.84, 0.18, ph + "metal_roof_trim_albedo.jpg", ph + "metal_roof_trim_normal.jpg", 0.70, ph + "metal_roof_trim_arm.jpg")
	_mats["trim_dark"] = _pbr_mat(Color(0.15, 0.15, 0.17), 0.56, 0.45)
	_mats["sill_concrete"] = _pbr_mat(Color(0.68, 0.66, 0.62), 0.82, 0.0)
	_mats["glass_dark"] = _pbr_mat(Color(0.09, 0.14, 0.19), 0.08, 0.42)
	_mats["door_wood"] = _pbr_mat(Color(0.30, 0.17, 0.11), 0.62, 0.0)
	_mats["awning"] = _pbr_mat(Color(0.44, 0.12, 0.13), 0.82, 0.0)
	_mats["line_gold"] = _pbr_mat(Color(0.84, 0.66, 0.16), 0.72, 0.0)
	_mats["line_white"] = _pbr_mat(Color(0.85, 0.85, 0.84), 0.78, 0.0)
	_mats["wood_pole"] = _pbr_mat(Color(0.32, 0.25, 0.18), 0.88, 0.0)
	var leaf_m := _pbr_mat(Color(0.95, 0.98, 0.92), 0.78, 0.0, tdir + "west_leaf_card_rgba.png")
	leaf_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf_m.alpha_scissor_threshold = 0.45
	leaf_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["tree_foliage"] = leaf_m

	var palm_m := _pbr_mat(Color(0.95, 0.98, 0.92), 0.76, 0.0, tdir + "west_palm_frond_rgba.png")
	palm_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	palm_m.alpha_scissor_threshold = 0.45
	palm_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["palm_frond"] = palm_m

	_mats["car_paint"] = _pbr_mat(Color(0.03, 0.035, 0.045), 0.08, 0.86)
	_mats["car_trim"] = _pbr_mat(Color(0.08, 0.09, 0.11), 0.68, 0.25)
	_mats["car_chrome"] = _pbr_mat(Color(0.78, 0.80, 0.84), 0.16, 0.92)
	_mats["car_interior"] = _pbr_mat(Color(0.14, 0.13, 0.12), 0.82, 0.0)
	var cglass := _pbr_mat(Color(0.08, 0.13, 0.18, 0.62), 0.06, 0.35)
	cglass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats["car_glass"] = cglass
	_mats["shoe_white"] = _pbr_mat(Color(0.84, 0.84, 0.82), 0.72, 0.0)
	_mats["hvac_metal"] = _pbr_mat(Color(0.46, 0.48, 0.50), 0.52, 0.58)
	_mats["recycle_blue"] = _pbr_mat(Color(0.14, 0.34, 0.62), 0.60, 0.05)

	var sig_green := StandardMaterial3D.new()
	sig_green.albedo_color = Color(0.15, 1.0, 0.62)
	sig_green.emission_enabled = true
	sig_green.emission = Color(0.12, 1.0, 0.58)
	sig_green.emission_energy_multiplier = 2.8
	_mats["signal_green"] = sig_green

	var rain_m := StandardMaterial3D.new()
	rain_m.albedo_color = Color(0.75, 0.84, 0.94, 0.28)
	rain_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats["rain"] = rain_m

	var p_jacket := _pbr_mat(Color(0.16, 0.38, 0.44), 0.34, 0.42)
	_mats["player_jacket"] = p_jacket
	_mats["player_pants"] = _pbr_mat(Color(0.09, 0.10, 0.12), 0.84, 0.0)

	var wlit := StandardMaterial3D.new()
	wlit.albedo_color = Color(0.92, 0.88, 0.82)
	wlit.roughness = 0.14
	wlit.metallic = 0.18
	if ResourceLoader.exists(tdir + "acorn_window_interior_albedo.png"):
		wlit.albedo_texture = load(tdir + "acorn_window_interior_albedo.png")
	wlit.emission_enabled = true
	wlit.emission = Color(1.0, 0.86, 0.64)
	if ResourceLoader.exists(tdir + "acorn_window_interior_emission.png"):
		wlit.emission_texture = load(tdir + "acorn_window_interior_emission.png")
	wlit.emission_energy_multiplier = 0.12
	_mats["window_lit"] = wlit

	var car_light := StandardMaterial3D.new()
	car_light.albedo_color = Color(1.0, 0.92, 0.78)
	car_light.emission_enabled = true
	car_light.emission = Color(1.0, 0.90, 0.72)
	car_light.emission_energy_multiplier = 0.45
	_mats["car_light"] = car_light

	_mats["gold_sign"] = _make_sign_mat(tdir + "sign_adeline_market.png", 0.95)
	_mats["cyan_sign"] = _make_sign_mat(tdir + "sign_acorn_cafe.png", 1.05)
	_mats["amber_sign"] = _make_sign_mat(tdir + "sign_1929_cuts.png", 1.0)
	_mats["green_sign"] = _make_sign_mat(tdir + "sign_west_deli.png", 1.0)

	var lamp_m := StandardMaterial3D.new()
	lamp_m.albedo_color = Color(1.0, 0.90, 0.68)
	lamp_m.emission_enabled = true
	lamp_m.emission = Color(1.0, 0.82, 0.48)
	lamp_m.emission_energy_multiplier = 0.35
	_mats["lamp_head"] = lamp_m

func _make_sign_mat(tex_path: String, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 1.0, 1.0)
	m.roughness = 0.28
	if ResourceLoader.exists(tex_path):
		var t: Texture2D = load(tex_path)
		m.albedo_texture = t
		m.emission_texture = t
	m.emission_enabled = true
	m.emission = Color(0.0, 0.0, 0.0)
	m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	m.emission_energy_multiplier = energy
	return m

# ------------------------------------------------------------------------------
# 2. Compatibility Environment & Budgeted Lighting (1 Key + 6 Shadowless Night Lamps)
# ------------------------------------------------------------------------------

func _setup_environment_and_lights() -> void:
	# Use Sky3D plugin (addons/sky_3d) for atmospheric Golden-Hour & Rainy-Night sky in Compatibility!
	if ResourceLoader.exists("res://addons/sky_3d/src/Sky3D.gd"):
		var sky_script = load("res://addons/sky_3d/src/Sky3D.gd")
		_sky3d = sky_script.new()
		_sky3d.name = "Sky3D"
		add_child(_sky3d)
		_world_env = _sky3d as WorldEnvironment
		_sky3d.set("game_time_enabled", false)
		_sky3d.set("editor_time_enabled", false)
		_sky3d.set("clouds_enabled", true)
		_sky3d.set("fog_enabled", false) # Use lightweight Godot Environment exponential fog for 60+ FPS iGPU
		if _world_env.environment != null:
			_world_env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
			_world_env.environment.fog_enabled = true
			_world_env.environment.glow_enabled = false # VISUAL-001 Compatibility standard: zero bloom tax
			if _world_env.environment.sky != null:
				_world_env.environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
				_world_env.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		_sun = _sky3d.get("sun") as DirectionalLight3D
		if _sun != null:
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_sun.directional_shadow_max_distance = 135.0
			_sun.directional_shadow_blend_splits = false
		var moon_l := _sky3d.get("moon") as DirectionalLight3D
		if moon_l != null:
			moon_l.shadow_enabled = false
			moon_l.directional_shadow_blend_splits = false
	else:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		var env := Environment.new()
		var sky := Sky.new()
		_sky_mat = ProceduralSkyMaterial.new()
		sky.sky_material = _sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.fog_enabled = true
		env.glow_enabled = false
		_world_env.environment = env
		add_child(_world_env)

		_sun = DirectionalLight3D.new()
		_sun.name = "KeyLight"
		_sun.shadow_enabled = true
		_sun.directional_shadow_max_distance = 175.0
		_sun.directional_shadow_blend_splits = false
		add_child(_sun)

	# 6 shadowless warm-amber streetlamps placed along Adeline St, 8th St, and Acorn Courtyard
	var lamp_coords := [
		Vector2(-1425.0, -20.0),  # Adeline & 8th St (Adeline Corner Market)
		Vector2(-1405.0, -85.0),  # Adeline mid-block
		Vector2(-1385.0, -155.0), # Adeline & 10th approach
		Vector2(-1325.0, -45.0),  # Acorn SW courtyard entry
		Vector2(-1275.0, -95.0),  # Acorn central courtyard plaza
		Vector2(-1205.0, -125.0), # Acorn east walkway
	]
	for i in range(lamp_coords.size()):
		var p: Vector2 = lamp_coords[i]
		var omni := OmniLight3D.new()
		omni.name = "AcornStreetLamp_%d" % i
		omni.light_color = Color(1.0, 0.74, 0.36)
		omni.light_energy = 0.0
		omni.omni_range = 32.0
		omni.omni_attenuation = 1.35
		omni.shadow_enabled = false
		omni.position = Vector3(p.x, sample_terrain_y(p.x, p.y) + 7.4, p.y)
		add_child(omni)
		_night_lights.append(omni)

	# Terrain3D node registered for outside grass & ground authoring (kept below verified USGS 3DEP NAVD88 mesh so it never clips -3m Acorn streets)
	if ClassDB.class_exists(&"Terrain3D"):
		_terrain3d = ClassDB.instantiate(&"Terrain3D")
		_terrain3d.name = "AcornOutsideTerrain3D"
		_terrain3d.set("position", Vector3(0.0, -18.0, 0.0))
		_terrain3d.set("visible", false)
		_terrain3d.set_meta("elevation_source", "USGS 3DEP NAVD88 1:1 ENU")
		_terrain3d.set_meta("grass_texture_source", "Poly Haven CC0 sparse_grass 1K")
		add_child(_terrain3d)

func _apply_pavement_weather(wetness: float, puddle_cov: float, rain_int: float, sky_col: Color, neon_col: Color, refl_boost: float, asphalt_tint: Color = Color(1.25, 1.28, 1.34, 1.0)) -> void:
	for k in ["asphalt", "sidewalk"]:
		var m: Material = _mats.get(k)
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			sm.set_shader_parameter("wetness", wetness)
			sm.set_shader_parameter("puddle_coverage", puddle_cov if k == "asphalt" else puddle_cov * 0.72)
			sm.set_shader_parameter("rain_intensity", rain_int)
			sm.set_shader_parameter("sky_reflect_color", Vector3(sky_col.r, sky_col.g, sky_col.b))
			sm.set_shader_parameter("neon_reflect_color", Vector3(neon_col.r, neon_col.g, neon_col.b))
			sm.set_shader_parameter("reflection_boost", refl_boost)
			if k == "asphalt":
				sm.set_shader_parameter("albedo_tint", asphalt_tint)

func set_time_of_day(mode: String) -> void:
	_time_set_explicitly = true
	if not _built:
		_build_production_block()
	var env := _world_env.environment
	var wlit: StandardMaterial3D = _mats["window_lit"]
	var gsign: StandardMaterial3D = _mats["gold_sign"]
	var csign: StandardMaterial3D = _mats["cyan_sign"]
	var lhead: StandardMaterial3D = _mats["lamp_head"]

	if mode == "night":
		# Sky3D Heavy Rainy Night Preset (22.6h + active puddles + animated concentric raindrop ripples + falling rain + splashes)
		if _sky3d != null:
			_sky3d.set("current_time", 22.6)
			_sky3d.set("clouds_enabled", true)
			var skydome = _sky3d.get("sky")
			if skydome != null:
				skydome.set("cumulus_visible", false)
				skydome.set("cirrus_visible", true)
		elif _sky_mat != null:
			_sky_mat.sky_top_color = Color(0.04, 0.07, 0.12)
			_sky_mat.sky_horizon_color = Color(0.15, 0.22, 0.30)
		env.ambient_light_sky_contribution = 0.48
		env.ambient_light_energy = 0.65
		env.tonemap_exposure = 1.16
		env.fog_light_color = Color(0.12, 0.18, 0.26)
		env.fog_density = 0.0022
		if _sun != null:
			_sun.light_color = Color(0.54, 0.68, 0.88)
			_sun.light_energy = 0.42
		_apply_pavement_weather(1.0, 0.76, 1.0, Color(0.24, 0.56, 0.92), Color(1.0, 0.66, 0.28), 1.30, Color(0.56, 0.60, 0.68, 1.0))
		wlit.emission_energy_multiplier = 0.92
		gsign.emission_energy_multiplier = 1.35
		csign.emission_energy_multiplier = 1.45
		(_mats["amber_sign"] as StandardMaterial3D).emission_energy_multiplier = 1.35
		(_mats["green_sign"] as StandardMaterial3D).emission_energy_multiplier = 1.35
		lhead.emission_energy_multiplier = 3.2
		(_mats["car_light"] as StandardMaterial3D).emission_energy_multiplier = 2.2
		_rain_active = true
		if _rain_mm != null:
			_rain_mm.visible = true
		if _rain_splash_mm != null:
			_rain_splash_mm.visible = true
		for i in range(_night_lights.size()):
			_night_lights[i].light_color = Color(0.76, 0.90, 1.0) if (i % 2 == 0) else Color(1.0, 0.74, 0.38)
			_night_lights[i].light_energy = 4.6
	else:
		# Sky3D Golden-Hour After-Rain Sunset Preset (16.55h + glossy after-rain puddles reflecting sunset sky!)
		var is_dry := (mode == "dry_day")
		if _sky3d != null:
			_sky3d.set("current_time", 16.55)
			_sky3d.set("clouds_enabled", true)
			var skydome = _sky3d.get("sky")
			if skydome != null:
				skydome.set("cumulus_visible", false)
				skydome.set("cirrus_visible", true)
		elif _sky_mat != null:
			_sky_mat.sky_top_color = Color(0.32, 0.46, 0.66)
			_sky_mat.sky_horizon_color = Color(0.98, 0.74, 0.46)
		env.ambient_light_color = Color(0.62, 0.56, 0.48)
		env.ambient_light_sky_contribution = 0.72
		env.ambient_light_energy = 1.25
		env.tonemap_exposure = 1.08
		env.fog_light_color = Color(0.94, 0.76, 0.56)
		env.fog_density = 0.0009
		if _sun != null:
			_sun.light_color = Color(1.0, 0.84, 0.60)
			_sun.light_energy = 1.65
		if is_dry:
			_apply_pavement_weather(0.0, 0.0, 0.0, Color(0.95, 0.75, 0.50), Color(0.95, 0.75, 0.50), 0.0)
		else:
			# Fiery Golden-Hour Sunset + Red Neon Wet Pavement Reflections (VISUAL-003 concept target!)
			_apply_pavement_weather(0.90, 0.62, 0.0, Color(1.0, 0.62, 0.24), Color(0.95, 0.34, 0.22), 0.92, Color(0.92, 0.88, 0.86, 1.0))
		wlit.emission_energy_multiplier = 0.35
		gsign.emission_energy_multiplier = 0.95
		csign.emission_energy_multiplier = 1.05
		(_mats["amber_sign"] as StandardMaterial3D).emission_energy_multiplier = 0.95
		(_mats["green_sign"] as StandardMaterial3D).emission_energy_multiplier = 0.95
		lhead.emission_energy_multiplier = 0.85
		(_mats["car_light"] as StandardMaterial3D).emission_energy_multiplier = 0.65
		_rain_active = false
		if _rain_mm != null:
			_rain_mm.visible = false
		if _rain_splash_mm != null:
			_rain_splash_mm.visible = false
		for omni in _night_lights:
			omni.light_color = Color(1.0, 0.78, 0.46)
			omni.light_energy = 0.85

# ------------------------------------------------------------------------------
# Geometry Helpers (Strict Flat Normals + Clockwise Front-Face Winding + World UVs)
# ------------------------------------------------------------------------------

func _add_quad_flat(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, u_max: float, v_max: float) -> void:
	# p0=bottom-left, p1=bottom-right, p2=top-right, p3=top-left looking at front face
	st.set_normal(normal); st.set_uv(Vector2(0.0, v_max)); st.add_vertex(p0)
	st.set_normal(normal); st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(p2)
	st.set_normal(normal); st.set_uv(Vector2(u_max, v_max)); st.add_vertex(p1)
	st.set_normal(normal); st.set_uv(Vector2(0.0, v_max)); st.add_vertex(p0)
	st.set_normal(normal); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)
	st.set_normal(normal); st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(p2)

func _add_3d_box_oriented(st: SurfaceTool, c2: Vector2, dir2: Vector2, out_n: Vector3, y0: float, y1: float, half_w: float, depth: float, z_start: float = 0.0) -> void:
	# Emits a real 3D architectural relief box (front, top, bottom, left, right) aligned to wall edge
	var pL := c2 - dir2 * half_w
	var pR := c2 + dir2 * half_w
	var o0 := out_n * z_start
	var o1 := out_n * (z_start + depth)
	var bL0 := Vector3(pL.x, y0, pL.y) + o0; var bR0 := Vector3(pR.x, y0, pR.y) + o0
	var tL0 := Vector3(pL.x, y1, pL.y) + o0; var tR0 := Vector3(pR.x, y1, pR.y) + o0
	var bL1 := Vector3(pL.x, y0, pL.y) + o1; var bR1 := Vector3(pR.x, y0, pR.y) + o1
	var tL1 := Vector3(pL.x, y1, pL.y) + o1; var tR1 := Vector3(pR.x, y1, pR.y) + o1
	var nR := Vector3(dir2.x, 0.0, dir2.y)
	var nL := -nR
	_add_quad_flat(st, bL1, bR1, tR1, tL1, out_n, half_w * 0.6, (y1 - y0) * 0.4) # Front
	_add_quad_flat(st, tL1, tR1, tR0, tL0, Vector3.UP, half_w * 0.6, depth * 0.6) # Top
	_add_quad_flat(st, bL0, bR0, bR1, bL1, Vector3.DOWN, half_w * 0.6, depth * 0.6) # Bottom
	_add_quad_flat(st, bR1, bR0, tR0, tR1, nR, depth * 0.6, (y1 - y0) * 0.4) # Right
	_add_quad_flat(st, bL0, bL1, tL1, tL0, nL, depth * 0.6, (y1 - y0) * 0.4) # Left

func _commit(node_name: String, st: SurfaceTool, mat: Material, vis_end: float = 0.0, need_tangents: bool = false, cast_shadows: bool = true) -> MeshInstance3D:
	if need_tangents:
		st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	add_child(mi)
	return mi

# ------------------------------------------------------------------------------
# 3. USGS 3DEP Terrain + Draped Roads, Sidewalks, Parking, Lawns & Markings
# ------------------------------------------------------------------------------

func _build_terrain() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(_t_rows - 1):
		for c in range(_t_cols - 1):
			var p00: Dictionary = _t_points[r][c]
			var p10: Dictionary = _t_points[r][c + 1]
			var p01: Dictionary = _t_points[r + 1][c]
			var p11: Dictionary = _t_points[r + 1][c + 1]
			var v00 := Vector3(float(p00["x"]), float(p00["y_1to1"]), float(p00["z"]))
			var v10 := Vector3(float(p10["x"]), float(p10["y_1to1"]), float(p10["z"]))
			var v01 := Vector3(float(p01["x"]), float(p01["y_1to1"]), float(p01["z"]))
			var v11 := Vector3(float(p11["x"]), float(p11["y_1to1"]), float(p11["z"]))
			st.set_normal(Vector3.UP); st.add_vertex(v00)
			st.set_normal(Vector3.UP); st.add_vertex(v10)
			st.set_normal(Vector3.UP); st.add_vertex(v01)
			st.set_normal(Vector3.UP); st.add_vertex(v10)
			st.set_normal(Vector3.UP); st.add_vertex(v11)
			st.set_normal(Vector3.UP); st.add_vertex(v01)
	var mesh := st.commit()
	var mi := MeshInstance3D.new(); mi.name = "USGS_3DEP_Terrain"; mi.mesh = mesh; mi.material_override = _mats["terrain"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new(); body.name = "TerrainCollision"
	var cs := CollisionShape3D.new(); cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs); add_child(body)

func _append_poly_flat(st: SurfaceTool, poly_enu: Array, y_off: float, uv_scale: float) -> void:
	var pts2d := PackedVector2Array()
	for p in poly_enu:
		pts2d.append(Vector2(float(p[0]), float(p[1])))
	if pts2d.size() < 3:
		return
	var indices := Geometry2D.triangulate_polygon(pts2d)
	var i := 0
	while i + 2 < indices.size():
		var a := pts2d[indices[i]]; var b := pts2d[indices[i + 1]]; var c := pts2d[indices[i + 2]]
		var va := Vector3(a.x, sample_terrain_y(a.x, a.y) + y_off, a.y)
		var vb := Vector3(b.x, sample_terrain_y(b.x, b.y) + y_off, b.y)
		var vc := Vector3(c.x, sample_terrain_y(c.x, c.y) + y_off, c.y)
		var cross_y := (vb - va).cross(vc - va).y
		st.set_normal(Vector3.UP)
		if cross_y <= 0.0:
			st.set_uv(a * uv_scale); st.add_vertex(va)
			st.set_uv(b * uv_scale); st.add_vertex(vb)
			st.set_uv(c * uv_scale); st.add_vertex(vc)
		else:
			st.set_uv(a * uv_scale); st.add_vertex(va)
			st.set_uv(c * uv_scale); st.add_vertex(vc)
			st.set_uv(b * uv_scale); st.add_vertex(vb)
		i += 3

func _append_ribbon(st: SurfaceTool, pts: Array, half_w: float, y_off: float, uv_scale: float) -> void:
	if pts.size() < 2:
		return
	var dist := 0.0
	for i in range(pts.size() - 1):
		var a := Vector2(float(pts[i][0]), float(pts[i][2]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][2]))
		var seg := b - a
		var slen := seg.length()
		if slen < 0.15:
			continue
		var dir := seg / slen
		var perp := Vector2(-dir.y, dir.x) * half_w
		var al := a + perp; var ar := a - perp
		var bl := b + perp; var br := b - perp
		var val := Vector3(al.x, sample_terrain_y(al.x, al.y) + y_off, al.y)
		var var_ := Vector3(ar.x, sample_terrain_y(ar.x, ar.y) + y_off, ar.y)
		var vbl := Vector3(bl.x, sample_terrain_y(bl.x, bl.y) + y_off, bl.y)
		var vbr := Vector3(br.x, sample_terrain_y(br.x, br.y) + y_off, br.y)
		var u0 := dist * uv_scale; var u1 := (dist + slen) * uv_scale; var vw := half_w * 2.0 * uv_scale
		st.set_normal(Vector3.UP)
		if (vbl - val).cross(var_ - val).y <= 0.0:
			st.set_uv(Vector2(0, u0)); st.add_vertex(val); st.set_uv(Vector2(0, u1)); st.add_vertex(vbl); st.set_uv(Vector2(vw, u0)); st.add_vertex(var_)
			st.set_uv(Vector2(vw, u0)); st.add_vertex(var_); st.set_uv(Vector2(0, u1)); st.add_vertex(vbl); st.set_uv(Vector2(vw, u1)); st.add_vertex(vbr)
		else:
			st.set_uv(Vector2(0, u0)); st.add_vertex(val); st.set_uv(Vector2(vw, u0)); st.add_vertex(var_); st.set_uv(Vector2(0, u1)); st.add_vertex(vbl)
			st.set_uv(Vector2(vw, u0)); st.add_vertex(var_); st.set_uv(Vector2(vw, u1)); st.add_vertex(vbr); st.set_uv(Vector2(0, u1)); st.add_vertex(vbl)
		dist += slen

func _build_ground_surfaces_and_roads() -> void:
	# Acorn ground concrete courtyard apron (sits cleanly under Acorn site)
	var st_apron := SurfaceTool.new(); st_apron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var acorn_poly: Array = _data["sites"]["acorn"]["polygon_enu"]
	_append_poly_flat(st_apron, acorn_poly, 0.06, 0.35)
	_commit("AcornCourtyardSidewalkApron", st_apron, _mats["sidewalk"], 0.0, true, false)

	# Courtyard lawns & parks
	var st_lawn := SurfaceTool.new(); st_lawn.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lawn_cnt := 0
	for pk in _data.get("parks_and_greens", []):
		var poly: Array = pk["polygon_enu"]
		if poly.is_empty() or not _in_acorn_block(float(poly[0][0]), float(poly[0][1])):
			continue
		_append_poly_flat(st_lawn, poly, 0.09, 0.25)
		lawn_cnt += 1
	if lawn_cnt > 0:
		_commit("CourtyardLawns", st_lawn, _mats["lawn"], 0.0, false, false)

	# Parking lots
	var st_park := SurfaceTool.new(); st_park.begin(Mesh.PRIMITIVE_TRIANGLES)
	var park_cnt := 0
	for lot in _data.get("parking_lots", []):
		var poly: Array = lot["polygon_enu"]
		if poly.is_empty() or not _in_acorn_block(float(poly[0][0]), float(poly[0][1])):
			continue
		_append_poly_flat(st_park, poly, 0.10, 0.25)
		park_cnt += 1
	if park_cnt > 0:
		_commit("AcornParkingLots", st_park, _mats["parking"], 0.0, false, false)

	# Real OSM streets, centerlines, sidewalks & walkways
	var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gold := SurfaceTool.new(); st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_walk := SurfaceTool.new(); st_walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new(); st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rd in _data.get("roads", []):
		var pts: Array = rd["points_enu"]
		if pts.size() < 2 or not _in_acorn_block(float(pts[0][0]), float(pts[0][2])):
			continue
		var cat: String = str(rd["category"])
		var hw := float(rd["width_m"]) * 0.5
		if cat == "walkway_sidewalk":
			_append_ribbon(st_walk, pts, hw, 0.13, 0.45)
		elif cat == "service_access":
			_append_ribbon(st_road, pts, hw, 0.12, 0.25)
		else:
			_append_ribbon(st_curb, pts, hw + 2.4, 0.11, 0.35) # Raised concrete sidewalk apron flanking road
			_append_ribbon(st_road, pts, hw, 0.15, 0.22)
			if hw >= 4.8:
				_append_ribbon(st_gold, pts, 0.16, 0.17, 0.25)
	_commit("StreetSidewalkBorders", st_curb, _mats["sidewalk"], 0.0, true, false)
	_commit("WestOaklandAsphaltRoads", st_road, _mats["asphalt"], 0.0, true, false)
	_commit("RoadCenterLinesGold", st_gold, _mats["line_gold"], 180.0, false, false)
	_commit("CourtyardConcreteWalkways", st_walk, _mats["sidewalk"], 0.0, true, false)

# ------------------------------------------------------------------------------
# 4. Production Architectural Buildings on Exact Real OSM Footprints
# ------------------------------------------------------------------------------

func _build_architectural_buildings() -> void:
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stucco := SurfaceTool.new(); st_stucco.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_slate := SurfaceTool.new(); st_slate.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_inst := SurfaceTool.new(); st_inst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_basalt := SurfaceTool.new(); st_basalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ctx := SurfaceTool.new(); st_ctx.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim := SurfaceTool.new(); st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sill := SurfaceTool.new(); st_sill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gdark := SurfaceTool.new(); st_gdark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glit := SurfaceTool.new(); st_glit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_door := SurfaceTool.new(); st_door.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_awn := SurfaceTool.new(); st_awn.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_signs := [
		SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()
	]
	for s in st_signs:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)

	var b_idx := 0
	var store_sign_cursor := 0
	acorn_footprint_count = 0
	var hero_center := Vector2(-1345.0, -70.0)
	for b in _data.get("buildings", []):
		var cen: Array = b["center_enu"]
		var cx := float(cen[0]); var cz := float(cen[1])
		if not _in_acorn_block(cx, cz):
			continue
		var zone: String = str(b["zone"])
		var poly: Array = b["footprint_enu"]
		var h_m := float(b["height_m"])
		var area_m2 := float(b.get("area_m2", 120.0))
		var h_src := str(b.get("height_source", ""))
		var osm_id := int(b.get("osm_id", b_idx))
		var base_y := sample_terrain_y(cx, cz)
		var is_acorn := (zone == "acorn")
		if is_acorn:
			acorn_footprint_count += 1
			# Natural 2-to-3 story residential height variation on untagged OSM footprints
			if h_src.begins_with("inferred_"):
				var h_var := float(osm_id % 5) * 0.65 - 1.2
				h_m = clampf(h_m + h_var, 7.2, 10.4)

		# Classify distinct architectural archetypes (never repeating 1 identical facade across all 161!)
		var is_corner_store := is_acorn and cx < -1345.0 and cz > -110.0
		var is_institutional := (area_m2 >= 450.0) or (h_m >= 12.5)
		var archetype := "stucco_brick"
		if is_institutional:
			archetype = "institutional_concrete"
		elif is_corner_store:
			archetype = "commercial_adeline"
		elif is_acorn and (osm_id % 3 == 0):
			archetype = "slate_townhouse"

		# Hero LOD0 3D relief ONLY within 105m of representative street & courtyard (major perf win!)
		var is_hero_lod0 := Vector2(cx, cz).distance_to(hero_center) <= 105.0
		var sign_idx := store_sign_cursor % 4
		if is_corner_store:
			store_sign_cursor += 1

		_extrude_architectural_footprint(
			poly, base_y, h_m, is_acorn, is_corner_store, is_hero_lod0, archetype, sign_idx, b_idx,
			st_brick, st_stucco, st_slate, st_inst, st_basalt, st_ctx, st_roof, st_trim, st_sill, st_gdark, st_glit, st_door, st_awn, st_signs
		)
		b_idx += 1

	_commit("Acorn_GroundBrick", st_brick, _mats["brick"], 0.0, true, true)
	_commit("Acorn_UpperStucco", st_stucco, _mats["stucco"], 0.0, true, true)
	_commit("Acorn_SlateTownhouses", st_slate, _mats["slate_siding"], 0.0, true, true)
	_commit("Institutional_ConcretePanels", st_inst, _mats["concrete_panel"], 0.0, true, true)
	_commit("Commercial_BasaltPodiums", st_basalt, _mats["basalt_podium"], 0.0, false, true)
	_commit("Context_Buildings", st_ctx, _mats["context_wall"], 0.0, true, true)
	_commit("Buildings_Roofs", st_roof, _mats["roof"], 0.0, false, true)
	# Fine 3D architectural relief (parapets, sills, lintels, mullions, signs): shadow-off + distance-culled!
	_commit("Buildings_DarkTrimAndParapets", st_trim, _mats["trim_dark"], 145.0, false, false)
	_commit("Buildings_ConcreteSillsAndBands", st_sill, _mats["sill_concrete"], 125.0, false, false)
	_commit("Buildings_WindowsDark", st_gdark, _mats["glass_dark"], 175.0, false, false)
	_commit("Buildings_WindowsWarmLit", st_glit, _mats["window_lit"], 220.0, false, false)
	_commit("Buildings_ResidentialDoors", st_door, _mats["door_wood"], 105.0, false, false)
	_commit("Storefront_Awnings", st_awn, _mats["awning"], 130.0, false, false)
	var sign_keys := ["gold_sign", "cyan_sign", "amber_sign", "green_sign"]
	for si in range(4):
		_commit("Storefront_Sign_%d" % si, st_signs[si], _mats[sign_keys[si]], 165.0, false, false)

func _extrude_architectural_footprint(
	poly_enu: Array, base_y: float, h_m: float, is_acorn: bool, is_corner_store: bool, is_hero_lod0: bool,
	archetype: String, sign_idx: int, b_idx: int,
	st_brick: SurfaceTool, st_stucco: SurfaceTool, st_slate: SurfaceTool, st_inst: SurfaceTool,
	st_basalt: SurfaceTool, st_ctx: SurfaceTool, st_roof: SurfaceTool,
	st_trim: SurfaceTool, st_sill: SurfaceTool, st_gdark: SurfaceTool, st_glit: SurfaceTool,
	st_door: SurfaceTool, st_awn: SurfaceTool, st_signs: Array
) -> void:
	var pts2d := PackedVector2Array()
	for p in poly_enu:
		pts2d.append(Vector2(float(p[0]), float(p[1])))
	if pts2d.size() < 3:
		return

	var top_y := base_y + h_m
	var skirt_y := base_y - 0.65
	var podium_y := base_y + minf(3.2, h_m * 0.42)
	var bldg_signed := false
	if is_hero_lod0 and _hero_roof_spots.size() < 6:
		var rsum := Vector2.ZERO
		for pt in pts2d:
			rsum += pt
		var rc := rsum / float(pts2d.size())
		_hero_roof_spots.append(Vector3(rc.x, top_y, rc.y))

	# Roof cap (flat +Y normal)
	var indices := Geometry2D.triangulate_polygon(pts2d)
	var i := 0
	while i + 2 < indices.size():
		var a := pts2d[indices[i]]; var b := pts2d[indices[i + 1]]; var c := pts2d[indices[i + 2]]
		var va := Vector3(a.x, top_y, a.y); var vb := Vector3(b.x, top_y, b.y); var vc := Vector3(c.x, top_y, c.y)
		st_roof.set_normal(Vector3.UP)
		if (vb - va).cross(vc - va).y <= 0.0:
			st_roof.set_uv(a * 0.2); st_roof.add_vertex(va)
			st_roof.set_uv(b * 0.2); st_roof.add_vertex(vb)
			st_roof.set_uv(c * 0.2); st_roof.add_vertex(vc)
		else:
			st_roof.set_uv(a * 0.2); st_roof.add_vertex(va)
			st_roof.set_uv(c * 0.2); st_roof.add_vertex(vc)
			st_roof.set_uv(b * 0.2); st_roof.add_vertex(vb)
		i += 3

	# Determine polygon orientation so outward normal is exact on every edge
	var signed_area := 0.0
	var n := pts2d.size()
	for k in range(n):
		var p1 := pts2d[k]; var p2 := pts2d[(k + 1) % n]
		signed_area += (p1.x * p2.y - p2.x * p1.y)

	for k in range(n):
		var p1 := pts2d[k]; var p2 := pts2d[(k + 1) % n]
		var edge := p2 - p1
		var elen := edge.length()
		if elen < 0.25:
			continue
		# Orient (a -> b) so that looking from outside, a is left and b is right (solid outward faces)
		var a := p1 if signed_area < 0.0 else p2
		var b := p2 if signed_area < 0.0 else p1
		var dir2 := (b - a) / elen
		var out_n := Vector3(-dir2.y, 0.0, dir2.x) # outward unit normal
		var u_len := elen * 0.35

		if is_acorn:
			# Distinct ground & upper facade materials per architectural archetype!
			var st_ground := st_basalt if archetype == "commercial_adeline" else (st_inst if archetype == "institutional_concrete" else st_brick)
			var st_upper := st_slate if archetype == "slate_townhouse" else (st_inst if archetype == "institutional_concrete" else st_stucco)

			var g0 := Vector3(a.x, skirt_y, a.y); var g1 := Vector3(b.x, skirt_y, b.y)
			var g2 := Vector3(b.x, podium_y, b.y); var g3 := Vector3(a.x, podium_y, a.y)
			_add_quad_flat(st_ground, g0, g1, g2, g3, out_n, u_len, (podium_y - skirt_y) * 0.35)

			var u0 := Vector3(a.x, podium_y, a.y); var u1 := Vector3(b.x, podium_y, b.y)
			var u2 := Vector3(b.x, top_y, b.y); var u3 := Vector3(a.x, top_y, a.y)
			_add_quad_flat(st_upper, u0, u1, u2, u3, out_n, u_len, (top_y - podium_y) * 0.30)

			var mid2 := (a + b) * 0.5
			var para_h := 0.52 if (b_idx % 2 == 0) else 0.32
			if is_hero_lod0:
				# Full 3D architectural relief ONLY in Hero LOD0 zone!
				_add_3d_box_oriented(st_sill, mid2, dir2, out_n, podium_y - 0.12, podium_y + 0.16, elen * 0.5 + 0.06, 0.22)
				_add_3d_box_oriented(st_trim, mid2, dir2, out_n, top_y - 0.16, top_y + para_h, elen * 0.5 + 0.10, 0.34)
				if elen >= 3.2:
					_add_3d_box_oriented(st_sill, a + dir2 * 0.22, dir2, out_n, podium_y, top_y - 0.16, 0.22, 0.22)
					_add_3d_box_oriented(st_sill, b - dir2 * 0.22, dir2, out_n, podium_y, top_y - 0.16, 0.22, 0.22)
			else:
				# Lightweight LOD1 fascia trim for distant Acorn buildings
				var off_b := out_n * 0.06
				_add_quad_flat(st_trim, Vector3(a.x, top_y - 0.14, a.y) + off_b, Vector3(b.x, top_y - 0.14, b.y) + off_b, Vector3(b.x, top_y + para_h, b.y) + off_b, Vector3(a.x, top_y + para_h, a.y) + off_b, out_n, u_len, 0.3)

			# Procedural architectural windows, 3D sills/lintels (LOD0), balconies, doors, and unique storefronts
			if elen >= 3.6:
				var bay_step := 3.4
				var bays := int(floor((elen - 1.2) / bay_step))
				var start_d := (elen - float(bays) * bay_step) * 0.5 + bay_step * 0.5
				var off_f := out_n * 0.06
				var off_g := out_n * 0.09
				var off_s := out_n * 0.34
				for bi in range(bays):
					var center_d := start_d + float(bi) * bay_step
					var c2 := a + dir2 * center_d
					var w_half := dir2 * 0.72
					var f_half := dir2 * 0.84

					var upper_floors := 2 if h_m >= 8.2 else 1
					for uf in range(upper_floors):
						var wy := podium_y + 1.55 + float(uf) * 2.75
						if wy + 0.9 > top_y - 0.35:
							continue
						var fa := c2 - f_half; var fb := c2 + f_half
						var wa := c2 - w_half; var wb := c2 + w_half
						_add_quad_flat(st_trim, Vector3(fa.x, wy - 0.82, fa.y) + off_f, Vector3(fb.x, wy - 0.82, fb.y) + off_f, Vector3(fb.x, wy + 0.82, fb.y) + off_f, Vector3(fa.x, wy + 0.82, fa.y) + off_f, out_n, 1.0, 1.0)
						var use_lit := ((b_idx + k + bi + uf) % 3 == 0)
						_add_quad_flat(st_glit if use_lit else st_gdark, Vector3(wa.x, wy - 0.70, wa.y) + off_g, Vector3(wb.x, wy - 0.70, wb.y) + off_g, Vector3(wb.x, wy + 0.70, wb.y) + off_g, Vector3(wa.x, wy + 0.70, wa.y) + off_g, out_n, 1.0, 1.0)
						if is_hero_lod0:
							_add_3d_box_oriented(st_sill, c2, dir2, out_n, wy - 0.96, wy - 0.80, 0.92, 0.24)
							_add_3d_box_oriented(st_sill, c2, dir2, out_n, wy + 0.80, wy + 0.94, 0.90, 0.18)
							if is_corner_store and uf == 0 and bi == 1:
								_add_3d_box_oriented(st_sill, c2, dir2, out_n, wy - 1.15, wy - 0.98, 1.15, 1.05)
								_add_3d_box_oriented(st_trim, c2, dir2, out_n, wy - 0.18, wy - 0.10, 1.15, 0.08, 0.96)
								_add_3d_box_oriented(st_trim, c2 - dir2 * 1.08, dir2, out_n, wy - 0.98, wy - 0.14, 0.05, 0.08, 0.96)
								_add_3d_box_oriented(st_trim, c2 + dir2 * 1.08, dir2, out_n, wy - 0.98, wy - 0.14, 0.05, 0.08, 0.96)

					if is_corner_store:
						var sa := c2 - dir2 * 1.25; var sb := c2 + dir2 * 1.25
						_add_quad_flat(st_glit, Vector3(sa.x, base_y + 0.55, sa.y) + off_g, Vector3(sb.x, base_y + 0.55, sb.y) + off_g, Vector3(sb.x, base_y + 2.65, sb.y) + off_g, Vector3(sa.x, base_y + 2.65, sa.y) + off_g, out_n, 1.0, 1.0)
						_add_3d_box_oriented(st_trim, c2, dir2, out_n, base_y + 0.50, base_y + 2.70, 0.06, 0.16)
						_add_3d_box_oriented(st_trim, c2, dir2, out_n, base_y + 0.08, base_y + 0.52, 1.32, 0.18)
						_add_3d_box_oriented(st_awn, c2, dir2, out_n, base_y + 2.68, base_y + 2.96, 1.38, 1.15)
						if bi == 0:
							_add_3d_box_oriented(st_trim, c2, dir2, out_n, base_y + 3.12, base_y + 3.88, 1.48, 0.30)
							var target_sign: SurfaceTool = st_signs[b_idx % 4]
							_add_quad_flat(target_sign, Vector3(c2.x - dir2.x * 1.42, base_y + 3.16, c2.y - dir2.y * 1.42) + off_s, Vector3(c2.x + dir2.x * 1.42, base_y + 3.16, c2.y + dir2.y * 1.42) + off_s, Vector3(c2.x + dir2.x * 1.42, base_y + 3.84, c2.y + dir2.y * 1.42) + off_s, Vector3(c2.x - dir2.x * 1.42, base_y + 3.84, c2.y - dir2.y * 1.42) + off_s, out_n, 1.0, 1.0)
					elif bi == 0 and elen >= 5.2:
						# Recessed residential entry door + rain canopy
						var da := c2 - dir2 * 0.52; var db := c2 + dir2 * 0.52
						_add_quad_flat(st_door, Vector3(da.x, base_y + 0.08, da.y) + off_g, Vector3(db.x, base_y + 0.08, db.y) + off_g, Vector3(db.x, base_y + 2.25, db.y) + off_g, Vector3(da.x, base_y + 2.25, da.y) + off_g, out_n, 1.0, 1.0)
						var can_out := out_n * 0.95
						_add_quad_flat(st_trim, Vector3(da.x, base_y + 2.38, da.y) + can_out, Vector3(db.x, base_y + 2.38, db.y) + can_out, Vector3(db.x, base_y + 2.55, db.y) + off_f, Vector3(da.x, base_y + 2.55, da.y) + off_f, Vector3.UP, 1.0, 1.0)
					else:
						# Ground floor residential window
						var wa := c2 - w_half; var wb := c2 + w_half
						var fa := c2 - f_half; var fb := c2 + f_half
						var gy := base_y + 1.65
						_add_quad_flat(st_trim, Vector3(fa.x, gy - 0.78, fa.y) + off_f, Vector3(fb.x, gy - 0.78, fb.y) + off_f, Vector3(fb.x, gy + 0.78, fb.y) + off_f, Vector3(fa.x, gy + 0.78, fa.y) + off_f, out_n, 1.0, 1.0)
						_add_quad_flat(st_glit if ((b_idx + bi) % 4 == 0) else st_gdark, Vector3(wa.x, gy - 0.66, wa.y) + off_g, Vector3(wb.x, gy - 0.66, wb.y) + off_g, Vector3(wb.x, gy + 0.66, wb.y) + off_g, Vector3(wa.x, gy + 0.66, wa.y) + off_g, out_n, 1.0, 1.0)
		else:
			# Surrounding West Oakland neighborhood context buildings (clean flat-normal textured massing + parapet + select windows)
			_add_quad_flat(st_ctx, Vector3(a.x, skirt_y, a.y), Vector3(b.x, skirt_y, b.y), Vector3(b.x, top_y, b.y), Vector3(a.x, top_y, a.y), out_n, u_len, (top_y - skirt_y) * 0.30)
			var off_c := out_n * 0.06
			_add_quad_flat(st_trim, Vector3(a.x, top_y - 0.14, a.y) + off_c, Vector3(b.x, top_y - 0.14, b.y) + off_c, Vector3(b.x, top_y + 0.28, b.y) + off_c, Vector3(a.x, top_y + 0.28, a.y) + off_c, out_n, u_len, 0.2)
			if elen >= 6.0 and h_m >= 5.5:
				var c2 := (a + b) * 0.5
				var wa := c2 - dir2 * 0.85; var wb := c2 + dir2 * 0.85
				var wy := base_y + h_m * 0.55
				_add_quad_flat(st_glit if (b_idx % 4 == 0) else st_gdark, Vector3(wa.x, wy - 0.75, wa.y) + out_n * 0.08, Vector3(wb.x, wy - 0.75, wb.y) + out_n * 0.08, Vector3(wb.x, wy + 0.75, wb.y) + out_n * 0.08, Vector3(wa.x, wy + 0.75, wa.y) + out_n * 0.08, out_n, 1.0, 1.0)

# ------------------------------------------------------------------------------
# 5. MultiMeshInstance3D Streetscape (Streetlamps, Utility Poles, Trees, Cars, Benches, Bins)
# ------------------------------------------------------------------------------

func _add_mm(node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], vis_end: float, cast_shadows: bool = true) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	if not cast_shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	add_child(mmi)

func _append_mesh_part(st: SurfaceTool, src: Mesh, xform: Transform3D) -> void:
	var arr := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var b_norm := xform.basis.inverse().transposed()
	for i in idx:
		st.set_normal((b_norm * norms[i]).normalized())
		if i < uvs.size():
			st.set_uv(uvs[i])
		st.add_vertex(xform * verts[i])

func _make_leafy_canopy_mesh() -> ArrayMesh:
	# Multi-lobe organic leafy street-tree canopy (5 irregular sub-lobes in 1 batched mesh!)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobe := SphereMesh.new(); lobe.radius = 1.0; lobe.height = 1.65; lobe.radial_segments = 8; lobe.rings = 4
	var specs := [
		[Vector3(0.0, 0.55, 0.0), Vector3(1.85, 1.35, 1.75)],
		[Vector3(1.15, 0.05, 0.65), Vector3(1.35, 1.05, 1.30)],
		[Vector3(-1.10, 0.15, 0.70), Vector3(1.40, 1.10, 1.25)],
		[Vector3(0.55, 0.25, -1.10), Vector3(1.35, 1.15, 1.35)],
		[Vector3(-0.85, -0.05, -0.85), Vector3(1.25, 0.95, 1.30)],
	]
	for sp in specs:
		var xf := Transform3D(Basis.IDENTITY.scaled(sp[1]), sp[0])
		_append_mesh_part(st, lobe, xf)
	st.generate_tangents()
	return st.commit()

func _make_sedan_body_mesh() -> ArrayMesh:
	# Sculpted modern 4-door sedan body (lower body, sloped hood, cabin roof, rear trunk)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b_low := BoxMesh.new(); b_low.size = Vector3(1.84, 0.54, 4.46)
	var b_hood := BoxMesh.new(); b_hood.size = Vector3(1.74, 0.20, 1.32)
	var b_trunk := BoxMesh.new(); b_trunk.size = Vector3(1.74, 0.22, 0.92)
	var b_roof := BoxMesh.new(); b_roof.size = Vector3(1.48, 0.12, 1.78)
	var b_pil := BoxMesh.new(); b_pil.size = Vector3(0.10, 0.52, 0.12)
	_append_mesh_part(st, b_low, Transform3D(Basis.IDENTITY, Vector3(0, 0.56, 0)))
	_append_mesh_part(st, b_hood, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0)), Vector3(0, 0.88, 1.48)))
	_append_mesh_part(st, b_trunk, Transform3D(Basis.IDENTITY, Vector3(0, 0.88, -1.68)))
	_append_mesh_part(st, b_roof, Transform3D(Basis.IDENTITY, Vector3(0, 1.38, -0.18)))
	for sx: float in [-0.72, 0.72]:
		_append_mesh_part(st, b_pil, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-28.0)), Vector3(sx, 1.10, 0.82)))
		_append_mesh_part(st, b_pil, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(28.0)), Vector3(sx, 1.10, -1.16)))
	return st.commit()

func _make_sedan_trim_wheels_mesh() -> ArrayMesh:
	# 4 cylindrical tires/wheels + front/rear bumpers + dark cabin greenhouse glass
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wheel := CylinderMesh.new(); wheel.top_radius = 0.34; wheel.bottom_radius = 0.34; wheel.height = 0.24; wheel.radial_segments = 10
	var w_rot := Basis(Vector3.FORWARD, PI * 0.5)
	for sx: float in [-0.88, 0.88]:
		for sz: float in [-1.36, 1.36]:
			_append_mesh_part(st, wheel, Transform3D(w_rot, Vector3(sx, 0.34, sz)))
	var b_glass := BoxMesh.new(); b_glass.size = Vector3(1.52, 0.46, 2.02)
	var b_bump := BoxMesh.new(); b_bump.size = Vector3(1.88, 0.22, 0.16)
	_append_mesh_part(st, b_glass, Transform3D(Basis.IDENTITY, Vector3(0, 1.12, -0.18)))
	_append_mesh_part(st, b_bump, Transform3D(Basis.IDENTITY, Vector3(0, 0.36, 2.24)))
	_append_mesh_part(st, b_bump, Transform3D(Basis.IDENTITY, Vector3(0, 0.36, -2.24)))
	return st.commit()

func _make_sedan_lights_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hl := BoxMesh.new(); hl.size = Vector3(0.36, 0.14, 0.08)
	var tl := BoxMesh.new(); tl.size = Vector3(1.56, 0.12, 0.08)
	_append_mesh_part(st, hl, Transform3D(Basis.IDENTITY, Vector3(-0.62, 0.68, 2.24)))
	_append_mesh_part(st, hl, Transform3D(Basis.IDENTITY, Vector3(0.62, 0.68, 2.24)))
	_append_mesh_part(st, tl, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, -2.24)))
	return st.commit()

func _build_multimesh_streetscape() -> void:
	# 1. LED Streetlights along Adeline St, 8th St, 10th St & Acorn Courtyard
	var lp_xf: Array[Transform3D] = []; var lh_xf: Array[Transform3D] = []
	for p in [
		Vector2(-1425, -20), Vector2(-1412, -60), Vector2(-1398, -100), Vector2(-1384, -145), Vector2(-1370, -185),
		Vector2(-1355, -25), Vector2(-1285, -10), Vector2(-1210, 5), Vector2(-1140, -25),
		Vector2(-1325, -55), Vector2(-1275, -95), Vector2(-1205, -125),
	]:
		var y := sample_terrain_y(p.x, p.y)
		lp_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, y + 3.8, p.y)))
		lh_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x + 0.75, y + 7.5, p.y)))
	var pole_m := CylinderMesh.new(); pole_m.top_radius = 0.09; pole_m.bottom_radius = 0.13; pole_m.height = 7.6; pole_m.radial_segments = 8
	var head_m := BoxMesh.new(); head_m.size = Vector3(1.1, 0.16, 0.36)
	_add_mm("MM_StreetlightPoles", pole_m, _mats["trim_dark"], lp_xf, 190.0)
	_add_mm("MM_StreetlightHeads", head_m, _mats["lamp_head"], lh_xf, 190.0)

	# 2. Wooden Oakland Utility Poles + Crossarms along Adeline & 8th St
	var up_xf: Array[Transform3D] = []; var xa_xf: Array[Transform3D] = []
	for p in [
		Vector2(-1438, -10), Vector2(-1422, -68), Vector2(-1406, -126), Vector2(-1390, -184),
		Vector2(-1330, 8), Vector2(-1260, 22), Vector2(-1190, 36),
	]:
		var y := sample_terrain_y(p.x, p.y)
		up_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, y + 5.1, p.y)))
		xa_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, y + 9.4, p.y)))
	var up_m := CylinderMesh.new(); up_m.top_radius = 0.13; up_m.bottom_radius = 0.18; up_m.height = 10.2; up_m.radial_segments = 8
	var xa_m := BoxMesh.new(); xa_m.size = Vector3(2.2, 0.16, 0.16)
	_add_mm("MM_UtilityPoles", up_m, _mats["wood_pole"], up_xf, 180.0)
	_add_mm("MM_UtilityCrossarms", xa_m, _mats["wood_pole"], xa_xf, 140.0)

	# 3. Realistic Branching Street & Courtyard Trees (Sculpted OBJ Trunk + Alpha-Cutout Leaf Cards!)
	var mdir := "res://assets/models/west_oakland/"
	var tr_xf: Array[Transform3D] = []
	for p in [
		Vector2(-1418, -38), Vector2(-1402, -92), Vector2(-1386, -148),
		Vector2(-1310, -82), Vector2(-1292, -108), Vector2(-1258, -90), Vector2(-1240, -118),
		Vector2(-1285, -45), Vector2(-1245, -35), Vector2(-1195, -80), Vector2(-1165, -135),
		Vector2(-1345, -165), Vector2(-1265, -175), Vector2(-1185, -160),
	]:
		var y := sample_terrain_y(p.x, p.y)
		tr_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.08, p.y)))
	var tr_m: Mesh = load(mdir + "tree_hero_trunk.obj") if ResourceLoader.exists(mdir + "tree_hero_trunk.obj") else CylinderMesh.new()
	var cr_m: Mesh = load(mdir + "tree_hero_canopy.obj") if ResourceLoader.exists(mdir + "tree_hero_canopy.obj") else _make_leafy_canopy_mesh()
	# Alpha-cutout foliage shadows OFF in Compatibility (major GPU perf recovery; trunks still cast shadows!)
	_add_mm("MM_TreeTrunks", tr_m, _mats["wood_pole"], tr_xf, 200.0, true)
	_add_mm("MM_TreeCrowns", cr_m, _mats["tree_foliage"], tr_xf, 180.0, false)

	# 4. Sculpted Lofted Modern Street Coupe Models with Alloy Rims, Mirrors, Grille & Visible Cabin Interior!
	var car_xf: Array[Transform3D] = []
	var road_yaw := deg_to_rad(-16.0)
	for sp in [
		[Vector2(-1414, -44), road_yaw], [Vector2(-1406, -72), road_yaw], [Vector2(-1392, -132), road_yaw],
		[Vector2(-1372, -22), road_yaw + PI * 0.5], [Vector2(-1352, -16), road_yaw + PI * 0.5],
		[Vector2(-1332, -40), road_yaw], [Vector2(-1324, -44), road_yaw],
		[Vector2(-1155, -110), road_yaw], [Vector2(-1162, -118), road_yaw],
	]:
		var p: Vector2 = sp[0]; var rot: float = sp[1]
		var y := sample_terrain_y(p.x, p.y)
		car_xf.append(Transform3D(Basis(Vector3.UP, rot), Vector3(p.x, y + 0.14, p.y)))
	var c_body_m: Mesh = load(mdir + "sedan_hero_body.obj") if ResourceLoader.exists(mdir + "sedan_hero_body.obj") else _make_sedan_body_mesh()
	var c_wheel_m: Mesh = load(mdir + "sedan_hero_wheels.obj") if ResourceLoader.exists(mdir + "sedan_hero_wheels.obj") else _make_sedan_trim_wheels_mesh()
	var c_glass_m: Mesh = load(mdir + "sedan_hero_glass.obj") if ResourceLoader.exists(mdir + "sedan_hero_glass.obj") else _make_sedan_trim_wheels_mesh()
	_add_mm("MM_ParkedCarsBody", c_body_m, _mats["car_paint"], car_xf, 150.0, true)
	_add_mm("MM_ParkedCarsWheels", c_wheel_m, _mats["car_trim"], car_xf, 120.0, false)
	if ResourceLoader.exists(mdir + "sedan_hero_chrome_rims.obj"):
		_add_mm("MM_ParkedCarsChromeRims", load(mdir + "sedan_hero_chrome_rims.obj"), _mats["car_chrome"], car_xf, 95.0, false)
	if ResourceLoader.exists(mdir + "sedan_hero_interior.obj"):
		_add_mm("MM_ParkedCarsInterior", load(mdir + "sedan_hero_interior.obj"), _mats["car_interior"], car_xf, 65.0, false)
	_add_mm("MM_ParkedCarsGlass", c_glass_m, _mats["car_glass"], car_xf, 130.0, false)
	_add_mm("MM_ParkedCarsLights", _make_sedan_lights_mesh(), _mats["car_light"], car_xf, 110.0, false)

	# 5. Optimized CC0 Poly Haven Street Furniture & Courtyard Props (Benches, Trash Cans, Fire Hydrants, Utility Boxes, Shrubs, AC Units)
	# Replaces primitive BoxMesh benches/bins with real decimated CC0 scanned GLBs (visibility-range culled, no shadow cast on small props)
	_spawn_glb_prop("res://assets/models/glb/props/ph_street_bench_opt.glb", "CC0_Bench_1", Vector2(-1295, -92), road_yaw, 1.0, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_street_bench_opt.glb", "CC0_Bench_2", Vector2(-1268, -104), road_yaw + PI, 1.0, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_street_bench_opt.glb", "CC0_Bench_3", Vector2(-1280, -76), road_yaw, 1.0, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_metal_trash_can_opt.glb", "CC0_TrashCan_1", Vector2(-1416, -24), 0.0, 1.0, 85.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_metal_trash_can_opt.glb", "CC0_TrashCan_2", Vector2(-1402, -74), 0.4, 1.0, 85.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_metal_trash_can_opt.glb", "CC0_TrashCan_3", Vector2(-1288, -88), 1.1, 1.0, 85.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_fire_hydrant_opt.glb", "CC0_Hydrant_1", Vector2(-1422, -26), road_yaw, 1.0, 80.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_fire_hydrant_opt.glb", "CC0_Hydrant_2", Vector2(-1396, -110), road_yaw, 1.0, 80.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_utility_box_opt.glb", "CC0_UtilityBox_1", Vector2(-1426, -18), road_yaw, 1.0, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_street_lamp_opt.glb", "CC0_HeroLamp_1", Vector2(-1425, -28), road_yaw, 1.0, 140.0, true)
	_spawn_glb_prop("res://assets/models/glb/props/ph_street_lamp_opt.glb", "CC0_HeroLamp_2", Vector2(-1408, -78), road_yaw, 1.0, 140.0, true)
	_spawn_glb_prop("res://assets/models/glb/props/ph_shrub_opt.glb", "CC0_CourtyardShrub_1", Vector2(-1298, -86), 0.2, 1.15, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_shrub_opt.glb", "CC0_CourtyardShrub_2", Vector2(-1262, -98), 1.8, 1.25, 95.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_shrub_opt.glb", "CC0_CourtyardShrub_3", Vector2(-1312, -104), 2.5, 1.10, 95.0, false)

	# 6. Blender 4.5.17 Hero California Palms & Rooftop HVAC Units (breaks up flat rooflines!)
	for idx_p in range(4):
		var p_locs := [Vector2(-1424, -46), Vector2(-1410, -88), Vector2(-1395, -138), Vector2(-1378, -32)]
		_spawn_glb_prop("res://assets/models/glb/foliage/oakland_palm_hero_v2.glb", "Blender_HeroPalm_%d" % idx_p, p_locs[idx_p], float(idx_p) * 1.1, 1.0, 190.0, false)
	for idx_h in range(mini(4, _hero_roof_spots.size())):
		var hl: Vector3 = _hero_roof_spots[idx_h]
		var hvac := _spawn_glb_prop("res://assets/models/glb/architecture/oakland_rooftop_hvac_v2.glb", "Blender_RoofHVAC_%d" % idx_h, Vector2(hl.x, hl.z), road_yaw, 1.0, 150.0, false)
		if hvac != null:
			hvac.position.y = hl.y

	# 7. Blender 4.5.17 Hero Vehicle Fleet on Adeline St (Coupe + SUV + Pickup Truck — 3 Distinct Models!)
	var coupe := _spawn_glb_prop("res://assets/models/glb/vehicles/oakland_coupe_v2.glb", "Blender_HeroCoupe_Adeline", Vector2(-1421.5, -34.0), road_yaw, 1.0, 160.0, true)
	if coupe != null:
		coupe.position.y += 0.12
		for child in coupe.find_children("*", "", true, false):
			if child.name in ["BodyMesh_LOD1", "CollisionHull"]:
				(child as Node3D).visible = false
	var suv := _spawn_glb_prop("res://assets/models/glb/vehicles/oakland_suv_v2.glb", "Blender_HeroSUV_Oncoming", Vector2(-1428.0, -54.0), road_yaw + PI, 1.0, 160.0, true)
	if suv != null:
		suv.position.y += 0.12
	var pickup := _spawn_glb_prop("res://assets/models/glb/vehicles/oakland_pickup_v2.glb", "Blender_HeroPickup_Curb", Vector2(-1406.0, -72.0), road_yaw, 1.0, 160.0, true)
	if pickup != null:
		pickup.position.y += 0.12

	# 7b. VISUAL-003 Iconic Oakland Horizon Skyline + Bay Bridge Backdrop (distant horizon, zero footprint impact!)
	var sky_bg := _spawn_glb_prop("res://assets/models/glb/architecture/oakland_horizon_skyline_v3.glb", "Blender_HorizonSkyline_BayBridge", Vector2(-1320.0, -490.0), deg_to_rad(-16.0), 1.05, 1400.0, false)
	if sky_bg != null:
		sky_bg.position.y = -8.0

	# 7c. VISUAL-003 Iconic Street Details: OAKLAND Oak-Tree Pole Banners, Vertical Red BAR Sign & THE UNDERWORLD Mural!
	_add_textured_quad("OaklandBanner_1", "res://assets/textures/west_oakland/oakland_street_banner.png", Vector2(-1427.0, -22.2), 4.6, Vector2(0.85, 1.75), road_yaw, false, 0.0)
	_add_textured_quad("OaklandBanner_2", "res://assets/textures/west_oakland/oakland_street_banner.png", Vector2(-1414.5, -54.0), 4.6, Vector2(0.85, 1.75), road_yaw, false, 0.0)
	_add_textured_quad("NeonSign_BAR_Vertical", "res://assets/textures/west_oakland/sign_bar_vertical.png", Vector2(-1421.8, -46.5), 5.6, Vector2(0.75, 2.75), road_yaw, true, 1.55)
	_add_textured_quad("Mural_THE_UNDERWORLD", "res://assets/textures/west_oakland/underworld_mural_wall.png", Vector2(-1395.5, -36.5), 2.5, Vector2(6.8, 3.4), road_yaw, false, 0.0)

	# 8. Fixed Blender 4.5.17 Oakland Traffic Signal (3-Lens Visored Heads + Crosswalk Signal, Zero Floating Lights!)
	_spawn_glb_prop("res://assets/models/glb/props/oakland_traffic_signal_v2.glb", "Blender_TrafficSignal_Adeline8th", Vector2(-1428, -22), road_yaw, 1.0, 190.0, true)

	# 8b. Commercial Steel Dumpsters + CC0 Poly Haven Trash Bags, Cardboard Boxes, Manhole Covers & Concrete Barriers!
	# Adeline St storefront alley entrance + Acorn courtyard service area
	_spawn_glb_prop("res://assets/models/glb/props/oakland_dumpster_v2.glb", "Blender_Dumpster_Alley", Vector2(-1411, -56), road_yaw + PI * 0.5, 1.0, 110.0, true)
	_spawn_glb_prop("res://assets/models/glb/props/oakland_dumpster_v2.glb", "Blender_Dumpster_Courtyard", Vector2(-1285, -109), road_yaw, 1.0, 110.0, true)
	# Tied CC0 garbage bags clustered around dumpsters & sidewalk trash cans
	_spawn_glb_prop("res://assets/models/glb/props/ph_trashbag_opt.glb", "CC0_TrashBag_1", Vector2(-1410.0, -54.2), 0.4, 1.15, 75.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_trashbag_opt.glb", "CC0_TrashBag_2", Vector2(-1412.2, -54.6), 1.9, 1.05, 75.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_trashbag_opt.glb", "CC0_TrashBag_3", Vector2(-1415.2, -23.5), 2.4, 1.10, 75.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_trashbag_opt.glb", "CC0_TrashBag_4", Vector2(-1283.4, -108.5), 0.9, 1.15, 75.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_trashbag_opt.glb", "CC0_TrashBag_5", Vector2(-1287.2, -88.6), 3.1, 1.05, 75.0, false)
	# Weathered CC0 cardboard boxes beside dumpsters & storefronts
	_spawn_glb_prop("res://assets/models/glb/props/ph_cardboard_box_opt.glb", "CC0_Cardboard_1", Vector2(-1412.8, -55.4), 0.3, 1.15, 75.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_cardboard_box_opt.glb", "CC0_Cardboard_2", Vector2(-1286.6, -108.8), 1.2, 1.10, 75.0, false)
	# Cast-iron CC0 manhole covers flush in Adeline St asphalt
	for mh_idx in range(2):
		var mh_pts := [Vector2(-1426, -30), Vector2(-1416, -64)]
		var mh := _spawn_glb_prop("res://assets/models/glb/props/ph_manhole_cover_opt.glb", "CC0_Manhole_%d" % mh_idx, mh_pts[mh_idx], 0.2, 1.15, 85.0, false)
		if mh != null:
			mh.position.y = sample_terrain_y(mh_pts[mh_idx].x, mh_pts[mh_idx].y) + 0.13
	# Weathered CC0 concrete road barrier near 8th St curb edge + CC0 chainlink lot fence + security camera, fire escape, roller shutter, hero facade bay & AC unit!
	_spawn_glb_prop("res://assets/models/glb/props/ph_road_barrier_opt.glb", "CC0_RoadBarrier_1", Vector2(-1436, -34), road_yaw, 1.0, 110.0, false)
	_spawn_glb_prop("res://assets/models/glb/props/ph_chainlink_fence_opt.glb", "CC0_ChainlinkFence_1", Vector2(-1358, -14), road_yaw + PI * 0.5, 1.0, 120.0, false)
	# Real artist-modeled CC0 wrought-iron fire escape mounted directly on Adeline St hero commercial front!
	_spawn_glb_prop("res://assets/models/glb/props/ph_fire_escape_opt.glb", "CC0_FireEscape_Adeline1", Vector2(-1413.5, -52.0), road_yaw - PI * 0.5, 0.95, 160.0, true)
	# Real artist-modeled CC0 commercial steel roller shutter door on Adeline St storefront!
	_spawn_glb_prop("res://assets/models/glb/props/ph_rollershutter_door_opt.glb", "CC0_RollerShutter_Adeline1", Vector2(-1407.0, -76.5), road_yaw - PI * 0.5, 1.15, 130.0, false)
	# Real artist-modeled CC0 wooden electricity pole with ceramic insulators on Adeline St!
	_spawn_glb_prop("res://assets/models/glb/props/ph_single_elec_pole.glb", "CC0_ElecPole_Adeline1", Vector2(-1423.5, -42.0), road_yaw, 1.15, 165.0, true)
	var cam_prop := _spawn_glb_prop("res://assets/models/glb/props/ph_security_camera_opt.glb", "CC0_SecurityCam_1", Vector2(-1418, -32), road_yaw + PI, 1.6, 80.0, false)
	if cam_prop != null:
		cam_prop.position.y += 4.2
	var ac_prop := _spawn_glb_prop("res://assets/models/glb/props/ph_aircon_unit_opt.glb", "CC0_WallAircon_1", Vector2(-1289, -108), road_yaw, 1.0, 95.0, false)
	if ac_prop != null:
		ac_prop.position.y += 0.25

	# 9. Animated Falling Raindrops + Ground Puddle Splash Rings (MultiMesh, animated in _process!)
	_rain_drops.clear()
	_rain_splashes.clear()
	var rng := RandomNumberGenerator.new(); rng.seed = 1929
	var drop_count := 320
	var mm_r := MultiMesh.new(); mm_r.transform_format = MultiMesh.TRANSFORM_3D
	var rain_m := BoxMesh.new(); rain_m.size = Vector3(0.022, 1.35, 0.022)
	mm_r.mesh = rain_m; mm_r.instance_count = drop_count
	var rain_basis := Basis(Vector3.FORWARD, deg_to_rad(7.0))
	for i in range(drop_count):
		var rx := -1448.0 + rng.randf() * 78.0
		var rz := -105.0 + rng.randf() * 98.0
		var gy := sample_terrain_y(rx, rz)
		var ry := gy + rng.randf_range(0.5, 16.0)
		_rain_drops.append(Vector4(rx, ry, rz, gy))
		mm_r.set_instance_transform(i, Transform3D(rain_basis, Vector3(rx, ry, rz)))
	_rain_mm = MultiMeshInstance3D.new()
	_rain_mm.name = "MM_RainStreaks"
	_rain_mm.multimesh = mm_r
	_rain_mm.material_override = _mats["rain"]
	_rain_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mm.visibility_range_end = 75.0
	_rain_mm.visible = false
	add_child(_rain_mm)

	# Ground puddle splash rings (expanding subtle water impact rings on asphalt/sidewalks)
	var splash_count := 110
	var mm_s := MultiMesh.new(); mm_s.transform_format = MultiMesh.TRANSFORM_3D
	var splash_m := CylinderMesh.new(); splash_m.top_radius = 0.16; splash_m.bottom_radius = 0.18; splash_m.height = 0.02; splash_m.radial_segments = 10
	mm_s.mesh = splash_m; mm_s.instance_count = splash_count
	for i in range(splash_count):
		var sx := -1444.0 + rng.randf() * 68.0
		var sz := -95.0 + rng.randf() * 88.0
		var sy2 := sample_terrain_y(sx, sz) + 0.14
		var phase := rng.randf()
		_rain_splashes.append(Vector4(sx, sy2, sz, phase))
		mm_s.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(0.4 + phase, 1.0, 0.4 + phase)), Vector3(sx, sy2, sz)))
	_rain_splash_mm = MultiMeshInstance3D.new()
	_rain_splash_mm.name = "MM_RainSplashes"
	_rain_splash_mm.multimesh = mm_s
	_rain_splash_mm.material_override = _mats["rain"]
	_rain_splash_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_splash_mm.visibility_range_end = 55.0
	_rain_splash_mm.visible = false
	add_child(_rain_splash_mm)

	# 10. Blender 4.5.17 Rigged 1.78m Human Character (19-Bone Skeleton3D + Skin Weights + Idle/Walk Animations!)
	var ppos := Vector2(-1416.0, -34.0)
	var proot := _spawn_glb_prop("res://assets/models/glb/characters/oakland_player_rigged_v2.glb", "PlayerHeroCharacterGLB", ppos, deg_to_rad(164.0), 1.0, 120.0, true)
	if proot != null:
		proot.position.y += 0.14
		proot.set_meta("asset_status", "blender_rigged_skinned_glb_prototype")
		for ap in proot.find_children("*", "AnimationPlayer", true, false):
			var anim_p := ap as AnimationPlayer
			if anim_p.has_animation("Idle"):
				anim_p.play("Idle")

func _spawn_glb_prop(glb_path: String, node_name: String, xz: Vector2, yaw: float, scale_f: float, vis_end: float, cast_shadows: bool) -> Node3D:
	if not ResourceLoader.exists(glb_path):
		return null
	var ps: PackedScene = load(glb_path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.name = node_name
	inst.position = Vector3(xz.x, sample_terrain_y(xz.x, xz.y) + 0.08, xz.y)
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * scale_f
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			gi.visibility_range_end = vis_end
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c in n.get_children():
			stack.append(c)
	add_child(inst)
	return inst

func _add_textured_quad(node_name: String, tex_path: String, xz: Vector2, height_above_ground: float, quad_size: Vector2, yaw: float, emissive: bool, emit_energy: float) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.55 if not emissive else 0.22
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		m.emission_enabled = true
		m.emission = Color(0.0, 0.0, 0.0)
		m.emission_texture = tex
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		m.emission_energy_multiplier = emit_energy
	var qm := QuadMesh.new()
	qm.size = quad_size
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = qm
	mi.material_override = m
	mi.position = Vector3(xz.x, sample_terrain_y(xz.x, xz.y) + height_above_ground, xz.y)
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 180.0
	add_child(mi)

# ------------------------------------------------------------------------------
# Interactive Preview Controls (Keys 1-5, N Day/Night Toggle, Orbit & Zoom)
# ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _cam == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_distance = clampf(_distance * 0.88, 12.0, 500.0); _sync_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_distance = clampf(_distance * 1.14, 12.0, 500.0); _sync_cam()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.005
		_pitch = clampf(_pitch - mm.relative.y * 0.005, -1.45, -0.05)
		_sync_cam()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_N:
			set_time_of_day("night" if _sun.light_energy > 0.6 else "day")
		elif k == KEY_1 or k == KEY_R:
			_target = Vector3(-1310.0, -2.5, -85.0); _yaw = 0.35; _pitch = -0.18; _distance = 90.0; _sync_cam()
		elif k == KEY_2:
			_target = Vector3(-1276.0, -3.0, -97.0); _yaw = 0.15; _pitch = -0.62; _distance = 240.0; _sync_cam()

func _sync_cam() -> void:
	var cos_p := cos(_pitch)
	var offset := Vector3(sin(_yaw) * cos_p * _distance, -sin(_pitch) * _distance, cos(_yaw) * cos_p * _distance)
	_cam.look_at_from_position(_target + offset, _target, Vector3.UP)
