class_name WestOaklandGeoSiteBuilder
extends Node3D
## Builds geographically verified 3D reconstructions of West Oakland's Acorn
## (Town Center At Acorn: Adeline-Filbert, 8th-10th St) and Cypress Village /
## Peralta Villa (10th-14th St, Kirkham-Mandela Pkwy) directly from compiled
## OpenStreetMap footprints/roads and USGS 3DEP NAVD88 elevation data.
##
## Coordinate System:
##   1:1 local tangent ENU meters anchored to Approved M1 Candidate A Origin
##   (37.8045 N, -122.2714 W, 13.0m NAVD88 -> (0,0,0)), +X=East, -Z=North, +Y=Up.

@export_enum("combined", "acorn", "cypress_village") var site_mode: String = "combined"
@export var data_path: String = "res://data/world/west_oakland_acorn_cypress_geo_v1.json"
@export var build_on_ready: bool = true

var _data: Dictionary = {}
var _t_rows: int = 0
var _t_cols: int = 0
var _t_points: Array = []
var _t_min_x: float = 0.0
var _t_max_x: float = 0.0
var _t_min_z: float = 0.0
var _t_max_z: float = 0.0
var _built: bool = false

func _ready() -> void:
	if build_on_ready and not _built:
		build_site()

func get_loaded_data() -> Dictionary:
	return _data

func build_site() -> bool:
	if _built:
		return true
	var f := FileAccess.open(data_path, FileAccess.READ)
	if f == null:
		printerr("WestOaklandGeoSiteBuilder: Cannot open " + data_path)
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("WestOaklandGeoSiteBuilder: Invalid JSON in " + data_path)
		return false
	_data = parsed

	var tg: Dictionary = _data["terrain_grid"]
	_t_rows = int(tg["rows"])
	_t_cols = int(tg["cols"])
	_t_points = tg["points"]
	_t_min_x = float(_t_points[0][0]["x"])
	_t_max_x = float(_t_points[0][_t_cols - 1]["x"])
	_t_max_z = float(_t_points[0][0]["z"]) # south = larger +Z
	_t_min_z = float(_t_points[_t_rows - 1][0]["z"]) # north = more negative Z

	_build_terrain_mesh()
	_build_parks_and_parking()
	_build_roads()
	_build_buildings()
	_build_site_boundary_markers()
	_built = true
	return true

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
	var y0 := lerpf(y00, y10, fc)
	var y1 := lerpf(y01, y11, fc)
	return lerpf(y0, y1, fr)

