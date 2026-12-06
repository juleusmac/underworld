class_name WestOaklandQualitySample
extends Node3D
## THE UNDERWORLD — Visual-Quality Hero Sample Revision 2 (Isolated in quality_sample/)
## Modern, premium open-world crime RPG vertical-slice showcase:
##   - Dressed modern streetwear hero character in relaxed arms-down stance (ZERO A-pose)
##   - Sculpted modern American street sport-sedan with wheel arches, 5-spoke alloys,
##     dark reflective glass cabin, glowing LED headlights/taillights, metallic paint
##   - Shared GPU-compressed (.ctex) PolyHaven PBR material library (eliminates duplicate
##     2K uncompressed GLB texture uploads while preserving full normal/roughness fidelity)
##   - Enriched West Oakland street storytelling (red curb zone, storm drain, upright oak/iron
##     bench, ADELINE ST street sign, barbershop A-frame chalkboard, newspaper box, wall flyer)

@export_enum("golden_hour", "rainy_night", "daytime") var initial_mode: String = "golden_hour"

var _world_env: WorldEnvironment = null
var _sky_mat: ShaderMaterial = null
var _sun: DirectionalLight3D = null
var _asphalt_mat: ShaderMaterial = null
var _glass_mat: ShaderMaterial = null
var _shared_pbr: Dictionary = {}
var _street_lights: Array[OmniLight3D] = []
var _interior_lights: Array[OmniLight3D] = []
var _rain_mm: MultiMeshInstance3D = null
var _rain_active: bool = false
var _rain_t: float = 0.0
var current_mode: String = "golden_hour"

const INTERIOR_ORIGIN := Vector3(60.0, 0.0, 0.0)


func _ready() -> void:
	_build_shared_pbr_library()
	_setup_environment()
	_build_street_and_sidewalk()
	_spawn_hero_architecture()
	_spawn_urban_dressing_and_vehicles()
	_build_distant_city_silhouette()
	_build_market_interior_showcase()
	_setup_lighting_rig()
	_build_rain_system()
	set_lighting_mode(initial_mode)


func _process(delta: float) -> void:
	if _rain_active and _rain_mm != null:
		_rain_t += delta * 14.0
		_rain_mm.position.y = -fmod(_rain_t, 5.5)


