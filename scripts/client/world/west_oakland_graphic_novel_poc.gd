class_name WestOaklandGraphicNovelPOC
extends Node3D
## THE UNDERWORLD — Cinematic Graphic Novel Style Visual Proof of Concept (West Oakland Street Section).
## Uses Blender 4.5.17 .blend -> .glb hero assets, Sky3D, Terrain3D, and custom Godot 4.7.2
## Compatibility shaders (3-band cel-shading + comic shadow hatching + distance-faded ink outlines +
## stylized wet-puddle reflections & raindrop ripples). Preserves all prior photorealistic work untouched.

@export_enum("golden_hour", "rainy_night") var initial_mood: String = "golden_hour"

var _sky3d: Node = null
var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _terrain3d: Node = null
var _night_lights: Array[OmniLight3D] = []
var _road_mat: ShaderMaterial = null
var _sidewalk_mat: ShaderMaterial = null
var _cel_mats: Array[ShaderMaterial] = []
var _rain_mm: MultiMeshInstance3D = null
var _rain_drops: Array[Vector4] = []
var _rain_active: bool = false
var _cel_shader: Shader = null
var _outline_mat: ShaderMaterial = null
var _cam: Camera3D = null
var _built: bool = false

func _ready() -> void:
	if not _built:
		_build_poc_scene()
	set_mood(initial_mood)

func _process(delta: float) -> void:
	if not _rain_active or _rain_mm == null or _rain_mm.multimesh == null:
		return
	var mm := _rain_mm.multimesh
	var rb := Basis(Vector3.FORWARD, deg_to_rad(8.0))
	var fall := 21.0 * delta
	for i in range(_rain_drops.size()):
		var d := _rain_drops[i]
		d.y -= fall
		if d.y < 0.4:
			d.y = 18.0
		_rain_drops[i] = d
		mm.set_instance_transform(i, Transform3D(rb, Vector3(d.x, d.y, d.z)))

func _build_poc_scene() -> void:
	_built = true
	_cel_shader = load("res://shaders/graphic_novel/gn_cel_surface.gdshader")
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = load("res://shaders/graphic_novel/gn_ink_outline.gdshader")
	_outline_mat.set_shader_parameter("outline_color", Color(0.03, 0.028, 0.045, 1.0))
	_outline_mat.set_shader_parameter("outline_width", 0.018)

	_setup_sky3d_and_terrain3d()
	_build_street_and_sidewalks()
	_build_hero_architecture_and_props()
	_build_rain_curtain()

	_cam = Camera3D.new()
	_cam.name = "Camera3D"
	_cam.fov = 50.0
	_cam.near = 0.2
	_cam.far = 1600.0
	_cam.current = true
	add_child(_cam)