func _mat(albedo: Color, roughness: float = 0.86, metallic: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _add_mesh_node(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi

func _in_site_filter(x: float, z: float) -> bool:
	if site_mode == "combined":
		return true
	if site_mode == "acorn":
		# Focus tightly around Acorn (Adeline-Filbert, 8th-10th St) + 120m surrounding street margin
		return x >= -1540.0 and x <= -1000.0 and z >= -340.0 and z <= 130.0
	if site_mode == "cypress_village":
		# Focus tightly around Cypress Village / Peralta Villa (10th-14th St, Kirkham-Mandela Pkwy) + margin
		return x >= -2020.0 and x <= -1440.0 and z >= -760.0 and z <= -80.0
	return true

# ------------------------------------------------------------------------------
# 1. Verified USGS 3DEP NAVD88 Terrain Mesh + StaticBody3D Collider
# ------------------------------------------------------------------------------

func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
			# Two triangles facing +Y (Godot 4 front-face is clockwise viewed from +Y)
			st.add_vertex(v00)
			st.add_vertex(v10)
			st.add_vertex(v01)
			st.add_vertex(v10)
			st.add_vertex(v11)
			st.add_vertex(v01)
	st.generate_normals()
	var terrain_mesh := st.commit()
	_add_mesh_node("USGS_3DEP_Terrain", terrain_mesh, _mat(Color(0.35, 0.36, 0.34), 0.94, 0.0))

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var cs := CollisionShape3D.new()
	cs.name = "TerrainShape"
	cs.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

# ------------------------------------------------------------------------------
# 2. Draped Parking Lots & Parks / Courtyards / Mandela Greenway
# ------------------------------------------------------------------------------

func _append_polygon_surface(st: SurfaceTool, poly_enu: Array, y_offset: float) -> void:
	var pts2d := PackedVector2Array()
	for p in poly_enu:
		pts2d.append(Vector2(float(p[0]), float(p[1])))
	if pts2d.size() < 3:
		return
	var indices := Geometry2D.triangulate_polygon(pts2d)
	if indices.is_empty():
		return
	var i := 0
	while i + 2 < indices.size():
		var a := pts2d[indices[i]]
		var b := pts2d[indices[i + 1]]
		var c := pts2d[indices[i + 2]]
		var va := Vector3(a.x, sample_terrain_y(a.x, a.y) + y_offset, a.y)
		var vb := Vector3(b.x, sample_terrain_y(b.x, b.y) + y_offset, b.y)
		var vc := Vector3(c.x, sample_terrain_y(c.x, c.y) + y_offset, c.y)
		# Ensure upward (+Y) front-facing winding (clockwise viewed from +Y => cross_y <= 0)
		var cross_y := (vb - va).cross(vc - va).y
		if cross_y <= 0.0:
			st.add_vertex(va)
			st.add_vertex(vb)
			st.add_vertex(vc)
		else:
			st.add_vertex(va)
			st.add_vertex(vc)
			st.add_vertex(vb)
		i += 3

func _build_parks_and_parking() -> void:
	var st_park := SurfaceTool.new()
	st_park.begin(Mesh.PRIMITIVE_TRIANGLES)
	var park_count := 0
	for pk in _data.get("parks_and_greens", []):
		var poly: Array = pk["polygon_enu"]
		if poly.is_empty():
			continue
		if not _in_site_filter(float(poly[0][0]), float(poly[0][1])):
			continue
		_append_polygon_surface(st_park, poly, 0.08)
		park_count += 1
	if park_count > 0:
		st_park.generate_normals()
		_add_mesh_node("ParksAndCourtyards", st_park.commit(), _mat(Color(0.24, 0.37, 0.22), 0.92, 0.0))

	var st_lot := SurfaceTool.new()
	st_lot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lot_count := 0
	for lot in _data.get("parking_lots", []):
		var poly: Array = lot["polygon_enu"]
		if poly.is_empty():
			continue
		if not _in_site_filter(float(poly[0][0]), float(poly[0][1])):
			continue
		_append_polygon_surface(st_lot, poly, 0.09)
		lot_count += 1
	if lot_count > 0:
		st_lot.generate_normals()
		_add_mesh_node("ParkingLots", st_lot.commit(), _mat(Color(0.21, 0.22, 0.24), 0.90, 0.0))

# ------------------------------------------------------------------------------
# 3. Draped Real OSM Street Network, Mandela Parkway & Walkways
# ------------------------------------------------------------------------------

func _append_road_ribbon(st: SurfaceTool, pts: Array, half_w: float, y_offset: float) -> void:
	if pts.size() < 2:
		return
	for i in range(pts.size() - 1):
		var a := Vector2(float(pts[i][0]), float(pts[i][2]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][2]))
		var seg := b - a
		var slen := seg.length()
		if slen < 0.15:
			continue
		var dir := seg / slen
		var perp := Vector2(-dir.y, dir.x) * half_w
		var al := a + perp
		var ar := a - perp
		var bl := b + perp
		var br := b - perp
		var val := Vector3(al.x, sample_terrain_y(al.x, al.y) + y_offset, al.y)
		var var_ := Vector3(ar.x, sample_terrain_y(ar.x, ar.y) + y_offset, ar.y)
		var vbl := Vector3(bl.x, sample_terrain_y(bl.x, bl.y) + y_offset, bl.y)
		var vbr := Vector3(br.x, sample_terrain_y(br.x, br.y) + y_offset, br.y)
		# Upward-facing quad (clockwise viewed from +Y => cross_y <= 0)
		var cross_y := (vbl - val).cross(var_ - val).y
		if cross_y <= 0.0:
			st.add_vertex(val); st.add_vertex(vbl); st.add_vertex(var_)
			st.add_vertex(var_); st.add_vertex(vbl); st.add_vertex(vbr)
		else:
			st.add_vertex(val); st.add_vertex(var_); st.add_vertex(vbl)
			st.add_vertex(var_); st.add_vertex(vbr); st.add_vertex(vbl)

func _build_roads() -> void:
	var st_mandela := SurfaceTool.new()
	var st_streets := SurfaceTool.new()
	var st_service := SurfaceTool.new()
	var st_walks := SurfaceTool.new()
	st_mandela.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_streets.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_service.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_walks.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c_m := 0; var c_s := 0; var c_sv := 0; var c_w := 0
	for rd in _data.get("roads", []):
		var pts: Array = rd["points_enu"]
		if pts.size() < 2:
			continue
		if not _in_site_filter(float(pts[0][0]), float(pts[0][2])):
			continue
		var cat: String = str(rd["category"])
		var hw := float(rd["width_m"]) * 0.5
		if cat == "mandela_parkway":
			_append_road_ribbon(st_mandela, pts, hw, 0.16)
			c_m += 1
		elif cat == "service_access":
			_append_road_ribbon(st_service, pts, hw, 0.12)
			c_sv += 1
		elif cat == "walkway_sidewalk":
			_append_road_ribbon(st_walks, pts, hw, 0.13)
			c_w += 1
		else:
			_append_road_ribbon(st_streets, pts, hw, 0.15)
			c_s += 1

	if c_m > 0:
		st_mandela.generate_normals()
		_add_mesh_node("MandelaParkway_ModernCarriageways", st_mandela.commit(), _mat(Color(0.11, 0.12, 0.14), 0.88, 0.0))
	if c_s > 0:
		st_streets.generate_normals()
		_add_mesh_node("WestOaklandStreets", st_streets.commit(), _mat(Color(0.15, 0.16, 0.18), 0.90, 0.0))
	if c_sv > 0:
		st_service.generate_normals()
		_add_mesh_node("SiteAccessRoads", st_service.commit(), _mat(Color(0.24, 0.25, 0.27), 0.90, 0.0))
	if c_w > 0:
		st_walks.generate_normals()
		_add_mesh_node("SidewalksAndCourtyardWalkways", st_walks.commit(), _mat(Color(0.50, 0.49, 0.46), 0.90, 0.0))

# ------------------------------------------------------------------------------
# 4. Exact Extruded OSM Building Footprints (Grouped by Community Zone)
# ------------------------------------------------------------------------------

func _append_extruded_building(st_wall: SurfaceTool, st_roof: SurfaceTool, poly_enu: Array, base_y: float, height_m: float) -> void:
	var pts2d := PackedVector2Array()
	for p in poly_enu:
		pts2d.append(Vector2(float(p[0]), float(p[1])))
	if pts2d.size() < 3:
		return
	var top_y := base_y + height_m
	var skirt_y := base_y - 0.8 # embed cleanly into sloped terrain

	# Roof triangulation (facing +Y)
	var indices := Geometry2D.triangulate_polygon(pts2d)
	var i := 0
	while i + 2 < indices.size():
		var a := pts2d[indices[i]]
		var b := pts2d[indices[i + 1]]
		var c := pts2d[indices[i + 2]]
		var va := Vector3(a.x, top_y, a.y)
		var vb := Vector3(b.x, top_y, b.y)
		var vc := Vector3(c.x, top_y, c.y)
		var cross_y := (vb - va).cross(vc - va).y
		if cross_y <= 0.0:
			st_roof.add_vertex(va); st_roof.add_vertex(vb); st_roof.add_vertex(vc)
		else:
			st_roof.add_vertex(va); st_roof.add_vertex(vc); st_roof.add_vertex(vb)
		i += 3

	# Compute signed area to orient outward-facing walls (Godot 4 clockwise front-face)
	var signed_area := 0.0
	var n := pts2d.size()
	for k in range(n):
		var p1 := pts2d[k]
		var p2 := pts2d[(k + 1) % n]
		signed_area += (p1.x * p2.y - p2.x * p1.y)

	for k in range(n):
		var p1 := pts2d[k]
		var p2 := pts2d[(k + 1) % n]
		if p1.distance_to(p2) < 0.05:
			continue
		var v1b := Vector3(p1.x, skirt_y, p1.y)
		var v2b := Vector3(p2.x, skirt_y, p2.y)
		var v1t := Vector3(p1.x, top_y, p1.y)
		var v2t := Vector3(p2.x, top_y, p2.y)
		if signed_area > 0.0:
			st_wall.add_vertex(v1b); st_wall.add_vertex(v2b); st_wall.add_vertex(v2t)
			st_wall.add_vertex(v1b); st_wall.add_vertex(v2t); st_wall.add_vertex(v1t)
		else:
			st_wall.add_vertex(v1b); st_wall.add_vertex(v2t); st_wall.add_vertex(v2b)
			st_wall.add_vertex(v1b); st_wall.add_vertex(v1t); st_wall.add_vertex(v2t)

func _build_buildings() -> void:
	var zones := ["acorn", "cypress_village", "peralta_villa", "context"]
	var wall_sts := {}
	var roof_sts := {}
	var counts := {}
	for z in zones:
		var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES); wall_sts[z] = sw
		var sr := SurfaceTool.new(); sr.begin(Mesh.PRIMITIVE_TRIANGLES); roof_sts[z] = sr
		counts[z] = 0

	for b in _data.get("buildings", []):
		var z: String = str(b["zone"])
		var cen: Array = b["center_enu"]
		var cx := float(cen[0])
		var cz := float(cen[1])
		if not _in_site_filter(cx, cz):
			continue
		var base_y := sample_terrain_y(cx, cz)
		var h_m := float(b["height_m"])
		_append_extruded_building(wall_sts[z], roof_sts[z], b["footprint_enu"], base_y, h_m)
		counts[z] = int(counts[z]) + 1

	var wall_mats := {
		"acorn": _mat(Color(0.64, 0.37, 0.25), 0.84, 0.0),           # Warm Acorn terracotta-brick
		"cypress_village": _mat(Color(0.28, 0.48, 0.62), 0.80, 0.0), # Distinct Cypress Village coastal blue-slate
		"peralta_villa": _mat(Color(0.68, 0.59, 0.42), 0.84, 0.0),   # Warm Peralta Villa sand-ochre
		"context": _mat(Color(0.52, 0.51, 0.49), 0.88, 0.0),         # Muted West Oakland neighborhood context
	}
	var roof_mats := {
		"acorn": _mat(Color(0.36, 0.24, 0.19), 0.90, 0.0),
		"cypress_village": _mat(Color(0.18, 0.28, 0.36), 0.88, 0.0),
		"peralta_villa": _mat(Color(0.42, 0.37, 0.28), 0.90, 0.0),
		"context": _mat(Color(0.34, 0.34, 0.35), 0.92, 0.0),
	}
	for z in zones:
		if int(counts[z]) > 0:
			var sw: SurfaceTool = wall_sts[z]
			var sr: SurfaceTool = roof_sts[z]
			sw.generate_normals()
			sr.generate_normals()
			_add_mesh_node("Buildings_%s_Walls" % z, sw.commit(), wall_mats[z])
			_add_mesh_node("Buildings_%s_Roofs" % z, sr.commit(), roof_mats[z])