func _make_pbr_std(albedo: String, normal: String = "", rough: String = "",
		tint: Color = Color.WHITE, uv_scale: Vector3 = Vector3.ONE,
		roughness_val: float = 0.82, metallic_val: float = 0.0, normal_sc: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = roughness_val
	m.metallic = metallic_val
	m.uv1_scale = uv_scale
	if albedo != "" and ResourceLoader.exists(albedo):
		m.albedo_texture = load(albedo)
	if normal != "" and ResourceLoader.exists(normal):
		m.normal_enabled = true
		m.normal_texture = load(normal)
		m.normal_scale = normal_sc
	if rough != "" and ResourceLoader.exists(rough):
		m.roughness_texture = load(rough)
	return m


func _build_shared_pbr_library() -> void:
	## Single deduplicated GPU-compressed (.ctex) PBR material table shared across all
	## architectural GLBs, sidewalk, curb, and interiors — eliminates duplicate 2K GLB embeds!
	var ph := "res://assets/third_party/polyhaven/textures/"
	_shared_pbr["QS_Brick_Terracotta"] = _make_pbr_std(
		ph + "red_brick_albedo.jpg", ph + "red_brick_normal.jpg", ph + "red_brick_rough.jpg",
		Color(0.84, 0.74, 0.68), Vector3.ONE, 0.84, 0.0, 1.05)
	_shared_pbr["QS_Brick_Weathered"] = _make_pbr_std(
		ph + "weathered_brick_alt_albedo.jpg", ph + "weathered_brick_alt_normal.jpg", "",
		Color(0.74, 0.66, 0.58), Vector3.ONE, 0.86, 0.0, 1.05)
	_shared_pbr["QS_Limestone_Trim"] = _make_pbr_std(
		ph + "concrete_panel_albedo.jpg", ph + "concrete_panel_normal.jpg", ph + "concrete_panel_rough.jpg",
		Color(0.80, 0.75, 0.68), Vector3.ONE, 0.82, 0.0, 0.65)
	_shared_pbr["QS_Concrete_Plinth"] = _make_pbr_std(
		ph + "concrete_panel_albedo.jpg", ph + "concrete_panel_normal.jpg", ph + "concrete_panel_rough.jpg",
		Color(0.46, 0.45, 0.44), Vector3.ONE, 0.88, 0.0, 0.75)
	_shared_pbr["QS_Metal_Charcoal"] = _make_pbr_std(
		ph + "metal_roof_trim_albedo.jpg", ph + "metal_roof_trim_normal.jpg", ph + "metal_roof_trim_rough.jpg",
		Color(0.24, 0.25, 0.27), Vector3.ONE, 0.45, 0.65, 0.55)
	_shared_pbr["QS_Wood_Door"] = _make_pbr_std(
		ph + "slate_siding_albedo.jpg", ph + "slate_siding_normal.jpg", "",
		Color(0.44, 0.29, 0.19), Vector3.ONE, 0.58, 0.0, 0.50)

	# Craftsman Duplex shared PBRs
	_shared_pbr["QS_Craftsman_SlateBlue"] = _make_pbr_std(
		ph + "slate_siding_albedo.jpg", ph + "slate_siding_normal.jpg", ph + "slate_siding_rough.jpg",
		Color(0.66, 0.82, 0.96), Vector3.ONE, 0.78, 0.0, 0.95)
	_shared_pbr["QS_Craftsman_CreamTrim"] = _make_pbr_std(
		ph + "stucco_warm_albedo.jpg", ph + "stucco_warm_normal.jpg", "",
		Color(0.88, 0.84, 0.76), Vector3.ONE, 0.68, 0.0, 0.35)
	_shared_pbr["QS_Craftsman_BrickPier"] = _shared_pbr["QS_Brick_Terracotta"]
	_shared_pbr["QS_Craftsman_Concrete"] = _shared_pbr["QS_Limestone_Trim"]
	_shared_pbr["QS_Craftsman_Shingles"] = _make_pbr_std(
		ph + "metal_roof_trim_albedo.jpg", ph + "metal_roof_trim_normal.jpg", "",
		Color(0.24, 0.23, 0.25), Vector3.ONE, 0.82, 0.0, 0.85)
	_shared_pbr["QS_Craftsman_WoodDoor"] = _shared_pbr["QS_Wood_Door"]

	# Market Interior shared PBRs
	_shared_pbr["QS_Int_Plaster"] = _make_pbr_std(
		ph + "clean_plaster_albedo.jpg", ph + "clean_plaster_normal.jpg", "",
		Color(0.84, 0.80, 0.72), Vector3.ONE, 0.84, 0.0, 0.45)
	_shared_pbr["QS_Int_Floor"] = _make_pbr_std(
		ph + "sidewalk_concrete_albedo.jpg", ph + "sidewalk_concrete_normal.jpg", ph + "sidewalk_concrete_rough.jpg",
		Color(0.46, 0.44, 0.41), Vector3.ONE, 0.42, 0.0, 0.40)
	_shared_pbr["QS_Int_Ceiling"] = _shared_pbr["QS_Limestone_Trim"]
	_shared_pbr["QS_Int_WoodCounter"] = _make_pbr_std(
		ph + "slate_siding_albedo.jpg", ph + "slate_siding_normal.jpg", "",
		Color(0.62, 0.43, 0.28), Vector3.ONE, 0.48, 0.0, 0.45)

	# Custom Fresnel Architectural Glass Shader (straight-on interior clarity + grazing sky reflection!)
	if ResourceLoader.exists("res://shaders/underworld_architectural_glass.gdshader"):
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = load("res://shaders/underworld_architectural_glass.gdshader")
		_shared_pbr["QS_Fresnel_Glass"] = _glass_mat


func _apply_shared_pbr_materials(root: Node3D) -> void:
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			if mat == null:
				continue
			var mname: String = mat.resource_name
			if _shared_pbr.has(mname):
				mi.set_surface_override_material(s, _shared_pbr[mname])


func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "QS_WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/underworld_cinematic_sky.gdshader")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.46, 0.62)
	env.ambient_light_sky_contribution = 0.42
	env.ambient_light_energy = 0.92

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.00
	env.tonemap_white = 6.0
	env.glow_enabled = false
	env.adjustment_enabled = false

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_aerial_perspective = 0.48
	env.fog_density = 0.0022

	_world_env.environment = env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "QS_Sun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 72.0
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.2
	add_child(_sun)


