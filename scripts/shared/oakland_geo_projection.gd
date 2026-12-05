class_name OaklandGeoProjection
extends RefCounted
## Authoritative multi-CRS coordinate conversion and moderate compression math for Oakland.
## Pure shared specification — zero rendering, UI, or SQLite dependencies.
##
## Separated Coordinate & Geometry Layers:
## 1. Source Coordinates:
##    - Primary Geographic CRS: WGS84 / EPSG:4326 (decimal degrees; NAVD88 meters elevation)
##    - Municipal Engineering CRS: NAD83 / California zone 3 (EPSG:2227 / ESRI:102643, ftUS)
##    - Source Tangent Plane: Uncompressed real meters (+East, +North) around Local Origin
## 2. Game-Transformed Coordinates:
##    - Godot World Space: Right-handed meters (+X = East, -Z = North, +Y = Elevation Up)
##    - Macro Horizontal Compression: Isotropic 1:4 (0.25) so coastline, avenues, and shapes
##      preserve authentic angular proportions with zero axis shear.
##    - Macro Vertical Relief Scale: 0.20 (1:5) relative to Local Civic Datum (13.0m NAVD88).
##    - Canonical Block Lattice: 120m x 120m playable blocks (matching OaklandBlockSpec).

const GEODETIC_CRS := "EPSG:4326"
const MUNICIPAL_CRS_EPSG := "EPSG:2227"
const MUNICIPAL_CRS_ESRI_WKID := 102643
const MUNICIPAL_UNITS := "us_survey_foot"
const VERTICAL_DATUM := "NAVD88"

# Exact U.S. Survey Foot factor (1200 / 3937 m) used by California SPCS83 Zone 3 (EPSG:2227)
const US_SURVEY_FOOT_TO_METERS: float = 1200.0 / 3937.0
const METERS_TO_US_SURVEY_FOOT: float = 3937.0 / 1200.0

# Provisional Local Origin Anchor:
# Downtown Oakland Civic Core (1 Frank H. Ogawa Plaza / Oakland City Hall, 14th & Broadway).
# Existing Phase 3 OaklandBlockSpec specifies ONLY local euclidean meters ([-60..+60]) and
# internal signage ("1929 GAME ST.", "GRAND AVE") with no prior lat/lon or State Plane anchor.
const ORIGIN_ANCHOR_ID := "provisional_downtown_civic_core"
const ORIGIN_LAT_DEG: float = 37.8045
const ORIGIN_LON_DEG: float = -122.2714
const ORIGIN_ELEV_NAVD88_M: float = 13.0

# WGS84 Ellipsoid (world geographic conversions)
const WGS84_SEMI_MAJOR_A: float = 6378137.0
const WGS84_FLATTENING_INV: float = 298.257223563

# GRS80 Ellipsoid & Official EPSG:2227 (NAD83 / California zone 3) LCC 2SP Parameters
const GRS80_SEMI_MAJOR_A: float = 6378137.0
const GRS80_FLATTENING_INV: float = 298.257222101
const EPSG2227_LAT_ORIGIN_DEG: float = 36.5
const EPSG2227_LON_ORIGIN_DEG: float = -120.5
const EPSG2227_STD_PARALLEL_1_DEG: float = 38.43333333333333
const EPSG2227_STD_PARALLEL_2_DEG: float = 37.06666666666667
const EPSG2227_FALSE_EASTING_M: float = 2000000.0
const EPSG2227_FALSE_NORTHING_M: float = 500000.0

# Moderate World Scale Compression (keep source geometry and game geometry strictly separate!)
const HORIZONTAL_SCALE: float = 0.25 # 1:4 isotropic macro geographic scale
const VERTICAL_SCALE: float = 0.20 # 1:5 elevation relief scale above local datum
const LOCAL_PLAYABLE_BLOCK_SCALE: float = 1.0 # Individual blocks/streets/actors remain 1:1 human scale

# Canonical multi-block lattice step matching OaklandBlockSpec (120m x 120m)
const GRID_BLOCK_SIZE_M: float = OaklandBlockSpec.BLOCK_WIDTH_M
const GRID_BLOCK_HALF_M: float = OaklandBlockSpec.BLOCK_HALF_EXTENT_M

# Citywide source bounds envelope (Census TIGER 0653000 / Municipal Oakland extent)
const OAKLAND_WGS84_MIN_LAT: float = 37.7080
const OAKLAND_WGS84_MAX_LAT: float = 37.8850
const OAKLAND_WGS84_MIN_LON: float = -122.3480
const OAKLAND_WGS84_MAX_LON: float = -122.1150

static var _meters_per_deg_lat: float = 0.0
static var _meters_per_deg_lon: float = 0.0
static var _factors_ready: bool = false