func _setup_sky3d_and_terrain3d() -> void:
	# 1. Sky3D Addon (Atmospheric sky + sun/moon directional lighting in Compatibility)
	if ResourceLoader.exists("res://addons/sky_3d/src/Sky3D.gd"):
		var sky_script = load("res://addons/sky_3d/src/Sky3D.gd")
		_sky3d = sky_script.new()
		_sky3d.name = "Sky3D"
		add_child(_sky3d)
		_world_env = _sky3d as WorldEnvironment
		_sky3d.set("game_time_enabled", false)
		_sky3d.set("editor_time_enabled", false)
		_sky3d.set("clouds_enabled", true)
		_sky3d.set("fog_enabled", false)
		if _world_env.environment != null:
			_world_env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
			_world_env.environment.fog_enabled = true
			_world_env.environment.glow_enabled = false
			if _world_env.environment.sky != null:
				_world_env.environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
				_world_env.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		_sun = _sky3d.get("sun") as DirectionalLight3D
		if _sun != null:
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_sun.directional_shadow_max_distance = 130.0
			_sun.directional_shadow_blend_splits = false
		var moon_l := _sky3d.get("moon") as DirectionalLight3D
		if moon_l != null:
			moon_l.shadow_enabled = false
	else:
		_world_env = WorldEnvironment.new()
		_world_env.environment = Environment.new()
		add_child(_world_env)
		_sun = DirectionalLight3D.new()
		_sun.shadow_enabled = true
		add_child(_sun)

	# 2. Terrain3D Addon (Registered for outside Oakland terrain & vegetation layer)
	if ClassDB.class_exists(&"Terrain3D"):
		_terrain3d = ClassDB.instantiate(&"Terrain3D")
		_terrain3d.name = "OaklandOutsideTerrain3D"
		_terrain3d.set("position", Vector3(0.0, -14.0, 0.0))
		_terrain3d.set("visible", false)
		add_child(_terrain3d)

	# 3. Warm Streetlamp & Storefront Spill OmniLights (shadowless for 60+ FPS iGPU)
	var light_defs := [
		[Vector3(-6.2, 3.2, -7.5), Color(1.0, 0.68, 0.30), 22.0],   # Storefront warm glow
		[Vector3(-6.8, 6.2, -16.0), Color(1.0, 0.72, 0.34), 28.0],  # Mid-block streetlamp
		[Vector3(7.2, 6.2, -4.0), Color(0.45, 0.78, 1.0), 26.0],    # Cool cyan corner lamp
		[Vector3(-6.5, 4.5, -32.0), Color(1.0, 0.42, 0.24), 26.0],  # Warm BAR neon bounce
	]
	for i in range(light_defs.size()):
		var ld: Array = light_defs[i]
		var o := OmniLight3D.new()
		o.name = "GN_StreetLight_%d" % i
		o.position = ld[0]
		o.light_color = ld[1]
		o.omni_range = ld[2]
		o.omni_attenuation = 1.3
		o.shadow_enabled = false
		add_child(o)
		_night_lights.append(o)

func _build_street_and_sidewalks() -> void:
	var ph := "res://assets/third_party/polyhaven/textures/"
	var tdir := "res://assets/textures/west_oakland/"
	var wet_sh: Shader = load("res://shaders/graphic_novel/gn_wet_pavement_comic.gdshader")

	_road_mat = ShaderMaterial.new()
	_road_mat.shader = wet_sh
	_road_mat.set_shader_parameter("albedo_tex", load(ph + "asphalt_road_albedo.jpg"))
	_road_mat.set_shader_parameter("normal_tex", load(ph + "asphalt_road_normal.jpg"))
	_road_mat.set_shader_parameter("puddle_scale", 0.14)

	_sidewalk_mat = ShaderMaterial.new()
	_sidewalk_mat.shader = wet_sh
	_sidewalk_mat.set_shader_parameter("albedo_tex", load(tdir + "west_sidewalk_albedo.png"))
	_sidewalk_mat.set_shader_parameter("normal_tex", load(ph + "sidewalk_concrete_normal.jpg"))
	_sidewalk_mat.set_shader_parameter("puddle_scale", 0.18)

	# Main Adeline St roadway (X = -7..+7m, Z = +20..-95m)
	_add_ground_plane("GN_AsphaltRoad", Vector3(0.0, 0.0, -36.0), Vector2(14.0, 120.0), _road_mat, Vector2(4.0, 26.0))
	# Raised concrete sidewalks left (X=-11.5) & right (X=+11.5)
	_add_box_solid("GN_SidewalkLeft", Vector3(-11.5, 0.08, -36.0), Vector3(9.0, 0.16, 120.0), _sidewalk_mat, false)
	_add_box_solid("GN_SidewalkRight", Vector3(11.5, 0.08, -36.0), Vector3(9.0, 0.16, 120.0), _sidewalk_mat, false)
	# Crisp ink-outlined curbs
	var curb_m := _make_cel_mat(Color(0.58, 0.56, 0.54), 0.78, 0.0, false)
	_add_box_solid("GN_CurbLeft", Vector3(-7.05, 0.09, -36.0), Vector3(0.24, 0.18, 120.0), curb_m, false)
	_add_box_solid("GN_CurbRight", Vector3(7.05, 0.09, -36.0), Vector3(0.24, 0.18, 120.0), curb_m, false)

	# Double yellow centerline + white crosswalk bars
	var yellow_m := _make_cel_mat(Color(0.92, 0.68, 0.14), 0.62, 0.0, false)
	var white_m := _make_cel_mat(Color(0.90, 0.90, 0.88), 0.68, 0.0, false)
	_add_box_solid("GN_CenterLineL", Vector3(-0.14, 0.012, -36.0), Vector3(0.11, 0.012, 110.0), yellow_m, false)
	_add_box_solid("GN_CenterLineR", Vector3(0.14, 0.012, -36.0), Vector3(0.11, 0.012, 110.0), yellow_m, false)
	for ci in range(7):
		var cx := -5.4 + float(ci) * 1.8
		_add_box_solid("GN_Crosswalk_%d" % ci, Vector3(cx, 0.014, -1.5), Vector3(0.75, 0.012, 3.2), white_m, false)

