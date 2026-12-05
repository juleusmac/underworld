class_name OaklandRoadVisualBuilder
extends RefCounted
## Client-only visual presentation builder for 120m x 120m Oakland M2 road blocks.
## Strictly separated from server physics/collision and SQLite; uses gl_compatibility-safe
## shared StandardMaterial3D materials and modern contemporary urban visual assets.

var _network: OaklandRoadNetwork = null
var _world_map: OaklandWorldMap = null
var _chunk_mesh_cache: Dictionary = {} # key "bx,bz" -> Array of {name, mesh, material, transform}

var _mat_ground: StandardMaterial3D
var _mat_water: StandardMaterial3D
var _mat_asphalt: StandardMaterial3D
var _mat_sidewalk: StandardMaterial3D
var _mat_viaduct_deck: StandardMaterial3D
var _mat_barrier: StandardMaterial3D
var _mat_marking_white: StandardMaterial3D
var _mat_marking_yellow: StandardMaterial3D
var _mat_lamp_pole: StandardMaterial3D
var _mat_lamp_led: StandardMaterial3D
var _lamp_pole_mesh: CylinderMesh
var _lamp_arm_mesh: BoxMesh
var _lamp_head_mesh: BoxMesh


func _init(network: OaklandRoadNetwork = null, world_map: OaklandWorldMap = null) -> void:
	_network = network if network != null else OaklandRoadNetwork.load_default()
	_world_map = world_map if world_map != null else OaklandWorldMap.load_default()
	_init_shared_materials()
	_init_shared_lamp_meshes()


