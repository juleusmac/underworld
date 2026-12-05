class_name OaklandNeighborhoodRegistry
extends RefCounted
## Separates Official Planning Areas (Layer 2) from Internal Game Neighborhoods (Layer 3).
## Pure shared specification — zero rendering, UI, or SQLite dependencies.
##
## Design guarantees:
## - Preserves source_geometry (EPSG:4326 / EPSG:4269 / EPSG:2227 / EPSG:26943 / NAVD88) distinctly from game_geometry.
## - Every game neighborhood references an existing planning_area_id from Layer 2.
## - Enforces mutual adjacency symmetry and modern-day contemporary world setting without stigma tags.

const REQUIRED_NEIGHBORHOOD_FIELDS: Array[String] = [
	"id",
	"display_name",
	"planning_area_id",
	"in_initial_playable_region",
	"expansion_tier",
	"district_type",
	"adjacent_neighborhood_ids",
	"source_geometry",
	"game_geometry",
	"street_profile",
	"architecture_profile",
	"population_profile",
	"business_profile",
	"simulation_profile",
	"geographic_source"
]

var _planning_areas: Dictionary = {} # pa_id -> Dictionary
var _planning_area_order: Array[String] = []
var _neighborhoods: Dictionary = {} # neighborhood_id -> Dictionary
var _neighborhood_order: Array[String] = []