func _build_hero_architecture_and_props() -> void:
	# 1. THREE DISTINCT BLENDER GRAPHIC-NOVEL BUILDINGS along West Oakland Street!
	# Building 1: 3-Story Oakland Brick Corner Building + Detailed Recessed Storefront (left foreground)
	_spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_bldg_corner_storefront.glb", "GN_Bldg1_CornerStorefront", Vector3(-13.8, 0.16, -12.0), PI * 0.5, 1.0, true, true)
	# Building 2: Bay Area Coastal Blue-Slate Victorian Townhouse w/ 3D Bay Windows & Pitched Roof (left mid-block)
	_spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_bldg_victorian_townhouse.glb", "GN_Bldg2_VictorianTownhouse", Vector3(-14.0, 0.16, -24.5), PI * 0.5, 1.0, true, true)
	# Building 3: 4-Story Warm Stucco Apartments w/ Wrought-Iron Balconies & Rooftop Water Tower (left far-block)
	_spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_bldg_midrise_apartments.glb", "GN_Bldg3_MidriseApartments", Vector3(-14.2, 0.16, -38.5), PI * 0.5, 1.0, true, true)

	# Right-side street edge context wall + THE UNDERWORLD crown graffiti mural!
	_spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_bldg_victorian_townhouse.glb", "GN_RightContext_1", Vector3(14.5, 0.16, -28.0), -PI * 0.5, 0.92, true, true)
	_add_sign_quad("GN_Mural_Underworld", "res://assets/textures/west_oakland/underworld_mural_wall.png", Vector3(9.4, 2.35, -24.0), Vector2(6.4, 3.2), -PI * 0.35, false, 0.0)

	# Detailed Storefront Illuminated Signage (Vertical Red BAR + OAKLAND Neon + OAKLAND Pole Banner!)
	_add_sign_quad("GN_Neon_OAKLAND", "res://assets/textures/west_oakland/sign_oakland_neon.png", Vector3(-8.7, 4.35, -10.5), Vector2(3.4, 1.15), PI * 0.5, true, 1.65)
	_add_sign_quad("GN_Neon_BAR", "res://assets/textures/west_oakland/sign_bar_vertical.png", Vector3(-8.4, 6.2, -16.8), Vector2(0.85, 2.95), 0.0, true, 1.85)
	_add_sign_quad("GN_OaklandBanner", "res://assets/textures/west_oakland/oakland_street_banner.png", Vector3(6.4, 4.85, -3.5), Vector2(0.88, 1.82), 0.0, false, 0.0)

	# 2. ONE STYLIZED HERO VEHICLE (Black Street Coupe with crisp ink outline + glowing LED taillights!)
	var coupe := _spawn_gn_glb("res://assets/models/glb/vehicles/oakland_coupe_v2.glb", "GN_HeroCoupe", Vector3(2.8, 0.02, -9.5), PI, 1.0, true, true)
	if coupe != null:
		for ch in coupe.find_children("*", "", true, false):
			if ch.name in ["BodyMesh_LOD1", "CollisionHull"]:
				(ch as Node3D).visible = false

	# 3. ONE STYLIZED PLAYER CHARACTER (Natural relaxed stance — denim jacket, hoodie, cap, rigged Skeleton3D!)
	var player := _spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_player_v1.glb", "GN_HeroPlayer", Vector3(-7.8, 0.16, -4.2), deg_to_rad(15.0), 1.0, true, true)
	if player != null:
		for ap in player.find_children("*", "AnimationPlayer", true, false):
			var a := ap as AnimationPlayer
			if a.has_animation("Idle"):
				a.play("Idle")

	# 4. ONE STYLIZED PEDESTRIAN (Distinct rust bomber jacket + beanie, walking along sidewalk!)
	var ped := _spawn_gn_glb("res://assets/models/glb/graphic_novel/gn_pedestrian_v1.glb", "GN_Pedestrian_1", Vector3(-8.3, 0.16, -15.5), deg_to_rad(175.0), 1.0, true, true)
	if ped != null:
		for ap in ped.find_children("*", "AnimationPlayer", true, false):
			var a := ap as AnimationPlayer
			if a.has_animation("Walk"):
				a.play("Walk")

	# 5. STREET FURNITURE, TRAFFIC SIGNAL, DUMPSTER, TREES & HORIZON SKYLINE (All Graphic-Novel Shaded!)
	_spawn_gn_glb("res://assets/models/glb/props/oakland_traffic_signal_v2.glb", "GN_TrafficSignal", Vector3(7.4, 0.16, -3.5), PI, 1.0, true, true)
	_spawn_gn_glb("res://assets/models/glb/props/ph_fire_hydrant_opt.glb", "GN_FireHydrant", Vector3(-7.4, 0.16, -7.2), 0.2, 1.0, true, false)
	_spawn_gn_glb("res://assets/models/glb/props/ph_metal_trash_can_opt.glb", "GN_TrashCan", Vector3(-7.6, 0.16, -18.5), 0.5, 1.0, true, false)
	_spawn_gn_glb("res://assets/models/glb/props/ph_trashbag_opt.glb", "GN_TrashBag", Vector3(-7.9, 0.16, -19.2), 1.2, 1.15, true, false)
	_spawn_gn_glb("res://assets/models/glb/props/oakland_dumpster_v2.glb", "GN_Dumpster", Vector3(9.2, 0.16, -15.0), -PI * 0.5, 1.0, true, true)
	_spawn_gn_glb("res://assets/models/glb/props/ph_street_bench_opt.glb", "GN_Bench", Vector3(-8.4, 0.16, -24.0), PI * 0.5, 1.0, true, false)
	_spawn_gn_glb("res://assets/models/glb/props/ph_manhole_cover_opt.glb", "GN_Manhole", Vector3(-1.4, 0.02, -13.0), 0.1, 1.15, false, false)
	_spawn_gn_glb("res://assets/models/glb/props/ph_fire_escape_opt.glb", "GN_FireEscape", Vector3(-8.9, 0.16, -14.0), PI * 0.5, 0.92, true, true)
	_spawn_gn_glb("res://assets/models/glb/foliage/oakland_street_tree_v2.glb", "GN_StreetTree_1", Vector3(-7.6, 0.16, -20.5), 0.6, 1.05, true, true)
	_spawn_gn_glb("res://assets/models/glb/foliage/oakland_palm_hero_v2.glb", "GN_Palm_1", Vector3(8.5, 0.16, -19.5), 0.4, 1.0, true, false)
	_spawn_gn_glb("res://assets/models/glb/foliage/oakland_palm_hero_v2.glb", "GN_Palm_2", Vector3(8.8, 0.16, -34.0), 1.8, 1.05, true, false)

	# Distant Bay Area Horizon Skyline & Bay Bridge Silhouette (no ink outline at 320m)
	_spawn_gn_glb("res://assets/models/glb/architecture/oakland_horizon_skyline_v3.glb", "GN_HorizonSkyline", Vector3(-15.0, -4.0, -340.0), deg_to_rad(-8.0), 0.85, false, false)

