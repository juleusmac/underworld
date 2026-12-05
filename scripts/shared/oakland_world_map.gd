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


func validate_full_map_integrity() -> Dictionary:
	if not _loaded:
		return {"ok": false, "code": "ERR_NOT_LOADED", "error": _last_error}

	var conn := _registry.verify_initial_region_connectivity()
	if not conn.get("ok", false):
		return {"ok": false, "code": "ERR_DISCONNECTED_INITIAL_REGION", "error": "Initial playable region is disconnected: %s" % [conn.get("unreachable_ids", [])]}

	# Verify pairwise zero interior overlap across ALL game neighborhoods + Piedmont enclave + Lake Merritt
	var entries: Array[Dictionary] = []
	for nb: Dictionary in _registry.get_all_neighborhoods():
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		entries.append({"id": String(nb["id"]), "poly": gg["polygon_world_xz"]})
	var pied := get_piedmont_enclave()
	if not pied.is_empty():
		entries.append({"id": "city_of_piedmont", "poly": (pied["game_geometry"] as Dictionary)["polygon_world_xz"]})
	var lake := get_lake_merritt_lagoon()
	if not lake.is_empty():
		entries.append({"id": "lake_merritt_lagoon", "poly": (lake["game_geometry"] as Dictionary)["polygon_world_xz"]})

	for i: int in range(entries.size()):
		for j: int in range(i + 1, entries.size()):
			if OaklandNeighborhoodRegistry.polygons_overlap_interior(entries[i]["poly"], entries[j]["poly"]):
				return {
					"ok": false,
					"code": "ERR_POLYGON_OVERLAP",
					"error": "Polygons '%s' and '%s' overlap." % [entries[i]["id"], entries[j]["id"]]
				}

	# Verify Block_0_0 spans strictly inside downtown_civic_core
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
		"planning_areas": get_planning_areas().size()
	}