func _add_mesh_box(nm: String, pos: Vector3, sz: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_street_and_sidewalk() -> void:
	var ph := "res://assets/third_party/polyhaven/textures/"

	# 1. Asphalt roadway using Direction D wet-puddle pavement shader
	var road := MeshInstance3D.new()
	road.name = "QS_AsphaltRoad"
	var rplane := PlaneMesh.new()
	rplane.size = Vector2(96.0, 22.0)
	road.mesh = rplane
	road.position = Vector3(2.0, 0.0, 11.5)
	if ResourceLoader.exists("res://shaders/underworld_noir_pavement.gdshader"):
		_asphalt_mat = ShaderMaterial.new()
		_asphalt_mat.shader = load("res://shaders/underworld_noir_pavement.gdshader")
		_asphalt_mat.set_shader_parameter("albedo_tex", load(ph + "asphalt_road_albedo.jpg"))
		_asphalt_mat.set_shader_parameter("normal_tex", load(ph + "asphalt_road_normal.jpg"))
		_asphalt_mat.set_shader_parameter("rough_tex", load(ph + "asphalt_road_rough.jpg"))
		_asphalt_mat.set_shader_parameter("uv_scale", Vector2(24.0, 6.0))
		_asphalt_mat.set_shader_parameter("base_tint", Color(0.44, 0.45, 0.48))
		_asphalt_mat.set_shader_parameter("wetness", 0.52)
		road.material_override = _asphalt_mat
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)

	# 2. Worn double-yellow centerline + crosswalk stripes + red hydrant curb paint + storm drain grate
	var mat_yellow := StandardMaterial3D.new()
	mat_yellow.albedo_color = Color(0.76, 0.58, 0.18)
	mat_yellow.roughness = 0.82
	var mat_white_paint := StandardMaterial3D.new()
	mat_white_paint.albedo_color = Color(0.78, 0.76, 0.72)
	mat_white_paint.roughness = 0.84
	var mat_red_curb := StandardMaterial3D.new()
	mat_red_curb.albedo_color = Color(0.62, 0.14, 0.12)
	mat_red_curb.roughness = 0.78
	var mat_grate := StandardMaterial3D.new()
	mat_grate.albedo_color = Color(0.16, 0.17, 0.19)
	mat_grate.metallic = 0.72
	mat_grate.roughness = 0.48

	_add_mesh_box("Lane_Yellow1", Vector3(2.0, 0.012, 10.75), Vector3(84.0, 0.01, 0.12), mat_yellow, false)
	_add_mesh_box("Lane_Yellow2", Vector3(2.0, 0.012, 11.02), Vector3(84.0, 0.01, 0.12), mat_yellow, false)
	for i in range(6):
		var cz: float = 5.6 + float(i) * 1.65
		_add_mesh_box("Crosswalk_%d" % i, Vector3(-12.6, 0.013, cz), Vector3(2.8, 0.01, 0.58), mat_white_paint, false)

	# 3. Raised Concrete Sidewalk (y = 0.15m) + Beveled Concrete Curb + Red Hydrant Zone
	var mat_sidewalk := _make_pbr_std(
		ph + "sidewalk_concrete_albedo.jpg", ph + "sidewalk_concrete_normal.jpg", ph + "sidewalk_concrete_rough.jpg",
		Color(0.74, 0.72, 0.69), Vector3(14.0, 3.0, 1.0), 0.86)
	var mat_curb := _make_pbr_std(
		ph + "concrete_panel_albedo.jpg", ph + "concrete_panel_normal.jpg", ph + "concrete_panel_rough.jpg",
		Color(0.66, 0.65, 0.62), Vector3(16.0, 0.6, 1.0), 0.88)
	var mat_grass := _make_pbr_std(
		ph + "courtyard_grass_albedo.jpg", ph + "courtyard_grass_normal.jpg", ph + "courtyard_grass_rough.jpg",
		Color(0.54, 0.62, 0.44), Vector3(6.0, 6.0, 1.0), 0.92)

	_add_mesh_box("QS_SidewalkSlab", Vector3(2.0, 0.075, -5.9), Vector3(86.0, 0.15, 20.2), mat_sidewalk, false)
	_add_mesh_box("QS_CurbStone", Vector3(2.0, 0.09, 4.28), Vector3(86.0, 0.18, 0.24), mat_curb, true)
	# Red painted fire-hydrant no-parking curb strip & cast-iron storm drain grate
	_add_mesh_box("QS_RedCurbZone", Vector3(-9.5, 0.095, 4.30), Vector3(3.4, 0.185, 0.25), mat_red_curb, false)
	_add_mesh_box("QS_StormDrain", Vector3(-7.4, 0.012, 4.72), Vector3(0.92, 0.02, 0.52), mat_grate, false)
	_add_mesh_box("QS_OppSidewalk", Vector3(2.0, 0.075, 22.0), Vector3(86.0, 0.15, 8.0), mat_sidewalk, false)

	# Craftsman front lawn + concrete walkway aligned dead-center with steps (x = 17.55)
	_add_mesh_box("QS_CraftsmanLawn", Vector3(15.2, 0.165, -0.05), Vector3(9.8, 0.03, 3.1), mat_grass, false)
	_add_mesh_box("QS_CraftsmanWalk", Vector3(17.55, 0.178, 0.55), Vector3(1.85, 0.03, 3.6), mat_curb, false)

	# 4. Grounding Contact-AO Grime Strips along Curb Gutter, Foundations & Under Parked Sedan
	var mat_ao := StandardMaterial3D.new()
	mat_ao.albedo_color = Color(0.06, 0.06, 0.07, 0.52)
	mat_ao.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_ao.roughness = 0.92
	_add_mesh_box("AO_CurbGutter", Vector3(2.0, 0.008, 4.58), Vector3(86.0, 0.008, 0.42), mat_ao, false)
	_add_mesh_box("AO_CommBase", Vector3(-1.5, 0.158, -0.65), Vector3(15.6, 0.008, 0.46), mat_ao, false)
	_add_mesh_box("AO_HouseBase", Vector3(15.2, 0.158, -1.65), Vector3(10.0, 0.008, 0.46), mat_ao, false)
	_add_mesh_box("AO_UnderSedan", Vector3(5.4, 0.011, 5.85), Vector3(4.55, 0.006, 1.92), mat_ao, false)


