extends SceneTree
## Phase 4 Milestone 1: Oakland Geographic Foundation Test Suite.
## Verifies coordinate conversions (EPSG:4326 <-> EPSG:2227 ftUS <-> GODOT_LOCAL_METERS),
## NAVD88 elevation mapping, 3-layer separation, planar non-overlap, Piedmont exclusion,
## Lake Merritt hydrography separation, Initial Playable Region connectivity,
## Block_0_0 prototype continuity, and primary-source/licensing policy constraints.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _run() -> void:
	print("=== Phase 4 Milestone 1: Oakland Geographic Foundation Tests ===")

	# 1. Coordinate Reference & Compression Math (WGS84 / EPSG:2227 / Godot Local Meters)
	_assert(OaklandGeoProjection.GEODETIC_CRS == "EPSG:4326", "Geodetic CRS should be EPSG:4326")
	_assert(OaklandGeoProjection.NAD83_GEODETIC_CRS == "EPSG:4269", "NAD83 Geodetic CRS should be EPSG:4269")
	_assert(OaklandGeoProjection.METRIC_SPCS_CRS_EPSG == "EPSG:26943", "Metric SPCS CRS should be EPSG:26943")
	_assert(OaklandGeoProjection.METRIC_SPCS_UNITS == "meter", "Metric SPCS units must be meter")
	_assert(OaklandGeoProjection.MUNICIPAL_CRS_EPSG == "EPSG:2227", "Municipal CRS should be EPSG:2227")
	_assert(OaklandGeoProjection.MUNICIPAL_CRS_ESRI_WKID == 102643, "Municipal ESRI WKID should be 102643")
	_assert(OaklandGeoProjection.MUNICIPAL_UNITS == "us_survey_foot", "Municipal units must be us_survey_foot")
	_assert(is_equal_approx(OaklandGeoProjection.US_SURVEY_FOOT_TO_METERS, 1200.0 / 3937.0), "Exact US Survey Foot factor required")
	_assert(is_equal_approx(OaklandGeoProjection.HORIZONTAL_SCALE, 0.25), "Horizontal scale should be 0.25 (1:4)")
	_assert(is_equal_approx(OaklandGeoProjection.VERTICAL_SCALE, 0.20), "Vertical scale should be 0.20 (1:5)")
	_assert(OaklandGeoProjection.WORLD_ERA == "modern_day_contemporary", "Locked world setting must be modern_day_contemporary")

	var datum_policy := OaklandGeoProjection.get_datum_transformation_policy()
	_assert(not bool(datum_policy.get("assumed_fixed_shift", true)), "Must NOT assume a hardcoded universal NAD83<->WGS84 shift")
	_assert("HTDP" in String(datum_policy.get("m2_precision_ingest_requirement", "")), "Datum policy must specify HTDP/NADCON5/Helmert for M2+ survey ingest")
	var era_policy := OaklandGeoProjection.get_world_setting_policy()
	_assert(String(era_policy.get("era", "")) == "modern_day_contemporary", "Era policy must enforce modern_day_contemporary")
	_assert("1929" in String(era_policy.get("brand_clarification", "")), "Era policy must clarify 1929 is title/brand only")

	var origin_world := OaklandGeoProjection.wgs84_to_world(
		OaklandGeoProjection.ORIGIN_LAT_DEG,
		OaklandGeoProjection.ORIGIN_LON_DEG,
		OaklandGeoProjection.ORIGIN_ELEV_NAVD88_M
	)
	_assert(origin_world.length() < 0.0001, "Local origin must map to Godot (0, 0, 0)")

	var test_lat := 37.8079
	var test_lon := -122.2690
	var test_elev := 23.0
	var world_pt := OaklandGeoProjection.wgs84_to_world(test_lat, test_lon, test_elev)
	_assert(world_pt.z < 0.0, "North of origin (19th St BART) must map to negative Z (-Z = North)")
	_assert(world_pt.x > 0.0, "East of origin must map to positive X (+X = East)")
	_assert(is_equal_approx(world_pt.y, (23.0 - 13.0) * 0.20), "NAVD88 elevation offset must scale by VERTICAL_SCALE")

	var inv_wgs := OaklandGeoProjection.world_to_wgs84(world_pt)
	_assert(absf(float(inv_wgs["lat"]) - test_lat) < 0.00001, "WGS84 latitude inverse round-trip failed")
	_assert(absf(float(inv_wgs["lon"]) - test_lon) < 0.00001, "WGS84 longitude inverse round-trip failed")
	_assert(absf(float(inv_wgs["elev_navd88_m"]) - test_elev) < 0.001, "NAVD88 elevation inverse round-trip failed")

	# Verify exact 64-bit EPSG:26943 (meters) and EPSG:2227 (ftUS) forward/inverse round-trips across known Oakland locations
	var datum_benchmarks := [
		["City Hall Origin", OaklandGeoProjection.ORIGIN_LAT_DEG, OaklandGeoProjection.ORIGIN_LON_DEG],
		["19th St BART", 37.8079, -122.2690],
		["West Oakland BART", 37.8049, -122.2951],
		["Temescal Corridor", 37.8365, -122.2665],
		["Grizzly Peak", 37.8821477, -122.2335794],
		["Oakland Airport (OAK)", 37.7213, -122.2207]
	]
	for bm: Array in datum_benchmarks:
		var b_name := String(bm[0])
		var b_lat := float(bm[1])
		var b_lon := float(bm[2])

		var p26943 := OaklandGeoProjection.wgs84_to_epsg26943_m_exact(b_lat, b_lon)
		var em := float(p26943["easting"])
		var nm := float(p26943["northing"])
		_assert(em > 1800000.0 and em < 1900000.0, "%s EPSG:26943 Easting out of Bay Area range: %.3f m" % [b_name, em])
		_assert(nm > 625000.0 and nm < 680000.0, "%s EPSG:26943 Northing out of Bay Area range: %.3f m" % [b_name, nm])
		var inv_26943 := OaklandGeoProjection.epsg26943_m_to_wgs84_exact(em, nm)
		var dlat_m: float = abs(float(inv_26943["lat"]) - b_lat) * OaklandGeoProjection.get_meters_per_deg_lat()
		var dlon_m: float = abs(float(inv_26943["lon"]) - b_lon) * OaklandGeoProjection.get_meters_per_deg_lon()
		var err_26943_m: float = sqrt(dlat_m * dlat_m + dlon_m * dlon_m)
		_assert(err_26943_m < 1e-6, "%s EPSG:26943 64-bit round-trip error %.9f m >= 1e-6 m" % [b_name, err_26943_m])

		var p2227 := OaklandGeoProjection.wgs84_to_epsg2227_ftus_exact(b_lat, b_lon)
		var ef := float(p2227["easting"])
		var nf := float(p2227["northing"])
		_assert(ef > 5900000.0 and ef < 6200000.0, "%s EPSG:2227 Easting out of Bay Area range: %.3f ftUS" % [b_name, ef])
		_assert(nf > 2050000.0 and nf < 2250000.0, "%s EPSG:2227 Northing out of Bay Area range: %.3f ftUS" % [b_name, nf])
		var inv_2227 := OaklandGeoProjection.epsg2227_ftus_to_wgs84(ef, nf)
		var dlat2_m: float = abs(float(inv_2227["lat"]) - b_lat) * OaklandGeoProjection.get_meters_per_deg_lat()
		var dlon2_m: float = abs(float(inv_2227["lon"]) - b_lon) * OaklandGeoProjection.get_meters_per_deg_lon()
		var err_2227_m: float = sqrt(dlat2_m * dlat2_m + dlon2_m * dlon2_m)
		_assert(err_2227_m < 1e-6, "%s EPSG:2227 64-bit round-trip error %.9f m >= 1e-6 m" % [b_name, err_2227_m])

		var conv_back_m := OaklandGeoProjection.epsg2227_ftus_to_epsg26943_m_exact(ef, nf)
		var unit_diff_m := sqrt(pow(float(conv_back_m["easting"]) - em, 2.0) + pow(float(conv_back_m["northing"]) - nm, 2.0))
		_assert(unit_diff_m < 1e-9, "%s ftUS<->meter consistency residual %.12f m >= 1e-9 m" % [b_name, unit_diff_m])

	# Verify isotropic horizontal scaling (zero axis shear)
	var real_en_diag := OaklandGeoProjection.wgs84_to_source_local_meters_en(37.8145, -122.2614)
	var world_xz_diag := OaklandGeoProjection.wgs84_to_world_xz(37.8145, -122.2614)
	_assert(is_equal_approx(absf(world_xz_diag.x / real_en_diag.x), OaklandGeoProjection.HORIZONTAL_SCALE), "East scale must match HORIZONTAL_SCALE")
	_assert(is_equal_approx(absf(world_xz_diag.y / real_en_diag.y), OaklandGeoProjection.HORIZONTAL_SCALE), "North scale must match HORIZONTAL_SCALE")

	# Verify Block_0_0 lattice compatibility with untouched OaklandBlockSpec
	_assert(OaklandGeoProjection.world_to_block_coords(OaklandBlockSpec.DEFAULT_SPAWN_POS) == Vector2i(0, 0), "Origin spawn must be inside Block_0_0")
	_assert(OaklandGeoProjection.world_to_block_coords(Vector3(120.0, 0.0, 0.0)) == Vector2i(1, 0), "X=+120m must map to Block_1_0")
	var sockets := OaklandGeoProjection.get_block_connection_sockets(Vector2i(0, 0))
	_assert(sockets["north"]["seam_pos"] == Vector3(0.0, 0.0, -60.0), "North seam tie-in must stay at Z=-60m")
	_assert(sockets["east"]["seam_pos"] == Vector3(60.0, 0.0, 0.0), "East seam tie-in must stay at X=+60m")

	# 2. Load OaklandWorldMap & Verify Three Separated Geographic Layers
	var wmap := OaklandWorldMap.load_default()
	_assert(wmap.is_loaded(), "OaklandWorldMap must load cleanly: %s" % wmap.get_last_error())
	var integrity := wmap.validate_full_map_integrity(128)
	_assert(integrity.get("ok", false), "Full OaklandWorldMap geometry-aware mosaic integrity check failed: %s" % integrity.get("error", ""))
	_assert(int(integrity.get("unmatched_edge_count", -1)) == 0, "Half-edge mosaic mismatch count must be 0, got %s" % integrity.get("unmatched_edge_count", -1))
	_assert(float(integrity.get("area_residual_world_m2", 999.0)) < 1.0, "World area conservation residual too large: %s m2" % integrity.get("area_residual_world_m2", -1.0))
	_assert(int(integrity.get("grid_uncovered_points", -1)) == 0, "Spatial grid lookup regression must have 0 uncovered buildable points, got %s" % integrity.get("grid_uncovered_points", -1))
	var real_20_km2 := float(integrity.get("area_real_20_districts_km2", 0.0))
	var aland_km2 := float(integrity.get("census_aland_km2", 0.0))
	var total_km2 := float(integrity.get("census_total_km2", 0.0))
	_assert(real_20_km2 > aland_km2 and real_20_km2 < total_km2, "Generalized 20-district harbor-inclusive area (%.2f km2) must lie between Census ALAND (%.2f km2) and Census Total (%.2f km2)" % [real_20_km2, aland_km2, total_km2])
	_assert(int(integrity.get("adjacency_edge_mismatches", -1)) == 0, "1D shared-edge adjacency dual graph must have 0 mismatches, got %s" % integrity.get("adjacency_edge_mismatches", -1))

	var doc_era := wmap.get_era_and_setting_policy()
	_assert(String(doc_era.get("era", "")) == "modern_day_contemporary", "Map dataset era_and_setting_policy must be locked modern_day_contemporary")

	var layer1 := wmap.get_municipal_boundary_layer()
	var tiger: Dictionary = layer1.get("census_tiger_metadata", {}) as Dictionary
	_assert(String(tiger.get("placefp", "")) == "0653000", "Layer 1 must preserve Census TIGER placefp 0653000")

	var planning_areas := wmap.get_planning_areas()
	_assert(planning_areas.size() >= 8, "Layer 2 must contain official Planning Area taxonomy")

	var reg := wmap.get_registry()
	var all_nbs := reg.get_all_neighborhoods()
	_assert(all_nbs.size() == 20, "Layer 3 should contain all 20 mapped Oakland districts, got %d" % all_nbs.size())
	var init_nbs := reg.get_initial_playable_neighborhoods()
	_assert(init_nbs.size() == 9, "Initial playable region should contain 9 connected districts, got %d" % init_nbs.size())

	# Verify Piedmont enclave exclusion & Lake Merritt hydrography separation
	var pied_pt := Vector2(OaklandGeoProjection.wgs84_to_world_xz(37.8240, -122.2315))
	_assert(wmap.is_point_in_piedmont_enclave(pied_pt), "City of Piedmont coordinate must be recognized as Piedmont enclave")
	_assert(not wmap.is_point_in_municipal_oakland(pied_pt), "Piedmont enclave must be excluded from Oakland municipal ownership")
	_assert(reg.find_neighborhood_at_world_xz(pied_pt).is_empty(), "No Oakland game neighborhood may cover City of Piedmont enclave")

	var lake_pt := OaklandGeoProjection.wgs84_to_world_xz(37.8040614, -122.2591035)
	_assert(wmap.is_point_in_lake_merritt(lake_pt), "USGS GNIS Lake Merritt coordinate must be inside lake_merritt_lagoon hydrography")
	_assert(reg.find_neighborhood_at_world_xz(lake_pt).is_empty(), "No terrestrial neighborhood may overwrite Lake Merritt lagoon")

	# Verify required schema & zero negative social/criminal tags or Wikipedia authorities
	for nb: Dictionary in all_nbs:
		var nid := String(nb["id"])
		var sg: Dictionary = nb["source_geometry"] as Dictionary
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		_assert(String(sg.get("crs", "")) == "EPSG:4326", "%s source_geometry CRS must be EPSG:4326" % nid)
		_assert(String(sg.get("reference_municipal_crs", "")) == "EPSG:2227", "%s source_geometry must record EPSG:2227" % nid)
		_assert(String(sg.get("reference_metric_crs", "")) == "EPSG:26943", "%s source_geometry must record EPSG:26943" % nid)
		_assert(sg.has("polygon_epsg26943_m"), "%s source_geometry must preserve polygon_epsg26943_m" % nid)
		_assert(String(gg.get("crs", "")) == "GODOT_LOCAL_METERS", "%s game_geometry CRS must be GODOT_LOCAL_METERS" % nid)
		var gsrc: Dictionary = nb["geographic_source"] as Dictionary
		_assert("wikipedia" not in String(gsrc.get("primary_authority", "")).to_lower(), "%s must not cite Wikipedia as authority" % nid)
		_assert(String(gsrc.get("secondary_policy", "")) == "no_wikipedia_boundary_authority", "%s policy marker missing" % nid)
		var nb_dump := JSON.stringify(nb).to_lower()
		for forbidden: String in ["high_crime", "gang_territory", "ghetto", "slum", "criminal_rate"]:
			_assert(not (forbidden in nb_dump), "%s must not hardcode social/criminal stigma '%s'" % [nid, forbidden])
		for historic_era_default: String in ["1920s", "1926", "1927", "1890s", "model t", "flapper", "prohibition", "speakeasy", "streetcar", "watchmaker", "cast_iron_civic_globe", "heritage_lantern"]:
			_assert(not (historic_era_default in nb_dump), "%s must not set historical 1920s era default '%s'" % [nid, historic_era_default])

	# Verify Initial Playable Region connects West Oakland <-> Downtown <-> Lake Merritt
	var conn := reg.verify_initial_region_connectivity()
	_assert(conn.get("ok", false), "Initial playable region must be fully connected")
	# Regression check for PIED_NE <-> HILLS_HWY13_PIED 1D shared border discovered in Shapely/GEOS audit
	var rockridge_adj := reg.get_adjacent_neighborhoods("rockridge_piedmont_ave")
	var glenview_adj := reg.get_adjacent_neighborhoods("glenview_dimond_laurel")
	_assert(rockridge_adj.has("glenview_dimond_laurel"), "rockridge_piedmont_ave must include glenview_dimond_laurel across shared PIED_NE <-> HILLS_HWY13_PIED border")
	_assert(glenview_adj.has("rockridge_piedmont_ave"), "glenview_dimond_laurel must include rockridge_piedmont_ave across shared PIED_NE <-> HILLS_HWY13_PIED border")
	for req_init: String in ["downtown_civic_core", "uptown_arts", "old_oakland_chinatown", "jack_london_waterfront", "west_oakland_prescott", "west_oakland_acorn_mcclymonds", "adams_point", "lakeshore_grand_lake", "cleveland_heights_eastlake"]:
		var rec := reg.get_neighborhood(req_init)
		_assert(not rec.is_empty() and bool(rec.get("in_initial_playable_region", false)), "Missing required initial playable district '%s'" % req_init)

	# Verify tangent-plane vs convergence-aligned EPSG:26943 coordinate standard across all district vertices
	var acc_report := OaklandGeoProjection.get_tangent_projection_accuracy_report()
	_assert(String(acc_report.get("m1_macro_standard_status", "")) == "VALIDATED_WITHIN_M1_TOLERANCE", "Tangent-plane M1 standard validation marker missing")
	var orig_m := OaklandGeoProjection.wgs84_to_epsg26943_m_exact(OaklandGeoProjection.ORIGIN_LAT_DEG, OaklandGeoProjection.ORIGIN_LON_DEG)
	var orig_lcc := OaklandGeoProjection.get_lcc_convergence_and_scale_at_wgs84(OaklandGeoProjection.ORIGIN_LAT_DEG, OaklandGeoProjection.ORIGIN_LON_DEG)
	var gamma := float(orig_lcc["convergence_rad"])
	var k0 := float(orig_lcc["point_scale_k"])
	var cos_g: float = cos(gamma)
	var sin_g: float = sin(gamma)
	var max_raw_err_m := 0.0
	var max_aligned_err_m := 0.0
	var sum_sq_aligned := 0.0
	var v_count := 0
	for nb: Dictionary in all_nbs:
		var sg: Dictionary = nb["source_geometry"] as Dictionary
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		var m_ring: Array = sg["polygon_epsg26943_m"] as Array
		var w_ring: Array = gg["polygon_world_xz"] as Array
		for vi: int in range(w_ring.size()):
			var dx_sp := float(m_ring[vi][0]) - float(orig_m["easting"])
			var dy_sp := float(m_ring[vi][1]) - float(orig_m["northing"])
			var dx_w := float(w_ring[vi][0]) / OaklandGeoProjection.HORIZONTAL_SCALE
			var dy_w := -float(w_ring[vi][1]) / OaklandGeoProjection.HORIZONTAL_SCALE
			var raw_d: float = Vector2(dx_w - dx_sp, dy_w - dy_sp).length()
			max_raw_err_m = maxf(max_raw_err_m, raw_d)
			var rx := (dx_sp * cos_g + dy_sp * sin_g) / k0
			var ry := (-dx_sp * sin_g + dy_sp * cos_g) / k0
			var aln_d: float = Vector2(dx_w - rx, dy_w - ry).length()
			max_aligned_err_m = maxf(max_aligned_err_m, aln_d)
			sum_sq_aligned += aln_d * aln_d
			v_count += 1
	var rmse_aligned: float = sqrt(sum_sq_aligned / float(max(1, v_count)))
	_assert(max_raw_err_m > 200.0 and max_raw_err_m < 260.0, "Expected ~247.9 m raw unrotated LCC convergence offset, got %.3f m" % max_raw_err_m)
	_assert(max_aligned_err_m < 12.0, "Aligned tangent vs EPSG:26943 max discrepancy (%.3f m) must remain < 12.0 m M1 macro threshold" % max_aligned_err_m)
	_assert(rmse_aligned < 4.0, "Aligned tangent vs EPSG:26943 RMSE (%.3f m) must remain < 4.0 m" % rmse_aligned)

	# Verify official landmark lookup & previously broken NW / Temescal / Channel wedge points
	for check: Array in [
		[37.8045, -122.2714, "downtown_civic_core", true],
		[37.8049, -122.2951, "west_oakland_prescott", true],
		[37.7942, -122.2747, "jack_london_waterfront", true],
		[37.8130, -122.2575, "adams_point", true],
		[37.7748, -122.2241, "fruitvale", false],
		[37.7213, -122.2207, "oakland_international_airport", false],
		[37.8200, -122.2950, "port_of_oakland", false],
		[37.8255, -122.2775, "west_oakland_acorn_mcclymonds", true],
		[37.8350, -122.2730, "temescal_north_oakland", false],
		[37.7960, -122.2602, "old_oakland_chinatown", true]
	]:
		var found := reg.find_neighborhood_at_wgs84(float(check[0]), float(check[1]))
		_assert(String(found.get("id", "")) == String(check[2]), "Point (%f, %f) resolved to '%s', expected '%s'" % [check[0], check[1], found.get("id", ""), check[2]])
		_assert(bool(found.get("in_initial_playable_region", false)) == bool(check[3]), "Initial playable flag mismatch for %s" % check[2])

	# Verify licensing audit, owner-locked decisions, and remaining M2 open items
	var srcs := wmap.get_data_sources_and_licensing()
	_assert(srcs.size() >= 4, "Must record >= 4 primary source & licensing records")
	var locked := wmap.get_owner_locked_decisions()
	_assert(locked.size() >= 5, "Must explicitly record >= 5 owner-locked M1 decisions (including modern era setting)")
	var unresolved := wmap.get_unresolved_decisions()
	_assert(unresolved.size() >= 3, "Must explicitly document remaining M2 open decisions rather than guessing")
	var proto_info := OaklandGeoProjection.get_prototype_inspection_summary()
	_assert(not bool(proto_info.get("explicit_source_crs_in_phase3", true)), "Must faithfully record that Phase 3 had no explicit source CRS")
	_assert(String(proto_info.get("anchor_decision_status", "")) == "LOCKED_OWNER_APPROVED", "Origin anchor decision must be marked LOCKED_OWNER_APPROVED")
	_assert(String(proto_info.get("era_setting", "")) == "modern_day_contemporary", "Prototype summary must affirm modern_day_contemporary setting")

	if _failures.is_empty():
		print("PASS: Phase 4 Milestone 1 Oakland Geographic Foundation passed all checks!")
		quit(0)
	else:
		printerr("FAILED Phase 4 Milestone 1 with %d errors." % _failures.size())
		quit(1)
