extends SceneTree
## Deterministic scene, PBR material, and 3D architectural asset builder for
## THE UNDERWORLD — Phase 4 M3 Visual Quality Prototype ("Cinematic Urban Realism").
##
## Upgrades Block_0_0 (120m x 120m) from primitive graybox/1929 placeholders to contemporary
## Oakland urban architecture while keeping oakland_block_collision.tscn 100% pure physics
## and preserving all Phase 3 / Phase 4 M2 collision, seam, and test contracts.

const ROOT_DIR := "res://scenes/world/oakland"
const MODULES_DIR := "res://scenes/world/oakland/modules"
const MATS_DIR := "res://assets/materials/oakland"
const TEX_DIR := "res://assets/textures/oakland_m3"

var _mats: Dictionary = {}


func _init() -> void:
	call_deferred("_build_all")


func _ensure_dirs() -> void:
	for rel: String in [ROOT_DIR, MODULES_DIR, MATS_DIR, TEX_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(rel))


func _load_tex(filename: String) -> Texture2D:
	var path := "%s/%s" % [TEX_DIR, filename]
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(path)))


func _save_mat(
	key: String,
	albedo: Color,
	roughness: float = 0.85,
	metallic: float = 0.0,
	albedo_tex: String = "",
	normal_tex: String = "",
	rough_tex: String = "",
	emission_color: Color = Color.BLACK,
	emission_energy: float = 0.0,
	emission_tex: String = "",
	transparency_mode: BaseMaterial3D.Transparency = BaseMaterial3D.TRANSPARENCY_DISABLED,
	uv_scale: Vector3 = Vector3.ONE,
	cull_mode: BaseMaterial3D.CullMode = BaseMaterial3D.CULL_BACK,
	normal_scale: float = 1.0,
	alpha_scissor: float = 0.42
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = uv_scale
	m.cull_mode = cull_mode
	m.transparency = transparency_mode
	if transparency_mode == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		m.alpha_scissor_threshold = alpha_scissor
	if not albedo_tex.is_empty():
		m.albedo_texture = _load_tex(albedo_tex)
	if not normal_tex.is_empty():
		m.normal_enabled = true
		m.normal_scale = normal_scale
		m.normal_texture = _load_tex(normal_tex)
	if not rough_tex.is_empty():
		m.roughness_texture = _load_tex(rough_tex)
	if emission_energy > 0.0 or not emission_tex.is_empty():
		m.emission_enabled = emission_energy > 0.0
		m.emission = emission_color
		m.emission_energy_multiplier = emission_energy
		if not emission_tex.is_empty():
			m.emission_texture = _load_tex(emission_tex)
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	var path := "%s/%s.tres" % [MATS_DIR, key]
	ResourceSaver.save(m, path)
	var reloaded := load(path) as StandardMaterial3D
	_mats[key] = reloaded
	return reloaded


func _init_materials() -> void:
	# Roadways, concrete sidewalks, ADA tactile mats & infrastructure
	_save_mat("asphalt", Color(0.68, 0.72, 0.78), 0.90, 0.02, "asphalt_albedo.png", "asphalt_normal.png", "asphalt_roughness.png", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.15)
	_save_mat("alley_cobble", Color(0.58, 0.62, 0.68), 0.88, 0.02, "asphalt_albedo.png", "asphalt_normal.png", "asphalt_roughness.png", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.0)
	_save_mat("concrete_sidewalk", Color(0.78, 0.78, 0.76), 0.86, 0.0, "sidewalk_concrete_albedo.png", "sidewalk_concrete_normal.png", "sidewalk_concrete_roughness.png", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.05)
	_save_mat("concrete_curb", Color(0.92, 0.92, 0.90), 0.82, 0.0, "curb_concrete_albedo.png", "curb_concrete_normal.png")
	_save_mat("ada_tactile", Color(1.0, 1.0, 1.0), 0.68, 0.0, "ada_tactile_albedo.png", "ada_tactile_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.35)
	_save_mat("storm_drain", Color(0.92, 0.94, 0.96), 0.46, 0.72, "storm_drain_albedo.png", "storm_drain_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.45)
	_save_mat("manhole_cast_iron", Color(0.92, 0.93, 0.95), 0.50, 0.75, "manhole_albedo.png", "manhole_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.45, 0.45)
	_save_mat("road_arrow_straight", Color(0.92, 0.93, 0.94), 0.58, 0.0, "road_arrow_straight.png", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA)
	_save_mat("road_arrow_left", Color(0.92, 0.93, 0.94), 0.58, 0.0, "road_arrow_left.png", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA)
	_save_mat("road_arrow_straight_right", Color(0.92, 0.93, 0.94), 0.58, 0.0, "road_arrow_straight_right.png", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA)
	_save_mat("line_white", Color(0.88, 0.89, 0.88), 0.58, 0.0)
	_save_mat("line_gold", Color(0.86, 0.64, 0.16), 0.55, 0.04)
	_save_mat("curb_red", Color(0.64, 0.12, 0.10), 0.76, 0.0)
	_save_mat("curb_yellow", Color(0.78, 0.58, 0.10), 0.74, 0.0)

	# Architectural Masonry, Limestone, Metal & Roof Membranes (lean GPU samplers without redundant brick/metal rough maps)
	_save_mat("brick_warm", Color(0.98, 0.96, 0.94), 0.86, 0.0, "brick_oakland_red_albedo.png", "brick_oakland_red_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.25)
	_save_mat("brick_dark", Color(0.98, 0.98, 1.0), 0.84, 0.02, "brick_charcoal_albedo.png", "brick_charcoal_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.2)
	_save_mat("limestone", Color(0.98, 0.97, 0.94), 0.78, 0.0, "limestone_panel_albedo.png", "limestone_panel_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.1)
	_save_mat("charcoal_facade", Color(0.145, 0.155, 0.18), 0.58, 0.22)
	_save_mat("slate_siding", Color(0.24, 0.28, 0.34), 0.74, 0.08, "limestone_panel_albedo.png", "limestone_panel_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 0.45)
	_save_mat("metal_cladding", Color(0.96, 0.98, 1.0), 0.42, 0.65, "metal_cladding_albedo.png", "metal_cladding_normal.png", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ONE, BaseMaterial3D.CULL_BACK, 1.25)
	_save_mat("roof_tpo", Color(0.94, 0.95, 0.96), 0.90, 0.0, "roof_tpo_albedo.png", "roof_tpo_normal.png")
	_save_mat("trim_black", Color(0.085, 0.092, 0.105), 0.36, 0.74)
	_save_mat("wood_door", Color(0.36, 0.22, 0.13), 0.62, 0.02)
	_save_mat("chrome", Color(0.76, 0.79, 0.82), 0.22, 0.88)
	_save_mat("hvac_galvanized", Color(0.58, 0.61, 0.64), 0.40, 0.75)

	# Glazing, Interior Room Atlas, Lighting & Branding Accents (upper-floor single-pass sky-reflective panes avoid alpha overdraw!)
	_save_mat("glass_dark", Color(0.18, 0.26, 0.34, 0.38), 0.05, 0.32, "", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA)
	_save_mat("glass_balcony", Color(0.50, 0.68, 0.76, 0.28), 0.08, 0.24, "", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA, Vector3.ONE, BaseMaterial3D.CULL_DISABLED)
	_save_mat("interior_dark", Color(0.56, 0.64, 0.74), 0.10, 0.36, "window_interior_dark_albedo.png")
	_save_mat("window_warm", Color(0.68, 0.74, 0.82), 0.09, 0.32, "window_interior_lit_albedo.png", "", "", Color(1.0, 0.90, 0.70), 0.0, "window_interior_lit_emission.png")
	_save_mat("storefront_lit", Color(1.0, 0.96, 0.90), 0.65, 0.0, "window_interior_lit_albedo.png", "", "", Color(1.0, 0.84, 0.56), 0.22, "window_interior_lit_emission.png")
	_save_mat("lamp_bulb", Color(0.98, 0.95, 0.88), 0.18, 0.0, "", "", "", Color(1.0, 0.88, 0.66), 0.12)
	# Champagne-gold brushed bronze architectural accent (non-emissive metallic trim!)
	_save_mat("gold_accent", Color(0.68, 0.54, 0.24), 0.30, 0.82)
	# Restrained THE UNDERWORLD electric gold backlit branding signage
	_save_mat("gold_sign_emissive", Color(0.94, 0.72, 0.22), 0.28, 0.45, "", "", "", Color(0.96, 0.74, 0.22), 0.25)

	# Storefront Awning & Canvas Materials
	_save_mat("awning_burgundy", Color(0.28, 0.08, 0.10), 0.68, 0.10)
	_save_mat("awning_forest", Color(0.08, 0.18, 0.14), 0.68, 0.10)

	# Modern Vehicles, Street Furniture & Botanicals
	_save_mat("hydrant_red", Color(0.68, 0.14, 0.11), 0.38, 0.28)
	_save_mat("recycle_blue", Color(0.11, 0.34, 0.66), 0.42, 0.18)
	_save_mat("signal_yellow", Color(0.86, 0.66, 0.14), 0.40, 0.22)
	_save_mat("signal_green", Color(0.20, 0.92, 0.52), 0.20, 0.0, "", "", "", Color(0.18, 0.92, 0.50), 1.45)
	_save_mat("signal_red", Color(0.92, 0.18, 0.16), 0.20, 0.0, "", "", "", Color(0.94, 0.18, 0.14), 1.45)
	_save_mat("signal_amber", Color(0.96, 0.64, 0.14), 0.20, 0.0, "", "", "", Color(0.96, 0.62, 0.12), 1.25)
	_save_mat("car_navy", Color(0.09, 0.16, 0.28), 0.20, 0.68)
	_save_mat("car_maroon", Color(0.36, 0.07, 0.09), 0.20, 0.68)
	_save_mat("car_olive", Color(0.22, 0.26, 0.22), 0.24, 0.62)
	_save_mat("car_black", Color(0.055, 0.06, 0.072), 0.18, 0.72)
	_save_mat("car_glass", Color(0.06, 0.09, 0.12), 0.06, 0.35)
	_save_mat("car_rubber", Color(0.07, 0.075, 0.08), 0.82, 0.02)
	_save_mat("car_headlight_led", Color(0.95, 0.97, 1.0), 0.12, 0.10, "", "", "", Color(0.92, 0.96, 1.0), 0.35)
	_save_mat("car_taillight_red", Color(0.85, 0.09, 0.10), 0.15, 0.10, "", "", "", Color(0.92, 0.12, 0.12), 0.20)
	_save_mat("tree_bark", Color(0.94, 0.92, 0.88), 0.92, 0.0, "tree_bark_albedo.png", "tree_bark_normal.png")
	var leaf_mat := _save_mat("tree_foliage", Color(0.96, 0.99, 0.94), 0.72, 0.0, "tree_foliage_albedo.png", "", "", Color.BLACK, 0.0, "", BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, Vector3.ONE, BaseMaterial3D.CULL_DISABLED, 1.0, 0.42)
	leaf_mat.backlight_enabled = true
	leaf_mat.backlight = Color(0.32, 0.50, 0.22)
	ResourceSaver.save(leaf_mat, "%s/tree_foliage.tres" % MATS_DIR)


func _mat(key: String) -> StandardMaterial3D:
	return _mats[key] as StandardMaterial3D


# ==============================================================================
# Lightweight SurfaceTool Mesh Batcher (World-Scale UVs + Shared Material Slots)
# ==============================================================================
class _MeshBatcher:
	var _sts: Dictionary = {} # mat_key -> SurfaceTool
	var _mats_ref: Dictionary

	func _init(mats: Dictionary) -> void:
		_mats_ref = mats

	func _st(mat_key: String) -> SurfaceTool:
		if not _sts.has(mat_key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			if _mats_ref.has(mat_key):
				st.set_material(_mats_ref[mat_key] as StandardMaterial3D)
			_sts[mat_key] = st
		return _sts[mat_key] as SurfaceTool

	func add_quad(mat_key: String, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2, normal: Vector3) -> void:
		var st := _st(mat_key)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var pos := [p0, p1, p2, p3][idx] as Vector3
			var uv := [uv0, uv1, uv2, uv3][idx] as Vector2
			st.set_normal(normal)
			st.set_uv(uv)
			st.add_vertex(pos)

	func add_box(size: Vector3, center: Vector3, mat_key: String, uv_scale: float = 0.25, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		var hz := size.z * 0.5
		var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))

		# 6 faces defined in CCW order when viewed from outside (+normal): (v0, v1, v2, v3)
		var faces := [
			# +Z front
			[Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz), Vector3(0, 0, 1), size.x * uv_scale, size.y * uv_scale],
			# -Z back
			[Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(0, 0, -1), size.x * uv_scale, size.y * uv_scale],
			# +X right
			[Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(1, 0, 0), size.z * uv_scale, size.y * uv_scale],
			# -X left
			[Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(-1, 0, 0), size.z * uv_scale, size.y * uv_scale],
			# +Y top
			[Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3(0, 1, 0), size.x * uv_scale, size.z * uv_scale],
			# -Y bottom
			[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(0, -1, 0), size.x * uv_scale, size.z * uv_scale],
		]
		var st := _st(mat_key)
		for f: Array in faces:
			var n_world := (basis * (f[4] as Vector3)).normalized()
			var w_uv := float(f[5])
			var h_uv := float(f[6])
			var verts := [
				center + basis * (f[0] as Vector3),
				center + basis * (f[1] as Vector3),
				center + basis * (f[2] as Vector3),
				center + basis * (f[3] as Vector3),
			]
			var uvs := [Vector2(0.0, 0.0), Vector2(w_uv, 0.0), Vector2(w_uv, h_uv), Vector2(0.0, h_uv)]
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n_world)
				st.set_uv(uvs[idx] as Vector2)
				st.add_vertex(verts[idx] as Vector3)

	func add_extruded_poly(pts_xz: Array[Vector2], y_bottom: float, y_top: float, top_mat: String, side_mat: String, uv_scale: float = 0.25) -> void:
		var n := pts_xz.size()
		if n < 3:
			return
		# Ensure CW winding in XZ for upward +Y cap
		var cw := OaklandRoadGeometryMath.ensure_cw_xz(pts_xz)
		var st_top := _st(top_mat)
		for i: int in range(1, n - 1):
			for p: Vector2 in [cw[0], cw[i + 1], cw[i]]:
				st_top.set_normal(Vector3.UP)
				st_top.set_uv(p * uv_scale)
				st_top.add_vertex(Vector3(p.x, y_top, p.y))
		var st_side := _st(side_mat)
		var acc_u := 0.0
		var h := y_top - y_bottom
		for i: int in range(n):
			var a := cw[i]
			var b := cw[(i + 1) % n]
			var seg_len := a.distance_to(b)
			if seg_len < 1e-4:
				continue
			var edge := Vector3(b.x - a.x, 0.0, b.y - a.y)
			var out_n := Vector3(edge.z, 0.0, -edge.x).normalized()
			var t0 := Vector3(a.x, y_top, a.y)
			var t1 := Vector3(b.x, y_top, b.y)
			var b1 := Vector3(b.x, y_bottom, b.y)
			var b0 := Vector3(a.x, y_bottom, a.y)
			var u0 := acc_u * uv_scale
			var u1 := (acc_u + seg_len) * uv_scale
			var vh := h * uv_scale
			var qv := [t0, t1, b1, t0, b1, b0]
			var qu := [Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, vh), Vector2(u0, 0.0), Vector2(u1, vh), Vector2(u0, vh)]
			for k: int in range(6):
				st_side.set_normal(out_n)
				st_side.set_uv(qu[k] as Vector2)
				st_side.add_vertex(qv[k] as Vector3)
			acc_u += seg_len

	func add_cylinder(top_r: float, bot_r: float, height: float, center: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO, radial_segs: int = 10) -> void:
		var st := _st(mat_key)
		var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
		var hy := height * 0.5
		for i: int in range(radial_segs):
			var a0 := TAU * float(i) / float(radial_segs)
			var a1 := TAU * float(i + 1) / float(radial_segs)
			var c0 := cos(a0); var s0 := sin(a0)
			var c1 := cos(a1); var s1 := sin(a1)
			var t0 := center + basis * Vector3(c0 * top_r, hy, s0 * top_r)
			var t1 := center + basis * Vector3(c1 * top_r, hy, s1 * top_r)
			var b1 := center + basis * Vector3(c1 * bot_r, -hy, s1 * bot_r)
			var b0 := center + basis * Vector3(c0 * bot_r, -hy, s0 * bot_r)
			var n0 := (basis * Vector3(c0, 0.0, s0)).normalized()
			var n1 := (basis * Vector3(c1, 0.0, s1)).normalized()
			var u0 := float(i) / float(radial_segs)
			var u1 := float(i + 1) / float(radial_segs)
			for idx: int in [0, 1, 2, 0, 2, 3]:
				var vp := [t0, t1, b1, b0][idx] as Vector3
				var vn := [n0, n1, n1, n0][idx] as Vector3
				var vu := [Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)][idx] as Vector2
				st.set_normal(vn)
				st.set_uv(vu)
				st.add_vertex(vp)
			# Caps
			var cap_top_n := (basis * Vector3.UP).normalized()
			for tp: Vector3 in [center + basis * Vector3(0, hy, 0), t1, t0]:
				st.set_normal(cap_top_n)
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(tp)
			var cap_bot_n := (basis * Vector3.DOWN).normalized()
			for bp: Vector3 in [center + basis * Vector3(0, -hy, 0), b0, b1]:
				st.set_normal(cap_bot_n)
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(bp)

	func commit_to_mesh_instance(parent: Node3D, node_name: String, pos: Vector3 = Vector3.ZERO, cast_shadows: bool = true, vis_end_m: float = 0.0) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for k: Variant in _sts.keys():
			var st := _sts[k] as SurfaceTool
			st.commit(mesh)
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		mi.position = pos
		if not cast_shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end_m > 0.0:
			mi.visibility_range_end = vis_end_m
		parent.add_child(mi)
		return mi


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = scene_root
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, scene_root)


func _save_scene(scene_root: Node, path: String) -> void:
	_set_owner_recursive(scene_root, scene_root)
	var packed := PackedScene.new()
	var err := packed.pack(scene_root)
	if err != OK:
		printerr("Failed packing scene %s (err=%d)" % [path, err])
	else:
		ResourceSaver.save(packed, path)
	scene_root.free()


func _add_box_mesh(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(mat_key)
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cyl_mesh(parent: Node3D, node_name: String, top_r: float, bot_r: float, height: float, pos: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO, radial_segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = radial_segs
	cm.material = _mat(mat_key)
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_box_collider(body: StaticBody3D, node_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


# ==============================================================================
# Contemporary Oakland Modular Props & Vehicles (Section 2 & Section 3)
# ==============================================================================
func _loft_car_section(mb: _MeshBatcher, stations: Array, mat_key: String, include_caps: bool = true) -> void:
	## Lofts a smooth cross-section quad tube across [z, y_bot, y_top, hw_bot, hw_top] stations.
	var st := mb._st(mat_key)
	var m := stations.size()
	for i: int in range(m - 1):
		var a: Array = stations[i] as Array
		var b: Array = stations[i + 1] as Array
		var za := float(a[0]); var yba := float(a[1]); var yta := float(a[2]); var wba := float(a[3]); var wta := float(a[4])
		var zb := float(b[0]); var ybb := float(b[1]); var ytb := float(b[2]); var wbb := float(b[3]); var wtb := float(b[4])
		# 4 cross-section corners around Z-axis (TopLeft, TopRight, BotRight, BotLeft)
		var ring_a := [Vector3(-wta, yta, za), Vector3(wta, yta, za), Vector3(wba, yba, za), Vector3(-wba, yba, za)]
		var ring_b := [Vector3(-wtb, ytb, zb), Vector3(wtb, ytb, zb), Vector3(wbb, ybb, zb), Vector3(-wbb, ybb, zb)]
		for side: int in range(4):
			var sn := (side + 1) % 4
			var p0 := ring_a[side] as Vector3
			var p1 := ring_a[sn] as Vector3
			var p2 := ring_b[sn] as Vector3
			var p3 := ring_b[side] as Vector3
			var nrm := (p2 - p0).cross(p1 - p0).normalized()
			if nrm.length_squared() < 1e-6:
				nrm = Vector3.UP
			for qv: Vector3 in [p0, p1, p2, p0, p2, p3]:
				st.set_normal(nrm)
				st.set_uv(Vector2(qv.z * 0.25, qv.y * 0.25))
				st.add_vertex(qv)
	if include_caps and m >= 2:
		var s0: Array = stations[0] as Array
		var s1: Array = stations[m - 1] as Array
		var f_pts := [Vector3(-float(s1[4]), float(s1[2]), float(s1[0])), Vector3(float(s1[4]), float(s1[2]), float(s1[0])), Vector3(float(s1[3]), float(s1[1]), float(s1[0])), Vector3(-float(s1[3]), float(s1[1]), float(s1[0]))]
		for qv: Vector3 in [f_pts[0], f_pts[1], f_pts[2], f_pts[0], f_pts[2], f_pts[3]]:
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(Vector2(qv.x, qv.y))
			st.add_vertex(qv)
		var b_pts := [Vector3(float(s0[4]), float(s0[2]), float(s0[0])), Vector3(-float(s0[4]), float(s0[2]), float(s0[0])), Vector3(-float(s0[3]), float(s0[1]), float(s0[0])), Vector3(float(s0[3]), float(s0[1]), float(s0[0]))]
		for qv: Vector3 in [b_pts[0], b_pts[1], b_pts[2], b_pts[0], b_pts[2], b_pts[3]]:
			st.set_normal(Vector3(0, 0, -1))
			st.set_uv(Vector2(qv.x, qv.y))
			st.add_vertex(qv)


func _build_sculpted_vehicle_mesh(paint_key: String, is_suv: bool) -> ArrayMesh:
	var mb := _MeshBatcher.new(_mats)
	var deck_z := -2.22
	var hood_z := 2.24
	# Lower sculpted beltline chassis loft (nose -> hood -> belt -> trunk -> bumper)
	var lower_stations := [
		[-2.24, 0.28, 0.68, 0.80, 0.78],
		[-2.05, 0.24, 0.94, 0.88, 0.82],
		[-1.30, 0.24, 0.96, 0.91, 0.85],
		[ 0.95, 0.24, 0.88, 0.91, 0.85],
		[ 1.85, 0.24, 0.74, 0.88, 0.82],
		[ 2.24, 0.25, 0.50, 0.78, 0.74],
	]
	_loft_car_section(mb, lower_stations, paint_key, true)

	# Upper aerodynamic glass greenhouse loft
	if not is_suv:
		var cabin_sedan := [
			[-1.72, 0.92, 0.96, 0.76, 0.72],
			[-1.02, 0.90, 1.32, 0.78, 0.66],
			[-0.10, 0.88, 1.38, 0.80, 0.68],
			[ 0.55, 0.88, 1.32, 0.78, 0.66],
			[ 1.18, 0.84, 0.88, 0.78, 0.72],
		]
		_loft_car_section(mb, cabin_sedan, "car_glass", true)
		mb.add_box(Vector3(1.28, 0.05, 1.25), Vector3(0, 1.39, -0.25), paint_key, 0.3)
	else:
		var cabin_suv := [
			[-2.00, 0.94, 1.44, 0.78, 0.68],
			[-0.95, 0.92, 1.52, 0.81, 0.70],
			[ 0.52, 0.88, 1.48, 0.80, 0.69],
			[ 1.22, 0.84, 0.88, 0.80, 0.74],
		]
		_loft_car_section(mb, cabin_suv, "car_glass", true)
		mb.add_box(Vector3(1.36, 0.06, 1.95), Vector3(0, 1.53, -0.45), paint_key, 0.3)
		mb.add_box(Vector3(0.05, 0.05, 1.75), Vector3(-0.56, 1.58, -0.45), "chrome")
		mb.add_box(Vector3(0.05, 0.05, 1.75), Vector3(0.56, 1.58, -0.45), "chrome")

	# Dark rocker skirts, honeycomb intake grille, LED lightbars & mirrors
	mb.add_box(Vector3(1.80, 0.10, 4.46), Vector3(0, 0.22, 0.0), "car_rubber")
	mb.add_box(Vector3(1.22, 0.16, 0.08), Vector3(0, 0.38, hood_z), "trim_black")
	mb.add_box(Vector3(1.32, 0.16, 0.08), Vector3(0, 0.30, deck_z - 0.01), "trim_black")
	mb.add_box(Vector3(0.40, 0.18, 0.04), Vector3(0, 0.54, deck_z - 0.02), "line_white")
	mb.add_box(Vector3(0.36, 0.07, 0.08), Vector3(-0.58, 0.56, hood_z), "car_headlight_led")
	mb.add_box(Vector3(0.36, 0.07, 0.08), Vector3(0.58, 0.56, hood_z), "car_headlight_led")
	mb.add_box(Vector3(1.52, 0.06, 0.08), Vector3(0.0, 0.72, deck_z), "car_taillight_red")
	mb.add_box(Vector3(0.20, 0.11, 0.15), Vector3(-0.92, 0.94, 0.60), paint_key)
	mb.add_box(Vector3(0.20, 0.11, 0.15), Vector3(0.92, 0.94, 0.60), paint_key)

	for wx: float in [-0.84, 0.84]:
		for wz: float in [1.38, -1.38]:
			mb.add_cylinder(0.33, 0.33, 0.24, Vector3(wx, 0.33, wz), "car_rubber", Vector3(0, 0, 90), 14)
			mb.add_cylinder(0.22, 0.22, 0.25, Vector3(wx, 0.33, wz), "chrome", Vector3(0, 0, 90), 10)
			mb.add_cylinder(0.07, 0.07, 0.26, Vector3(wx, 0.33, wz), "trim_black", Vector3(0, 0, 90), 8)

	var mesh := ArrayMesh.new()
	for k: Variant in mb._sts.keys():
		(mb._sts[k] as SurfaceTool).commit(mesh)
	return mesh


func _build_modules() -> void:
	# 1. Contemporary Oakland LED Cobra-Head Streetlight (batched into 1 MeshInstance3D + OmniLight3D)
	var lamp := Node3D.new()
	lamp.name = "OaklandStreetlight"
	var mb_lamp := _MeshBatcher.new(_mats)
	mb_lamp.add_cylinder(0.22, 0.24, 0.14, Vector3(0, 0.07, 0), "trim_black", Vector3.ZERO, 8)
	mb_lamp.add_cylinder(0.065, 0.115, 5.4, Vector3(0, 2.75, 0), "trim_black", Vector3.ZERO, 10)
	mb_lamp.add_box(Vector3(0.10, 0.10, 1.35), Vector3(0, 5.38, 0.58), "trim_black", 0.5, Vector3(-10, 0, 0))
	mb_lamp.add_box(Vector3(0.36, 0.12, 0.72), Vector3(0, 5.52, 1.32), "trim_black")
	mb_lamp.add_box(Vector3(0.28, 0.04, 0.54), Vector3(0, 5.45, 1.34), "lamp_bulb")
	mb_lamp.commit_to_mesh_instance(lamp, "StreetlightMesh", Vector3.ZERO, true)
	var omni := OmniLight3D.new()
	omni.name = "WarmPoolLight"
	omni.position = Vector3(0, 4.95, 1.35)
	omni.light_color = Color(1.0, 0.78, 0.42)
	omni.light_energy = 4.2
	omni.omni_range = 19.0
	omni.omni_attenuation = 1.18
	omni.shadow_enabled = false
	omni.visible = false # Daytime default; toggled ON cleanly by OaklandBlockVisualController
	lamp.add_child(omni)
	_save_scene(lamp, "%s/oakland_streetlight.tscn" % MODULES_DIR)

	# 2. Contemporary Street Signpost ("1929 GAME ST" / "13TH ST" reflective blades)
	var sign_root := Node3D.new()
	sign_root.name = "OaklandStreetSign"
	var mb_sign := _MeshBatcher.new(_mats)
	mb_sign.add_cylinder(0.048, 0.065, 3.4, Vector3(0, 1.7, 0), "trim_black", Vector3.ZERO, 8)
	mb_sign.add_box(Vector3(1.18, 0.24, 0.045), Vector3(0, 3.16, 0), "awning_forest")
	mb_sign.add_box(Vector3(0.045, 0.24, 1.08), Vector3(0, 2.90, 0), "charcoal_facade")
	mb_sign.commit_to_mesh_instance(sign_root, "SignMesh", Vector3.ZERO, false, 95.0)
	for dir_mult: float in [1.0, -1.0]:
		var lbl := Label3D.new()
		lbl.name = "LabelMain_%s" % ("F" if dir_mult > 0 else "B")
		lbl.text = "1929 GAME ST"
		lbl.font_size = 32
		lbl.pixel_size = 0.004
		lbl.modulate = Color(0.95, 0.80, 0.34)
		lbl.position = Vector3(0, 3.16, 0.03 * dir_mult)
		if dir_mult < 0:
			lbl.rotation_degrees = Vector3(0, 180, 0)
		sign_root.add_child(lbl)

		var lbl_c := Label3D.new()
		lbl_c.name = "LabelCross_%s" % ("R" if dir_mult > 0 else "L")
		lbl_c.text = "13TH ST"
		lbl_c.font_size = 30
		lbl_c.pixel_size = 0.004
		lbl_c.modulate = Color(0.96, 0.97, 0.96)
		lbl_c.position = Vector3(0.03 * dir_mult, 2.90, 0)
		lbl_c.rotation_degrees = Vector3(0, 90.0 if dir_mult > 0 else -90.0, 0)
		sign_root.add_child(lbl_c)
	_save_scene(sign_root, "%s/oakland_street_sign.tscn" % MODULES_DIR)

	# 3. Contemporary Oakland Vehicles (Modern Sedans & EV Crossovers — 1 MeshInstance3D total per car!)
	for pair: Array in [
		["oakland_parked_sedan_navy", "car_navy", true],
		["oakland_parked_sedan_maroon", "car_maroon", false],
		["oakland_parked_sedan_olive", "car_olive", true],
		["oakland_parked_sedan_black", "car_black", false]
	]:
		var car := Node3D.new()
		car.name = String(pair[0])
		var body_mi := MeshInstance3D.new()
		body_mi.name = "SculptedBody"
		body_mi.mesh = _build_sculpted_vehicle_mesh(String(pair[1]), bool(pair[2]))
		car.add_child(body_mi)
		_save_scene(car, "%s/%s.tscn" % [MODULES_DIR, String(pair[0])])

	# 4. Modern Municipal Fire Hydrant (batched single MeshInstance3D)
	var hydrant := Node3D.new()
	hydrant.name = "OaklandHydrant"
	var mb_hyd := _MeshBatcher.new(_mats)
	mb_hyd.add_cylinder(0.19, 0.21, 0.10, Vector3(0, 0.05, 0), "hydrant_red", Vector3.ZERO, 8)
	mb_hyd.add_cylinder(0.13, 0.14, 0.56, Vector3(0, 0.38, 0), "hydrant_red", Vector3.ZERO, 10)
	mb_hyd.add_cylinder(0.09, 0.09, 0.36, Vector3(0, 0.50, 0.05), "chrome", Vector3(90, 0, 0), 8)
	mb_hyd.add_cylinder(0.065, 0.065, 0.42, Vector3(0, 0.52, 0), "chrome", Vector3(0, 0, 90), 8)
	mb_hyd.add_cylinder(0.09, 0.16, 0.14, Vector3(0, 0.72, 0), "hydrant_red", Vector3.ZERO, 8)
	mb_hyd.add_cylinder(0.04, 0.04, 0.08, Vector3(0, 0.82, 0), "chrome", Vector3.ZERO, 6)
	mb_hyd.commit_to_mesh_instance(hydrant, "HydrantMesh", Vector3.ZERO, false, 85.0)
	_save_scene(hydrant, "%s/oakland_hydrant.tscn" % MODULES_DIR)

	# 5. Modern Logistics Pallets & Utility Containers (batched single MeshInstance3D)
	var crates := Node3D.new()
	crates.name = "OaklandCrateCluster"
	var mb_cr := _MeshBatcher.new(_mats)
	mb_cr.add_box(Vector3(1.2, 0.14, 1.0), Vector3(-0.55, 0.07, 0.0), "wood_door")
	mb_cr.add_box(Vector3(1.1, 0.82, 0.92), Vector3(-0.55, 0.55, 0.0), "charcoal_facade")
	mb_cr.add_box(Vector3(1.12, 0.05, 0.94), Vector3(-0.55, 0.62, 0.0), "gold_accent")
	mb_cr.add_box(Vector3(1.0, 0.14, 0.95), Vector3(0.66, 0.07, 0.12), "wood_door", 0.3, Vector3(0, 12, 0))
	mb_cr.add_box(Vector3(0.92, 0.74, 0.88), Vector3(0.66, 0.51, 0.12), "slate_siding", 0.3, Vector3(0, 12, 0))
	mb_cr.commit_to_mesh_instance(crates, "CrateClusterMesh", Vector3.ZERO, false, 95.0)
	_save_scene(crates, "%s/oakland_crate_cluster.tscn" % MODULES_DIR)

	# 6. Contemporary Dual Trash & Recycling Bins (batched single MeshInstance3D)
	var trash_bin := Node3D.new()
	trash_bin.name = "OaklandTrashBin"
	var mb_bin := _MeshBatcher.new(_mats)
	mb_bin.add_box(Vector3(0.54, 0.94, 0.54), Vector3(-0.30, 0.47, 0), "trim_black")
	mb_bin.add_box(Vector3(0.56, 0.12, 0.56), Vector3(-0.30, 0.98, 0), "chrome")
	mb_bin.add_box(Vector3(0.54, 0.94, 0.54), Vector3(0.30, 0.47, 0), "recycle_blue")
	mb_bin.add_box(Vector3(0.56, 0.12, 0.56), Vector3(0.30, 0.98, 0), "chrome")
	mb_bin.commit_to_mesh_instance(trash_bin, "DualBinMesh", Vector3.ZERO, false, 90.0)
	_save_scene(trash_bin, "%s/oakland_trash_bin.tscn" % MODULES_DIR)

	# 7. Contemporary Contoured Steel & Cedar Bench (batched single MeshInstance3D)
	var bench := Node3D.new()
	bench.name = "OaklandBench"
	var mb_bch := _MeshBatcher.new(_mats)
	for slat_z: float in [-0.18, -0.05, 0.08, 0.21]:
		mb_bch.add_box(Vector3(2.15, 0.05, 0.10), Vector3(0, 0.44, slat_z), "wood_door")
	for back_y: float in [0.62, 0.76, 0.90]:
		mb_bch.add_box(Vector3(2.15, 0.10, 0.05), Vector3(0, back_y, -0.25), "wood_door", 0.3, Vector3(-10, 0, 0))
	for lx: float in [-0.96, 0.0, 0.96]:
		mb_bch.add_box(Vector3(0.08, 0.44, 0.52), Vector3(lx, 0.22, 0.0), "trim_black")
	for arm_x: float in [-1.02, 1.02]:
		mb_bch.add_box(Vector3(0.06, 0.06, 0.48), Vector3(arm_x, 0.64, -0.02), "trim_black")
	mb_bch.commit_to_mesh_instance(bench, "BenchMesh", Vector3.ZERO, false, 90.0)
	_save_scene(bench, "%s/oakland_bench.tscn" % MODULES_DIR)

	# 8. NEW M3 Module: Oakland Cantilevered Traffic Signal Assembly (batched single MeshInstance3D)
	var sig := Node3D.new()
	sig.name = "OaklandTrafficSignal"
	var mb_sig := _MeshBatcher.new(_mats)
	mb_sig.add_cylinder(0.20, 0.24, 0.35, Vector3(0, 0.175, 0), "trim_black", Vector3.ZERO, 8)
	mb_sig.add_cylinder(0.11, 0.16, 5.8, Vector3(0, 2.9, 0), "trim_black", Vector3.ZERO, 10)
	mb_sig.add_cylinder(0.06, 0.10, 6.2, Vector3(3.0, 5.45, 0), "trim_black", Vector3(0, 0, 90), 8)
	for head_x: float in [2.6, 5.2]:
		mb_sig.add_box(Vector3(0.38, 1.10, 0.28), Vector3(head_x, 5.05, 0.12), "trim_black")
		mb_sig.add_cylinder(0.10, 0.10, 0.08, Vector3(head_x, 5.38, 0.26), "signal_red", Vector3(90, 0, 0), 8)
		mb_sig.add_cylinder(0.10, 0.10, 0.08, Vector3(head_x, 5.05, 0.26), "signal_amber", Vector3(90, 0, 0), 8)
		mb_sig.add_cylinder(0.10, 0.10, 0.08, Vector3(head_x, 4.72, 0.26), "signal_green", Vector3(90, 0, 0), 8)
	mb_sig.add_box(Vector3(0.32, 0.36, 0.24), Vector3(0, 2.75, 0.22), "trim_black")
	mb_sig.add_box(Vector3(0.14, 0.24, 0.08), Vector3(0, 1.05, 0.16), "signal_yellow")
	mb_sig.commit_to_mesh_instance(sig, "TrafficSignalMesh", Vector3.ZERO, true)
	_save_scene(sig, "%s/oakland_traffic_signal.tscn" % MODULES_DIR)

	# 9. Upgraded M3 Module: Urban Street Tree (Flared Root Bark + Concrete Tree Well Curb + Layered Canopy)
	var tree := Node3D.new()
	tree.name = "OaklandStreetTree"
	var tmb := _MeshBatcher.new(_mats)
	# Concrete tree-pit border curb & recessed steel soil grate
	tmb.add_box(Vector3(1.86, 0.09, 1.86), Vector3(0, 0.045, 0), "concrete_curb")
	tmb.add_box(Vector3(1.50, 0.02, 1.50), Vector3(0, 0.025, 0), "trim_black")
	# Flared lower collar -> main trunk -> sculptural limb forks
	tmb.add_cylinder(0.20, 0.27, 0.65, Vector3(0, 0.32, 0), "tree_bark", Vector3.ZERO, 8)
	tmb.add_cylinder(0.14, 0.20, 2.35, Vector3(0, 1.65, 0), "tree_bark", Vector3.ZERO, 8)
	for br: Array in [
		[Vector3(20, 0, 24), 1.45],
		[Vector3(-18, 0, -25), 1.40],
		[Vector3(24, 0, -8), 1.35],
		[Vector3(-22, 0, 12), 1.38]
	]:
		var br_rot := br[0] as Vector3
		var br_len := float(br[1])
		var br_basis := Basis.from_euler(Vector3(deg_to_rad(br_rot.x), deg_to_rad(br_rot.y), deg_to_rad(br_rot.z)))
		tmb.add_cylinder(0.055, 0.085, br_len, Vector3(0, 2.45, 0) + br_basis * Vector3(0, br_len * 0.5, 0), "tree_bark", br_rot, 6)
	var canopy_centers := [
		[Vector3(0.0, 4.40, 0.0), 2.35],
		[Vector3(-1.02, 3.90, 0.68), 1.80],
		[Vector3(1.02, 4.00, -0.58), 1.82],
		[Vector3(0.50, 3.80, 0.90), 1.68],
		[Vector3(-0.58, 4.10, -0.88), 1.72],
		[Vector3(0.05, 5.25, 0.12), 1.55]
	]
	for cc: Array in canopy_centers:
		var cp := cc[0] as Vector3
		var sz := float(cc[1])
		var hs := sz * 0.5
		for yaw_deg: float in [0.0, 45.0, 90.0, 135.0]:
			var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
			var n_v := (b * Vector3.BACK).normalized()
			tmb.add_quad("tree_foliage", cp + b * Vector3(-hs, hs, 0), cp + b * Vector3(hs, hs, 0), cp + b * Vector3(hs, -hs, 0), cp + b * Vector3(-hs, -hs, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), n_v)
		var bh := Basis(Vector3.RIGHT, deg_to_rad(28.0))
		tmb.add_quad("tree_foliage", cp + bh * Vector3(-hs, 0, -hs), cp + bh * Vector3(hs, 0, -hs), cp + bh * Vector3(hs, 0, hs), cp + bh * Vector3(-hs, 0, hs), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)
	tmb.commit_to_mesh_instance(tree, "CanopyAndTrunkMesh", Vector3.ZERO, true)
	_save_scene(tree, "%s/oakland_street_tree.tscn" % MODULES_DIR)

	# 10. NEW M3 Module: Contemporary Glass & Aluminum AC Transit Bus Shelter (batched 1 MeshInstance3D)
	var shelter := Node3D.new()
	shelter.name = "OaklandBusShelter"
	var mb_sh := _MeshBatcher.new(_mats)
	for px: float in [-1.65, 0.0, 1.65]:
		mb_sh.add_box(Vector3(0.09, 2.48, 0.09), Vector3(px, 1.24, -0.68), "trim_black")
	mb_sh.add_box(Vector3(3.85, 0.14, 1.78), Vector3(0, 2.52, -0.05), "trim_black", 0.4, Vector3(3.0, 0, 0))
	mb_sh.add_box(Vector3(3.87, 0.05, 0.05), Vector3(0, 2.52, 0.84), "gold_sign_emissive")
	mb_sh.add_box(Vector3(3.25, 2.15, 0.04), Vector3(0, 1.25, -0.68), "glass_balcony")
	mb_sh.add_box(Vector3(0.04, 2.15, 1.15), Vector3(-1.68, 1.25, -0.10), "glass_balcony")
	mb_sh.add_box(Vector3(0.28, 2.25, 0.72), Vector3(1.68, 1.25, -0.25), "charcoal_facade")
	mb_sh.add_box(Vector3(0.30, 1.50, 0.56), Vector3(1.68, 1.32, -0.25), "storefront_lit")
	mb_sh.add_box(Vector3(2.20, 0.07, 0.44), Vector3(-0.25, 0.46, -0.36), "chrome")
	mb_sh.add_box(Vector3(0.08, 0.45, 0.40), Vector3(-1.15, 0.225, -0.36), "trim_black")
	mb_sh.add_box(Vector3(0.08, 0.45, 0.40), Vector3(0.65, 0.225, -0.36), "trim_black")
	mb_sh.commit_to_mesh_instance(shelter, "BusShelterMesh", Vector3.ZERO, true)
	_save_scene(shelter, "%s/oakland_bus_shelter.tscn" % MODULES_DIR)

	# 11. NEW M3 Module: Fiber/Power Utility Box & Protective Bollards (batched 1 MeshInstance3D)
	var util := Node3D.new()
	util.name = "OaklandUtilityBox"
	var mb_ut := _MeshBatcher.new(_mats)
	mb_ut.add_box(Vector3(1.36, 0.10, 0.96), Vector3(0, 0.05, 0), "concrete_curb")
	mb_ut.add_box(Vector3(1.12, 1.24, 0.72), Vector3(0, 0.72, 0), "slate_siding")
	mb_ut.add_box(Vector3(0.04, 1.05, 0.74), Vector3(0.0, 0.72, 0), "trim_black")
	mb_ut.add_cylinder(0.075, 0.075, 0.92, Vector3(-0.82, 0.46, 0.36), "signal_yellow", Vector3.ZERO, 8)
	mb_ut.add_cylinder(0.075, 0.075, 0.92, Vector3(0.82, 0.46, 0.36), "signal_yellow", Vector3.ZERO, 8)
	mb_ut.commit_to_mesh_instance(util, "UtilityBoxMesh", Vector3.ZERO, false, 95.0)
	_save_scene(util, "%s/oakland_utility_box.tscn" % MODULES_DIR)


# ==============================================================================
# Building Specs & 4-Sided Contemporary Oakland Architectural Mesh Builder
# ==============================================================================
func _build_buildings_spec() -> Array[Dictionary]:
	## Preserves exact M2 collider bounds while upgrading signage, facade styles, and finishes
	## to contemporary Bay Area urban realism (modern retail, offices, apartments, lofts).
	return [
		{
			"name": "BankCornerBuilding_NW",
			"pos": Vector3(-22.0, 0.18, -36.0),
			"size": Vector3(20.0, 14.0, 18.0),
			"body_mat": "limestone",
			"trim_mat": "charcoal_facade",
			"awning_mat": "trim_black",
			"sign_text": "OAKLAND TRUST FINANCIAL",
			"face_dir": "east",
			"secondary_dir": "north",
			"doors": 2,
			"floors": 3,
			"style": "corner_financial",
			"lit_windows": true
		},
		{
			"name": "HaberdasheryRow_NW",
			"pos": Vector3(-19.5, 0.18, -16.5),
			"size": Vector3(15.0, 10.5, 19.0),
			"body_mat": "brick_warm",
			"trim_mat": "trim_black",
			"awning_mat": "awning_burgundy",
			"sign_text": "TELEGRAPH ATELIER & ROASTERS",
			"face_dir": "east",
			"secondary_dir": "south",
			"doors": 2,
			"floors": 3,
			"style": "retail_loft",
			"lit_windows": true
		},
		{
			"name": "BrickAnnex_NW",
			"pos": Vector3(-39.5, 0.18, -24.0),
			"size": Vector3(12.0, 9.5, 22.0),
			"body_mat": "brick_dark",
			"trim_mat": "charcoal_facade",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"secondary_dir": "south",
			"doors": 1,
			"floors": 2,
			"style": "adaptive_brick",
			"lit_windows": false
		},
		{
			"name": "CopperKettleDiner_SW",
			"pos": Vector3(-19.5, 0.18, 15.5),
			"size": Vector3(15.0, 8.5, 18.0),
			"body_mat": "charcoal_facade",
			"trim_mat": "trim_black",
			"awning_mat": "awning_burgundy",
			"sign_text": "COPPER KETTLE BISTRO",
			"face_dir": "east",
			"secondary_dir": "north",
			"doors": 1,
			"floors": 2,
			"style": "hospitality_bistro",
			"lit_windows": true
		},
		{
			"name": "UndergroundSocialClub_SW",
			"pos": Vector3(-21.5, 0.18, 35.5),
			"size": Vector3(19.0, 12.0, 19.0),
			"body_mat": "charcoal_facade",
			"trim_mat": "trim_black",
			"awning_mat": "awning_forest",
			"sign_text": "THE UNDERWORLD",
			"face_dir": "east",
			"secondary_dir": "south",
			"doors": 2,
			"floors": 3,
			"style": "underworld_flagship",
			"lit_windows": true
		},
		{
			"name": "GarageWorkshop_SW",
			"pos": Vector3(-39.5, 0.18, 29.0),
			"size": Vector3(12.0, 7.5, 22.0),
			"body_mat": "metal_cladding",
			"trim_mat": "trim_black",
			"awning_mat": "",
			"sign_text": "BAYSIDE EV & MOBILITY",
			"face_dir": "west",
			"secondary_dir": "north",
			"doors": 2,
			"floors": 1,
			"style": "ev_garage",
			"lit_windows": false
		},
		{
			"name": "ApothecaryCorner_NE",
			"pos": Vector3(20.0, 0.18, -36.5),
			"size": Vector3(16.0, 11.5, 17.0),
			"body_mat": "brick_warm",
			"trim_mat": "limestone",
			"awning_mat": "awning_forest",
			"sign_text": "ADAMS MARKET & PHARMACY",
			"face_dir": "west",
			"secondary_dir": "north",
			"doors": 1,
			"floors": 3,
			"style": "retail_loft",
			"lit_windows": true
		},
		{
			"name": "BrownstoneWalkupA_NE",
			"pos": Vector3(19.0, 0.18, -16.5),
			"size": Vector3(14.0, 12.5, 19.0),
			"body_mat": "brick_dark",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"secondary_dir": "south",
			"doors": 2,
			"floors": 3,
			"residential": true,
			"style": "modern_residential",
			"lit_windows": true
		},
		{
			"name": "ApartmentCourtyardRear_NE",
			"pos": Vector3(39.0, 0.18, -26.0),
			"size": Vector3(13.0, 12.0, 32.0),
			"body_mat": "slate_siding",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "east",
			"secondary_dir": "north",
			"doors": 2,
			"floors": 3,
			"residential": true,
			"style": "modern_residential",
			"lit_windows": true
		},
		{
			"name": "ResidentialRowhouses_SE",
			"pos": Vector3(19.0, 0.18, 17.5),
			"size": Vector3(14.0, 11.5, 22.0),
			"body_mat": "brick_warm",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"secondary_dir": "north",
			"doors": 3,
			"floors": 3,
			"residential": true,
			"style": "modern_residential",
			"lit_windows": true
		},
		{
			"name": "FreightWarehouse_SE",
			"pos": Vector3(28.5, 0.18, 38.0),
			"size": Vector3(33.0, 10.0, 14.0),
			"body_mat": "brick_dark",
			"trim_mat": "charcoal_facade",
			"awning_mat": "",
			"sign_text": "WEST COAST ROASTERY & LOGISTICS",
			"face_dir": "south",
			"secondary_dir": "west",
			"doors": 2,
			"floors": 2,
			"style": "industrial_loft",
			"lit_windows": true
		}
	]


func _build_streetlights_spec() -> Array[Dictionary]:
	# Preserve clean intersection & boulevard rhythm along curbs (avoiding all test paths)
	return [
		{"pos": Vector3(-6.8, 0.18, -42.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-6.8, 0.18, -19.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-6.8, 0.18, 18.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-6.8, 0.18, 42.0), "rot": 90.0, "lit": false},
		{"pos": Vector3(6.8, 0.18, -42.0), "rot": -90.0, "lit": false},
		{"pos": Vector3(6.8, 0.18, -16.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(6.8, 0.18, 20.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(6.8, 0.18, 42.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(-48.5, 0.18, -48.5), "rot": 135.0, "lit": false},
		{"pos": Vector3(48.5, 0.18, -48.5), "rot": -135.0, "lit": false},
		{"pos": Vector3(-48.5, 0.18, 48.5), "rot": 45.0, "lit": false},
		{"pos": Vector3(48.5, 0.18, 48.5), "rot": -45.0, "lit": false}
	]


func _build_cars_spec() -> Array[Dictionary]:
	return [
		{"scene": "oakland_parked_sedan_black", "pos": Vector3(-4.5, 0.0, -24.0), "rot": 0.0},
		{"scene": "oakland_parked_sedan_maroon", "pos": Vector3(-4.5, 0.0, 26.0), "rot": 0.0},
		{"scene": "oakland_parked_sedan_navy", "pos": Vector3(4.5, 0.0, -14.0), "rot": 180.0},
		{"scene": "oakland_parked_sedan_olive", "pos": Vector3(4.5, 0.0, 32.0), "rot": 180.0},
		{"scene": "oakland_parked_sedan_navy", "pos": Vector3(-24.0, 0.0, 54.5), "rot": 90.0}
	]


func _build_props_spec() -> Array[Dictionary]:
	return [
		{"type": "sign", "pos": Vector3(-7.0, 0.18, -49.5), "rot": 0.0},
		{"type": "sign", "pos": Vector3(7.0, 0.18, 49.5), "rot": 180.0},
		{"type": "hydrant", "pos": Vector3(-7.0, 0.18, -11.0), "rot": 0.0},
		{"type": "hydrant", "pos": Vector3(7.0, 0.18, 12.0), "rot": 0.0},
		{"type": "bin", "pos": Vector3(-10.8, 0.18, 9.8), "rot": 90.0},
		{"type": "bin", "pos": Vector3(10.8, 0.18, -10.5), "rot": -90.0},
		{"type": "bench", "pos": Vector3(10.6, 0.18, -21.0), "rot": -90.0},
		{"type": "bench", "pos": Vector3(10.6, 0.18, 16.0), "rot": -90.0},
		{"type": "crates", "pos": Vector3(-31.5, 0.18, -8.5), "rot": 0.0},
		{"type": "crates", "pos": Vector3(31.5, 0.18, 28.0), "rot": 18.0},
		# Contemporary Oakland street furniture (avoiding (2..9,-8.0) and (8..12,-36.5) test lanes!)
		{"type": "signal", "pos": Vector3(-7.4, 0.18, -46.0), "rot": 0.0},
		{"type": "signal", "pos": Vector3(7.4, 0.18, 46.0), "rot": 180.0},
		{"type": "signal", "pos": Vector3(-7.4, 0.18, 6.2), "rot": 0.0},
		{"type": "signal", "pos": Vector3(7.4, 0.18, -5.8), "rot": 180.0},
		{"type": "shelter", "pos": Vector3(8.2, 0.18, 25.5), "rot": -90.0},
		{"type": "utility", "pos": Vector3(-10.5, 0.18, -49.5), "rot": 0.0},
		{"type": "utility", "pos": Vector3(45.5, 0.18, 49.0), "rot": 180.0},
		{"type": "tree", "pos": Vector3(-7.8, 0.18, -31.0), "rot": 15.0},
		{"type": "tree", "pos": Vector3(-7.8, 0.18, -13.5), "rot": 75.0},
		{"type": "tree", "pos": Vector3(-7.8, 0.18, 13.0), "rot": 120.0},
		{"type": "tree", "pos": Vector3(-7.8, 0.18, 30.0), "rot": 210.0},
		{"type": "tree", "pos": Vector3(7.8, 0.18, -26.5), "rot": 45.0},
		{"type": "tree", "pos": Vector3(7.8, 0.18, 33.5), "rot": 165.0},
		{"type": "tree", "pos": Vector3(-28.0, 0.18, -51.0), "rot": 90.0},
		{"type": "tree", "pos": Vector3(28.0, 0.18, 51.0), "rot": 35.0}
	]


func _sidewalk_quadrants() -> Array[Dictionary]:
	return [
		{"name": "NW_Sidewalk", "pos": Vector3(-29.5, 0.09, -28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "SW_Sidewalk", "pos": Vector3(-29.5, 0.09, 28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "NE_Sidewalk", "pos": Vector3(29.5, 0.09, -28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "SE_Sidewalk", "pos": Vector3(29.5, 0.09, 28.5), "size": Vector3(47.0, 0.18, 49.0)}
	]


# ==============================================================================
# Pure Headless Collision Shell (Unvisualized & Physics-Invariant)
# ==============================================================================
func _build_collision_scene(buildings: Array[Dictionary], lamps: Array[Dictionary], cars: Array[Dictionary], props: Array[Dictionary]) -> void:
	var col_root := Node3D.new()
	col_root.name = "OaklandBlockCollisionShell"

	var ground := StaticBody3D.new()
	ground.name = "GroundAndStreets"
	_add_box_collider(ground, "MainRoadFoundation", Vector3(120.0, 1.0, 120.0), Vector3(0.0, -0.5, 0.0))
	for sw: Dictionary in _sidewalk_quadrants():
		_add_box_collider(ground, String(sw["name"]), sw["size"], sw["pos"])
	col_root.add_child(ground)

	var b_body := StaticBody3D.new()
	b_body.name = "BuildingSolids"
	for b: Dictionary in buildings:
		var sz: Vector3 = b["size"]
		var base_pos: Vector3 = b["pos"]
		_add_box_collider(b_body, String(b["name"]), sz, base_pos + Vector3(0, sz.y * 0.5, 0))
		if bool(b.get("residential", false)):
			var sign_x := -1.0 if String(b["face_dir"]) == "west" else 1.0
			_add_box_collider(b_body, String(b["name"]) + "_Stoop", Vector3(1.6, 0.45, sz.z * 0.55), base_pos + Vector3(sign_x * (sz.x * 0.5 + 0.8), 0.225, 0.0))
	col_root.add_child(b_body)

	var props_body := StaticBody3D.new()
	props_body.name = "PropsAndVehiclesCollision"
	var idx := 0
	for l: Dictionary in lamps:
		idx += 1
		var lp: Vector3 = l["pos"]
		_add_box_collider(props_body, "Lamp_%d" % idx, Vector3(0.45, 5.2, 0.45), lp + Vector3(0, 2.6, 0))
	idx = 0
	for c: Dictionary in cars:
		idx += 1
		var cp: Vector3 = c["pos"]
		_add_box_collider(props_body, "Car_%d" % idx, Vector3(1.90, 1.48, 4.55), cp + Vector3(0, 0.74, 0), Vector3(0, float(c["rot"]), 0))
	idx = 0
	for p: Dictionary in props:
		idx += 1
		var pp: Vector3 = p["pos"]
		var pt := String(p["type"])
		match pt:
			"sign":
				_add_box_collider(props_body, "Sign_%d" % idx, Vector3(0.28, 3.2, 0.28), pp + Vector3(0, 1.6, 0))
			"hydrant":
				_add_box_collider(props_body, "Hydrant_%d" % idx, Vector3(0.42, 0.85, 0.42), pp + Vector3(0, 0.425, 0))
			"bin":
				_add_box_collider(props_body, "Bin_%d" % idx, Vector3(1.18, 1.0, 0.62), pp + Vector3(0, 0.50, 0), Vector3(0, float(p["rot"]), 0))
			"bench":
				_add_box_collider(props_body, "Bench_%d" % idx, Vector3(2.20, 0.92, 0.65), pp + Vector3(0, 0.46, 0), Vector3(0, float(p["rot"]), 0))
			"crates":
				_add_box_collider(props_body, "Crates_%d" % idx, Vector3(2.35, 1.2, 1.30), pp + Vector3(0, 0.60, 0), Vector3(0, float(p["rot"]), 0))
			"signal":
				_add_box_collider(props_body, "Signal_%d" % idx, Vector3(0.45, 5.8, 0.45), pp + Vector3(0, 2.9, 0))
			"tree":
				_add_box_collider(props_body, "TreeTrunk_%d" % idx, Vector3(0.45, 3.0, 0.45), pp + Vector3(0, 1.5, 0))
			"shelter":
				_add_box_collider(props_body, "BusShelter_%d" % idx, Vector3(3.8, 2.5, 1.5), pp + Vector3(0, 1.25, -0.05), Vector3(0, float(p["rot"]), 0))
			"utility":
				_add_box_collider(props_body, "UtilityBox_%d" % idx, Vector3(1.36, 1.35, 0.96), pp + Vector3(0, 0.675, 0), Vector3(0, float(p["rot"]), 0))
	col_root.add_child(props_body)

	var bounds := StaticBody3D.new()
	bounds.name = "WorldBoundaryWalls"
	_add_box_collider(bounds, "NorthWall", Vector3(122.0, 12.0, 1.0), Vector3(0, 5.5, -60.5))
	_add_box_collider(bounds, "SouthWall", Vector3(122.0, 12.0, 1.0), Vector3(0, 5.5, 60.5))
	_add_box_collider(bounds, "WestWall", Vector3(1.0, 12.0, 122.0), Vector3(-60.5, 5.5, 0))
	_add_box_collider(bounds, "EastWall", Vector3(1.0, 12.0, 122.0), Vector3(60.5, 5.5, 0))
	col_root.add_child(bounds)

	_save_scene(col_root, "%s/oakland_block_collision.tscn" % ROOT_DIR)


# ==============================================================================
# Curved Corner Sidewalks, Roadway Surfaces, Curbs, Drains, Markings & ADA Ramps
# ==============================================================================
func _make_rounded_rect_xz(x0: float, x1: float, z0: float, z1: float, radius: float, segs: int = 5) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	# Corners in CW order in XZ (where +X right, +Z down -> CW on screen!)
	var r := radius
	# 1. Top-Left (x0, z0)
	for i: int in range(segs + 1):
		var a := PI + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x0 + r + cos(a) * r, z0 + r + sin(a) * r))
	# 2. Top-Right (x1, z0)
	for i: int in range(segs + 1):
		var a := -PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x1 - r + cos(a) * r, z0 + r + sin(a) * r))
	# 3. Bottom-Right (x1, z1)
	for i: int in range(segs + 1):
		var a := 0.0 + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x1 - r + cos(a) * r, z1 - r + sin(a) * r))
	# 4. Bottom-Left (x0, z1)
	for i: int in range(segs + 1):
		var a := PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x0 + r + cos(a) * r, z1 - r + sin(a) * r))
	return pts


func _build_streets_and_sidewalks(parent: Node3D) -> void:
	# Partition road & sidewalk meshes into 4 quadrant patches + central corridor so
	# gl_compatibility's 8-OmniLight3D-per-mesh cap never drops streetlamp pools at night!
	var mb_markings := _MeshBatcher.new(_mats)

	# 1. Partition Asphalt into 4 Quadrant Tiles (60m x 60m -> cuts 12 draw calls vs 4x4 while respecting gl_compatibility's 8-OmniLight cap!)
	for qx: int in range(2):
		for qz: int in range(2):
			var mb_tile := _MeshBatcher.new(_mats)
			var cx := -30.0 + float(qx) * 60.0
			var cz := -30.0 + float(qz) * 60.0
			mb_tile.add_box(Vector3(60.0, 0.20, 60.0), Vector3(cx, -0.10, cz), "asphalt", 0.095)
			mb_tile.commit_to_mesh_instance(parent, "AsphaltTile_%d_%d" % [qx, qz], Vector3.ZERO, false)

	# Slightly darker resurfaced East-West Canal/13th St cross-corridor apron
	mb_markings.add_box(Vector3(46.0, 0.008, 7.6), Vector3(-29.5, 0.001, 0.0), "alley_cobble", 0.14)
	mb_markings.add_box(Vector3(46.0, 0.008, 7.6), Vector3(29.5, 0.001, 0.0), "alley_cobble", 0.14)

	# 2. Four Separate Radiused Concrete Sidewalk Quadrants + ADA Flush Curb Ramps
	var quad_defs := [
		["NW", -53.0, -6.0, -53.0, -4.0, -1.0],
		["SW", -53.0, -6.0,  4.0, 53.0, -1.0],
		["NE",   6.0, 53.0, -53.0, -4.0,  1.0],
		["SE",   6.0, 53.0,  4.0, 53.0,  1.0],
	]
	for qd: Array in quad_defs:
		var q_name := String(qd[0])
		var x0 := float(qd[1])
		var x1 := float(qd[2])
		var z0 := float(qd[3])
		var z1 := float(qd[4])
		var sx := float(qd[5])
		var mb_sw := _MeshBatcher.new(_mats)
		var gutter_pts := _make_rounded_rect_xz(x0 - 0.45, x1 + 0.45, z0 - 0.45, z1 + 0.45, 2.85, 5)
		mb_sw.add_extruded_poly(gutter_pts, -0.02, 0.006, "concrete_curb", "concrete_curb", 0.35)
		var sw_pts := _make_rounded_rect_xz(x0, x1, z0, z1, 2.40, 5)
		mb_sw.add_extruded_poly(sw_pts, 0.0, 0.18, "concrete_sidewalk", "concrete_curb", 0.25)

		# Flush recessed ADA tactile warning pads & beveled curb transition apron (strictly inside |x|>=6.0!)
		var ramp_zs: Array = [-7.8, -48.2] if z0 < 0.0 else [7.8, 48.2]
		for rz: float in ramp_zs:
			var curb_x := sx * 6.0
			mb_sw.add_box(Vector3(0.40, 0.04, 2.3), Vector3(curb_x - sx * 0.14, 0.03, rz), "concrete_curb", 0.5, Vector3(0, 0, -sx * 12.0))
			mb_sw.add_box(Vector3(0.64, 0.015, 2.2), Vector3(curb_x + sx * 0.48, 0.184, rz), "ada_tactile", 0.90)

		mb_sw.commit_to_mesh_instance(parent, "SidewalkQuad_%s" % q_name, Vector3.ZERO, false)

	# 4. Double Restrained Amber Centerline + Dashed Lane Lines + Stop Bars + Crosswalks
	for z_seg: float in [-37.0, -27.0, -17.0, 17.0, 27.0, 37.0]:
		mb_markings.add_box(Vector3(0.11, 0.012, 8.2), Vector3(-0.12, 0.006, z_seg), "line_gold")
		mb_markings.add_box(Vector3(0.11, 0.012, 8.2), Vector3(0.12, 0.006, z_seg), "line_gold")
	# Dashed white lane lines (Northbound x=+2.8, Southbound x=-2.8)
	for lz: float in [-39.0, -31.0, -23.0, -15.0, 15.0, 23.0, 31.0, 39.0]:
		mb_markings.add_box(Vector3(0.10, 0.012, 2.8), Vector3(-2.7, 0.006, lz), "line_white")
		mb_markings.add_box(Vector3(0.10, 0.012, 2.8), Vector3(2.7, 0.006, lz), "line_white")
	# Stop bars before intersections
	for sb: Array in [
		[Vector3(-2.7, 0.007, -11.2), Vector3(5.2, 0.012, 0.42)],
		[Vector3(2.7, 0.007, 11.2), Vector3(5.2, 0.012, 0.42)],
		[Vector3(-2.7, 0.007, -45.2), Vector3(5.2, 0.012, 0.42)],
		[Vector3(2.7, 0.007, 45.2), Vector3(5.2, 0.012, 0.42)],
	]:
		mb_markings.add_box(sb[1] as Vector3, sb[0] as Vector3, "line_white")

	# Continental Zebra Crosswalks (N/S Broadway + Central E/W 13th St)
	for cw_z: float in [-48.2, -7.8, 7.8, 48.2]:
		for cx: float in [-4.5, -2.7, -0.9, 0.9, 2.7, 4.5]:
			mb_markings.add_box(Vector3(0.68, 0.012, 3.0), Vector3(cx, 0.007, cw_z), "line_white")
	for cw_x: float in [-8.6, 8.6]:
		for cz: float in [-2.8, -1.4, 0.0, 1.4, 2.8]:
			mb_markings.add_box(Vector3(2.5, 0.012, 0.56), Vector3(cw_x, 0.007, cz), "line_white")

	# 5. Slotted Cast-Iron Gutter Storm Drains & Roadway Manholes
	for drain_pos: Vector3 in [
		Vector3(-6.18, 0.010, -10.5), Vector3(6.18, 0.010, -10.5),
		Vector3(-6.18, 0.010, 10.5), Vector3(6.18, 0.010, 10.5),
		Vector3(-6.18, 0.010, -45.8), Vector3(6.18, 0.010, -45.8),
		Vector3(-6.18, 0.010, 45.8), Vector3(6.18, 0.010, 45.8),
	]:
		mb_markings.add_quad("storm_drain",
			drain_pos + Vector3(-0.32, 0, -0.62), drain_pos + Vector3(0.32, 0, -0.62),
			drain_pos + Vector3(0.32, 0, 0.62), drain_pos + Vector3(-0.32, 0, 0.62),
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)

	for mh_pos: Vector3 in [
		Vector3(-1.4, 0.011, -30.0), Vector3(1.5, 0.011, -18.0),
		Vector3(-1.5, 0.011, 20.0), Vector3(1.4, 0.011, 35.0),
		Vector3(-22.0, 0.011, 1.2), Vector3(24.0, 0.011, -1.2),
	]:
		mb_markings.add_quad("manhole_cast_iron",
			mh_pos + Vector3(-0.5, 0, -0.5), mh_pos + Vector3(0.5, 0, -0.5),
			mh_pos + Vector3(0.5, 0, 0.5), mh_pos + Vector3(-0.5, 0, 0.5),
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)

	# 6. Painted Lane Directional Turn & Through Arrows
	for ar: Array in [
		["road_arrow_straight_right", Vector3(2.8, 0.011, 18.0), 0.0],
		["road_arrow_left", Vector3(1.2, 0.011, 15.0), 0.0],
		["road_arrow_straight", Vector3(2.8, 0.011, -28.0), 0.0],
		["road_arrow_straight_right", Vector3(-2.8, 0.011, -18.0), 180.0],
		["road_arrow_left", Vector3(-1.2, 0.011, -15.0), 180.0],
		["road_arrow_straight", Vector3(-2.8, 0.011, 28.0), 180.0],
	]:
		var mat_k := String(ar[0])
		var cp := ar[1] as Vector3
		var yaw := deg_to_rad(float(ar[2]))
		var b := Basis(Vector3.UP, yaw)
		mb_markings.add_quad(mat_k,
			cp + b * Vector3(-0.85, 0, -1.7), cp + b * Vector3(0.85, 0, -1.7),
			cp + b * Vector3(0.85, 0, 1.7), cp + b * Vector3(-0.85, 0, 1.7),
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)

	# Flush California municipal red fire-hydrant & yellow loading zone curb paint (zero protruding ledge!)
	for c_paint: Array in [
		[-6.12, -11.0, 3.6, "curb_red", -1.0],
		[6.12, 12.0, 3.6, "curb_red", 1.0],
		[-6.12, 16.0, 4.8, "curb_yellow", -1.0],
	]:
		var cx := float(c_paint[0])
		var cz := float(c_paint[1])
		var clen := float(c_paint[2])
		var cmat := String(c_paint[3])
		var sgn := float(c_paint[4])
		mb_markings.add_box(Vector3(0.24, 0.010, clen), Vector3(cx, 0.182, cz), cmat)
		mb_markings.add_box(Vector3(0.025, 0.182, clen), Vector3(sgn * 5.995, 0.091, cz), cmat)
	mb_markings.add_box(Vector3(6.2, 0.010, 0.24), Vector3(28.5, 0.182, 52.88), "curb_yellow")
	mb_markings.add_box(Vector3(6.2, 0.182, 0.025), Vector3(28.5, 0.091, 53.005), "curb_yellow")

	mb_markings.commit_to_mesh_instance(parent, "RoadMarkingsAndDrains", Vector3.ZERO, false)


# ==============================================================================
# Four-Sided Contemporary Oakland Building Architect (Batched Multi-Surface Mesh)
# ==============================================================================
func _add_recessed_window_bay(
	mb: _MeshBatcher,
	face_origin: Vector3,
	basis: Basis,
	u_pos: float,
	v_bot: float,
	win_w: float,
	win_h: float,
	frame_mat: String,
	sill_mat: String,
	interior_mat: String,
	atlas_idx: int,
	has_balcony: bool = false,
	add_outer_glass: bool = false
) -> void:
	# Recess depth inside outer plane = 0.14m so frame/mullions stand proud with genuine shadow relief!
	var n_out := (basis * Vector3.BACK).normalized()
	var ax_u := (basis * Vector3.RIGHT).normalized()
	var ax_v := Vector3.UP

	var hw := win_w * 0.5
	var v_top := v_bot + win_h
	var v_mid := v_bot + win_h * 0.5

	# Perimeter anodized metal frame members (extruded proud over recessed glass)
	var fw := 0.08
	var fd := 0.14
	mb.add_box(Vector3(win_w + fw * 2.0, fw, fd), face_origin + ax_u * u_pos + ax_v * (v_top + fw * 0.5) - n_out * 0.01, frame_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))
	mb.add_box(Vector3(win_w + 0.24, 0.12, 0.22), face_origin + ax_u * u_pos + ax_v * (v_bot - 0.06) + n_out * 0.04, sill_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))
	mb.add_box(Vector3(fw, win_h, fd), face_origin + ax_u * (u_pos - hw - fw * 0.5) + ax_v * v_mid - n_out * 0.01, frame_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))
	mb.add_box(Vector3(fw, win_h, fd), face_origin + ax_u * (u_pos + hw + fw * 0.5) + ax_v * v_mid - n_out * 0.01, frame_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))
	# Central vertical mullion & horizontal transom bar
	mb.add_box(Vector3(0.055, win_h, 0.10), face_origin + ax_u * u_pos + ax_v * v_mid - n_out * 0.02, frame_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))
	mb.add_box(Vector3(win_w, 0.05, 0.10), face_origin + ax_u * u_pos + ax_v * (v_bot + win_h * 0.72) - n_out * 0.02, frame_mat, 0.5, Vector3(0, rad_to_deg(basis.get_euler().y), 0))

	# Recessed interior parallax room plane (at -0.10m from facade face); ground storefronts layer translucent glass over deep rooms
	var col := atlas_idx % 2
	var row := (atlas_idx / 2) % 2
	var u0 := col * 0.5 + 0.02
	var u1 := col * 0.5 + 0.48
	var vv0 := row * 0.5 + 0.02
	var vv1 := row * 0.5 + 0.48

	var pane_offset := 0.115 if add_outer_glass else 0.075
	var p_in_tl := face_origin + ax_u * (u_pos - hw) + ax_v * v_top - n_out * pane_offset
	var p_in_tr := face_origin + ax_u * (u_pos + hw) + ax_v * v_top - n_out * pane_offset
	var p_in_br := face_origin + ax_u * (u_pos + hw) + ax_v * v_bot - n_out * pane_offset
	var p_in_bl := face_origin + ax_u * (u_pos - hw) + ax_v * v_bot - n_out * pane_offset
	mb.add_quad(interior_mat, p_in_tl, p_in_tr, p_in_br, p_in_bl, Vector2(u0, vv0), Vector2(u1, vv0), Vector2(u1, vv1), Vector2(u0, vv1), n_out)

	if add_outer_glass:
		var p_gl_tl := face_origin + ax_u * (u_pos - hw) + ax_v * v_top - n_out * 0.045
		var p_gl_tr := face_origin + ax_u * (u_pos + hw) + ax_v * v_top - n_out * 0.045
		var p_gl_br := face_origin + ax_u * (u_pos + hw) + ax_v * v_bot - n_out * 0.045
		var p_gl_bl := face_origin + ax_u * (u_pos - hw) + ax_v * v_bot - n_out * 0.045
		mb.add_quad("glass_dark", p_gl_tl, p_gl_tr, p_gl_br, p_gl_bl, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), n_out)

	if has_balcony:
		var yaw_deg := rad_to_deg(basis.get_euler().y)
		mb.add_box(Vector3(win_w + 0.45, 0.14, 1.10), face_origin + ax_u * u_pos + ax_v * (v_bot - 0.12) + n_out * 0.56, frame_mat, 0.5, Vector3(0, yaw_deg, 0))
		mb.add_box(Vector3(win_w + 0.42, 0.96, 0.04), face_origin + ax_u * u_pos + ax_v * (v_bot + 0.44) + n_out * 1.08, "glass_balcony", 0.5, Vector3(0, yaw_deg, 0))
		mb.add_box(Vector3(win_w + 0.46, 0.06, 0.08), face_origin + ax_u * u_pos + ax_v * (v_bot + 0.95) + n_out * 1.08, "chrome", 0.5, Vector3(0, yaw_deg, 0))
		for rail_u: float in [-(hw + 0.18), hw + 0.18]:
			mb.add_box(Vector3(0.05, 0.96, 1.06), face_origin + ax_u * (u_pos + rail_u) + ax_v * (v_bot + 0.44) + n_out * 0.56, frame_mat, 0.5, Vector3(0, yaw_deg, 0))