func _build_rain_curtain() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 2026
	var count := 280
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new(); bm.size = Vector3(0.024, 1.55, 0.024)
	mm.mesh = bm; mm.instance_count = count
	var rb := Basis(Vector3.FORWARD, deg_to_rad(8.0))
	for i in range(count):
		var rx := rng.randf_range(-16.0, 16.0)
		var ry := rng.randf_range(0.5, 18.0)
		var rz := rng.randf_range(-48.0, 6.0)
		_rain_drops.append(Vector4(rx, ry, rz, 0.0))
		mm.set_instance_transform(i, Transform3D(rb, Vector3(rx, ry, rz)))
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.76, 0.88, 1.0, 0.36)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mm = MultiMeshInstance3D.new()
	_rain_mm.name = "GN_RainStreaks"
	_rain_mm.multimesh = mm
	_rain_mm.material_override = rm
	_rain_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mm.visible = false
	add_child(_rain_mm)

func _make_cel_mat(col: Color, rough: float, metal: float, use_outline: bool, emit_col: Color = Color(0, 0, 0), emit_e: float = 0.0, tex: Texture2D = null) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _cel_shader
	sm.set_shader_parameter("albedo_color", col)
	sm.set_shader_parameter("roughness_val", rough)
	sm.set_shader_parameter("metallic_val", metal)
	sm.set_shader_parameter("emission_color", Vector3(emit_col.r, emit_col.g, emit_col.b))
	sm.set_shader_parameter("emission_energy", emit_e)
	if tex != null:
		sm.set_shader_parameter("use_albedo_tex", true)
		sm.set_shader_parameter("albedo_tex", tex)
	if use_outline and emit_e < 0.8:
		sm.next_pass = _outline_mat
	_cel_mats.append(sm)
	return sm

