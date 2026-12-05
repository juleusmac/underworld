class_name OaklandRoadGeometryMath
extends RefCounted
## Pure shared convex polygon prism & mesh geometry helpers for M2 Oakland blocks.
## Shared identically by Collision Builder (headless) and Visual Builder (client)
## to prevent vertex drift across seams or duplicated polygon fan math.


static func polygon_xz_to_vec2(poly_xz: Array) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for p_var: Variant in poly_xz:
		var pair: Array = p_var as Array
		if pair.size() >= 2:
			pts.append(Vector2(float(pair[0]), float(pair[1])))
	return ensure_cw_xz(pts)


static func ensure_cw_xz(pts: Array[Vector2]) -> Array[Vector2]:
	## Ensures consistent winding around +Y up (signed area > 0 in XZ -> flip for upward outward normals).
	if pts.size() < 3:
		return pts
	var area2 := 0.0
	for i: int in range(pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		area2 += (a.x * b.y) - (b.x * a.y)
	if area2 < 0.0:
		var rev: Array[Vector2] = []
		for i: int in range(pts.size() - 1, -1, -1):
			rev.append(pts[i])
		return rev
	return pts


static func make_convex_prism_points(poly_xz: Array, y_bottom: float, y_top: float) -> PackedVector3Array:
	var pts := polygon_xz_to_vec2(poly_xz)
	var out := PackedVector3Array()
	if pts.size() < 3:
		return out
	for p: Vector2 in pts:
		out.append(Vector3(p.x, y_top, p.y))
		out.append(Vector3(p.x, y_bottom, p.y))
	return out


static func _ramp_y_at(pt: Vector2, start_xz: Vector2, end_xz: Vector2, start_y: float, end_y: float) -> float:
	var d := end_xz - start_xz
	var len_sq := d.length_squared()
	if len_sq < 1e-6:
		return start_y
	var t := clampf((pt - start_xz).dot(d) / len_sq, 0.0, 1.0)
	return lerpf(start_y, end_y, t)


static func make_sloped_ramp_prism_points(
	poly_xz: Array,
	start_xz: Vector2,
	end_xz: Vector2,
	start_y: float,
	end_y: float,
	thickness_m: float = 0.8
) -> PackedVector3Array:
	var pts := polygon_xz_to_vec2(poly_xz)
	var out := PackedVector3Array()
	if pts.size() < 3:
		return out
	for p: Vector2 in pts:
		var yt := _ramp_y_at(p, start_xz, end_xz, start_y, end_y)
		out.append(Vector3(p.x, yt, p.y))
		out.append(Vector3(p.x, yt - thickness_m, p.y))
	return out


static func append_convex_poly_to_surface_tool(
	st: SurfaceTool,
	poly_xz: Array,
	y_top: float,
	y_bottom: float = -1.0,
	include_sides: bool = false
) -> void:
	var pts := polygon_xz_to_vec2(poly_xz)
	if pts.size() < 3:
		return
	var n := pts.size()
	var up := Vector3.UP
	# Top cap fan
	for i: int in range(1, n - 1):
		st.set_normal(up)
		st.add_vertex(Vector3(pts[0].x, y_top, pts[0].y))
		st.set_normal(up)
		st.add_vertex(Vector3(pts[i + 1].x, y_top, pts[i + 1].y))
		st.set_normal(up)
		st.add_vertex(Vector3(pts[i].x, y_top, pts[i].y))

	if not include_sides:
		return

	# Vertical side skirts
	for i: int in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var edge := Vector3(b.x - a.x, 0.0, b.y - a.y)
		var out_n := Vector3(edge.z, 0.0, -edge.x).normalized()
		var t0 := Vector3(a.x, y_top, a.y)
		var t1 := Vector3(b.x, y_top, b.y)
		var b1 := Vector3(b.x, y_bottom, b.y)
		var b0 := Vector3(a.x, y_bottom, a.y)

		for tri_v: Vector3 in [t0, t1, b1, t0, b1, b0]:
			st.set_normal(out_n)
			st.add_vertex(tri_v)


static func append_sloped_ramp_to_surface_tool(
	st: SurfaceTool,
	poly_xz: Array,
	start_xz: Vector2,
	end_xz: Vector2,
	start_y: float,
	end_y: float,
	thickness_m: float = 0.8
) -> void:
	var pts := polygon_xz_to_vec2(poly_xz)
	if pts.size() < 3:
		return
	var n := pts.size()
	var dir := end_xz - start_xz
	var len_h := maxf(0.01, dir.length())
	var dir_n := dir / len_h
	var slope_vec := Vector3(dir_n.x * len_h, end_y - start_y, dir_n.y * len_h).normalized()
	var right_vec := Vector3(-dir_n.y, 0.0, dir_n.x)
	var up_n := right_vec.cross(slope_vec).normalized()
	if up_n.y < 0.0:
		up_n = -up_n

	var top_pts: Array[Vector3] = []
	var bot_pts: Array[Vector3] = []
	for p: Vector2 in pts:
		var yt := _ramp_y_at(p, start_xz, end_xz, start_y, end_y)
		top_pts.append(Vector3(p.x, yt, p.y))
		bot_pts.append(Vector3(p.x, yt - thickness_m, p.y))

	for i: int in range(1, n - 1):
		st.set_normal(up_n)
		st.add_vertex(top_pts[0])
		st.set_normal(up_n)
		st.add_vertex(top_pts[i + 1])
		st.set_normal(up_n)
		st.add_vertex(top_pts[i])

	for i: int in range(n):
		var j := (i + 1) % n
		var t0 := top_pts[i]
		var t1 := top_pts[j]
		var b1 := bot_pts[j]
		var b0 := bot_pts[i]
		var edge := Vector3(t1.x - t0.x, 0.0, t1.z - t0.z)
		var out_n := Vector3(edge.z, 0.0, -edge.x).normalized()
		for tri_v: Vector3 in [t0, t1, b1, t0, b1, b0]:
			st.set_normal(out_n)
			st.add_vertex(tri_v)