func _populate_building_facade(parent: Node3D, b: Dictionary, b_index: int) -> void:
	var b_node := Node3D.new()
	b_node.name = String(b["name"])
	var pos: Vector3 = b["pos"]
	var sz: Vector3 = b["size"]
	var face_dir := String(b["face_dir"])
	var secondary_dir := String(b.get("secondary_dir", ""))
	var floors := int(b["floors"])
	var body_mat := String(b["body_mat"])
	var trim_mat := String(b["trim_mat"])
	var awning_mat := String(b["awning_mat"])
	var style := String(b.get("style", "retail_loft"))
	var is_res := bool(b.get("residential", false))
	var b_lit := bool(b.get("lit_windows", true))

	b_node.position = pos
	# Split coarse shadow-casting envelope (StructureMesh) from crisp facade articulation (FacadeDetailMesh, cast_shadow=OFF)
	var mb_struct := _MeshBatcher.new(_mats)
	var mb_detail := _MeshBatcher.new(_mats)

	# 1. Core Architectural Volume recessed -0.18m inside collider so recessed bays never clip masonry!
	var core_sz := Vector3(sz.x - 0.36, sz.y - 0.35, sz.z - 0.36)
	mb_struct.add_box(core_sz, Vector3(0, core_sz.y * 0.5, 0), body_mat, 0.24)

	# Architectural water-table base plinth & ground-floor beltline stringcourse
	var base_mat := "limestone" if body_mat != "limestone" else "charcoal_facade"
	mb_struct.add_box(Vector3(sz.x - 0.08, 0.52, sz.z - 0.08), Vector3(0, 0.26, 0), base_mat, 0.3)
	mb_detail.add_box(Vector3(sz.x + 0.06, 0.22, sz.z + 0.06), Vector3(0, 3.55, 0), trim_mat, 0.35)

	# Parapet walls framing real TPO membrane roof
	var par_h := 0.58
	var par_y := core_sz.y + par_h * 0.5 - 0.05
	mb_struct.add_box(Vector3(core_sz.x - 0.3, 0.08, core_sz.z - 0.3), Vector3(0, core_sz.y - 0.02, 0), "roof_tpo", 0.20)
	for edge_par: Array in [
		[Vector3(sz.x + 0.04, par_h, 0.34), Vector3(0, par_y, sz.z * 0.5 - 0.15)],
		[Vector3(sz.x + 0.04, par_h, 0.34), Vector3(0, par_y, -(sz.z * 0.5 - 0.15))],
		[Vector3(0.34, par_h, sz.z + 0.04), Vector3(sz.x * 0.5 - 0.15, par_y, 0)],
		[Vector3(0.34, par_h, sz.z + 0.04), Vector3(-(sz.x * 0.5 - 0.15), par_y, 0)],
	]:
		mb_struct.add_box(edge_par[0] as Vector3, edge_par[1] as Vector3, body_mat, 0.24)
	# Sheet-metal parapet coping cap
	mb_struct.add_box(Vector3(sz.x + 0.16, 0.10, 0.42), Vector3(0, core_sz.y + par_h - 0.02, sz.z * 0.5 - 0.15), trim_mat, 0.5)
	mb_struct.add_box(Vector3(sz.x + 0.16, 0.10, 0.42), Vector3(0, core_sz.y + par_h - 0.02, -(sz.z * 0.5 - 0.15)), trim_mat, 0.5)
	mb_struct.add_box(Vector3(0.42, 0.10, sz.z + 0.16), Vector3(sz.x * 0.5 - 0.15, core_sz.y + par_h - 0.02, 0), trim_mat, 0.5)
	mb_struct.add_box(Vector3(0.42, 0.10, sz.z + 0.16), Vector3(-(sz.x * 0.5 - 0.15), core_sz.y + par_h - 0.02, 0), trim_mat, 0.5)

	# Corner structural pilasters on all 4 corners
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			mb_struct.add_box(Vector3(0.85, core_sz.y, 0.85), Vector3(cx * (sz.x * 0.5 - 0.32), core_sz.y * 0.5, cz * (sz.z * 0.5 - 0.32)), base_mat if style != "underworld_flagship" else "charcoal_facade", 0.28)

	# 2. Varied Skyline Silhouettes & Articulated Rooftop Infrastructure
	var ry := core_sz.y
	var hvac_x := -sz.x * 0.16
	var hvac_z := -sz.z * 0.12
	mb_detail.add_box(Vector3(3.4, 1.15, 2.2), Vector3(hvac_x, ry + 0.575, hvac_z), "hvac_galvanized", 0.45)
	mb_detail.add_box(Vector3(1.1, 0.22, 1.1), Vector3(hvac_x - 0.75, ry + 1.24, hvac_z), "trim_black", 0.5)
	mb_detail.add_box(Vector3(1.1, 0.22, 1.1), Vector3(hvac_x + 0.75, ry + 1.24, hvac_z), "trim_black", 0.5)
	mb_detail.add_box(Vector3(0.55, 0.45, 3.8), Vector3(hvac_x + 1.8, ry + 0.35, hvac_z + 1.8), "hvac_galvanized", 0.45)
	# Roof stair access bulkhead
	mb_struct.add_box(Vector3(2.8, 2.2, 3.2), Vector3(sz.x * 0.20, ry + 1.1, sz.z * 0.18), trim_mat, 0.3)
	mb_detail.add_box(Vector3(1.05, 1.9, 0.12), Vector3(sz.x * 0.20, ry + 0.95, sz.z * 0.18 + 1.62), "hvac_galvanized", 0.5)

	if style == "corner_financial":
		# Stepped classical-modern limestone & recessed glass penthouse tier
		mb_struct.add_box(Vector3(sz.x * 0.56, 2.1, sz.z * 0.50), Vector3(0.2, ry + 1.05, -0.2), "limestone", 0.30)
		mb_struct.add_box(Vector3(sz.x * 0.60, 0.20, sz.z * 0.54), Vector3(0.2, ry + 2.15, -0.2), "charcoal_facade", 0.4)
		mb_detail.add_box(Vector3(sz.x * 0.58, 1.15, sz.z * 0.46), Vector3(0.2, ry + 1.20, -0.2), "interior_dark", 0.5)
		mb_detail.add_box(Vector3(0.12, 3.6, 0.12), Vector3(-sz.x * 0.32, ry + 1.8, sz.z * 0.28), "chrome")
	elif style == "underworld_flagship":
		# Rooftop VIP terrace pergola & brushed gold crown accents
		mb_struct.add_box(Vector3(sz.x * 0.54, 1.55, sz.z * 0.48), Vector3(-0.6, ry + 0.78, 0.0), "charcoal_facade", 0.35)
		for p_z: float in [-4.0, 0.0, 4.0]:
			mb_detail.add_box(Vector3(6.4, 0.16, 0.18), Vector3(0.6, ry + 2.45, p_z), "trim_black", 0.5)
		for c_px: float in [-2.2, 3.4]:
			mb_detail.add_box(Vector3(0.20, 2.45, 0.20), Vector3(c_px, ry + 1.22, -4.0), "trim_black", 0.5)
			mb_detail.add_box(Vector3(0.20, 2.45, 0.20), Vector3(c_px, ry + 1.22, 4.0), "trim_black", 0.5)
		mb_detail.add_box(Vector3(0.08, 0.08, 8.6), Vector3(3.8, ry + 2.48, 0.0), "gold_sign_emissive", 0.5)
		# Vertical champagne-gold architectural facade fins
		for fin_z: float in [-7.2, -3.6, 3.6, 7.2]:
			mb_detail.add_box(Vector3(0.24, core_sz.y - 1.2, 0.12), Vector3(sz.x * 0.5 - 0.04, core_sz.y * 0.5, fin_z), "gold_accent", 0.5)
	elif style == "industrial_loft":
		# Three sawtooth clerestory skylight monitors + cylindrical galvanized roof water tank
		for sk_x: float in [-9.2, 0.0, 9.2]:
			mb_struct.add_box(Vector3(5.6, 1.35, 8.4), Vector3(sk_x, ry + 0.68, 0.0), "metal_cladding", 0.35, Vector3(0, 0, -14.0))
			mb_detail.add_box(Vector3(0.16, 1.15, 7.9), Vector3(sk_x - 2.65, ry + 0.72, 0.0), "storefront_lit", 0.5)
		mb_struct.add_cylinder(1.55, 1.65, 2.8, Vector3(sz.x * 0.34, ry + 3.0, -sz.z * 0.22), "hvac_galvanized", Vector3.ZERO, 10)
		mb_detail.add_box(Vector3(2.2, 1.7, 2.2), Vector3(sz.x * 0.34, ry + 0.85, -sz.z * 0.22), "trim_black", 0.5)
	elif is_res:
		# Stepped residential brick cornice breaks & masonry chimney flues for organic silhouette
		mb_struct.add_box(Vector3(1.1, 1.4, 1.4), Vector3(-sz.x * 0.28, ry + 0.7, sz.z * 0.24), body_mat, 0.35)
		mb_struct.add_box(Vector3(1.25, 0.16, 1.55), Vector3(-sz.x * 0.28, ry + 1.44, sz.z * 0.24), "limestone", 0.5)
		if sz.z >= 20.0:
			mb_struct.add_box(Vector3(3.6, 1.1, sz.z * 0.36), Vector3(-sz.x * 0.20, ry + 0.55, -sz.z * 0.14), body_mat, 0.30)

	# 3. Four-Sided Facade Bay Grid (Street + Secondary + Side/Alley Elevations)
	var dirs := [
		["east",  Vector3(sz.x * 0.5 - 0.04, 0, 0),    90.0, sz.z],
		["west",  Vector3(-(sz.x * 0.5 - 0.04), 0, 0), -90.0, sz.z],
		["south", Vector3(0, 0, sz.z * 0.5 - 0.04),     0.0, sz.x],
		["north", Vector3(0, 0, -(sz.z * 0.5 - 0.04)), 180.0, sz.x],
	]

	for d_arr: Array in dirs:
		var d_name := String(d_arr[0])
		var d_pos := d_arr[1] as Vector3
		var d_rot := float(d_arr[2])
		var span := float(d_arr[3])
		var d_basis := Basis(Vector3.UP, deg_to_rad(d_rot))
		var is_primary := (d_name == face_dir)
		var is_secondary := (d_name == secondary_dir)
		var col_cnt := maxi(2, int((span - 2.6) / 3.4))
		var col_step := (span - 3.6) / maxf(1.0, float(col_cnt - 1))

		# Ground Floor Articulation
		if is_primary or is_secondary:
			var door_cnt := int(b["doors"]) if is_primary else 1
			for c_idx: int in range(col_cnt):
				var ux := -((span - 3.6) * 0.5) + float(c_idx) * col_step
				var seed_idx := b_index * 17 + c_idx * 3 + d_name.length()
				if is_res and is_primary and c_idx < door_cnt:
					# Modern Brownstone / Townhouse Stoop with Handrails
					mb_detail.add_box(Vector3(2.2, 0.42, 1.48), d_pos + d_basis * Vector3(ux, 0.21, 0.74), "limestone", 0.4, Vector3(0, d_rot, 0))
					mb_detail.add_box(Vector3(1.5, 2.5, 0.14), d_pos + d_basis * Vector3(ux, 1.65, 0.02), "wood_door", 0.5, Vector3(0, d_rot, 0))
					mb_detail.add_box(Vector3(1.8, 0.12, 0.95), d_pos + d_basis * Vector3(ux, 3.05, 0.48), trim_mat, 0.5, Vector3(0, d_rot, 0))
					mb_detail.add_box(Vector3(0.05, 0.85, 1.35), d_pos + d_basis * Vector3(ux - 0.95, 0.82, 0.72), "chrome", 0.5, Vector3(0, d_rot, 0))
					mb_detail.add_box(Vector3(0.05, 0.85, 1.35), d_pos + d_basis * Vector3(ux + 0.95, 0.82, 0.72), "chrome", 0.5, Vector3(0, d_rot, 0))
				elif style == "ev_garage" and is_primary:
					_add_recessed_window_bay(mb_detail, d_pos, d_basis, ux, 0.15, 2.75, 2.95, "trim_black", "charcoal_facade", "interior_dark", seed_idx, false, true)
				else:
					var is_door_bay := (c_idx == col_cnt / 2) or (door_cnt > 1 and c_idx == 0)
					if is_door_bay and is_primary:
						_add_recessed_window_bay(mb_detail, d_pos, d_basis, ux, 0.08, 2.10, 3.15, "chrome" if style == "underworld_flagship" else trim_mat, "charcoal_facade", "storefront_lit", seed_idx, false, true)
					else:
						var smat := "storefront_lit" if b_lit else "interior_dark"
						_add_recessed_window_bay(mb_detail, d_pos, d_basis, ux, 0.55, 2.60, 2.65, trim_mat, base_mat, smat, seed_idx, false, true)
					if style == "hospitality_bistro" and is_primary and absf(ux) > 1.2:
						# Bistro steel & glass outdoor patio railing + small cafe table/chairs inside patio zone
						mb_detail.add_box(Vector3(2.8, 0.92, 0.06), d_pos + d_basis * Vector3(ux, 0.46, 1.45), "glass_balcony", 0.5, Vector3(0, d_rot, 0))
						mb_detail.add_box(Vector3(2.85, 0.06, 0.08), d_pos + d_basis * Vector3(ux, 0.94, 1.45), "trim_black", 0.5, Vector3(0, d_rot, 0))
						mb_detail.add_cylinder(0.36, 0.36, 0.05, d_pos + d_basis * Vector3(ux, 0.74, 0.85), "wood_door", Vector3.ZERO, 8)
						mb_detail.add_cylinder(0.05, 0.06, 0.72, d_pos + d_basis * Vector3(ux, 0.36, 0.85), "trim_black", Vector3.ZERO, 6)

			# Slim Modern Glass-and-Steel Architectural Canopy
			if is_primary and not awning_mat.is_empty():
				var can_w := span * 0.72
				mb_detail.add_box(Vector3(can_w, 0.08, 1.55), d_pos + d_basis * Vector3(0, 3.30, 0.78), "trim_black", 0.5, Vector3(0, d_rot, 0))
				mb_detail.add_box(Vector3(can_w - 0.14, 0.05, 1.42), d_pos + d_basis * Vector3(0, 3.31, 0.78), awning_mat if awning_mat != "trim_black" else "glass_balcony", 0.5, Vector3(0, d_rot, 0))
				for rod_x: float in [-can_w * 0.36, 0.0, can_w * 0.36]:
					mb_detail.add_box(Vector3(0.035, 0.035, 1.40), d_pos + d_basis * Vector3(rod_x, 3.48, 0.70), "chrome", 0.5, Vector3(14, d_rot, 0))

			# Primary Storefront Sign Board + Channel Backlight Trim
			var sign_txt := String(b.get("sign_text", ""))
			if is_primary and not sign_txt.is_empty():
				var sb_w := minf(span * 0.70, 11.4)
				mb_detail.add_box(Vector3(sb_w, 0.72, 0.14), d_pos + d_basis * Vector3(0, 4.02, 0.07), "charcoal_facade", 0.5, Vector3(0, d_rot, 0))
				mb_detail.add_box(Vector3(sb_w + 0.08, 0.05, 0.16), d_pos + d_basis * Vector3(0, 4.40, 0.07), "gold_sign_emissive", 0.5, Vector3(0, d_rot, 0))
				mb_detail.add_box(Vector3(sb_w + 0.08, 0.05, 0.16), d_pos + d_basis * Vector3(0, 3.64, 0.07), "gold_sign_emissive", 0.5, Vector3(0, d_rot, 0))
				var s_lbl := Label3D.new()
				s_lbl.name = "FacadeSignText"
				s_lbl.text = sign_txt
				s_lbl.font_size = 38
				s_lbl.pixel_size = 0.0056
				s_lbl.modulate = Color(0.98, 0.80, 0.32)
				s_lbl.position = d_pos + d_basis * Vector3(0, 4.02, 0.16)
				s_lbl.rotation_degrees = Vector3(0, d_rot, 0)
				b_node.add_child(s_lbl)

		# Upper Floors Fenestration across ALL 4 Elevations (single-pass glossy panes, ZERO upper alpha overdraw!)
		for fl: int in range(1, floors):
			var wy := 1.65 + float(fl) * 3.15
			if wy + 2.1 >= core_sz.y - 0.3:
				continue
			var bay_stride := col_cnt if (is_primary or is_secondary) else maxi(2, col_cnt - 1)
			var u_span := (span - 3.6)
			for c_idx: int in range(bay_stride):
				var ux := 0.0 if bay_stride == 1 else (-(u_span * 0.5) + float(c_idx) * (u_span / maxf(1.0, float(bay_stride - 1))))
				var seed_idx := b_index * 31 + fl * 11 + c_idx * 5 + d_name.length()
				var is_window_lit := b_lit and (((fl * 3 + c_idx + b_index) % 5) != 0)
				var win_mat := "window_warm" if is_window_lit else "interior_dark"
				var add_balc := is_res and is_primary and ((c_idx + fl) % 2 == 0)
				_add_recessed_window_bay(mb_detail, d_pos, d_basis, ux, wy, 1.75, 2.15, trim_mat, base_mat, win_mat, seed_idx, add_balc, false)

	mb_struct.commit_to_mesh_instance(b_node, "StructureMesh", Vector3.ZERO, true)
	mb_detail.commit_to_mesh_instance(b_node, "FacadeDetailMesh", Vector3.ZERO, false, 145.0)
	var occ := OccluderInstance3D.new()
	occ.name = "BuildingOccluder"
	var box_occ := BoxOccluder3D.new()
	box_occ.size = Vector3(maxf(2.0, core_sz.x - 0.8), maxf(2.0, core_sz.y - 0.8), maxf(2.0, core_sz.z - 0.8))
	occ.occluder = box_occ
	occ.position = Vector3(0, box_occ.size.y * 0.5, 0)
	b_node.add_child(occ)
	if style in ["corner_financial", "hospitality_bistro", "underworld_flagship", "retail_loft"] and String(b["name"]) != "HaberdasheryRow_NW":
		var out_sign := Vector3(1, 0, 0) if face_dir == "east" else (Vector3(-1, 0, 0) if face_dir == "west" else Vector3(0, 0, 1))
		var out_off := (sz.x * 0.5 + 1.8) if face_dir in ["east", "west"] else (sz.z * 0.5 + 1.8)
		var sl := OmniLight3D.new()
		sl.name = "StorefrontGlowLight"
		sl.position = out_sign * out_off + Vector3(0, 3.1, 0)
		sl.light_color = Color(1.0, 0.80, 0.44)
		sl.light_energy = 1.65
		sl.omni_range = 10.5
		sl.omni_attenuation = 1.4
		sl.shadow_enabled = false
		sl.visible = false
		b_node.add_child(sl)
	parent.add_child(b_node)