func _spawn_glb(path: String, nm: String, pos: Vector3, rot_y: float = 0.0, scl: float = 1.0) -> Node3D:
	var inst: Node3D = null
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			inst = ps.instantiate() as Node3D
	if inst == null:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(abs_path, state) == OK:
				inst = doc.generate_scene(state) as Node3D
	if inst == null:
		push_warning("QS missing GLB: " + path)
		return null
	inst.name = nm
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * scl
	for child in inst.find_children("*", "MeshInstance3D", true, false):
		var cnm := child.name.to_lower()
		if "colonly" in cnm or cnm.ends_with("-col"):
			(child as MeshInstance3D).visible = false
	_apply_shared_pbr_materials(inst)
	add_child(inst)
	return inst


func _spawn_hero_architecture() -> void:
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_commercial_r3.glb",
		"QS_HeroCommercialRow_R3", Vector3(-1.5, 0.15, -5.9), PI, 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_craftsman_r3.glb",
		"QS_HeroCraftsmanDuplex_R3", Vector3(15.2, 0.15, -6.9), PI, 1.0)

	# Weathered West Oakland music flyer decal on the center stone pilaster for environmental storytelling
	var poster_path := ProjectSettings.globalize_path("res://assets/textures/quality_sample/qs_r2_poster.png")
	if FileAccess.file_exists(poster_path):
		var img := Image.load_from_file(poster_path)
		var tex := ImageTexture.create_from_image(img)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_texture = tex
		pmat.roughness = 0.85
		_add_mesh_box("QS_WallPoster", Vector3(-1.52, 1.72, -0.68), Vector3(0.32, 0.48, 0.015), pmat, false)


