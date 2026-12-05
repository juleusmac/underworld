class_name OaklandWorldMap
extends RefCounted
## Unified world-map foundation loading the three separated Oakland geographic layers:
## 1) Layer 1: Official Municipal Boundary, Enclave Exclusion (City of Piedmont), Hydrography
## 2) Layer 2: Official City of Oakland Planning Areas (General Plan LUTE / OakDOT)
## 3) Layer 3: Internal Game Neighborhood Registry (OaklandNeighborhoodRegistry)
## Plus reference corridors, NAVD88 elevation benchmarks, licensing metadata, and Block_0_0 tie-in.
## Pure shared specification — zero rendering, UI, or SQLite dependencies.

const DEFAULT_GEOGRAPHY_DATA_PATH := "res://data/world/oakland_geography_v1.json"

var _raw_doc: Dictionary = {}
var _registry: OaklandNeighborhoodRegistry = OaklandNeighborhoodRegistry.new()
var _loaded: bool = false
var _last_error: String = ""


static func load_default() -> OaklandWorldMap:
	var map := OaklandWorldMap.new()
	map.load_from_path(DEFAULT_GEOGRAPHY_DATA_PATH)
	return map


func load_from_path(res_path: String = DEFAULT_GEOGRAPHY_DATA_PATH) -> Dictionary:
	_loaded = false
	_last_error = ""
	if not FileAccess.file_exists(res_path):
		_last_error = "Missing Oakland geography dataset: %s" % res_path
		return {"ok": false, "code": "ERR_MISSING_GEO_DATA", "error": _last_error}

	var raw_text := FileAccess.get_file_as_string(res_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_last_error = "Failed parsing JSON dictionary from %s" % res_path
		return {"ok": false, "code": "ERR_MALFORMED_GEO_JSON", "error": _last_error}

	_raw_doc = parsed as Dictionary
	for req_key: String in [
		"schema_version",
		"projection",
		"data_sources_and_licensing",
		"era_and_setting_policy",
		"layer_1_official_municipal_boundary",
		"layer_2_official_planning_areas",
		"layer_3_game_neighborhood_registry"
	]:
		if not _raw_doc.has(req_key):
			_last_error = "Oakland geography dataset missing required top-level key '%s'." % req_key
			return {"ok": false, "code": "ERR_MISSING_TOP_KEY", "error": _last_error}

	var pa_arr: Array = _raw_doc.get("layer_2_official_planning_areas", []) as Array
	var nb_arr: Array = _raw_doc.get("layer_3_game_neighborhood_registry", []) as Array
	var reg_res := _registry.load_from_arrays(pa_arr, nb_arr)
	if not reg_res.get("ok", false):
		_last_error = String(reg_res.get("error", "Registry validation failed."))
		return reg_res

	_loaded = true
	return {"ok": true, "neighborhood_count": nb_arr.size(), "planning_area_count": pa_arr.size()}


func is_loaded() -> bool:
	return _loaded


func get_last_error() -> String:
	return _last_error


func get_schema_version() -> String:
	return String(_raw_doc.get("schema_version", ""))


func get_projection_metadata() -> Dictionary:
	return (_raw_doc.get("projection", {}) as Dictionary).duplicate(true)


func get_data_sources_and_licensing() -> Array:
	return (_raw_doc.get("data_sources_and_licensing", []) as Array).duplicate(true)


func get_municipal_boundary_layer() -> Dictionary:
	return (_raw_doc.get("layer_1_official_municipal_boundary", {}) as Dictionary).duplicate(true)


func get_city_outer_footprint_xz() -> Array:
	var l1: Dictionary = _raw_doc.get("layer_1_official_municipal_boundary", {}) as Dictionary
	var fp: Dictionary = l1.get("oakland_city_footprint", {}) as Dictionary
	var gg: Dictionary = fp.get("game_geometry", {}) as Dictionary
	return gg.get("polygon_world_xz", []) as Array


func get_piedmont_enclave() -> Dictionary:
	var l1: Dictionary = _raw_doc.get("layer_1_official_municipal_boundary", {}) as Dictionary
	var exs: Array = l1.get("enclave_exclusions", []) as Array
	for item: Variant in exs:
		var d: Dictionary = item as Dictionary
		if String(d.get("id", "")) == "city_of_piedmont":
			return d.duplicate(true)
	return {}


func get_hydrography() -> Array:
	var l1: Dictionary = _raw_doc.get("layer_1_official_municipal_boundary", {}) as Dictionary
	return (l1.get("hydrography", []) as Array).duplicate(true)


func get_lake_merritt_lagoon() -> Dictionary:
	for h: Variant in get_hydrography():
		var d: Dictionary = h as Dictionary
		if String(d.get("id", "")) == "lake_merritt_lagoon":
			return d
	return {}


func get_planning_areas() -> Array[Dictionary]:
	return _registry.get_all_planning_areas()


func get_registry() -> OaklandNeighborhoodRegistry:
	return _registry


func get_reference_corridors() -> Array:
	return (_raw_doc.get("reference_corridors", []) as Array).duplicate(true)


func get_elevation_benchmarks() -> Array:
	return (_raw_doc.get("elevation_benchmarks", []) as Array).duplicate(true)


func get_landmarks() -> Array:
	return (_raw_doc.get("landmarks_reference", []) as Array).duplicate(true)


func get_prototype_anchor_info() -> Dictionary:
	return (_raw_doc.get("prototype_anchor_link", {}) as Dictionary).duplicate(true)


func get_unresolved_decisions() -> Array:
	return (_raw_doc.get("unresolved_decisions", []) as Array).duplicate(true)


func get_owner_locked_decisions() -> Array:
	return (_raw_doc.get("owner_locked_decisions", []) as Array).duplicate(true)


func get_era_and_setting_policy() -> Dictionary:
	return (_raw_doc.get("era_and_setting_policy", {}) as Dictionary).duplicate(true)


func get_area_accounting() -> Dictionary:
	var l1: Dictionary = _raw_doc.get("layer_1_official_municipal_boundary", {}) as Dictionary
	return (l1.get("area_accounting", {}) as Dictionary).duplicate(true)


func is_point_in_piedmont_enclave(world_xz: Vector2) -> bool:
	var p := get_piedmont_enclave()
	if p.is_empty():
		return false
	var gg: Dictionary = p.get("game_geometry", {}) as Dictionary
	return OaklandNeighborhoodRegistry.point_in_polygon(world_xz, gg.get("polygon_world_xz", []) as Array)


func is_point_in_lake_merritt(world_xz: Vector2) -> bool:
	var lm := get_lake_merritt_lagoon()
	if lm.is_empty():
		return false
	var gg: Dictionary = lm.get("game_geometry", {}) as Dictionary
	return OaklandNeighborhoodRegistry.point_in_polygon(world_xz, gg.get("polygon_world_xz", []) as Array)


func is_point_in_municipal_oakland(world_xz: Vector2) -> bool:
	var outer := get_city_outer_footprint_xz()
	if not OaklandNeighborhoodRegistry.point_in_polygon(world_xz, outer):
		return false
	return not is_point_in_piedmont_enclave(world_xz)


func is_point_in_initial_playable_region(world_xz: Vector2) -> bool:
	var nb := _registry.find_neighborhood_at_world_xz(world_xz)
	if nb.is_empty():
		return false
	return bool(nb.get("in_initial_playable_region", false))


static func _quantized_edge_key(a: Vector2, b: Vector2) -> String:
	var ax := roundi(a.x * 1000.0)
	var az := roundi(a.y * 1000.0)
	var bx := roundi(b.x * 1000.0)
	var bz := roundi(b.y * 1000.0)
	var ka := "%d,%d" % [ax, az]
	var kb := "%d,%d" % [bx, bz]
	return "%s|%s" % [ka, kb] if ka <= kb else "%s|%s" % [kb, ka]


func validate_full_map_integrity(grid_resolution: int = 128) -> Dictionary:
	if not _loaded:
		return {"ok": false, "code": "ERR_NOT_LOADED", "error": _last_error}

	var era_policy := get_era_and_setting_policy()
	if String(era_policy.get("era", "")) != OaklandGeoProjection.WORLD_ERA:
		return {"ok": false, "code": "ERR_INVALID_WORLD_ERA", "error": "Phase 4 world era must be locked to modern_day_contemporary."}

	var conn_init := _registry.verify_region_connectivity(true)
	if not conn_init.get("ok", false):
		return {"ok": false, "code": "ERR_DISCONNECTED_INITIAL_REGION", "error": "Initial playable region is disconnected: %s" % [conn_init.get("unreachable_ids", [])]}

	var conn_all := _registry.verify_region_connectivity(false)
	if not conn_all.get("ok", false):
		return {"ok": false, "code": "ERR_DISCONNECTED_CITYWIDE_GRAPH", "error": "Full 20-district adjacency graph is disconnected: %s" % [conn_all.get("unreachable_ids", [])]}

	# Gather all 22 mosaic parts (20 districts + Piedmont enclave + Lake Merritt lagoon)
	var entries: Array[Dictionary] = []
	var sum_districts_world_m2: float = 0.0
	for nb: Dictionary in _registry.get_all_neighborhoods():
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		var wpoly: Array = gg["polygon_world_xz"] as Array
		sum_districts_world_m2 += absf(OaklandNeighborhoodRegistry.polygon_signed_area(wpoly))
		entries.append({"id": String(nb["id"]), "poly": wpoly})
	var pied := get_piedmont_enclave()
	if pied.is_empty():
		return {"ok": false, "code": "ERR_MISSING_PIEDMONT_ENCLAVE", "error": "Missing Piedmont enclave exclusion polygon."}
	var pied_poly: Array = (pied["game_geometry"] as Dictionary)["polygon_world_xz"] as Array
	var pied_world_m2 := absf(OaklandNeighborhoodRegistry.polygon_signed_area(pied_poly))
	entries.append({"id": "city_of_piedmont", "poly": pied_poly})

	var lake := get_lake_merritt_lagoon()
	if lake.is_empty():
		return {"ok": false, "code": "ERR_MISSING_LAKE_MERRITT", "error": "Missing Lake Merritt hydrography polygon."}
	var lake_poly: Array = (lake["game_geometry"] as Dictionary)["polygon_world_xz"] as Array
	var lake_world_m2 := absf(OaklandNeighborhoodRegistry.polygon_signed_area(lake_poly))
	entries.append({"id": "lake_merritt_lagoon", "poly": lake_poly})

	# 1. Pairwise non-overlap across all 22 polygons
	for i: int in range(entries.size()):
		for j: int in range(i + 1, entries.size()):
			if OaklandNeighborhoodRegistry.polygons_overlap_interior(entries[i]["poly"], entries[j]["poly"]):
				return {
					"ok": false,
					"code": "ERR_POLYGON_OVERLAP",
					"error": "Polygons '%s' and '%s' overlap." % [entries[i]["id"], entries[j]["id"]]
				}

	# 2. Exact Half-Edge Mosaic Check + Non-Extrusion Outside Municipal Outer Ring
	var outer := get_city_outer_footprint_xz()
	var outer_vec := OaklandNeighborhoodRegistry._to_vec2_array(outer)
	if outer_vec.size() < 3:
		return {"ok": false, "code": "ERR_MISSING_OUTER_FOOTPRINT", "error": "Invalid municipal outer footprint polygon."}
	var outer_world_m2 := absf(OaklandNeighborhoodRegistry.polygon_signed_area(outer))

	var outer_edge_set: Dictionary = {}
	for i: int in range(outer_vec.size()):
		outer_edge_set[_quantized_edge_key(outer_vec[i], outer_vec[(i + 1) % outer_vec.size()])] = true

	var edge_counts: Dictionary = {}
	var edge_owners: Dictionary = {}
	for item: Dictionary in entries:
		var pts := OaklandNeighborhoodRegistry._to_vec2_array(item["poly"])
		var centroid := Vector2.ZERO
		for p: Vector2 in pts:
			centroid += p
		centroid /= float(pts.size())
		for i: int in range(pts.size()):
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			var ek := _quantized_edge_key(a, b)
			edge_counts[ek] = int(edge_counts.get(ek, 0)) + 1
			if not edge_owners.has(ek):
				edge_owners[ek] = []
			(edge_owners[ek] as Array).append(String(item["id"]))
			# Check slightly interior-nudged edge midpoint & vertex stay inside municipal outer ring
			var mid_in := a.lerp(b, 0.5).lerp(centroid, 0.015)
			var vtx_in := a.lerp(centroid, 0.015)
			if not OaklandNeighborhoodRegistry.point_in_polygon(mid_in, outer) or not OaklandNeighborhoodRegistry.point_in_polygon(vtx_in, outer):
				return {
					"ok": false,
					"code": "ERR_POLYGON_EXTRUDS_OUTSIDE_OUTER",
					"error": "Polygon '%s' extends outside Layer 1 municipal boundary near %s." % [item["id"], a]
				}

	var unmatched_edges := 0
	for ek: Variant in edge_counts.keys():
		var expected := 1 if outer_edge_set.has(ek) else 2
		if int(edge_counts[ek]) != expected:
			unmatched_edges += 1
	for ok_edge: Variant in outer_edge_set.keys():
		if not edge_counts.has(ok_edge):
			unmatched_edges += 1
	if unmatched_edges > 0:
		return {
			"ok": false,
			"code": "ERR_INCOMPLETE_MOSAIC_EDGES",
			"error": "Planar half-edge mosaic check found %d unmatched boundary/interior edges." % unmatched_edges,
			"unmatched_edge_count": unmatched_edges
		}

	# 2B. Exact 1D Shared-Edge Dual-Graph Adjacency Verification Across All 20 Districts
	var derived_adj: Dictionary = {}
	for nb_id: String in _registry.get_all_neighborhood_ids():
		derived_adj[nb_id] = {}
	for ek: Variant in edge_owners.keys():
		var owners: Array = edge_owners[ek] as Array
		if owners.size() == 2:
			var oa := String(owners[0])
			var ob := String(owners[1])
			if oa != ob and derived_adj.has(oa) and derived_adj.has(ob):
				(derived_adj[oa] as Dictionary)[ob] = true
				(derived_adj[ob] as Dictionary)[oa] = true

	var adj_mismatches := 0
	for nb_id: String in _registry.get_all_neighborhood_ids():
		var actual_map: Dictionary = derived_adj[nb_id] as Dictionary
		var declared_list := _registry.get_adjacent_neighborhoods(nb_id)
		var declared_map: Dictionary = {}
		for d_id: String in declared_list:
			declared_map[d_id] = true
			if not actual_map.has(d_id):
				adj_mismatches += 1
				return {
					"ok": false,
					"code": "ERR_ADJACENCY_EDGE_MISMATCH",
					"error": "Neighborhood '%s' declares non-edge-sharing neighbor '%s'." % [nb_id, d_id]
				}
		for act_var: Variant in actual_map.keys():
			var act_id := String(act_var)
			if not declared_map.has(act_id):
				adj_mismatches += 1
				return {
					"ok": false,
					"code": "ERR_ADJACENCY_EDGE_MISMATCH",
					"error": "Neighborhood '%s' omits 1D edge-sharing neighbor '%s' in adjacent_neighborhood_ids." % [nb_id, act_id]
				}

	# 3. Exact Area Conservation Check (world m2)
	var parts_world_m2 := sum_districts_world_m2 + pied_world_m2 + lake_world_m2
	var area_residual_world_m2 := absf(outer_world_m2 - parts_world_m2)
	var area_residual_pct := (area_residual_world_m2 / outer_world_m2) * 100.0
	if area_residual_world_m2 > 1.0:
		return {
			"ok": false,
			"code": "ERR_AREA_CONSERVATION_MISMATCH",
			"error": "Area conservation residual %.3f m2 exceeds 1.0 m2 tolerance." % area_residual_world_m2,
			"area_residual_world_m2": area_residual_world_m2
		}

	var scale_sq := OaklandGeoProjection.HORIZONTAL_SCALE * OaklandGeoProjection.HORIZONTAL_SCALE
	var area_real_20_km2 := (sum_districts_world_m2 / scale_sq) / 1000000.0
	var tiger: Dictionary = get_municipal_boundary_layer().get("census_tiger_metadata", {}) as Dictionary
	var census_aland_km2 := float(tiger.get("aland_m2", 0)) / 1000000.0
	var census_total_km2 := float(tiger.get("total_area_m2", float(tiger.get("aland_m2", 0)) + float(tiger.get("awater_m2", 0)))) / 1000000.0

	# 4. Spatial Grid Lookup Regression Check (exercises find_neighborhood_at_world_xz end-to-end)
	var min_x := outer_vec[0].x
	var max_x := outer_vec[0].x
	var min_z := outer_vec[0].y
	var max_z := outer_vec[0].y
	for p: Vector2 in outer_vec:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)

	var grid_buildable_pts := 0
	var grid_uncovered_pts := 0
	for ix: int in range(grid_resolution):
		var px := min_x + (max_x - min_x) * (float(ix) + 0.5) / float(grid_resolution)
		for iz: int in range(grid_resolution):
			var pz := min_z + (max_z - min_z) * (float(iz) + 0.5) / float(grid_resolution)
			var pt := Vector2(px, pz)
			if is_point_in_municipal_oakland(pt) and not is_point_in_lake_merritt(pt):
				grid_buildable_pts += 1
				if _registry.find_neighborhood_at_world_xz(pt).is_empty():
					grid_uncovered_pts += 1

	var grid_uncovered_pct := (float(grid_uncovered_pts) / float(max(1, grid_buildable_pts))) * 100.0
	if grid_uncovered_pts > 0:
		return {
			"ok": false,
			"code": "ERR_GRID_COVERAGE_GAP",
			"error": "Grid lookup found %d/%d uncovered municipal points (%.3f%%)." % [grid_uncovered_pts, grid_buildable_pts, grid_uncovered_pct],
			"grid_uncovered_points": grid_uncovered_pts,
			"grid_uncovered_pct": grid_uncovered_pct
		}

	# 5. Verify Block_0_0 spans strictly inside downtown_civic_core
	var dc := _registry.get_neighborhood("downtown_civic_core")
	if dc.is_empty():
		return {"ok": false, "code": "ERR_MISSING_PROTOTYPE_HOST", "error": "Missing downtown_civic_core host neighborhood."}
	var dc_poly: Array = (dc["game_geometry"] as Dictionary)["polygon_world_xz"]
	var half := OaklandBlockSpec.BLOCK_HALF_EXTENT_M
	for corner: Vector2 in [
		Vector2(-half, -half),
		Vector2(half, -half),
		Vector2(half, half),
		Vector2(-half, half),
		Vector2(OaklandBlockSpec.DEFAULT_SPAWN_POS.x, OaklandBlockSpec.DEFAULT_SPAWN_POS.z)
	]:
		if not OaklandNeighborhoodRegistry.point_in_polygon(corner, dc_poly):
			return {"ok": false, "code": "ERR_PROTOTYPE_OUTSIDE_DOWNTOWN", "error": "Block_0_0 point %s outside downtown_civic_core." % corner}

	return {
		"ok": true,
		"neighborhoods": _registry.get_all_neighborhood_ids().size(),
		"initial_playable": _registry.get_initial_playable_neighborhoods().size(),
		"planning_areas": get_planning_areas().size(),
		"unmatched_edge_count": unmatched_edges,
		"adjacency_edge_mismatches": adj_mismatches,
		"area_outer_world_m2": outer_world_m2,
		"area_parts_world_m2": parts_world_m2,
		"area_residual_world_m2": area_residual_world_m2,
		"area_residual_pct": area_residual_pct,
		"area_real_20_districts_km2": area_real_20_km2,
		"census_aland_km2": census_aland_km2,
		"census_total_km2": census_total_km2,
		"grid_resolution": grid_resolution,
		"grid_buildable_points": grid_buildable_pts,
		"grid_uncovered_points": grid_uncovered_pts,
		"grid_uncovered_pct": grid_uncovered_pct
	}