# ==============================================================================
# Block Scene, World Scene (with M3 Visual Controller), & Dev Preview Scene
# ==============================================================================
func _build_oakland_block_scene(
	buildings: Array[Dictionary],
	lamps: Array[Dictionary],
	cars: Array[Dictionary],
	props: Array[Dictionary]
) -> void:
	var block := Node3D.new()
	block.name = "OaklandBlock_01"

	var col_scene := load("%s/oakland_block_collision.tscn" % ROOT_DIR) as PackedScene
	var col_inst := col_scene.instantiate()
	col_inst.name = "SharedCollision"
	block.add_child(col_inst)

	var ground_vis := Node3D.new()
	ground_vis.name = "StreetsAndSidewalks"
	block.add_child(ground_vis)
	_build_streets_and_sidewalks(ground_vis)

	var bld_group := Node3D.new()
	bld_group.name = "Buildings"
	block.add_child(bld_group)
	for bi: int in range(buildings.size()):
		_populate_building_facade(bld_group, buildings[bi], bi + 1)

	var props_group := Node3D.new()
	props_group.name = "StreetFurnitureAndVehicles"
	block.add_child(props_group)

	var lamp_scene := load("%s/oakland_streetlight.tscn" % MODULES_DIR) as PackedScene
	var sign_scene := load("%s/oakland_street_sign.tscn" % MODULES_DIR) as PackedScene
	var hydrant_scene := load("%s/oakland_hydrant.tscn" % MODULES_DIR) as PackedScene
	var crates_scene := load("%s/oakland_crate_cluster.tscn" % MODULES_DIR) as PackedScene
	var bin_scene := load("%s/oakland_trash_bin.tscn" % MODULES_DIR) as PackedScene
	var bench_scene := load("%s/oakland_bench.tscn" % MODULES_DIR) as PackedScene
	var sig_scene := load("%s/oakland_traffic_signal.tscn" % MODULES_DIR) as PackedScene
	var tree_scene := load("%s/oakland_street_tree.tscn" % MODULES_DIR) as PackedScene
	var shelter_scene := load("%s/oakland_bus_shelter.tscn" % MODULES_DIR) as PackedScene
	var utility_scene := load("%s/oakland_utility_box.tscn" % MODULES_DIR) as PackedScene

	var i := 0
	for l: Dictionary in lamps:
		i += 1
		var li := lamp_scene.instantiate() as Node3D
		li.name = "Streetlight_%d" % i
		li.position = l["pos"]
		li.rotation_degrees = Vector3(0, float(l["rot"]), 0)
		li.set_meta("lit_at_night", bool(l["lit"]))
		var pool := li.get_node_or_null("WarmPoolLight") as OmniLight3D
		if pool != null:
			pool.visible = false
		props_group.add_child(li)

	i = 0
	for c: Dictionary in cars:
		i += 1
		var cs := load("%s/%s.tscn" % [MODULES_DIR, String(c["scene"])]) as PackedScene
		var ci := cs.instantiate() as Node3D
		ci.name = "ParkedCar_%d" % i
		ci.position = c["pos"]
		ci.rotation_degrees = Vector3(0, float(c["rot"]), 0)
		props_group.add_child(ci)

	i = 0
	for p: Dictionary in props:
		i += 1
		var src: PackedScene = null
		match String(p["type"]):
			"sign":
				src = sign_scene
			"hydrant":
				src = hydrant_scene
			"crates":
				src = crates_scene
			"bin":
				src = bin_scene
			"bench":
				src = bench_scene
			"signal":
				src = sig_scene
			"tree":
				src = tree_scene
			"shelter":
				src = shelter_scene
			"utility":
				src = utility_scene
		if src != null:
			var pi := src.instantiate() as Node3D
			pi.name = "Prop_%s_%d" % [String(p["type"]).capitalize(), i]
			pi.position = p["pos"]
			pi.rotation_degrees = Vector3(0, float(p["rot"]), 0)
			props_group.add_child(pi)

	var markers := Node3D.new()
	markers.name = "DesignSocketsAndSpawns"
	block.add_child(markers)

	var spawn_m := Marker3D.new()
	spawn_m.name = "DefaultSpawn"
	spawn_m.position = OaklandBlockSpec.DEFAULT_SPAWN_POS
	markers.add_child(spawn_m)

	for npc_spec: Array in [
		["FutureNPC_DinerGreeter", Vector3(-11.2, 0.18, 15.5)],
		["FutureNPC_ClubDoorman", Vector3(-11.2, 0.18, 35.5)],
		["FutureNPC_ApothecaryClerk", Vector3(11.2, 0.18, -36.5)],
		["FutureNPC_CourtyardContact", Vector3(29.0, 0.18, 22.0)],
		["FutureMission_WarehouseDock", Vector3(28.5, 0.18, 46.5)]
	]:
		var nm := Marker3D.new()
		nm.name = String(npc_spec[0])
		nm.position = npc_spec[1]
		markers.add_child(nm)

	for exp_spec: Array in [
		["ExpansionNorth", Vector3(0.0, 0.0, -60.0)],
		["ExpansionSouth", Vector3(0.0, 0.0, 60.0)],
		["ExpansionWest", Vector3(-60.0, 0.0, 0.0)],
		["ExpansionEast", Vector3(60.0, 0.0, 0.0)]
	]:
		var em := Marker3D.new()
		em.name = String(exp_spec[0])
		em.position = exp_spec[1]
		markers.add_child(em)

	_save_scene(block, "%s/oakland_block.tscn" % ROOT_DIR)