func _spawn_urban_dressing_and_vehicles() -> void:
	# 1. REVISION 2/3 SCULPTED MODERN STREET SEDANS parked along the curb
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_sedan_r2.glb",
		"QS_HeroSedan_R2", Vector3(5.4, 0.005, 5.85), deg_to_rad(90.0), 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_sedan_r2.glb",
		"QS_SecondSedan_R3", Vector3(-16.2, 0.005, 5.85), deg_to_rad(90.0), 1.0)

	# 2. REVISION 3 REAL ANATOMICAL MPFB2 STREETWEAR CHARACTERS (Hero + Neighborhood NPCs!)
	#    MPFB2 faces -Y in Blender -> +Z in Godot! So rot_y = deg_to_rad(22.0) faces naturally toward camera/street.
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_character_r3.glb",
		"QS_HeroCharacter_R3", Vector3(-3.3, 0.15, 1.85), deg_to_rad(20.0), 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_npc_oakland_r3.glb",
		"QS_NPC_Sidewalk_R3", Vector3(10.8, 0.15, 2.35), deg_to_rad(-42.0), 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_character_r2.glb",
		"QS_NPC_Bench_R3", Vector3(-0.2, 0.15, 2.65), PI + deg_to_rad(-28.0), 0.98)

	# 3. REVISION 2 CURATED WEST OAKLAND STREET FURNITURE & STORYTELLING PROPS
	_spawn_glb("res://assets/models/glb/quality_sample/qs_bench_r2.glb",
		"QS_Bench_R2", Vector3(1.2, 0.15, 3.25), 0.0, 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_street_sign_r2.glb",
		"QS_StreetSign_R2", Vector3(-10.1, 0.15, 3.65), PI, 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_chalkboard_r2.glb",
		"QS_Chalkboard_R2", Vector3(0.65, 0.15, 0.35), PI + deg_to_rad(-16.0), 1.0)
	_spawn_glb("res://assets/models/glb/quality_sample/qs_newsbox_r2.glb",
		"QS_Newsbox_R2", Vector3(-7.4, 0.15, 3.45), PI, 1.0)

	# 4. Existing validated Oakland streetlamps, corner hydrant, trash can, manhole, alley dressing & palms
	_spawn_glb("res://assets/models/glb/props/ph_street_lamp_opt.glb",
		"QS_StreetLamp_L", Vector3(-10.9, 0.15, 3.65), deg_to_rad(90.0), 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_street_lamp_opt.glb",
		"QS_StreetLamp_R", Vector3(9.4, 0.15, 3.65), deg_to_rad(90.0), 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_street_lamp_opt.glb",
		"QS_StreetLamp_FarR", Vector3(23.5, 0.15, 3.65), deg_to_rad(90.0), 1.0)

	_spawn_glb("res://assets/models/glb/props/ph_fire_hydrant_opt.glb",
		"QS_Hydrant", Vector3(-9.4, 0.15, 3.72), 0.0, 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_metal_trash_can_opt.glb",
		"QS_TrashCan", Vector3(-8.3, 0.15, 3.45), 0.0, 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_manhole_cover_opt.glb",
		"QS_Manhole", Vector3(-2.4, 0.012, 8.2), 0.0, 1.0)

	# Alley dressing between Commercial Row and Craftsman Duplex
	_spawn_glb("res://assets/models/glb/props/oakland_dumpster_v2.glb",
		"QS_AlleyDumpster", Vector3(7.45, 0.15, -4.6), deg_to_rad(88.0), 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_utility_box_opt.glb",
		"QS_AlleyUtilBox", Vector3(6.35, 0.15, -2.2), deg_to_rad(90.0), 1.0)
	_spawn_glb("res://assets/models/glb/props/ph_chainlink_fence_opt.glb",
		"QS_AlleyFence", Vector3(8.4, 0.15, -8.5), 0.0, 1.0)

	# Bay Area California Palms & yard shrubs
	_spawn_glb("res://assets/models/glb/foliage/oakland_palm_hero_v2.glb",
		"QS_Palm_L", Vector3(-13.8, 0.15, -2.4), 0.4, 1.0)
	_spawn_glb("res://assets/models/glb/foliage/oakland_palm_hero_v2.glb",
		"QS_Palm_R", Vector3(22.2, 0.15, 1.6), 2.1, 0.96)
	_spawn_glb("res://assets/models/glb/props/ph_shrub_opt.glb",
		"QS_Shrub_1", Vector3(13.2, 0.16, -0.35), 0.3, 0.92)
	_spawn_glb("res://assets/models/glb/props/ph_shrub_opt.glb",
		"QS_Shrub_2", Vector3(14.8, 0.16, -0.45), 1.8, 0.84)