func _make_mat(col: Color, rough: float = 0.85, unshaded: bool = false, double_sided: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _init_shared_materials() -> void:
	# Contemporary modern Oakland palette (no historical 1920s styling)
	_mat_ground = _make_mat(Color(0.24, 0.27, 0.23), 0.96, false, true)
	_mat_water = _make_mat(Color(0.11, 0.26, 0.36), 0.22, false, true)
	_mat_asphalt = _make_mat(Color(0.16, 0.17, 0.19), 0.88, false, true)
	_mat_sidewalk = _make_mat(Color(0.68, 0.69, 0.67), 0.88, false, true)
	_mat_viaduct_deck = _make_mat(Color(0.38, 0.40, 0.43), 0.85, false, true)
	_mat_barrier = _make_mat(Color(0.76, 0.77, 0.78), 0.80, false, true)
	_mat_marking_white = _make_mat(Color(0.95, 0.96, 0.98), 0.45, true, true)
	_mat_marking_yellow = _make_mat(Color(0.98, 0.78, 0.18), 0.45, true, true)
	_mat_lamp_pole = _make_mat(Color(0.18, 0.20, 0.23), 0.45)
	_mat_lamp_led = _make_mat(Color(0.96, 0.98, 1.0), 0.15, true)


func _init_shared_lamp_meshes() -> void:
	_lamp_pole_mesh = CylinderMesh.new()
	_lamp_pole_mesh.top_radius = 0.08
	_lamp_pole_mesh.bottom_radius = 0.12
	_lamp_pole_mesh.height = 5.4
	_lamp_pole_mesh.radial_segments = 8
	_lamp_arm_mesh = BoxMesh.new()
	_lamp_arm_mesh.size = Vector3(1.5, 0.10, 0.12)
	_lamp_head_mesh = BoxMesh.new()
	_lamp_head_mesh.size = Vector3(0.65, 0.09, 0.28)


func build_block_visual_node(block_coords: Vector2i) -> Node3D:
	## Block (0, 0) renders via its existing rich Phase 3 scene (CityGridBlocks/Block_0_0);
	## all exterior M2 blocks build lightweight gl_compatibility batched visual nodes.
	var root := Node3D.new()
	root.name = "BlockVisual_%d_%d" % [block_coords.x, block_coords.y]
	if block_coords == Vector2i.ZERO:
		return root

	var key := OaklandRoadNetwork.block_key(block_coords)
	var entries := _get_or_build_chunk_visuals(block_coords, key)
	for ent_var: Variant in entries:
		var ent: Dictionary = ent_var as Dictionary
		var mi := MeshInstance3D.new()
		mi.name = String(ent["name"])
		mi.mesh = ent["mesh"] as Mesh
		mi.material_override = ent["material"] as Material
		mi.transform = ent["transform"] as Transform3D
		root.add_child(mi)

	return root


func _get_or_build_chunk_visuals(block_coords: Vector2i, key: String) -> Array:
	if _chunk_mesh_cache.has(key):
		return _chunk_mesh_cache[key] as Array

	var entries: Array = []
	var man := _network.get_block_manifest(block_coords)
	var center := OaklandGeoProjection.block_coords_to_world_center(block_coords)
	var touches_water := _network.is_block_touching_water(block_coords, _world_map)

	# 1. Ground / basin backdrop plane
	var base_plane := PlaneMesh.new()
	base_plane.size = Vector2(OaklandBlockSpec.BLOCK_WIDTH_M, OaklandBlockSpec.BLOCK_DEPTH_M)
	entries.append({
		"name": "GroundPlane",
		"mesh": base_plane,
		"material": _mat_water if touches_water else _mat_ground,
		"transform": Transform3D(Basis.IDENTITY, Vector3(center.x, -2.4 if touches_water else -0.04, center.z))
	})

	# 2. Asphalt roadways + intersection aprons batched into one SurfaceTool mesh per block
	var road_surfaces: Array = man.get("road_surfaces", []) as Array
	var aprons: Array = man.get("aprons", []) as Array
	if not road_surfaces.is_empty() or not aprons.is_empty():
		var st_road := SurfaceTool.new()
		st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
		for rs_var: Variant in road_surfaces:
			var rs: Dictionary = rs_var as Dictionary
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_road, rs.get("polygon_xz", []) as Array, float(rs.get("y", 0.0)), -0.1, false)
		for ap_var: Variant in aprons:
			var ap: Dictionary = ap_var as Dictionary
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_road, ap.get("polygon_xz", []) as Array, float(ap.get("y", 0.0)) + 0.002, -0.1, false)
		var road_mesh := st_road.commit()
		if road_mesh != null:
			entries.append({"name": "AsphaltRoads", "mesh": road_mesh, "material": _mat_asphalt, "transform": Transform3D.IDENTITY})

	# 3. Extruded concrete sidewalks (+0.18m curb tops & sides)
	var sidewalks: Array = man.get("sidewalk_surfaces", []) as Array
	if not sidewalks.is_empty():
		var st_sw := SurfaceTool.new()
		st_sw.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sw_var: Variant in sidewalks:
			var sw: Dictionary = sw_var as Dictionary
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_sw, sw.get("polygon_xz", []) as Array, float(sw.get("top_y", 0.18)), 0.0, true)
		var sw_mesh := st_sw.commit()
		if sw_mesh != null:
			entries.append({"name": "ConcreteSidewalks", "mesh": sw_mesh, "material": _mat_sidewalk, "transform": Transform3D.IDENTITY})

	# 4. Viaduct freeway decks, sloped ramps, and concrete Jersey barriers
	var decks: Array = man.get("viaduct_decks", []) as Array
	var ramps: Array = man.get("ramp_surfaces", []) as Array
	if not decks.is_empty() or not ramps.is_empty():
		var st_vd := SurfaceTool.new()
		st_vd.begin(Mesh.PRIMITIVE_TRIANGLES)
		for vd_var: Variant in decks:
			var vd: Dictionary = vd_var as Dictionary
			var ty := float(vd.get("deck_top_y", 6.0))
			var th := float(vd.get("deck_thickness_m", 1.2))
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_vd, vd.get("polygon_xz", []) as Array, ty, ty - th, true)
		for rm_var: Variant in ramps:
			var rm: Dictionary = rm_var as Dictionary
			var sa: Array = rm.get("start_xz", [0.0, 0.0]) as Array
			var ea: Array = rm.get("end_xz", [0.0, 0.0]) as Array
			OaklandRoadGeometryMath.append_sloped_ramp_to_surface_tool(
				st_vd,
				rm.get("polygon_xz", []) as Array,
				Vector2(float(sa[0]), float(sa[1])),
				Vector2(float(ea[0]), float(ea[1])),
				float(rm.get("start_y", 0.0)),
				float(rm.get("end_y", 0.0)),
				0.8
			)
		var vd_mesh := st_vd.commit()
		if vd_mesh != null:
			entries.append({"name": "ViaductAndRamps", "mesh": vd_mesh, "material": _mat_viaduct_deck, "transform": Transform3D.IDENTITY})

	var barriers: Array = man.get("viaduct_barriers", []) as Array
	if not barriers.is_empty():
		var st_br := SurfaceTool.new()
		st_br.begin(Mesh.PRIMITIVE_TRIANGLES)
		for vb_var: Variant in barriers:
			var vb: Dictionary = vb_var as Dictionary
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_br, vb.get("polygon_xz", []) as Array, float(vb.get("top_y", 7.15)), float(vb.get("bottom_y", 6.0)), true)
		var br_mesh := st_br.commit()
		if br_mesh != null:
			entries.append({"name": "ViaductBarriers", "mesh": br_mesh, "material": _mat_barrier, "transform": Transform3D.IDENTITY})

	# 5. Modern continental crosswalk bars & centerline thermoplastic stripes
	var crosswalks: Array = man.get("crosswalks", []) as Array
	if not crosswalks.is_empty() or not road_surfaces.is_empty():
		var st_mk := SurfaceTool.new()
		st_mk.begin(Mesh.PRIMITIVE_TRIANGLES)
		for xw_var: Variant in crosswalks:
			var xw: Dictionary = xw_var as Dictionary
			OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_mk, xw.get("polygon_xz", []) as Array, float(xw.get("y", 0.015)), 0.0, false)
		var mk_mesh := st_mk.commit()
		if mk_mesh != null:
			entries.append({"name": "CrosswalkMarkings", "mesh": mk_mesh, "material": _mat_marking_white, "transform": Transform3D.IDENTITY})

	# Centerline yellow strip indicators inside block bounds along surface arterials & freeway centerlines
	var st_yl := SurfaceTool.new()
	st_yl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_yellow := false
	for rs_var: Variant in road_surfaces:
		var rs: Dictionary = rs_var as Dictionary
		if rs.has("centerline_xz"):
			var cl: Array = rs["centerline_xz"] as Array
			var p0 := Vector2(float(cl[0][0]), float(cl[0][1]))
			var p1 := Vector2(float(cl[1][0]), float(cl[1][1]))
			var strip := _clip_centerline_strip(p0, p1, 0.25, center)
			if not strip.is_empty():
				OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_yl, strip, float(rs.get("y", 0.0)) + 0.02, 0.0, false)
				has_yellow = true
	for vd_var: Variant in decks:
		var vd: Dictionary = vd_var as Dictionary
		if vd.has("centerline_xz"):
			var cl: Array = vd["centerline_xz"] as Array
			var p0 := Vector2(float(cl[0][0]), float(cl[0][1]))
			var p1 := Vector2(float(cl[1][0]), float(cl[1][1]))
			var strip := _clip_centerline_strip(p0, p1, 0.28, center)
			if not strip.is_empty():
				OaklandRoadGeometryMath.append_convex_poly_to_surface_tool(st_yl, strip, float(vd.get("deck_top_y", 6.0)) + 0.02, 0.0, false)
				has_yellow = true
	if has_yellow:
		var yl_mesh := st_yl.commit()
		if yl_mesh != null:
			entries.append({"name": "CenterlineStripes", "mesh": yl_mesh, "material": _mat_marking_yellow, "transform": Transform3D.IDENTITY})

	# 6. Modern contemporary LED streetlamps along arterial sidewalks (max 2 per block for draw-call budget)
	var placed_lamps := 0
	for sw_var: Variant in sidewalks:
		if placed_lamps >= 2:
			break
		var poly: Array = (sw_var as Dictionary).get("polygon_xz", []) as Array
		if poly.size() < 3:
			continue
		var sum_p := Vector2.ZERO
		for pv: Variant in poly:
			var pa: Array = pv as Array
			sum_p += Vector2(float(pa[0]), float(pa[1]))
		var lamp_pos := sum_p / float(poly.size())
		entries.append({
			"name": "LedLampPole_%d" % placed_lamps,
			"mesh": _lamp_pole_mesh,
			"material": _mat_lamp_pole,
			"transform": Transform3D(Basis.IDENTITY, Vector3(lamp_pos.x, 2.88, lamp_pos.y))
		})
		entries.append({
			"name": "LedLampHead_%d" % placed_lamps,
			"mesh": _lamp_head_mesh,
			"material": _mat_lamp_led,
			"transform": Transform3D(Basis.IDENTITY, Vector3(lamp_pos.x, 5.58, lamp_pos.y))
		})
		placed_lamps += 1

	_chunk_mesh_cache[key] = entries
	return entries


func _clip_centerline_strip(p0: Vector2, p1: Vector2, half_w: float, block_center: Vector3) -> Array:
	var dir := p1 - p0
	var length := dir.length()
	if length < 0.5:
		return []
	var d := dir / length
	var n := Vector2(-d.y, d.x)
	var q0 := p0 - n * half_w
	var q1 := p1 - n * half_w
	var q2 := p1 + n * half_w
	var q3 := p0 + n * half_w
	var half_b := OaklandBlockSpec.BLOCK_HALF_EXTENT_M
	var min_x := block_center.x - half_b
	var max_x := block_center.x + half_b
	var min_z := block_center.z - half_b
	var max_z := block_center.z + half_b
	var clipped := Geometry2D.intersect_polygons(
		PackedVector2Array([q0, q1, q2, q3]),
		PackedVector2Array([Vector2(min_x, min_z), Vector2(max_x, min_z), Vector2(max_x, max_z), Vector2(min_x, max_z)])
	)
	if clipped.is_empty() or clipped[0].size() < 3:
		return []
	var out: Array = []
	for v: Vector2 in clipped[0]:
		out.append([v.x, v.y])
	return out


func get_cached_visual_chunk_count() -> int:
	return _chunk_mesh_cache.size()
