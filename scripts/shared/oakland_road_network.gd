class_name OaklandRoadNetwork
extends RefCounted
## Phase 4 M2 Oakland Road Network specification loader & query API.
## Pure shared specification — zero rendering, UI, or SQLite dependencies.
##
## Strictly separates:
## 1) Road Geometry (corridors & segments anchored in canonical EPSG:26943 + exact GRS80 ENU world XZ)
## 2) Vehicle Lane Graph (directed unidirectional travel/ramp lanes, speed limits, turn links)
## 3) Pedestrian Navigation Graph (continuous sidewalks + intersection crosswalks, freeway-free)
## 4) Intersections & Control (signalized hubs, freeway interchanges, ramp terminals, turn rules)
## 5) 120m x 120m Block Manifests & Boundary Seam Contracts

const DEFAULT_ROAD_NETWORK_PATH := "res://data/world/oakland_road_network_m2_v1.json"

var _raw_doc: Dictionary = {}
var _loaded: bool = false
var _last_error: String = ""

var _corridors_by_id: Dictionary = {}
var _segments_by_id: Dictionary = {}
var _intersections_by_id: Dictionary = {}
var _lanes_by_id: Dictionary = {}
var _outgoing_links_by_lane: Dictionary = {}
var _ped_nodes_by_id: Dictionary = {}
var _ped_adj_by_node: Dictionary = {}
var _block_manifests_by_key: Dictionary = {}
var _populated_block_coords: Array[Vector2i] = []


static func load_default() -> OaklandRoadNetwork:
	var net := OaklandRoadNetwork.new()
	net.load_from_path(DEFAULT_ROAD_NETWORK_PATH)
	return net


