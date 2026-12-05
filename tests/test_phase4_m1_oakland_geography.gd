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
	_assert(OaklandGeoProjection.MUNICIPAL_CRS_EPSG == "EPSG:2227", "Municipal CRS should be EPSG:2227")
	_assert(OaklandGeoProjection.MUNICIPAL_CRS_ESRI_WKID == 102643, "Municipal ESRI WKID should be 102643")
	_assert(OaklandGeoProjection.MUNICIPAL_UNITS == "us_survey_foot", "Municipal units must be us_survey_foot")
	_assert(is_equal_approx(OaklandGeoProjection.US_SURVEY_FOOT_TO_METERS, 1200.0 / 3937.0), "Exact US Survey Foot factor required")
	_assert(is_equal_approx(OaklandGeoProjection.HORIZONTAL_SCALE, 0.25), "Horizontal scale should be 0.25 (1:4)")
	_assert(is_equal_approx(OaklandGeoProjection.VERTICAL_SCALE, 0.20), "Vertical scale should be 0.20 (1:5)")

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

	# Verify exact EPSG:2227 (NAD83 CA Zone 3, US Survey Feet) forward & inverse round-trip
	var sp_ftus := OaklandGeoProjection.wgs84_to_epsg2227_ftus(OaklandGeoProjection.ORIGIN_LAT_DEG, OaklandGeoProjection.ORIGIN_LON_DEG)
	_assert(sp_ftus.x > 5900000.0 and sp_ftus.x < 6200000.0, "Oakland City Hall EPSG:2227 Easting out of expected Bay Area range: %.1f" % sp_ftus.x)
	_assert(sp_ftus.y > 2050000.0 and sp_ftus.y < 2250000.0, "Oakland City Hall EPSG:2227 Northing out of expected Bay Area range: %.1f" % sp_ftus.y)
	var inv_sp := OaklandGeoProjection.epsg2227_ftus_to_wgs84(sp_ftus.x, sp_ftus.y)
	_assert(absf(float(inv_sp["lat"]) - OaklandGeoProjection.ORIGIN_LAT_DEG) < 0.00001, "EPSG:2227 latitude round-trip failed")
	_assert(absf(float(inv_sp["lon"]) - OaklandGeoProjection.ORIGIN_LON_DEG) < 0.00001, "EPSG:2227 longitude round-trip failed")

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
	var integrity := wmap.validate_full_map_integrity()
	_assert(integrity.get("ok", false), "Full OaklandWorldMap planar integrity check failed: %s" % integrity.get("error", ""))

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
		_assert(String(gg.get("crs", "")) == "GODOT_LOCAL_METERS", "%s game_geometry CRS must be GODOT_LOCAL_METERS" % nid)
		var gsrc: Dictionary = nb["geographic_source"] as Dictionary
		_assert("wikipedia" not in String(gsrc.get("primary_authority", "")).to_lower(), "%s must not cite Wikipedia as authority" % nid)
		_assert(String(gsrc.get("secondary_policy", "")) == "no_wikipedia_boundary_authority", "%s policy marker missing" % nid)
		var nb_dump := JSON.stringify(nb).to_lower()
		for forbidden: String in ["high_crime", "gang_territory", "ghetto", "slum", "criminal_rate"]:
			_assert(not (forbidden in nb_dump), "%s must not hardcode social/criminal stigma '%s'" % [nid, forbidden])

	# Verify Initial Playable Region connects West Oakland <-> Downtown <-> Lake Merritt
	var conn := reg.verify_initial_region_connectivity()
	_assert(conn.get("ok", false), "Initial playable region must be fully connected")
	for req_init: String in ["downtown_civic_core", "uptown_arts", "old_oakland_chinatown", "jack_london_waterfront", "west_oakland_prescott", "west_oakland_acorn_mcclymonds", "adams_point", "lakeshore_grand_lake", "cleveland_heights_eastlake"]:
		var rec := reg.get_neighborhood(req_init)
		_assert(not rec.is_empty() and bool(rec.get("in_initial_playable_region", false)), "Missing required initial playable district '%s'" % req_init)

	# Verify official landmark lookup resolution
	for check: Array in [
		[37.8045, -122.2714, "downtown_civic_core", true],
		[37.8049, -122.2951, "west_oakland_prescott", true],
		[37.7942, -122.2747, "jack_london_waterfront", true],
		[37.8130, -122.2575, "adams_point", true],
		[37.7748, -122.2241, "fruitvale", false],
		[37.7213, -122.2207, "oakland_international_airport", false]
	]:
		var found := reg.find_neighborhood_at_wgs84(float(check[0]), float(check[1]))
		_assert(String(found.get("id", "")) == String(check[2]), "Landmark (%f, %f) resolved to '%s', expected '%s'" % [check[0], check[1], found.get("id", ""), check[2]])
		_assert(bool(found.get("in_initial_playable_region", false)) == bool(check[3]), "Initial playable flag mismatch for %s" % check[2])

	# Verify licensing audit & unresolved decisions explicitly recorded
	var srcs := wmap.get_data_sources_and_licensing()
	_assert(srcs.size() >= 4, "Must record >= 4 primary source & licensing records")
	var unresolved := wmap.get_unresolved_decisions()
	_assert(unresolved.size() >= 3, "Must explicitly document unresolved owner decisions rather than guessing")
	var proto_info := OaklandGeoProjection.get_prototype_inspection_summary()
	_assert(not bool(proto_info.get("explicit_source_crs_in_phase3", true)), "Must faithfully record that Phase 3 had no explicit source CRS")

	if _failures.is_empty():
		print("PASS: Phase 4 Milestone 1 Oakland Geographic Foundation passed all checks!")
		quit(0)
	else:
		printerr("FAILED Phase 4 Milestone 1 with %d errors." % _failures.size())
		quit(1)