func _spawn_gn_glb(path: String, node_name: String, pos: Vector3, yaw: float, scale_f: float, apply_outline: bool, cast_shadows: bool) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * scale_f

	# Convert every surface material to our Cinematic Graphic Novel Cel + Ink Outline shader!
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mesh := mi.mesh
			if mesh != null:
				for si in range(mesh.get_surface_count()):
					var orig := mi.get_active_material(si)
					if orig is StandardMaterial3D:
						var s3 := orig as StandardMaterial3D
						var emit_c := s3.emission if s3.emission_enabled else Color(0, 0, 0)
						var emit_e := s3.emission_energy_multiplier if s3.emission_enabled else 0.0
						var cm := _make_cel_mat(s3.albedo_color, s3.roughness, s3.metallic, apply_outline, emit_c, emit_e, s3.albedo_texture)
						mi.set_surface_override_material(si, cm)
		for c in n.get_children():
			stack.append(c)
	add_child(inst)
	return inst

func _add_ground_plane(node_name: String, pos: Vector3, sz: Vector2, mat: Material, uv_rep: Vector2) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := sz.x * 0.5; var hd := sz.y * 0.5
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(-hw, 0, -hd))
	st.set_normal(Vector3.UP); st.set_uv(Vector2(uv_rep.x, 0)); st.add_vertex(Vector3(hw, 0, -hd))
	st.set_normal(Vector3.UP); st.set_uv(Vector2(uv_rep.x, uv_rep.y)); st.add_vertex(Vector3(hw, 0, hd))
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(-hw, 0, -hd))
	st.set_normal(Vector3.UP); st.set_uv(Vector2(uv_rep.x, uv_rep.y)); st.add_vertex(Vector3(hw, 0, hd))
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0, uv_rep.y)); st.add_vertex(Vector3(-hw, 0, hd))
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name; mi.mesh = st.commit(); mi.material_override = mat
	mi.position = pos; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _add_box_solid(node_name: String, pos: Vector3, sz: Vector3, mat: Material, cast_shadows: bool) -> void:
	var bm := BoxMesh.new(); bm.size = sz
	var mi := MeshInstance3D.new()
	mi.name = node_name; mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _add_sign_quad(node_name: String, tex_path: String, pos: Vector3, sz: Vector2, yaw: float, emissive: bool, emit_e: float) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = 0.35
	if emissive:
		m.emission_enabled = true; m.emission = Color(0, 0, 0); m.emission_texture = tex
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD; m.emission_energy_multiplier = emit_e
	var qm := QuadMesh.new(); qm.size = sz
	var mi := MeshInstance3D.new()
	mi.name = node_name; mi.mesh = qm; mi.material_override = m
	mi.position = pos; mi.rotation.y = yaw; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func set_mood(mood: String) -> void:
	if not _built:
		_build_poc_scene()
	var env := _world_env.environment
	if mood == "rainy_night":
		# Deep Cinematic Graphic-Novel Rainy Noir (cool midnight indigo shadows + cyan/red neon reflections!)
		if _sky3d != null:
			_sky3d.set("current_time", 22.6)
			var sk = _sky3d.get("sky")
			if sk != null:
				sk.set("cumulus_visible", false); sk.set("cirrus_visible", true)
		env.ambient_light_color = Color(0.16, 0.22, 0.36)
		env.ambient_light_sky_contribution = 0.50
		env.ambient_light_energy = 0.72
		env.tonemap_exposure = 1.15
		env.fog_light_color = Color(0.09, 0.14, 0.24)
		env.fog_density = 0.0045
		if _sun != null:
			_sun.light_color = Color(0.50, 0.68, 0.96)
			_sun.light_energy = 0.55
		for cm in _cel_mats:
			cm.set_shader_parameter("shadow_tint", Vector3(0.08, 0.12, 0.24))
			cm.set_shader_parameter("rim_color", Vector3(0.32, 0.76, 1.0))
			cm.set_shader_parameter("rim_strength", 0.72)
		for pm in [_road_mat, _sidewalk_mat]:
			pm.set_shader_parameter("wetness", 1.0)
			pm.set_shader_parameter("puddle_coverage", 0.72)
			pm.set_shader_parameter("rain_intensity", 1.0)
			pm.set_shader_parameter("albedo_tint", Color(0.55, 0.60, 0.72, 1.0))
			pm.set_shader_parameter("sky_reflect_color", Vector3(0.20, 0.58, 0.98))
			pm.set_shader_parameter("neon_reflect_color", Vector3(1.0, 0.24, 0.36))
			pm.set_shader_parameter("reflection_boost", 1.35)
		for l in _night_lights:
			l.light_energy = 4.2
		_rain_active = true
		if _rain_mm != null: _rain_mm.visible = true
	else:
		# Dramatic Graphic-Novel California Golden Hour (fiery amber rim light + purple-indigo comic shadows!)
		if _sky3d != null:
			_sky3d.set("current_time", 16.85)
			var sk = _sky3d.get("sky")
			if sk != null:
				sk.set("cumulus_visible", false); sk.set("cirrus_visible", true)
		env.ambient_light_color = Color(0.58, 0.44, 0.46)
		env.ambient_light_sky_contribution = 0.68
		env.ambient_light_energy = 1.05
		env.tonemap_exposure = 1.08
		env.fog_light_color = Color(0.95, 0.58, 0.34)
		env.fog_density = 0.0022
		if _sun != null:
			_sun.light_color = Color(1.0, 0.72, 0.40)
			_sun.light_energy = 1.75
		for cm in _cel_mats:
			cm.set_shader_parameter("shadow_tint", Vector3(0.18, 0.14, 0.28))
			cm.set_shader_parameter("rim_color", Vector3(1.0, 0.68, 0.28))
			cm.set_shader_parameter("rim_strength", 0.62)
		for pm in [_road_mat, _sidewalk_mat]:
			pm.set_shader_parameter("wetness", 0.92)
			pm.set_shader_parameter("puddle_coverage", 0.62)
			pm.set_shader_parameter("rain_intensity", 0.0)
			pm.set_shader_parameter("albedo_tint", Color(0.90, 0.84, 0.82, 1.0))
			pm.set_shader_parameter("sky_reflect_color", Vector3(1.0, 0.58, 0.18))
			pm.set_shader_parameter("neon_reflect_color", Vector3(0.98, 0.26, 0.22))
			pm.set_shader_parameter("reflection_boost", 1.18)
		for l in _night_lights:
			l.light_energy = 1.15
		_rain_active = false
		if _rain_mm != null: _rain_mm.visible = false