func _build_distant_city_silhouette() -> void:
	var ph := "res://assets/third_party/polyhaven/textures/"
	var mat_bg_brick := _make_pbr_std(ph + "weathered_brick_alt_albedo.jpg", "", "",
		Color(0.42, 0.38, 0.36), Vector3(3.0, 2.0, 1.0), 0.90)
	var mat_bg_stucco := _make_pbr_std(ph + "stucco_warm_albedo.jpg", ph + "stucco_warm_normal.jpg", "",
		Color(0.50, 0.47, 0.44), Vector3(3.0, 2.0, 1.0), 0.90, 0.0, 0.5)
	var mat_bg_far := StandardMaterial3D.new()
	mat_bg_far.albedo_color = Color(0.28, 0.31, 0.38)
	mat_bg_far.roughness = 0.92
	var mat_bg_win := StandardMaterial3D.new()
	mat_bg_win.albedo_color = Color(0.14, 0.16, 0.20)
	mat_bg_win.roughness = 0.25

	_add_mesh_box("Bg_Left1", Vector3(-22.0, 5.2, -9.0), Vector3(13.0, 10.4, 11.0), mat_bg_brick, false)
	_add_mesh_box("Bg_Left2", Vector3(-36.0, 4.2, -12.0), Vector3(12.0, 8.4, 10.0), mat_bg_stucco, false)
	# Right neighboring apartment building with cornice & window bays (no bare flat brown box!)
	_add_mesh_box("Bg_Right1", Vector3(29.5, 4.6, -8.5), Vector3(12.0, 9.2, 11.0), mat_bg_stucco, false)
	_add_mesh_box("Bg_Right1_Cornice", Vector3(29.5, 9.25, -8.5), Vector3(12.4, 0.32, 11.4), _shared_pbr["QS_Limestone_Trim"], false)
	for row_y in [3.2, 6.4]:
		for wx in [25.8, 28.5, 31.2]:
			_add_mesh_box("BgR_Win_%.0f_%.0f" % [wx, row_y], Vector3(wx, row_y, -2.96), Vector3(1.2, 1.7, 0.08), mat_bg_win, false)

	var towers := [
		[Vector3(-34.0, 14.0, -58.0), Vector3(14.0, 28.0, 14.0)],
		[Vector3(-12.0, 18.0, -72.0), Vector3(16.0, 36.0, 16.0)],
		[Vector3(10.0, 15.0, -66.0), Vector3(14.0, 30.0, 14.0)],
		[Vector3(32.0, 21.0, -78.0), Vector3(18.0, 42.0, 16.0)],
		[Vector3(52.0, 12.0, -60.0), Vector3(14.0, 24.0, 14.0)],
	]
	for idx in range(towers.size()):
		var t: Array = towers[idx]
		_add_mesh_box("Skyline_%d" % idx, t[0] as Vector3, t[1] as Vector3, mat_bg_far, false)


func _build_market_interior_showcase() -> void:
	_spawn_glb("res://assets/models/glb/quality_sample/qs_hero_market_interior.glb",
		"QS_HeroMarketInterior", INTERIOR_ORIGIN, PI, 1.0)

	var lp1 := OmniLight3D.new()
	lp1.name = "QS_IntLight1"
	lp1.position = INTERIOR_ORIGIN + Vector3(-1.4, 2.95, 0.8)
	lp1.light_color = Color(1.0, 0.94, 0.84)
	lp1.light_energy = 1.75
	lp1.omni_range = 8.5
	lp1.shadow_enabled = false
	add_child(lp1)
	_interior_lights.append(lp1)

	var lp2 := OmniLight3D.new()
	lp2.name = "QS_IntLight2"
	lp2.position = INTERIOR_ORIGIN + Vector3(1.5, 2.95, -1.2)
	lp2.light_color = Color(0.92, 0.96, 1.0)
	lp2.light_energy = 1.65
	lp2.omni_range = 8.5
	lp2.shadow_enabled = false
	add_child(lp2)
	_interior_lights.append(lp2)