static var _lcc_ready: bool = false
static var _lcc_e: float = 0.0
static var _lcc_n: float = 0.0
static var _lcc_F: float = 0.0
static var _lcc_rho0: float = 0.0


static func _ensure_factors() -> void:
	if _factors_ready:
		return
	var f := 1.0 / WGS84_FLATTENING_INV
	var e2 := f * (2.0 - f)
	var lat_rad := deg_to_rad(ORIGIN_LAT_DEG)
	var sin_lat := sin(lat_rad)
	var cos_lat := cos(lat_rad)
	var denom := 1.0 - e2 * sin_lat * sin_lat
	var radius_meridional := WGS84_SEMI_MAJOR_A * (1.0 - e2) / pow(denom, 1.5)
	var radius_prime_vertical := WGS84_SEMI_MAJOR_A / sqrt(denom)
	_meters_per_deg_lat = (PI / 180.0) * radius_meridional
	_meters_per_deg_lon = (PI / 180.0) * radius_prime_vertical * cos_lat
	_factors_ready = true


static func _lcc_m(lat_rad: float, e: float) -> float:
	var s := sin(lat_rad)
	return cos(lat_rad) / sqrt(1.0 - e * e * s * s)


static func _lcc_t(lat_rad: float, e: float) -> float:
	var s := sin(lat_rad)
	var e_s := e * s
	return tan(PI * 0.25 - lat_rad * 0.5) / pow((1.0 - e_s) / (1.0 + e_s), e * 0.5)


static func _ensure_lcc_2227() -> void:
	if _lcc_ready:
		return
	var f := 1.0 / GRS80_FLATTENING_INV
	var e2 := f * (2.0 - f)
	_lcc_e = sqrt(e2)
	var phi0 := deg_to_rad(EPSG2227_LAT_ORIGIN_DEG)
	var phi1 := deg_to_rad(EPSG2227_STD_PARALLEL_1_DEG)
	var phi2 := deg_to_rad(EPSG2227_STD_PARALLEL_2_DEG)
	var m1 := _lcc_m(phi1, _lcc_e)
	var m2 := _lcc_m(phi2, _lcc_e)
	var t0 := _lcc_t(phi0, _lcc_e)
	var t1 := _lcc_t(phi1, _lcc_e)
	var t2 := _lcc_t(phi2, _lcc_e)
	_lcc_n = (log(m1) - log(m2)) / (log(t1) - log(t2))
	_lcc_F = m1 / (_lcc_n * pow(t1, _lcc_n))
	_lcc_rho0 = GRS80_SEMI_MAJOR_A * _lcc_F * pow(t0, _lcc_n)
	_lcc_ready = true


static func us_survey_feet_to_meters(feet_us: float) -> float:
	return feet_us * US_SURVEY_FOOT_TO_METERS


static func meters_to_us_survey_feet(meters: float) -> float:
	return meters * METERS_TO_US_SURVEY_FOOT


static func get_meters_per_deg_lat() -> float:
	_ensure_factors()
	return _meters_per_deg_lat


static func get_meters_per_deg_lon() -> float:
	_ensure_factors()
	return _meters_per_deg_lon


static func wgs84_to_epsg2227_ftus(lat_deg: float, lon_deg: float) -> Vector2:
	## Forward conversion from geographic degrees (NAD83/WGS84 equiv at macro scale)
	## to NAD83 / California zone 3 (EPSG:2227 / ESRI:102643) in U.S. Survey Feet (Easting, Northing).
	_ensure_lcc_2227()
	var phi := deg_to_rad(lat_deg)
	var lam := deg_to_rad(lon_deg)
	var lam0 := deg_to_rad(EPSG2227_LON_ORIGIN_DEG)
	var t := _lcc_t(phi, _lcc_e)
	var rho := GRS80_SEMI_MAJOR_A * _lcc_F * pow(t, _lcc_n)
	var theta := _lcc_n * (lam - lam0)
	var easting_m := EPSG2227_FALSE_EASTING_M + rho * sin(theta)
	var northing_m := EPSG2227_FALSE_NORTHING_M + (_lcc_rho0 - rho * cos(theta))
	return Vector2(meters_to_us_survey_feet(easting_m), meters_to_us_survey_feet(northing_m))