func _build_oakland_world_scene() -> void:
	var world := Node3D.new()
	world.name = "OaklandWorld"

	# Contemporary Cinematic Daytime Atmosphere (ACES Filmic + Sky Bounce + Night Toggle via VisualController)
	var env := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.24, 0.44, 0.72)
	psky.sky_horizon_color = Color(0.68, 0.76, 0.86)
	psky.ground_bottom_color = Color(0.14, 0.15, 0.17)
	psky.ground_horizon_color = Color(0.42, 0.46, 0.52)
	psky.sun_angle_max = 22.0
	sky.sky_material = psky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.90
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.glow_enabled = false
	env.glow_intensity = 0.48
	env.glow_bloom = 0.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.74, 0.82)
	env.fog_density = 0.0020
	var env_path := "%s/oakland_env.tres" % ROOT_DIR
	ResourceSaver.save(env, env_path)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = load(env_path) as Environment
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "DuskKeyLight"
	sun.rotation_degrees = Vector3(-40.0, 34.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.24
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 105.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	world.add_child(sun)

	var vctrl := Node.new()
	vctrl.name = "M3VisualController"
	vctrl.set_script(load("res://scripts/client/world/oakland_block_visual_controller.gd"))
	world.add_child(vctrl)

	var blocks := Node3D.new()
	blocks.name = "CityGridBlocks"
	world.add_child(blocks)
	var block_scene := load("%s/oakland_block.tscn" % ROOT_DIR) as PackedScene
	var b0 := block_scene.instantiate()
	b0.name = "Block_0_0"
	blocks.add_child(b0)

	_save_scene(world, "%s/oakland_world.tscn" % ROOT_DIR)


func _build_offline_dev_preview_scene() -> void:
	## OFFLINE-ONLY editor & visual block explorer scene (with Third-Person Player & Camera).
	var prev := Node3D.new()
	prev.name = "OaklandOfflineDevPreview"
	prev.set_script(load("res://scripts/client/dev/oakland_dev_preview_controller.gd"))

	var world_scene := load("%s/oakland_world.tscn" % ROOT_DIR) as PackedScene
	var world_inst := world_scene.instantiate()
	world_inst.name = "OaklandWorld"
	prev.add_child(world_inst)

	var player_scene := load("res://scenes/player/player.tscn") as PackedScene
	var player_inst := player_scene.instantiate()
	player_inst.name = "Player"
	player_inst.position = OaklandBlockSpec.DEFAULT_SPAWN_POS
	prev.add_child(player_inst)

	var cam := Camera3D.new()
	cam.name = "DevPreviewCamera"
	cam.position = Vector3(0.0, 4.5, 18.0)
	cam.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	cam.fov = 68.0
	cam.set_script(load("res://scripts/client/dev/oakland_dev_preview_camera.gd"))
	prev.add_child(cam)

	var hud := CanvasLayer.new()
	hud.name = "DevPreviewBanner"
	var pnl := PanelContainer.new()
	pnl.name = "OverlayCard"
	pnl.position = Vector2(16, 16)
	var lbl := Label.new()
	lbl.name = "HelpText"
	lbl.text = "OFFLINE DEV PREVIEW — 1929 GAME ST. (M3 CINEMATIC URBAN REALISM)"
	pnl.add_child(lbl)
	hud.add_child(pnl)
	prev.add_child(hud)

	_save_scene(prev, "%s/oakland_dev_preview.tscn" % ROOT_DIR)


func _build_all() -> void:
	print("=== Generating Phase 4 M3 Oakland Block Cinematic Prototype ===")
	_ensure_dirs()
	_init_materials()
	var buildings := _build_buildings_spec()
	var lamps := _build_streetlights_spec()
	var cars := _build_cars_spec()
	var props := _build_props_spec()

	_build_modules()
	_build_collision_scene(buildings, lamps, cars, props)
	_build_oakland_block_scene(buildings, lamps, cars, props)
	_build_oakland_world_scene()
	_build_offline_dev_preview_scene()
	print("PHASE 4 M3 OAKLAND BLOCK SCENES GENERATED SUCCESSFULLY.")
	quit(0)