func load_from_path(res_path: String = DEFAULT_ROAD_NETWORK_PATH) -> Dictionary:
	_loaded = false
	_last_error = ""
	_clear_indices()

	if not FileAccess.file_exists(res_path):
		_last_error = "Missing Oakland M2 road network dataset: %s" % res_path
		return {"ok": false, "code": "ERR_MISSING_ROAD_DATA", "error": _last_error}

	var raw_text := FileAccess.get_file_as_string(res_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_last_error = "Malformed JSON in %s" % res_path
		return {"ok": false, "code": "ERR_MALFORMED_ROAD_JSON", "error": _last_error}

	_raw_doc = parsed as Dictionary
	for req_key: String in [
		"schema_version",
		"projection_spec",
		"road_geometry",
		"vehicle_lane_graph",
		"pedestrian_navigation_graph",
		"intersections",
		"block_manifests"
	]:
		if not _raw_doc.has(req_key):
			_last_error = "Road network dataset missing required key '%s'." % req_key
			return {"ok": false, "code": "ERR_MISSING_ROAD_KEY", "error": _last_error}

	_build_indices()
	_loaded = true
	return {
		"ok": true,
		"corridor_count": _corridors_by_id.size(),
		"segment_count": _segments_by_id.size(),
		"intersection_count": _intersections_by_id.size(),
		"vehicle_lane_count": _lanes_by_id.size(),
		"pedestrian_node_count": _ped_nodes_by_id.size(),
		"populated_block_count": _populated_block_coords.size()
	}


func _clear_indices() -> void:
	_corridors_by_id.clear()
	_segments_by_id.clear()
	_intersections_by_id.clear()
	_lanes_by_id.clear()
	_outgoing_links_by_lane.clear()
	_ped_nodes_by_id.clear()
	_ped_adj_by_node.clear()
	_block_manifests_by_key.clear()
	_populated_block_coords.clear()


func _build_indices() -> void:
	var rg: Dictionary = _raw_doc.get("road_geometry", {}) as Dictionary
	for c_var: Variant in (rg.get("corridors", []) as Array):
		var c: Dictionary = c_var as Dictionary
		_corridors_by_id[String(c.get("id", ""))] = c

	for s_var: Variant in (rg.get("segments", []) as Array):
		var s: Dictionary = s_var as Dictionary
		_segments_by_id[String(s.get("id", ""))] = s

	for ix_var: Variant in (_raw_doc.get("intersections", []) as Array):
		var ix: Dictionary = ix_var as Dictionary
		_intersections_by_id[String(ix.get("id", ""))] = ix

	var vg: Dictionary = _raw_doc.get("vehicle_lane_graph", {}) as Dictionary
	for l_var: Variant in (vg.get("vehicle_lanes", []) as Array):
		var l: Dictionary = l_var as Dictionary
		var lid := String(l.get("id", ""))
		_lanes_by_id[lid] = l
		_outgoing_links_by_lane[lid] = []

	for lnk_var: Variant in (vg.get("lane_links", []) as Array):
		var lnk: Dictionary = lnk_var as Dictionary
		var from_id := String(lnk.get("from_lane_id", ""))
		if _outgoing_links_by_lane.has(from_id):
			(_outgoing_links_by_lane[from_id] as Array).append(lnk)

	var pg: Dictionary = _raw_doc.get("pedestrian_navigation_graph", {}) as Dictionary
	for pn_var: Variant in (pg.get("pedestrian_nodes", []) as Array):
		var pn: Dictionary = pn_var as Dictionary
		var pid := String(pn.get("id", ""))
		_ped_nodes_by_id[pid] = pn
		_ped_adj_by_node[pid] = []

	for pe_var: Variant in (pg.get("pedestrian_edges", []) as Array):
		var pe: Dictionary = pe_var as Dictionary
		var u := String(pe.get("from_node", ""))
		var v := String(pe.get("to_node", ""))
		var cost := float(pe.get("length_m", 1.0))
		if _ped_adj_by_node.has(u) and _ped_adj_by_node.has(v):
			(_ped_adj_by_node[u] as Array).append({"to": v, "cost": cost, "edge": pe})
			if bool(pe.get("bidirectional", true)):
				(_ped_adj_by_node[v] as Array).append({"to": u, "cost": cost, "edge": pe})

	var bm: Dictionary = _raw_doc.get("block_manifests", {}) as Dictionary
	for b_key: Variant in bm.keys():
		var k_str := String(b_key)
		var b_rec: Dictionary = bm[b_key] as Dictionary
		_block_manifests_by_key[k_str] = b_rec
		var coords_arr: Array = b_rec.get("block_coords", [0, 0]) as Array
		if coords_arr.size() == 2:
			_populated_block_coords.append(Vector2i(int(coords_arr[0]), int(coords_arr[1])))


func is_loaded() -> bool:
	return _loaded


func get_last_error() -> String:
	return _last_error


func get_projection_spec() -> Dictionary:
	return (_raw_doc.get("projection_spec", {}) as Dictionary).duplicate(true)


func get_era_setting_policy() -> Dictionary:
	return (_raw_doc.get("era_and_setting_policy", {}) as Dictionary).duplicate(true)


func get_initial_playable_districts_covered() -> Array:
	return (_raw_doc.get("initial_playable_districts_covered", []) as Array).duplicate()


func get_walkable_world_bounds() -> Dictionary:
	var ps: Dictionary = _raw_doc.get("projection_spec", {}) as Dictionary
	var wb: Dictionary = ps.get("walkable_world_bounds", {}) as Dictionary
	var mn: Array = wb.get("min", [-655.0, -8.0, -480.0]) as Array
	var mx: Array = wb.get("max", [680.0, 64.0, 405.0]) as Array
	return {
		"min": Vector3(float(mn[0]), float(mn[1]), float(mn[2])),
		"max": Vector3(float(mx[0]), float(mx[1]), float(mx[2]))
	}


# --- Layer 1: Road Geometry API ---

func get_corridors() -> Array:
	return _corridors_by_id.values()


func get_corridor(corridor_id: String) -> Dictionary:
	return _corridors_by_id.get(corridor_id, {}) as Dictionary


func get_segments() -> Array:
	return _segments_by_id.values()


func get_segment(segment_id: String) -> Dictionary:
	return _segments_by_id.get(segment_id, {}) as Dictionary


func get_segments_for_district(district_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for seg_var: Variant in _segments_by_id.values():
		var seg: Dictionary = seg_var as Dictionary
		if district_id in (seg.get("district_ids", []) as Array):
			out.append(seg)
	return out


# --- Layer 2: Vehicle Lane Graph API ---

func get_vehicle_lanes() -> Array:
	return _lanes_by_id.values()


func get_vehicle_lane(lane_id: String) -> Dictionary:
	return _lanes_by_id.get(lane_id, {}) as Dictionary


func get_lane_links() -> Array:
	var vg: Dictionary = _raw_doc.get("vehicle_lane_graph", {}) as Dictionary
	return vg.get("lane_links", []) as Array


func get_outgoing_lane_links(lane_id: String) -> Array:
	return _outgoing_links_by_lane.get(lane_id, []) as Array


func find_vehicle_lane_path(from_lane_id: String, to_lane_id: String) -> Array[String]:
	if not _lanes_by_id.has(from_lane_id) or not _lanes_by_id.has(to_lane_id):
		return []
	if from_lane_id == to_lane_id:
		return [from_lane_id]

	# BFS / Dijkstra shortest path over travel time
	var dist := {from_lane_id: 0.0}
	var prev := {}
	var frontier: Array[String] = [from_lane_id]
	while not frontier.is_empty():
		var best_idx := 0
		var best_d := float(dist[frontier[0]])
		for i: int in range(1, frontier.size()):
			var d_i := float(dist[frontier[i]])
			if d_i < best_d:
				best_d = d_i
				best_idx = i
		var cur := frontier[best_idx]
		frontier.remove_at(best_idx)
		if cur == to_lane_id:
			break
		for lnk_var: Variant in get_outgoing_lane_links(cur):
			var lnk: Dictionary = lnk_var as Dictionary
			var nxt := String(lnk.get("to_lane_id", ""))
			if not _lanes_by_id.has(nxt):
				continue
			var edge_cost := float((_lanes_by_id[nxt] as Dictionary).get("cost_seconds", 1.0)) + 0.5
			var cand := best_d + edge_cost
			if not dist.has(nxt) or cand < float(dist[nxt]):
				dist[nxt] = cand
				prev[nxt] = cur
				if not (nxt in frontier):
					frontier.append(nxt)

	if not prev.has(to_lane_id):
		return []
	var rev_path: Array[String] = []
	var step := to_lane_id
	while step != "":
		rev_path.append(step)
		step = String(prev.get(step, ""))
	rev_path.reverse()
	return rev_path


# --- Layer 3: Pedestrian Navigation Graph API ---

func get_pedestrian_nodes() -> Array:
	return _ped_nodes_by_id.values()


func get_pedestrian_node(node_id: String) -> Dictionary:
	return _ped_nodes_by_id.get(node_id, {}) as Dictionary


func get_pedestrian_edges() -> Array:
	var pg: Dictionary = _raw_doc.get("pedestrian_navigation_graph", {}) as Dictionary
	return pg.get("pedestrian_edges", []) as Array


func get_pedestrian_nodes_in_district(district_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pn_var: Variant in _ped_nodes_by_id.values():
		var pn: Dictionary = pn_var as Dictionary
		if String(pn.get("district_id", "")) == district_id:
			out.append(pn)
	return out


func find_pedestrian_path(from_node_id: String, to_node_id: String) -> Array[String]:
	if not _ped_nodes_by_id.has(from_node_id) or not _ped_nodes_by_id.has(to_node_id):
		return []
	if from_node_id == to_node_id:
		return [from_node_id]

	var dist := {from_node_id: 0.0}
	var prev := {}
	var frontier: Array[String] = [from_node_id]
	while not frontier.is_empty():
		var best_idx := 0
		var best_d := float(dist[frontier[0]])
		for i: int in range(1, frontier.size()):
			var d_i := float(dist[frontier[i]])
			if d_i < best_d:
				best_d = d_i
				best_idx = i
		var cur := frontier[best_idx]
		frontier.remove_at(best_idx)
		if cur == to_node_id:
			break
		for nb_var: Variant in (_ped_adj_by_node.get(cur, []) as Array):
			var nb: Dictionary = nb_var as Dictionary
			var nxt := String(nb.get("to", ""))
			var cand := best_d + float(nb.get("cost", 1.0))
			if not dist.has(nxt) or cand < float(dist[nxt]):
				dist[nxt] = cand
				prev[nxt] = cur
				if not (nxt in frontier):
					frontier.append(nxt)

	if not prev.has(to_node_id):
		return []
	var rev_path: Array[String] = []
	var step := to_node_id
	while step != "":
		rev_path.append(step)
		step = String(prev.get(step, ""))
	rev_path.reverse()
	return rev_path


# --- Layer 4: Intersections & Control API ---

func get_intersections() -> Array:
	return _intersections_by_id.values()


func get_intersection(ix_id: String) -> Dictionary:
	return _intersections_by_id.get(ix_id, {}) as Dictionary


func get_intersections_in_district(district_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ix_var: Variant in _intersections_by_id.values():
		var ix: Dictionary = ix_var as Dictionary
		if String(ix.get("district_id", "")) == district_id:
			out.append(ix)
	return out


# --- Layer 5/6: 120m x 120m Block Manifest & Seam Contracts ---

static func block_key(block_coords: Vector2i) -> String:
	return "%d,%d" % [block_coords.x, block_coords.y]


func get_populated_block_coords() -> Array[Vector2i]:
	return _populated_block_coords.duplicate()


func has_block(block_coords: Vector2i) -> bool:
	return _block_manifests_by_key.has(block_key(block_coords))


func get_block_manifest(block_coords: Vector2i) -> Dictionary:
	return _block_manifests_by_key.get(block_key(block_coords), {}) as Dictionary


func get_block_seams(block_coords: Vector2i) -> Dictionary:
	var man := get_block_manifest(block_coords)
	return man.get("seams", {}) as Dictionary


func is_block_touching_water(block_coords: Vector2i, world_map: OaklandWorldMap = null) -> bool:
	var wm := world_map if world_map != null else OaklandWorldMap.load_default()
	if not wm.is_loaded():
		return false
	var center := OaklandGeoProjection.block_coords_to_world_center(block_coords)
	for dx: float in [-45.0, 0.0, 45.0]:
		for dz: float in [-45.0, 0.0, 45.0]:
			if wm.is_point_in_lake_merritt(Vector2(center.x + dx, center.z + dz)):
				return true
	return false


func verify_seam_continuity(tolerance_m: float = 0.001) -> Dictionary:
	## Verifies every shared seam between block (bx,bz) East <-> (bx+1,bz) West and
	## South <-> (bx,bz+1) North matches in segment IDs, world position, width, and elevation.
	var checked_pairs := 0
	var mismatches: Array[String] = []
	for bc: Vector2i in _populated_block_coords:
		var m_a := get_block_manifest(bc)
		var seams_a: Dictionary = m_a.get("seams", {}) as Dictionary

		# East <-> West pair
		var east_arr: Array = seams_a.get("east", []) as Array
		if not east_arr.is_empty():
			checked_pairs += 1
			var nb_e := bc + Vector2i(1, 0)
			if not has_block(nb_e):
				mismatches.append("Missing eastern neighbor %s for %s" % [nb_e, bc])
			else:
				var west_b: Array = (get_block_seams(nb_e).get("west", []) as Array)
				if east_arr.size() != west_b.size():
					mismatches.append("Seam count mismatch %s East (%d) vs %s West (%d)" % [bc, east_arr.size(), nb_e, west_b.size()])
				else:
					for i: int in range(east_arr.size()):
						var sa: Dictionary = east_arr[i] as Dictionary
						var sb: Dictionary = west_b[i] as Dictionary
						if String(sa.get("segment_id", "")) != String(sb.get("segment_id", "")):
							mismatches.append("Seam segment mismatch at %s East[%d]" % [bc, i])
						else:
							var wa: Array = sa["world_pos"] as Array
							var wb: Array = sb["world_pos"] as Array
							var pa := Vector3(float(wa[0]), float(wa[1]), float(wa[2]))
							var pb := Vector3(float(wb[0]), float(wb[1]), float(wb[2]))
							if pa.distance_to(pb) > tolerance_m or absf(float(sa["road_width_m"]) - float(sb["road_width_m"])) > tolerance_m:
								mismatches.append("Seam geometry mismatch between %s and %s on %s" % [bc, nb_e, sa["segment_id"]])

		# South <-> North pair
		var south_arr: Array = seams_a.get("south", []) as Array
		if not south_arr.is_empty():
			checked_pairs += 1
			var nb_s := bc + Vector2i(0, 1)
			if not has_block(nb_s):
				mismatches.append("Missing southern neighbor %s for %s" % [nb_s, bc])
			else:
				var north_b: Array = (get_block_seams(nb_s).get("north", []) as Array)
				if south_arr.size() != north_b.size():
					mismatches.append("Seam count mismatch %s South (%d) vs %s North (%d)" % [bc, south_arr.size(), nb_s, north_b.size()])
				else:
					for i: int in range(south_arr.size()):
						var sa: Dictionary = south_arr[i] as Dictionary
						var sb: Dictionary = north_b[i] as Dictionary
						if String(sa.get("segment_id", "")) != String(sb.get("segment_id", "")):
							mismatches.append("Seam segment mismatch at %s South[%d]" % [bc, i])
						else:
							var wa: Array = sa["world_pos"] as Array
							var wb: Array = sb["world_pos"] as Array
							var pa := Vector3(float(wa[0]), float(wa[1]), float(wa[2]))
							var pb := Vector3(float(wb[0]), float(wb[1]), float(wb[2]))
							if pa.distance_to(pb) > tolerance_m or absf(float(sa["road_width_m"]) - float(sb["road_width_m"])) > tolerance_m:
								mismatches.append("Seam geometry mismatch between %s and %s on %s" % [bc, nb_s, sa["segment_id"]])

	return {"ok": mismatches.is_empty(), "checked_seams": checked_pairs, "mismatches": mismatches}


func verify_turn_legality(links_override: Array = []) -> Dictionary:
	## Validates every lane_link for intersection topology binding, no same-segment U-turns,
	## no illegal grade jumps without ramp connectors, turn angles <= 125 deg, and maneuver matching.
	var errs: Array[String] = []
	var links_to_check: Array = get_lane_links() if links_override.is_empty() else links_override
	var max_turn_deg := 0.0
	for lnk_var: Variant in links_to_check:
		var lnk: Dictionary = lnk_var as Dictionary
		var lid := String(lnk.get("id", ""))
		var fid := String(lnk.get("from_lane_id", ""))
		var tid := String(lnk.get("to_lane_id", ""))
		var ix_id := String(lnk.get("intersection_id", ""))
		if not _lanes_by_id.has(fid) or not _lanes_by_id.has(tid):
			errs.append("Turn link '%s' references missing lane(s)." % lid)
			continue
		var la: Dictionary = _lanes_by_id[fid] as Dictionary
		var lb: Dictionary = _lanes_by_id[tid] as Dictionary
		if String(la.get("segment_id", "")) == String(lb.get("segment_id", "")):
			errs.append("Illegal same-segment U-turn on link '%s'." % lid)
		if ix_id == "block_0_0_civic_hub":
			if not String(la.get("to_intersection_id", "")).begins_with("ix_block0_") or not String(lb.get("from_intersection_id", "")).begins_with("ix_block0_"):
				errs.append("Illegal portal binding on block_0_0_civic_hub link '%s'." % lid)
		else:
			if String(la.get("to_intersection_id", "")) != ix_id or String(lb.get("from_intersection_id", "")) != ix_id:
				errs.append("Wrong-way intersection mismatch on link '%s' (ix='%s')." % [lid, ix_id])
		if int(la.get("grade_level", 0)) != int(lb.get("grade_level", 0)) and String(la.get("road_class", "")) != "ramp" and String(lb.get("road_class", "")) != "ramp":
			errs.append("Illegal grade-level jump without ramp on link '%s'." % lid)

		var wa: Array = la.get("world_waypoints", []) as Array
		var wb: Array = lb.get("world_waypoints", []) as Array
		if wa.size() >= 2 and wb.size() >= 2:
			var va := Vector2(float(wa[1][0]) - float(wa[0][0]), float(wa[1][2]) - float(wa[0][2]))
			var vb := Vector2(float(wb[1][0]) - float(wb[0][0]), float(wb[1][2]) - float(wb[0][2]))
			if va.length() > 0.01 and vb.length() > 0.01:
				var signed_deg := rad_to_deg(va.angle_to(vb))
				max_turn_deg = maxf(max_turn_deg, absf(signed_deg))
				if absf(signed_deg) > 125.0:
					errs.append("Turn angle %.2f deg exceeds 125 deg ceiling on link '%s'." % [absf(signed_deg), lid])
				var exp_m := "straight" if absf(signed_deg) < 35.0 else ("right_turn" if signed_deg > 0.0 else "left_turn")
				if String(lnk.get("maneuver", "")) != exp_m:
					errs.append("Turn maneuver mismatch on link '%s': got '%s', expected '%s' (%.1f deg)." % [lid, lnk.get("maneuver", ""), exp_m, signed_deg])

	return {"ok": errs.is_empty(), "errors": errs, "checked_links": links_to_check.size(), "max_turn_deg": max_turn_deg}


func verify_grade_separation(extra_segments: Array = []) -> Dictionary:
	## Detects any 2D segment centerline crossings without a shared intersection node and asserts
	## vertical separation >= 4.5 m (zero false at-grade crossings between freeways and surface streets).
	var errs: Array[String] = []
	var segs: Array = get_segments().duplicate()
	segs.append_array(extra_segments)
	var grade_separated_count := 0
	for i: int in range(segs.size()):
		var sa: Dictionary = segs[i] as Dictionary
		var na1 := String(sa.get("start_intersection_id", ""))
		var na2 := String(sa.get("end_intersection_id", ""))
		var ca: Array = (sa.get("game_geometry", {}) as Dictionary).get("centerline_world_pos", []) as Array
		if ca.size() < 2:
			continue
		var a0 := Vector2(float(ca[0][0]), float(ca[0][2]))
		var a1 := Vector2(float(ca[1][0]), float(ca[1][2]))
		var ya := 0.5 * (float(sa.get("start_y", 0.0)) + float(sa.get("end_y", 0.0)))
		for j: int in range(i + 1, segs.size()):
			var sb: Dictionary = segs[j] as Dictionary
			var nb1 := String(sb.get("start_intersection_id", ""))
			var nb2 := String(sb.get("end_intersection_id", ""))
			if na1 == nb1 or na1 == nb2 or na2 == nb1 or na2 == nb2:
				continue
			var cb: Array = (sb.get("game_geometry", {}) as Dictionary).get("centerline_world_pos", []) as Array
			if cb.size() < 2:
				continue
			var b0 := Vector2(float(cb[0][0]), float(cb[0][2]))
			var b1 := Vector2(float(cb[1][0]), float(cb[1][2]))
			var hit: Variant = Geometry2D.segment_intersects_segment(a0, a1, b0, b1)
			if hit != null:
				var yb := 0.5 * (float(sb.get("start_y", 0.0)) + float(sb.get("end_y", 0.0)))
				var dy := absf(ya - yb)
				if dy < 4.5:
					errs.append("False at-grade crossing between '%s' (y=%.2f) and '%s' (y=%.2f) at %s." % [sa.get("id", ""), ya, sb.get("id", ""), yb, hit])
				else:
					grade_separated_count += 1
	return {"ok": errs.is_empty(), "errors": errs, "grade_separated_crossings": grade_separated_count}


static func _extract_edge_intervals_1d(items: Array, fixed_coord: float, is_x_edge: bool) -> Array[String]:
	var out: Array[String] = []
	for it_var: Variant in items:
		var it: Dictionary = it_var as Dictionary
		var pts: Array = it.get("polygon_xz", []) as Array
		var sid := String(it.get("segment_id", ""))
		var n := pts.size()
		for i: int in range(n):
			var a: Array = pts[i] as Array
			var b: Array = pts[(i + 1) % n] as Array
			var ca := float(a[0]) if is_x_edge else float(a[1])
			var cb := float(b[0]) if is_x_edge else float(b[1])
			if absf(ca - fixed_coord) < 0.002 and absf(cb - fixed_coord) < 0.002:
				var va := float(a[1]) if is_x_edge else float(a[0])
				var vb := float(b[1]) if is_x_edge else float(b[0])
				var lo := minf(va, vb)
				var hi := maxf(va, vb)
				if hi - lo > 0.01:
					out.append("%s:%.3f..%.3f" % [sid, lo, hi])
	out.sort()
	return out


func verify_physical_polygon_seams(blocks_override: Dictionary = {}) -> Dictionary:
	## Verifies physical Sutherland-Hodgman clipped polygon boundary continuity across every shared
	## adjacent block seam (excluding Block_0_0 interior scene geometry).
	var errs: Array[String] = []
	var src_blocks: Dictionary = _block_manifests_by_key if blocks_override.is_empty() else blocks_override
	var checked_edges := 0
	for k_var: Variant in src_blocks.keys():
		var b_key := String(k_var)
		var bman: Dictionary = src_blocks[k_var] as Dictionary
		var coords: Array = bman.get("block_coords", [0, 0]) as Array
		var bx := int(coords[0])
		var bz := int(coords[1])
		if bx == 0 and bz == 0:
			continue
		for kind: String in ["road_surfaces", "sidewalk_surfaces", "viaduct_decks", "viaduct_barriers"]:
			var nb_e := "%d,%d" % [bx + 1, bz]
			if not (bx + 1 == 0 and bz == 0) and src_blocks.has(nb_e):
				checked_edges += 1
				var x_line := float(bx) * OaklandBlockSpec.BLOCK_WIDTH_M + OaklandBlockSpec.BLOCK_HALF_EXTENT_M
				var ia := _extract_edge_intervals_1d(bman.get(kind, []) as Array, x_line, true)
				var ib := _extract_edge_intervals_1d((src_blocks[nb_e] as Dictionary).get(kind, []) as Array, x_line, true)
				if ia != ib:
					errs.append("Physical %s seam mismatch %s East %s vs %s West %s" % [kind, b_key, ia, nb_e, ib])
			var nb_s := "%d,%d" % [bx, bz + 1]
			if not (bx == 0 and bz + 1 == 0) and src_blocks.has(nb_s):
				checked_edges += 1
				var z_line := float(bz) * OaklandBlockSpec.BLOCK_WIDTH_M + OaklandBlockSpec.BLOCK_HALF_EXTENT_M
				var ia_s := _extract_edge_intervals_1d(bman.get(kind, []) as Array, z_line, false)
				var ib_s := _extract_edge_intervals_1d((src_blocks[nb_s] as Dictionary).get(kind, []) as Array, z_line, false)
				if ia_s != ib_s:
					errs.append("Physical %s seam mismatch %s South %s vs %s North %s" % [kind, b_key, ia_s, nb_s, ib_s])
	return {"ok": errs.is_empty(), "errors": errs, "checked_polygon_edges": checked_edges}


func verify_full_polygon_exclusions(world_map: OaklandWorldMap = null, blocks_override: Dictionary = {}) -> Dictionary:
	## Checks every vertex and edge midpoint of all surface road, sidewalk, apron, and crosswalk polygons
	## against municipal Oakland bounds, Lake Merritt hydrography, and City of Piedmont enclave exclusions.
	var errs: Array[String] = []
	var wm := world_map if world_map != null else OaklandWorldMap.load_default()
	if not wm.is_loaded():
		return {"ok": false, "errors": ["OaklandWorldMap not loaded."]}
	var src_blocks: Dictionary = _block_manifests_by_key if blocks_override.is_empty() else blocks_override
	var checked_samples := 0
	for k_var: Variant in src_blocks.keys():
		var b_key := String(k_var)
		var bman: Dictionary = src_blocks[k_var] as Dictionary
		for kind: String in ["road_surfaces", "sidewalk_surfaces", "aprons", "crosswalks"]:
			for it_var: Variant in (bman.get(kind, []) as Array):
				var it: Dictionary = it_var as Dictionary
				var pts: Array = it.get("polygon_xz", []) as Array
				var n := pts.size()
				for i: int in range(n):
					var p: Array = pts[i] as Array
					var q: Array = pts[(i + 1) % n] as Array
					for t: float in [0.0, 0.5]:
						var sx := lerpf(float(p[0]), float(q[0]), t)
						var sz := lerpf(float(p[1]), float(q[1]), t)
						var pt := Vector2(sx, sz)
						checked_samples += 1
						if not wm.is_point_in_municipal_oakland(pt):
							errs.append("Boundary violation in %s (%s): point %s outside Oakland." % [b_key, kind, pt])
						if wm.is_point_in_lake_merritt(pt):
							errs.append("Exclusion violation in %s (%s): point %s inside Lake Merritt water." % [b_key, kind, pt])
						if wm.is_point_in_piedmont_enclave(pt):
							errs.append("Exclusion violation in %s (%s): point %s inside Piedmont enclave." % [b_key, kind, pt])
	return {"ok": errs.is_empty(), "errors": errs, "checked_samples": checked_samples}


func verify_network_invariants(world_map: OaklandWorldMap = null) -> Dictionary:
	var errors: Array[String] = []
	if not _loaded:
		return {"ok": false, "errors": ["Network not loaded: " + _last_error]}

	var wm := world_map if world_map != null else OaklandWorldMap.load_default()
	# 1. Vehicle lane strong connectivity (forward AND reverse) + zero sink/source + zero illegal grade jumps across all 9 districts
	var rev_adj := {}
	for lid_k: Variant in _lanes_by_id.keys():
		rev_adj[String(lid_k)] = []
	for lnk_var: Variant in get_lane_links():
		var lnk: Dictionary = lnk_var as Dictionary
		var fid := String(lnk.get("from_lane_id", ""))
		var tid := String(lnk.get("to_lane_id", ""))
		if rev_adj.has(tid):
			(rev_adj[tid] as Array).append(fid)
		if _lanes_by_id.has(fid) and _lanes_by_id.has(tid):
			var la: Dictionary = _lanes_by_id[fid] as Dictionary
			var lb: Dictionary = _lanes_by_id[tid] as Dictionary
			if int(la.get("grade_level", 0)) != int(lb.get("grade_level", 0)) and String(la.get("road_class", "")) != "ramp" and String(lb.get("road_class", "")) != "ramp":
				errors.append("Illegal grade-level jump without ramp on link '%s'." % lnk.get("id", ""))

	for lid_k: Variant in _lanes_by_id.keys():
		var lid_s := String(lid_k)
		if get_outgoing_lane_links(lid_s).is_empty():
			errors.append("Dead-end sink vehicle lane '%s' has zero outgoing links." % lid_s)
		if (rev_adj[lid_s] as Array).is_empty():
			errors.append("Dead-end source vehicle lane '%s' has zero incoming links." % lid_s)

	var v_seed := ""
	for l_var: Variant in _lanes_by_id.values():
		var l: Dictionary = l_var as Dictionary
		if String(l.get("from_intersection_id", "")) == "ix_block0_north":
			v_seed = String(l.get("id", ""))
			break
	if v_seed.is_empty():
		errors.append("Missing seed vehicle lane at ix_block0_north.")
	else:
		var visited_v := {v_seed: true}
		var q: Array[String] = [v_seed]
		while not q.is_empty():
			var cur := String(q.pop_front())
			for lnk_var: Variant in get_outgoing_lane_links(cur):
				var nxt := String((lnk_var as Dictionary).get("to_lane_id", ""))
				if not visited_v.has(nxt):
					visited_v[nxt] = true
					q.append(nxt)
		if visited_v.size() != _lanes_by_id.size():
			errors.append("Vehicle lane graph not strongly connected forward (%d / %d reachable)." % [visited_v.size(), _lanes_by_id.size()])

		var visited_rev := {v_seed: true}
		var rq: Array[String] = [v_seed]
		while not rq.is_empty():
			var cur := String(rq.pop_front())
			for prev_var: Variant in (rev_adj.get(cur, []) as Array):
				var prev_id := String(prev_var)
				if not visited_rev.has(prev_id):
					visited_rev[prev_id] = true
					rq.append(prev_id)
		if visited_rev.size() != _lanes_by_id.size():
			errors.append("Vehicle lane graph cannot return to Downtown from all lanes (%d / %d reachable)." % [visited_rev.size(), _lanes_by_id.size()])

		var v_districts := {}
		for lid: Variant in visited_v.keys():
			var lane := get_vehicle_lane(String(lid))
			var ix := get_intersection(String(lane.get("to_intersection_id", "")))
			v_districts[String(ix.get("district_id", ""))] = true
		for did: Variant in get_initial_playable_districts_covered():
			if not v_districts.has(String(did)):
				errors.append("Vehicle lane graph cannot reach initial playable district '%s'." % did)

	# 2. Pedestrian connectivity & freeway exclusion across all 9 districts
	if _ped_nodes_by_id.is_empty():
		errors.append("Pedestrian graph has zero nodes.")
	else:
		var p_seed := String(_ped_nodes_by_id.keys()[0])
		var visited_p := {p_seed: true}
		var pq: Array[String] = [p_seed]
		while not pq.is_empty():
			var cur := String(pq.pop_front())
			for nb_var: Variant in (_ped_adj_by_node.get(cur, []) as Array):
				var nxt := String((nb_var as Dictionary).get("to", ""))
				if not visited_p.has(nxt):
					visited_p[nxt] = true
					pq.append(nxt)
		if visited_p.size() != _ped_nodes_by_id.size():
			errors.append("Pedestrian graph disconnected (%d / %d reachable)." % [visited_p.size(), _ped_nodes_by_id.size()])
		var p_districts := {}
		for pid: Variant in visited_p.keys():
			p_districts[String((_ped_nodes_by_id[String(pid)] as Dictionary).get("district_id", ""))] = true
		for did: Variant in get_initial_playable_districts_covered():
			if not p_districts.has(String(did)):
				errors.append("Pedestrian graph cannot reach initial playable district '%s'." % did)

	for pe_var: Variant in get_pedestrian_edges():
		var seg_id := String((pe_var as Dictionary).get("segment_id", ""))
		if _segments_by_id.has(seg_id):
			var rc := String((_segments_by_id[seg_id] as Dictionary).get("road_class", ""))
			if rc in ["freeway", "ramp"]:
				errors.append("Illegal pedestrian edge on freeway/ramp segment '%s'." % seg_id)

	# 3. Exclusion checks (surface roads/nodes strictly outside Lake Merritt & Piedmont)
	if wm.is_loaded():
		for ix_var: Variant in _intersections_by_id.values():
			var ix: Dictionary = ix_var as Dictionary
			var wp: Array = (ix.get("game_geometry", {}) as Dictionary).get("world_pos", [0.0, 0.0, 0.0]) as Array
			var p2 := Vector2(float(wp[0]), float(wp[2]))
			if not wm.is_point_in_municipal_oakland(p2):
				errors.append("Intersection %s outside municipal Oakland." % ix.get("id", ""))
			if wm.is_point_in_lake_merritt(p2):
				errors.append("Intersection %s inside Lake Merritt water." % ix.get("id", ""))
			if wm.is_point_in_piedmont_enclave(p2):
				errors.append("Intersection %s inside Piedmont enclave." % ix.get("id", ""))

	var seam_res := verify_seam_continuity()
	if not seam_res.get("ok", false):
		for mm: String in (seam_res.get("mismatches", []) as Array):
			errors.append(mm)

	var turn_res := verify_turn_legality()
	if not turn_res.get("ok", false):
		for te: String in (turn_res.get("errors", []) as Array):
			errors.append(te)

	var grade_res := verify_grade_separation()
	if not grade_res.get("ok", false):
		for ge: String in (grade_res.get("errors", []) as Array):
			errors.append(ge)

	var poly_seam_res := verify_physical_polygon_seams()
	if not poly_seam_res.get("ok", false):
		for pe: String in (poly_seam_res.get("errors", []) as Array):
			errors.append(pe)

	var poly_exc_res := verify_full_polygon_exclusions(wm)
	if not poly_exc_res.get("ok", false):
		for ee: String in (poly_exc_res.get("errors", []) as Array):
			errors.append(ee)

	return {"ok": errors.is_empty(), "errors": errors, "checked_seams": seam_res.get("checked_seams", 0)}