func _setup_lighting_rig() -> void:
	var specs := [
		["StreetLamp_L", Vector3(-10.9, 5.2, 4.4), Color(1.0, 0.74, 0.42), 18.0],
		["StreetLamp_R", Vector3(9.4, 5.2, 4.4), Color(1.0, 0.74, 0.42), 18.0],
		["Barber_Spill", Vector3(-5.2, 3.1, 0.4), Color(1.0, 0.76, 0.46), 11.0],
		["Market_Spill", Vector3(2.2, 3.1, 0.4), Color(1.0, 0.84, 0.58), 11.0],
		["Porch_Spill", Vector3(17.5, 2.7, -0.4), Color(1.0, 0.74, 0.40), 9.5],
		["Alley_Fill", Vector3(8.2, 4.2, -3.5), Color(0.76, 0.82, 0.96), 12.0],
	]
	for sp in specs:
		var ol := OmniLight3D.new()
		ol.name = "QS_Light_" + str(sp[0])
		ol.position = sp[1] as Vector3
		ol.light_color = sp[2] as Color
		ol.omni_range = float(sp[3])
		ol.omni_attenuation = 1.55
		ol.shadow_enabled = false
		add_child(ol)
		_street_lights.append(ol)


func _build_rain_system() -> void:
	_rain_mm = MultiMeshInstance3D.new()
	_rain_mm.name = "QS_RainStreaks"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 360
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.72)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.74, 0.84, 0.96, 0.26)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	quad.material = mat
	mm.mesh = quad
	var rng := RandomNumberGenerator.new()
	rng.seed = 1929
	for i in range(mm.instance_count):
		var p := Vector3(rng.randf_range(-16.0, 24.0), rng.randf_range(0.5, 14.0), rng.randf_range(-4.0, 14.0))
		var b := Basis().rotated(Vector3.FORWARD, deg_to_rad(8.0))
		mm.set_instance_transform(i, Transform3D(b, p))
	_rain_mm.multimesh = mm
	_rain_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mm.visible = false
	add_child(_rain_mm)