# ------------------------------------------------------------------------------
# 5. Verified Site Boundary Outlines (Acorn, Cypress Village, Peralta Villa, Memorial Park)
# ------------------------------------------------------------------------------

func _build_site_boundary_markers() -> void:
	var sites: Dictionary = _data.get("sites", {})
	var colors := {
		"acorn": Color(0.95, 0.42, 0.18),
		"cypress_village": Color(0.16, 0.72, 0.95),
		"peralta_villa": Color(0.92, 0.76, 0.24),
		"cypress_freeway_memorial_park": Color(0.22, 0.85, 0.42),
	}
	for sk in colors.keys():
		if not sites.has(sk):
			continue
		if site_mode == "acorn" and sk != "acorn":
			continue
		if site_mode == "cypress_village" and sk == "acorn":
			continue
		var poly: Array = sites[sk]["polygon_enu"]
		if poly.size() < 3:
			continue
		var ring := []
		for p in poly:
			ring.append([float(p[0]), 0.0, float(p[1])])
		ring.append([float(poly[0][0]), 0.0, float(poly[0][1])])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_road_ribbon(st, ring, 1.4, 0.34)
		st.generate_normals()
		_add_mesh_node("BoundaryOutline_%s" % sk, st.commit(), _mat(colors[sk], 0.5, 0.0, true))