static func epsg2227_ftus_to_wgs84(easting_ftus: float, northing_ftus: float) -> Dictionary:
	## Inverse conversion from EPSG:2227 / ESRI:102643 U.S. Survey Feet to geographic degrees (lat, lon).
	_ensure_lcc_2227()
	var x := us_survey_feet_to_meters(easting_ftus) - EPSG2227_FALSE_EASTING_M
	var y := us_survey_feet_to_meters(northing_ftus) - EPSG2227_FALSE_NORTHING_M
	var rho_prime := _lcc_rho0 - y
	var rho := signf(_lcc_n) * sqrt(x * x + rho_prime * rho_prime)
	var theta := atan2(x, rho_prime) if _lcc_n > 0.0 else atan2(-x, -rho_prime)
	var t := pow(rho / (GRS80_SEMI_MAJOR_A * _lcc_F), 1.0 / _lcc_n)
	var lam0 := deg_to_rad(EPSG2227_LON_ORIGIN_DEG)
	var lon_rad := lam0 + (theta / _lcc_n)
	var phi := PI * 0.5 - 2.0 * atan(t)
	for _iter: int in range(8):
		var s := _lcc_e * sin(phi)
		var next_phi := PI * 0.5 - 2.0 * atan(t * pow((1.0 - s) / (1.0 + s), _lcc_e * 0.5))
		if absf(next_phi - phi) < 1e-12:
			phi = next_phi
			break
		phi = next_phi
	return {"lat": rad_to_deg(phi), "lon": rad_to_deg(lon_rad)}


static func elevation_navd88_to_world_y(elev_navd88_m: float) -> float:
	return (elev_navd88_m - ORIGIN_ELEV_NAVD88_M) * VERTICAL_SCALE


static func world_y_to_elevation_navd88(world_y: float) -> float:
	return ORIGIN_ELEV_NAVD88_M + (world_y / VERTICAL_SCALE)


static func wgs84_to_source_local_meters_en(lat_deg: float, lon_deg: float) -> Vector2:
	## SOURCE GEOMETRY HELPER (UNCOMPRESSED): Real 1:1 meters (+East, +North) relative to Origin.
	_ensure_factors()
	var east_m := (lon_deg - ORIGIN_LON_DEG) * _meters_per_deg_lon
	var north_m := (lat_deg - ORIGIN_LAT_DEG) * _meters_per_deg_lat
	return Vector2(east_m, north_m)


static func wgs84_to_world_xz(lat_deg: float, lon_deg: float) -> Vector2:
	## GAME-TRANSFORMED HELPER: Compressed Godot meters Vector2(world_x, world_z).
	## Axis convention: +X = East, -Z = North (+Z = South).
	var real_en := wgs84_to_source_local_meters_en(lat_deg, lon_deg)
	return Vector2(real_en.x * HORIZONTAL_SCALE, -real_en.y * HORIZONTAL_SCALE)


static func wgs84_to_world(lat_deg: float, lon_deg: float, elev_navd88_m: float = ORIGIN_ELEV_NAVD88_M) -> Vector3:
	var xz := wgs84_to_world_xz(lat_deg, lon_deg)
	return Vector3(xz.x, elevation_navd88_to_world_y(elev_navd88_m), xz.y)


static func epsg2227_ftus_to_world(easting_ftus: float, northing_ftus: float, elev_navd88_m: float = ORIGIN_ELEV_NAVD88_M) -> Vector3:
	var ll := epsg2227_ftus_to_wgs84(easting_ftus, northing_ftus)
	return wgs84_to_world(float(ll["lat"]), float(ll["lon"]), elev_navd88_m)


static func world_xz_to_wgs84(world_x: float, world_z: float) -> Dictionary:
	_ensure_factors()
	var real_east_m := world_x / HORIZONTAL_SCALE
	var real_north_m := -world_z / HORIZONTAL_SCALE
	return {
		"lat": ORIGIN_LAT_DEG + (real_north_m / _meters_per_deg_lat),
		"lon": ORIGIN_LON_DEG + (real_east_m / _meters_per_deg_lon)
	}


static func world_to_wgs84(world_pos: Vector3) -> Dictionary:
	var ll := world_xz_to_wgs84(world_pos.x, world_pos.z)
	ll["elev_navd88_m"] = world_y_to_elevation_navd88(world_pos.y)
	return ll


static func world_to_epsg2227_ftus(world_pos: Vector3) -> Vector2:
	var ll := world_xz_to_wgs84(world_pos.x, world_pos.z)
	return wgs84_to_epsg2227_ftus(float(ll["lat"]), float(ll["lon"]))


static func world_distance_to_real_meters(world_dist_m: float) -> float:
	return world_dist_m / HORIZONTAL_SCALE


static func real_meters_to_world_distance(real_dist_m: float) -> float:
	return real_dist_m * HORIZONTAL_SCALE


static func world_to_block_coords(world_pos: Vector3) -> Vector2i:
	## Maps Godot world coordinates to canonical 120m x 120m modular block indices.
	## Preserves existing Block_0_0 (OaklandBlockSpec) centered at (0, 0, 0) spanning [-60..+60).
	var bx := int(floor((world_pos.x + GRID_BLOCK_HALF_M) / GRID_BLOCK_SIZE_M))
	var bz := int(floor((world_pos.z + GRID_BLOCK_HALF_M) / GRID_BLOCK_SIZE_M))
	return Vector2i(bx, bz)