func set_lighting_mode(mode: String) -> void:
	current_mode = mode
	var env := _world_env.environment
	if env == null:
		return

	if mode == "rainy_night":
		_sun.rotation_degrees = Vector3(-34.0, 142.0, 0.0)
		_sun.light_color = Color(0.54, 0.72, 1.0)
		_sun.light_energy = 0.44

		_sky_mat.set_shader_parameter("zenith_color", Color(0.03, 0.06, 0.13))
		_sky_mat.set_shader_parameter("horizon_color", Color(0.11, 0.16, 0.26))
		_sky_mat.set_shader_parameter("sun_color", Color(0.45, 0.62, 0.88))
		_sky_mat.set_shader_parameter("cloud_lit_color", Color(0.24, 0.30, 0.44))
		_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.06, 0.08, 0.14))
		_sky_mat.set_shader_parameter("cloud_coverage", 0.56)
		_sky_mat.set_shader_parameter("sun_glow_strength", 0.35)
		_sky_mat.set_shader_parameter("night_stars", 0.65)

		env.ambient_light_color = Color(0.20, 0.26, 0.38)
		env.ambient_light_sky_contribution = 0.32
		env.ambient_light_energy = 0.82
		env.tonemap_exposure = 1.22
		env.fog_light_color = Color(0.09, 0.13, 0.21)
		env.fog_density = 0.0038

		if _asphalt_mat != null:
			_asphalt_mat.set_shader_parameter("wetness", 0.92)
			_asphalt_mat.set_shader_parameter("rain_intensity", 1.0)
			_asphalt_mat.set_shader_parameter("puddle_reflect_tint", Color(0.95, 0.62, 0.30))
		if _glass_mat != null:
			_glass_mat.set_shader_parameter("reflect_sky_top", Color(0.08, 0.14, 0.28))
			_glass_mat.set_shader_parameter("reflect_horizon", Color(0.75, 0.48, 0.24))
			_glass_mat.set_shader_parameter("reflection_strength", 0.95)
			_glass_mat.set_shader_parameter("base_alpha", 0.22)

		for i in range(_street_lights.size()):
			_street_lights[i].light_energy = 3.8 if i < 2 else (2.6 if i < 5 else 1.4)
		_rain_active = true
		if _rain_mm != null:
			_rain_mm.visible = true

	elif mode == "daytime":
		_sun.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
		_sun.light_color = Color(1.0, 0.96, 0.89)
		_sun.light_energy = 1.55

		_sky_mat.set_shader_parameter("zenith_color", Color(0.18, 0.42, 0.76))
		_sky_mat.set_shader_parameter("horizon_color", Color(0.68, 0.80, 0.92))
		_sky_mat.set_shader_parameter("sun_color", Color(1.0, 0.96, 0.86))
		_sky_mat.set_shader_parameter("cloud_lit_color", Color(0.98, 0.98, 0.99))
		_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.56, 0.64, 0.76))
		_sky_mat.set_shader_parameter("cloud_coverage", 0.42)
		_sky_mat.set_shader_parameter("sun_glow_strength", 0.85)
		_sky_mat.set_shader_parameter("night_stars", 0.0)

		env.ambient_light_color = Color(0.54, 0.64, 0.78)
		env.ambient_light_sky_contribution = 0.48
		env.ambient_light_energy = 0.94
		env.tonemap_exposure = 1.02
		env.fog_light_color = Color(0.66, 0.77, 0.88)
		env.fog_density = 0.0014

		if _asphalt_mat != null:
			_asphalt_mat.set_shader_parameter("wetness", 0.0)
			_asphalt_mat.set_shader_parameter("rain_intensity", 0.0)
			_asphalt_mat.set_shader_parameter("puddle_reflect_tint", Color(0.50, 0.62, 0.76))
		if _glass_mat != null:
			_glass_mat.set_shader_parameter("reflect_sky_top", Color(0.28, 0.54, 0.86))
			_glass_mat.set_shader_parameter("reflect_horizon", Color(0.78, 0.86, 0.94))
			_glass_mat.set_shader_parameter("reflection_strength", 1.25)
			_glass_mat.set_shader_parameter("base_alpha", 0.32)

		for ol in _street_lights:
			ol.light_energy = 0.0
		_rain_active = false
		if _rain_mm != null:
			_rain_mm.visible = false

	else:
		_sun.rotation_degrees = Vector3(-18.0, 38.0, 0.0)
		_sun.light_color = Color(1.0, 0.76, 0.48)
		_sun.light_energy = 1.48

		_sky_mat.set_shader_parameter("zenith_color", Color(0.15, 0.27, 0.48))
		_sky_mat.set_shader_parameter("horizon_color", Color(0.90, 0.56, 0.36))
		_sky_mat.set_shader_parameter("sun_color", Color(1.0, 0.82, 0.54))
		_sky_mat.set_shader_parameter("cloud_lit_color", Color(1.0, 0.78, 0.54))
		_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.32, 0.36, 0.52))
		_sky_mat.set_shader_parameter("cloud_coverage", 0.50)
		_sky_mat.set_shader_parameter("sun_glow_strength", 1.25)
		_sky_mat.set_shader_parameter("night_stars", 0.0)

		env.ambient_light_color = Color(0.42, 0.50, 0.68)
		env.ambient_light_sky_contribution = 0.42
		env.ambient_light_energy = 0.92
		env.tonemap_exposure = 1.00
		env.fog_light_color = Color(0.80, 0.58, 0.46)
		env.fog_density = 0.0020

		if _asphalt_mat != null:
			_asphalt_mat.set_shader_parameter("wetness", 0.48)
			_asphalt_mat.set_shader_parameter("rain_intensity", 0.0)
			_asphalt_mat.set_shader_parameter("puddle_reflect_tint", Color(0.98, 0.66, 0.36))
		if _glass_mat != null:
			_glass_mat.set_shader_parameter("reflect_sky_top", Color(0.24, 0.36, 0.58))
			_glass_mat.set_shader_parameter("reflect_horizon", Color(0.96, 0.64, 0.38))
			_glass_mat.set_shader_parameter("reflection_strength", 1.15)
			_glass_mat.set_shader_parameter("base_alpha", 0.24)

		for i in range(_street_lights.size()):
			_street_lights[i].light_energy = 1.25 if i < 2 else (1.45 if i < 5 else 0.55)
		_rain_active = false
		if _rain_mm != null:
			_rain_mm.visible = false