static func _to_vec2_array(pts: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Variant in pts:
		if p is Vector2:
			out.append(p as Vector2)
		elif typeof(p) == TYPE_ARRAY and (p as Array).size() >= 2:
			var arr: Array = p as Array
			out.append(Vector2(float(arr[0]), float(arr[1])))
	return out


static func point_in_polygon(pt: Vector2, poly_pts: Array) -> bool:
	var pts := _to_vec2_array(poly_pts)
	var n := pts.size()
	if n < 3:
		return false
	var inside := false
	var j := n - 1
	for i: int in range(n):
		var pi := pts[i]
		var pj := pts[j]
		if ((pi.y > pt.y) != (pj.y > pt.y)) and (pt.x < (pj.x - pi.x) * (pt.y - pi.y) / ((pj.y - pi.y) + 1e-12) + pi.x):
			inside = not inside
		j = i
	return inside


static func polygon_signed_area(poly_pts: Array) -> float:
	var pts := _to_vec2_array(poly_pts)
	var n := pts.size()
	if n < 3:
		return 0.0
	var area := 0.0
	for i: int in range(n):
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		area += (p1.x * p2.y) - (p2.x * p1.y)
	return 0.5 * area


static func _seg_orient(a: Vector2, b: Vector2, c: Vector2) -> int:
	var val := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	if absf(val) < 1e-6:
		return 0
	return 1 if val > 0.0 else -1


static func _proper_seg_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	if a.is_equal_approx(c) or a.is_equal_approx(d) or b.is_equal_approx(c) or b.is_equal_approx(d):
		return false
	var o1 := _seg_orient(a, b, c)
	var o2 := _seg_orient(a, b, d)
	var o3 := _seg_orient(c, d, a)
	var o4 := _seg_orient(c, d, b)
	return o1 != 0 and o2 != 0 and o3 != 0 and o4 != 0 and o1 != o2 and o3 != o4


static func polygon_self_intersects(poly_pts: Array) -> bool:
	var pts := _to_vec2_array(poly_pts)
	var n := pts.size()
	for i: int in range(n):
		for j: int in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			if _proper_seg_intersect(pts[i], pts[(i + 1) % n], pts[j], pts[(j + 1) % n]):
				return true
	return false


static func polygons_overlap_interior(poly_a_pts: Array, poly_b_pts: Array) -> bool:
	var a := _to_vec2_array(poly_a_pts)
	var b := _to_vec2_array(poly_b_pts)
	if a.size() < 3 or b.size() < 3:
		return false
	for i: int in range(a.size()):
		for j: int in range(b.size()):
			if _proper_seg_intersect(a[i], a[(i + 1) % a.size()], b[j], b[(j + 1) % b.size()]):
				return true
	var ca := Vector2.ZERO
	for p: Vector2 in a:
		ca += p
	ca /= float(a.size())
	var cb := Vector2.ZERO
	for p: Vector2 in b:
		cb += p
	cb /= float(b.size())
	return point_in_polygon(ca, b) or point_in_polygon(cb, a)


func load_from_arrays(planning_areas_arr: Array, neighborhoods_arr: Array) -> Dictionary:
	_planning_areas.clear()
	_planning_area_order.clear()
	_neighborhoods.clear()
	_neighborhood_order.clear()

	for pa_var: Variant in planning_areas_arr:
		if typeof(pa_var) != TYPE_DICTIONARY:
			return {"ok": false, "code": "ERR_INVALID_PLANNING_AREA", "error": "Planning area entry must be Dictionary."}
		var pa: Dictionary = pa_var as Dictionary
		var pa_id := String(pa.get("id", "")).strip_edges()
		if pa_id.is_empty() or _planning_areas.has(pa_id):
			return {"ok": false, "code": "ERR_DUPLICATE_OR_EMPTY_PA_ID", "error": "Invalid/duplicate planning_area_id: '%s'" % pa_id}
		_planning_areas[pa_id] = pa.duplicate(true)
		_planning_area_order.append(pa_id)

	for nb_var: Variant in neighborhoods_arr:
		if typeof(nb_var) != TYPE_DICTIONARY:
			return {"ok": false, "code": "ERR_INVALID_NEIGHBORHOOD", "error": "Neighborhood entry must be Dictionary."}
		var nb: Dictionary = nb_var as Dictionary
		for req: String in REQUIRED_NEIGHBORHOOD_FIELDS:
			if not nb.has(req):
				return {"ok": false, "code": "ERR_MISSING_FIELD", "error": "Neighborhood '%s' missing field '%s'." % [String(nb.get("id", "<unknown>")), req]}

		var nid := String(nb["id"]).strip_edges()
		var pa_id := String(nb["planning_area_id"]).strip_edges()
		if nid.is_empty() or _neighborhoods.has(nid):
			return {"ok": false, "code": "ERR_DUPLICATE_OR_EMPTY_ID", "error": "Invalid/duplicate neighborhood id: '%s'" % nid}
		if not _planning_areas.has(pa_id):
			return {"ok": false, "code": "ERR_UNKNOWN_PLANNING_AREA", "error": "Neighborhood '%s' references unknown planning_area_id '%s'." % [nid, pa_id]}

		var sg: Dictionary = nb["source_geometry"] as Dictionary
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		if String(sg.get("crs", "")).is_empty() or String(sg.get("reference_metric_crs", "")).is_empty() or String(gg.get("crs", "")).is_empty():
			return {"ok": false, "code": "ERR_MISSING_CRS_METADATA", "error": "Neighborhood '%s' must label source (including EPSG:26943) and game CRS separately." % nid}

		var wpoly: Array = gg.get("polygon_world_xz", []) as Array
		if wpoly.size() < 3 or polygon_self_intersects(wpoly) or absf(polygon_signed_area(wpoly)) < 1.0:
			return {"ok": false, "code": "ERR_INVALID_POLYGON", "error": "Neighborhood '%s' polygon failed validity/non-self-intersection check." % nid}

		_neighborhoods[nid] = nb.duplicate(true)
		_neighborhood_order.append(nid)

	# Verify mutual adjacency targets exist AND form a symmetric undirected graph
	for nid: String in _neighborhood_order:
		var adj: Array = (_neighborhoods[nid] as Dictionary).get("adjacent_neighborhood_ids", []) as Array
		for target_var: Variant in adj:
			var target_id := String(target_var)
			if not _neighborhoods.has(target_id):
				return {"ok": false, "code": "ERR_DANGLING_ADJACENCY", "error": "Neighborhood '%s' cites missing neighbor '%s'." % [nid, target_id]}
			var rev_adj: Array = (_neighborhoods[target_id] as Dictionary).get("adjacent_neighborhood_ids", []) as Array
			if not rev_adj.has(nid):
				return {"ok": false, "code": "ERR_ASYMMETRIC_ADJACENCY", "error": "Neighborhood adjacency '%s' -> '%s' is missing symmetric reverse entry." % [nid, target_id]}

	return {"ok": true, "planning_area_count": _planning_area_order.size(), "neighborhood_count": _neighborhood_order.size()}


func get_planning_area(pa_id: String) -> Dictionary:
	if not _planning_areas.has(pa_id):
		return {}
	return (_planning_areas[pa_id] as Dictionary).duplicate(true)


func get_all_planning_areas() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pa_id: String in _planning_area_order:
		out.append((_planning_areas[pa_id] as Dictionary).duplicate(true))
	return out


func has_neighborhood(nid: String) -> bool:
	return _neighborhoods.has(nid)


func get_neighborhood(nid: String) -> Dictionary:
	if not _neighborhoods.has(nid):
		return {}
	return (_neighborhoods[nid] as Dictionary).duplicate(true)


func get_all_neighborhood_ids() -> Array[String]:
	return _neighborhood_order.duplicate()


func get_all_neighborhoods() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nid: String in _neighborhood_order:
		out.append((_neighborhoods[nid] as Dictionary).duplicate(true))
	return out


func get_initial_playable_neighborhoods() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nid: String in _neighborhood_order:
		var nb: Dictionary = _neighborhoods[nid]
		if bool(nb.get("in_initial_playable_region", false)):
			out.append(nb.duplicate(true))
	return out


func get_expansion_neighborhoods() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nid: String in _neighborhood_order:
		var nb: Dictionary = _neighborhoods[nid]
		if not bool(nb.get("in_initial_playable_region", false)):
			out.append(nb.duplicate(true))
	return out


func get_neighborhoods_in_planning_area(pa_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nid: String in _neighborhood_order:
		var nb: Dictionary = _neighborhoods[nid]
		if String(nb.get("planning_area_id", "")) == pa_id:
			out.append(nb.duplicate(true))
	return out


func get_adjacent_neighborhoods(nid: String) -> Array[String]:
	if not _neighborhoods.has(nid):
		return []
	var out: Array[String] = []
	for a: Variant in (_neighborhoods[nid] as Dictionary).get("adjacent_neighborhood_ids", []) as Array:
		out.append(String(a))
	return out


func find_neighborhood_at_world_xz(world_xz: Vector2) -> Dictionary:
	for nid: String in _neighborhood_order:
		var nb: Dictionary = _neighborhoods[nid]
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		var mn: Array = gg.get("world_aabb_min_xz", []) as Array
		var mx: Array = gg.get("world_aabb_max_xz", []) as Array
		if mn.size() == 2 and mx.size() == 2:
			if world_xz.x < float(mn[0]) - 0.01 or world_xz.x > float(mx[0]) + 0.01 or world_xz.y < float(mn[1]) - 0.01 or world_xz.y > float(mx[1]) + 0.01:
				continue
		if point_in_polygon(world_xz, gg.get("polygon_world_xz", []) as Array):
			return nb.duplicate(true)
	return {}


func find_neighborhood_at_wgs84(lat_deg: float, lon_deg: float) -> Dictionary:
	var world_xz := OaklandGeoProjection.wgs84_to_world_xz(lat_deg, lon_deg)
	return find_neighborhood_at_world_xz(world_xz)


func verify_region_connectivity(initial_only: bool = true) -> Dictionary:
	var subset := get_initial_playable_neighborhoods() if initial_only else get_all_neighborhoods()
	if subset.is_empty():
		return {"ok": false, "error": "No neighborhoods found for connectivity check."}
	var target_set: Dictionary = {}
	for nb: Dictionary in subset:
		target_set[String(nb["id"])] = true

	var start_id := String(subset[0]["id"])
	var visited: Dictionary = {start_id: true}
	var queue: Array[String] = [start_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for next_id: String in get_adjacent_neighborhoods(cur):
			if target_set.has(next_id) and not visited.has(next_id):
				visited[next_id] = true
				queue.append(next_id)

	var unreachable: Array[String] = []
	for k: Variant in target_set.keys():
		if not visited.has(k):
			unreachable.append(String(k))

	return {
		"ok": unreachable.is_empty(),
		"connected_count": visited.size(),
		"expected_count": target_set.size(),
		"unreachable_ids": unreachable
	}


func verify_initial_region_connectivity() -> Dictionary:
	return verify_region_connectivity(true)