static func block_coords_to_world_center(block_coords: Vector2i) -> Vector3:
	return Vector3(float(block_coords.x) * GRID_BLOCK_SIZE_M, 0.0, float(block_coords.y) * GRID_BLOCK_SIZE_M)


static func block_coords_to_world_aabb(block_coords: Vector2i, min_y: float = -4.0, height_y: float = 128.0) -> AABB:
	var c := block_coords_to_world_center(block_coords)
	return AABB(
		Vector3(c.x - GRID_BLOCK_HALF_M, min_y, c.z - GRID_BLOCK_HALF_M),
		Vector3(GRID_BLOCK_SIZE_M, height_y, GRID_BLOCK_SIZE_M)
	)


static func get_block_connection_sockets(block_coords: Vector2i) -> Dictionary:
	var c := block_coords_to_world_center(block_coords)
	return {
		"north": {"neighbor": block_coords + Vector2i(0, -1), "seam_pos": Vector3(c.x, 0.0, c.z - GRID_BLOCK_HALF_M), "road_width_m": OaklandBlockSpec.CENTER_STREET_HALF_W * 2.0},
		"south": {"neighbor": block_coords + Vector2i(0, 1), "seam_pos": Vector3(c.x, 0.0, c.z + GRID_BLOCK_HALF_M), "road_width_m": OaklandBlockSpec.CENTER_STREET_HALF_W * 2.0},
		"west": {"neighbor": block_coords + Vector2i(-1, 0), "seam_pos": Vector3(c.x - GRID_BLOCK_HALF_M, 0.0, c.z), "road_width_m": OaklandBlockSpec.CENTER_STREET_HALF_W * 2.0},
		"east": {"neighbor": block_coords + Vector2i(1, 0), "seam_pos": Vector3(c.x + GRID_BLOCK_HALF_M, 0.0, c.z), "road_width_m": OaklandBlockSpec.CENTER_STREET_HALF_W * 2.0}
	}


static func get_city_footprint_world_rect() -> Rect2:
	var nw := wgs84_to_world_xz(OAKLAND_WGS84_MAX_LAT, OAKLAND_WGS84_MIN_LON)
	var se := wgs84_to_world_xz(OAKLAND_WGS84_MIN_LAT, OAKLAND_WGS84_MAX_LON)
	return Rect2(nw, se - nw)


static func get_prototype_inspection_summary() -> Dictionary:
	return {
		"prototype_scene_paths": [
			"res://scenes/world/oakland/oakland_block.tscn",
			"res://scenes/world/oakland/oakland_block_collision.tscn",
			"res://scenes/world/oakland/oakland_world.tscn",
			"res://scenes/world/oakland/oakland_dev_preview.tscn"
		],
		"prototype_spec_class": "OaklandBlockSpec",
		"prototype_bounds_local_m": {"min": [-60.0, -60.0], "max": [60.0, 60.0], "road_y": 0.0, "sidewalk_y": 0.18},
		"prototype_default_spawn": [OaklandBlockSpec.DEFAULT_SPAWN_POS.x, OaklandBlockSpec.DEFAULT_SPAWN_POS.y, OaklandBlockSpec.DEFAULT_SPAWN_POS.z],
		"observed_street_labels": ["1929 GAME ST.", "GRAND AVE", "Grand/Adams Aves", "Canal Alley"],
		"observed_business_labels": ["OAKLAND TRUST & EXCHANGE", "TELEGRAPH SUITS & SUNDRIES", "ADAMS CORNER APOTHECARY", "COPPER KETTLE DINER", "THE UNDERWORLD CLUB", "BAYSIDE AUTO WORKS"],
		"explicit_source_crs_in_phase3": false,
		"provisional_origin_anchor_name": "Downtown Oakland Civic Core (1 Frank H. Ogawa Plaza / 14th & Broadway)",
		"provisional_origin_wgs84": [ORIGIN_LAT_DEG, ORIGIN_LON_DEG],
		"alternative_candidate_anchor": "Uptown / Grand Ave & Telegraph-Broadway corridor (~37.8115 N, -122.2680 W)",
		"containment_conflict_noted_for_m2": "PlayerKinematics._enforce_block_containment() clamps movement to OaklandBlockSpec.PLAYER_WORLD_BOUNDS ([-59.5..59.5]) and oakland_block_collision.tscn builds WorldBoundaryWalls at +-60m; both stay untouched in M1 and require M2 expansion update."
	}
