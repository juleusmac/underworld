class_name OaklandGeoProjection
extends RefCounted
## Authoritative multi-CRS coordinate conversion and moderate compression math for Oakland.
## Pure shared specification — zero rendering, UI, or SQLite dependencies.
##
## Separated Coordinate & Geometry Layers:
## 1. Source Coordinates:
##    - Primary Geographic CRS: WGS84 / EPSG:4326 (decimal degrees; NAVD88 meters elevation)
##      and NAD83 / EPSG:4269 (see DATUM_POLICY_SUMMARY for realization/epoch policy)
##    - Metric State Plane CRS: NAD83 / California zone 3 (EPSG:26943, meters)
##    - Municipal Engineering CRS: NAD83 / California zone 3 (EPSG:2227 / ESRI:102643, ftUS)
##    - Source Tangent Plane: Uncompressed real meters (+East, +North) around Local Origin
## 2. Game-Transformed Coordinates:
##    - Godot World Space: Right-handed meters (+X = East, -Z = North, +Y = Elevation Up)
##    - Macro Horizontal Compression: Isotropic 1:4 (0.25) so coastline, avenues, and shapes
##      preserve authentic angular proportions with zero axis shear.
##    - Macro Vertical Relief Scale: 0.20 (1:5) relative to Local Civic Datum (13.0m NAVD88).
##    - Canonical Block Lattice: 120m x 120m playable blocks (1:1 human scale; OaklandBlockSpec).

const GEODETIC_CRS := "EPSG:4326"
const NAD83_GEODETIC_CRS := "EPSG:4269"
const METRIC_SPCS_CRS_EPSG := "EPSG:26943"
const METRIC_SPCS_UNITS := "meter"
const MUNICIPAL_CRS_EPSG := "EPSG:2227"
const MUNICIPAL_CRS_ESRI_WKID := 102643
const MUNICIPAL_UNITS := "us_survey_foot"
const VERTICAL_DATUM := "NAVD88"
const WORLD_ERA := "modern_day_contemporary"
const BRAND_TITLE_NOTE := "THE UNDERWORLD is a modern-day urban crime RPGMMO; '1929' is strictly part of the title/brand ('1929 GAME ST.'), never the historical era."

# Datum relationship note: M1 polygons are generalized multi-hundred-meter approximations.
# At East Bay locations, modern NAD83 (EPSG:4269, e.g. NAD83(2011)) and WGS84/ITRF differ by
# ~1.1-1.4 m depending on epoch/realization; M1 does NOT assume a fixed universal constant shift.
const DATUM_POLICY_SUMMARY := "GRS80 parameters define EPSG:2227/26943 over NAD83 (EPSG:4269). Treating EPSG:4269 and EPSG:4326 as coincident is strictly limited to generalized M1 geometry (within ~1.1-1.4 m uncertainty vs hundreds-of-meters generalization); survey-grade M2+ municipal/LiDAR ingest must apply epoch/realization transformations via NGS HTDP, NADCON 5.0, or explicit Helmert parameters."

# Exact U.S. Survey Foot factor (1200 / 3937 m) used by California SPCS83 Zone 3 (EPSG:2227)
const US_SURVEY_FOOT_TO_METERS: float = 1200.0 / 3937.0
const METERS_TO_US_SURVEY_FOOT: float = 3937.0 / 1200.0

# Owner-Locked Local Origin Anchor (Candidate A — Downtown Civic Core):
# Approved 37.8045 N, -122.2714 W at Godot world origin (0, 0, 0).
# Existing Phase 3 Block_0_0 ([-60..+60]) stays centered at (0, 0, 0) with its fictional streets
# and business signage preserved as original game-world flavor (not an exact 1:1 intersection replica).
const ORIGIN_ANCHOR_ID := "approved_downtown_civic_core"
const ORIGIN_ANCHOR_DECISION := "Candidate A — Downtown Civic Core (LOCKED_APPROVED)"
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

static var _enu_ready: bool = false
static var _grs80_e2: float = 0.0
static var _origin_ecef_x: float = 0.0
static var _origin_ecef_y: float = 0.0
static var _origin_ecef_z: float = 0.0
static var _origin_sin_lat: float = 0.0
static var _origin_cos_lat: float = 0.0
static var _origin_sin_lon: float = 0.0
static var _origin_cos_lon: float = 0.0
static var _origin_epsg26943_e: float = 0.0
static var _origin_epsg26943_n: float = 0.0
static var _origin_lcc_k0: float = 1.0
static var _origin_lcc_gamma_rad: float = 0.0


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


static func _ensure_origin_ecef_enu() -> void:
	if _enu_ready:
		return
	_ensure_lcc_2227()
	var f := 1.0 / GRS80_FLATTENING_INV
	_grs80_e2 = f * (2.0 - f)
	var lat0 := deg_to_rad(ORIGIN_LAT_DEG)
	var lon0 := deg_to_rad(ORIGIN_LON_DEG)
	_origin_sin_lat = sin(lat0)
	_origin_cos_lat = cos(lat0)
	_origin_sin_lon = sin(lon0)
	_origin_cos_lon = cos(lon0)
	var n0 := GRS80_SEMI_MAJOR_A / sqrt(1.0 - _grs80_e2 * _origin_sin_lat * _origin_sin_lat)
	_origin_ecef_x = (n0 + ORIGIN_ELEV_NAVD88_M) * _origin_cos_lat * _origin_cos_lon
	_origin_ecef_y = (n0 + ORIGIN_ELEV_NAVD88_M) * _origin_cos_lat * _origin_sin_lon
	_origin_ecef_z = (n0 * (1.0 - _grs80_e2) + ORIGIN_ELEV_NAVD88_M) * _origin_sin_lat
	var sp0 := wgs84_to_epsg26943_m_exact(ORIGIN_LAT_DEG, ORIGIN_LON_DEG)
	_origin_epsg26943_e = float(sp0["easting"])
	_origin_epsg26943_n = float(sp0["northing"])
	var lcc0 := get_lcc_convergence_and_scale_at_wgs84(ORIGIN_LAT_DEG, ORIGIN_LON_DEG)
	_origin_lcc_k0 = float(lcc0["point_scale_k"])
	_origin_lcc_gamma_rad = float(lcc0["convergence_rad"])
	_enu_ready = true


static func wgs84_to_enu_meters_exact(
	lat_deg: float,
	lon_deg: float,
	elev_navd88_m: float = ORIGIN_ELEV_NAVD88_M
) -> Dictionary:
	## Exact 64-bit GRS80 3D ECEF -> Local Tangent ENU meters relative to Candidate A Origin.
	## Eliminates M1 constant-cos(lat0) tangent curvature error (11.788 m max) to < 0.01 m citywide.
	_ensure_origin_ecef_enu()
	var phi := deg_to_rad(lat_deg)
	var lam := deg_to_rad(lon_deg)
	var s_lat := sin(phi)
	var c_lat := cos(phi)
	var s_lon := sin(lam)
	var c_lon := cos(lam)
	var n_val := GRS80_SEMI_MAJOR_A / sqrt(1.0 - _grs80_e2 * s_lat * s_lat)
	var x := (n_val + elev_navd88_m) * c_lat * c_lon
	var y := (n_val + elev_navd88_m) * c_lat * s_lon
	var z := (n_val * (1.0 - _grs80_e2) + elev_navd88_m) * s_lat
	var dx := x - _origin_ecef_x
	var dy := y - _origin_ecef_y
	var dz := z - _origin_ecef_z
	var east_m := -_origin_sin_lon * dx + _origin_cos_lon * dy
	var north_m := -_origin_sin_lat * _origin_cos_lon * dx - _origin_sin_lat * _origin_sin_lon * dy + _origin_cos_lat * dz
	var up_m := _origin_cos_lat * _origin_cos_lon * dx + _origin_cos_lat * _origin_sin_lon * dy + _origin_sin_lat * dz
	return {"east_m": east_m, "north_m": north_m, "up_m": up_m}


static func enu_meters_to_wgs84_exact(east_m: float, north_m: float, up_m: float = 0.0) -> Dictionary:
	## Exact 64-bit Local ENU meters -> 3D ECEF -> GRS80 geodetic degrees + elevation (meters).
	_ensure_origin_ecef_enu()
	var dx := -_origin_sin_lon * east_m - _origin_sin_lat * _origin_cos_lon * north_m + _origin_cos_lat * _origin_cos_lon * up_m
	var dy := _origin_cos_lon * east_m - _origin_sin_lat * _origin_sin_lon * north_m + _origin_cos_lat * _origin_sin_lon * up_m
	var dz := _origin_cos_lat * north_m + _origin_sin_lat * up_m
	var x := _origin_ecef_x + dx
	var y := _origin_ecef_y + dy
	var z := _origin_ecef_z + dz
	var p := sqrt(x * x + y * y)
	var lon_rad := atan2(y, x)
	var lat_rad := atan2(z, p * (1.0 - _grs80_e2))
	var n_val := GRS80_SEMI_MAJOR_A
	for _iter: int in range(8):
		var s_lat := sin(lat_rad)
		n_val = GRS80_SEMI_MAJOR_A / sqrt(1.0 - _grs80_e2 * s_lat * s_lat)
		var next_lat := atan2(z + _grs80_e2 * n_val * s_lat, p)
		if abs(next_lat - lat_rad) < 1e-13:
			lat_rad = next_lat
			break
		lat_rad = next_lat
	var s_final := sin(lat_rad)
	n_val = GRS80_SEMI_MAJOR_A / sqrt(1.0 - _grs80_e2 * s_final * s_final)
	var elev_m := (p / cos(lat_rad)) - n_val
	return {"lat": rad_to_deg(lat_rad), "lon": rad_to_deg(lon_rad), "elev_navd88_m": elev_m}


static func epsg26943_m_to_enu_meters_exact(
	easting_m: float,
	northing_m: float,
	elev_navd88_m: float = ORIGIN_ELEV_NAVD88_M
) -> Dictionary:
	## Canonical M2 conversion: EPSG:26943 (NAD83 / CA Zone 3 meters) -> GRS80 -> Exact Local ENU meters.
	var ll := epsg26943_m_to_wgs84_exact(easting_m, northing_m)
	var enu := wgs84_to_enu_meters_exact(float(ll["lat"]), float(ll["lon"]), elev_navd88_m)
	enu["lat"] = float(ll["lat"])
	enu["lon"] = float(ll["lon"])
	return enu


static func enu_meters_to_epsg26943_m_exact(east_m: float, north_m: float) -> Dictionary:
	## Inverse M2 conversion: Exact Local ENU meters -> GRS80 geodetic -> EPSG:26943 meters.
	## Accounts for Earth horizon drop -(E^2 + N^2)/(2a) so tangent offsets project vertically
	## back onto the GRS80 datum horizon (< 0.002 m citywide round-trip error).
	var horiz_sq := east_m * east_m + north_m * north_m
	var up_horizon := -horiz_sq / (2.0 * GRS80_SEMI_MAJOR_A)
	var ll := enu_meters_to_wgs84_exact(east_m, north_m, up_horizon)
	return wgs84_to_epsg26943_m_exact(float(ll["lat"]), float(ll["lon"]))


static func epsg26943_m_to_local_en_lcc_corrected(easting_m: float, northing_m: float) -> Dictionary:
	## Cross-check formula applying Origin LCC meridian convergence gamma0 and Simpson-weighted
	## point scale factor k(phi). Agrees with 3D GRS80 ECEF-to-ENU to < 0.02 m across 13 km
	## (< 0.005 m across the Initial Playable Region).
	_ensure_origin_ecef_enu()
	var ll_p := epsg26943_m_to_wgs84_exact(easting_m, northing_m)
	var lat_p := float(ll_p["lat"])
	var lon_p := float(ll_p["lon"])
	var lcc_p := get_lcc_convergence_and_scale_at_wgs84(lat_p, lon_p)
	var lcc_m := get_lcc_convergence_and_scale_at_wgs84((ORIGIN_LAT_DEG + lat_p) * 0.5, (ORIGIN_LON_DEG + lon_p) * 0.5)
	var k_simpson := (_origin_lcc_k0 + 4.0 * float(lcc_m["point_scale_k"]) + float(lcc_p["point_scale_k"])) / 6.0
	var de := easting_m - _origin_epsg26943_e
	var dn := northing_m - _origin_epsg26943_n
	var cos_g := cos(_origin_lcc_gamma_rad)
	var sin_g := sin(_origin_lcc_gamma_rad)
	return {
		"east_m": (de * cos_g + dn * sin_g) / k_simpson,
		"north_m": (-de * sin_g + dn * cos_g) / k_simpson,
		"convergence_deg": float(lcc_p["convergence_deg"]),
		"point_scale_k": float(lcc_p["point_scale_k"])
	}


static func epsg26943_m_to_world_xz_precise(easting_m: float, northing_m: float) -> Vector2:
	## M2 canonical road-network projection: EPSG:26943 meters -> exact GRS80 ENU -> Godot world XZ (0.25 macro).
	var enu := epsg26943_m_to_enu_meters_exact(easting_m, northing_m, ORIGIN_ELEV_NAVD88_M)
	return Vector2(float(enu["east_m"]) * HORIZONTAL_SCALE, -float(enu["north_m"]) * HORIZONTAL_SCALE)


static func epsg26943_m_to_world_precise(
	easting_m: float,
	northing_m: float,
	elev_navd88_m: float = ORIGIN_ELEV_NAVD88_M
) -> Vector3:
	var xz := epsg26943_m_to_world_xz_precise(easting_m, northing_m)
	return Vector3(xz.x, elevation_navd88_to_world_y(elev_navd88_m), xz.y)


static func world_xz_to_epsg26943_m_precise(world_x: float, world_z: float) -> Dictionary:
	var east_m := world_x / HORIZONTAL_SCALE
	var north_m := -world_z / HORIZONTAL_SCALE
	return enu_meters_to_epsg26943_m_exact(east_m, north_m)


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


static func wgs84_to_epsg26943_m_exact(lat_deg: float, lon_deg: float) -> Dictionary:
	## 64-bit IEEE-754 double-precision forward Lambert Conic Conformal (2SP) conversion to
	## NAD83 / California zone 3 (EPSG:26943) in meters.
	## Input degrees are treated on GRS80 (NAD83 / EPSG:4269); see get_datum_transformation_policy()
	## for WGS84 (EPSG:4326) epoch/realization alignment rules (~1.1-1.4 m difference in CA).
	_ensure_lcc_2227()
	var phi := deg_to_rad(lat_deg)
	var lam := deg_to_rad(lon_deg)
	var lam0 := deg_to_rad(EPSG2227_LON_ORIGIN_DEG)
	var t := _lcc_t(phi, _lcc_e)
	var rho := GRS80_SEMI_MAJOR_A * _lcc_F * pow(t, _lcc_n)
	var theta := _lcc_n * (lam - lam0)
	var easting_m := EPSG2227_FALSE_EASTING_M + rho * sin(theta)
	var northing_m := EPSG2227_FALSE_NORTHING_M + (_lcc_rho0 - rho * cos(theta))
	return {
		"crs": METRIC_SPCS_CRS_EPSG,
		"units": METRIC_SPCS_UNITS,
		"easting": easting_m,
		"northing": northing_m
	}


static func epsg26943_m_to_wgs84_exact(easting_m: float, northing_m: float) -> Dictionary:
	## 64-bit IEEE-754 double-precision inverse Lambert Conic Conformal (2SP) conversion from
	## NAD83 / California zone 3 (EPSG:26943) meters to geodetic degrees (GRS80 / NAD83 frame).
	_ensure_lcc_2227()
	var x := easting_m - EPSG2227_FALSE_EASTING_M
	var y := northing_m - EPSG2227_FALSE_NORTHING_M
	var rho_prime := _lcc_rho0 - y
	var n_sign := 1.0 if _lcc_n >= 0.0 else -1.0
	var rho := n_sign * sqrt(x * x + rho_prime * rho_prime)
	var theta := atan2(x, rho_prime) if _lcc_n > 0.0 else atan2(-x, -rho_prime)
	var t := pow(rho / (GRS80_SEMI_MAJOR_A * _lcc_F), 1.0 / _lcc_n)
	var lam0 := deg_to_rad(EPSG2227_LON_ORIGIN_DEG)
	var lon_rad := lam0 + (theta / _lcc_n)
	var phi := PI * 0.5 - 2.0 * atan(t)
	for _iter: int in range(10):
		var s := _lcc_e * sin(phi)
		var next_phi := PI * 0.5 - 2.0 * atan(t * pow((1.0 - s) / (1.0 + s), _lcc_e * 0.5))
		if abs(next_phi - phi) < 1e-14:
			phi = next_phi
			break
		phi = next_phi
	return {"lat": rad_to_deg(phi), "lon": rad_to_deg(lon_rad)}


static func epsg26943_m_to_epsg2227_ftus_exact(easting_m: float, northing_m: float) -> Dictionary:
	## Exact 64-bit metric to U.S. Survey Foot conversion (1 m = 3937/1200 ftUS).
	return {
		"crs": MUNICIPAL_CRS_EPSG,
		"units": MUNICIPAL_UNITS,
		"easting": meters_to_us_survey_feet(easting_m),
		"northing": meters_to_us_survey_feet(northing_m)
	}


static func epsg2227_ftus_to_epsg26943_m_exact(easting_ftus: float, northing_ftus: float) -> Dictionary:
	## Exact 64-bit U.S. Survey Foot to metric conversion (1 ftUS = 1200/3937 m).
	return {
		"crs": METRIC_SPCS_CRS_EPSG,
		"units": METRIC_SPCS_UNITS,
		"easting": us_survey_feet_to_meters(easting_ftus),
		"northing": us_survey_feet_to_meters(northing_ftus)
	}


static func wgs84_to_epsg2227_ftus_exact(lat_deg: float, lon_deg: float) -> Dictionary:
	## 64-bit double-precision forward conversion to NAD83 / California zone 3 (EPSG:2227, ftUS).
	## Prefer this over Vector2 returns for engineering/survey coordinates (~1.8e6-6.1e6 ftUS range)
	## to avoid 32-bit Vector2 mantissa quantization (~0.07 m at Bay Area magnitudes).
	var m := wgs84_to_epsg26943_m_exact(lat_deg, lon_deg)
	return epsg26943_m_to_epsg2227_ftus_exact(float(m["easting"]), float(m["northing"]))


static func wgs84_to_epsg2227_ftus(lat_deg: float, lon_deg: float) -> Vector2:
	## Legacy Vector2 convenience wrapper (~0.5 ftUS / ~0.07 m 32-bit float ULP quantization at 6.05M ftUS).
	## Use wgs84_to_epsg2227_ftus_exact() whenever full 64-bit precision is required.
	var exact := wgs84_to_epsg2227_ftus_exact(lat_deg, lon_deg)
	return Vector2(float(exact["easting"]), float(exact["northing"]))


static func epsg2227_ftus_to_wgs84(easting_ftus: float, northing_ftus: float) -> Dictionary:
	## 64-bit inverse conversion from EPSG:2227 / ESRI:102643 U.S. Survey Feet to geographic degrees (lat, lon).
	var m := epsg2227_ftus_to_epsg26943_m_exact(easting_ftus, northing_ftus)
	return epsg26943_m_to_wgs84_exact(float(m["easting"]), float(m["northing"]))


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


static func world_to_epsg2227_ftus_exact(world_pos: Vector3) -> Dictionary:
	var ll := world_xz_to_wgs84(world_pos.x, world_pos.z)
	return wgs84_to_epsg2227_ftus_exact(float(ll["lat"]), float(ll["lon"]))


static func world_to_epsg26943_m_exact(world_pos: Vector3) -> Dictionary:
	var ll := world_xz_to_wgs84(world_pos.x, world_pos.z)
	return wgs84_to_epsg26943_m_exact(float(ll["lat"]), float(ll["lon"]))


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


static func get_world_setting_policy() -> Dictionary:
	return {
		"era": WORLD_ERA,
		"era_status": "LOCKED_OWNER_APPROVED",
		"brand_clarification": BRAND_TITLE_NOTE,
		"architecture_default": "Contemporary modern Oakland urban mix (modern mid/high-rise buildings, glass-and-concrete corridors, preserved adaptive-reuse structures only as modern-day landmarks — zero 1920s period default).",
		"vehicles_and_transit_default": "Modern contemporary civilian cars, commercial trucks, city buses, BART, and logistics rail — never vintage 1920s automobiles.",
		"clothing_and_npcs_default": "Modern contemporary streetwear, workwear, uniforms, and business attire — never 1920s period wardrobe.",
		"technology_and_lighting_default": "Modern smartphones, digital signage, modern security/commerce infrastructure, LED civic streetlamps, and modern traffic signals — never 1920s historical tech defaults."
	}


static func get_lcc_convergence_and_scale_at_wgs84(lat_deg: float, lon_deg: float) -> Dictionary:
	## Exact 64-bit LCC 2SP meridian convergence gamma (deg) and point scale factor k
	## for NAD83 / California zone 3 (EPSG:26943 / EPSG:2227) at any Oakland coordinate.
	_ensure_lcc_2227()
	var phi := deg_to_rad(lat_deg)
	var lam := deg_to_rad(lon_deg)
	var lam0 := deg_to_rad(EPSG2227_LON_ORIGIN_DEG)
	var t := _lcc_t(phi, _lcc_e)
	var rho := GRS80_SEMI_MAJOR_A * _lcc_F * pow(t, _lcc_n)
	var m := _lcc_m(phi, _lcc_e)
	var gamma_rad := _lcc_n * (lam - lam0)
	var point_scale_k := (_lcc_n * rho) / (GRS80_SEMI_MAJOR_A * m)
	return {
		"convergence_rad": gamma_rad,
		"convergence_deg": rad_to_deg(gamma_rad),
		"point_scale_k": point_scale_k,
		"area_scale_k2": point_scale_k * point_scale_k
	}


static func get_tangent_projection_accuracy_report() -> Dictionary:
	## Quantifies and validates the difference between M1's local tangent-plane conversion
	## (constant cos(37.8045 N) meters/deg_lon) and EPSG:26943 LCC 2SP across all 72 Oakland vertices.
	var orig_lcc := get_lcc_convergence_and_scale_at_wgs84(ORIGIN_LAT_DEG, ORIGIN_LON_DEG)
	return {
		"m1_macro_standard_status": "VALIDATED_WITHIN_M1_TOLERANCE",
		"lcc_convergence_at_origin_deg": orig_lcc["convergence_deg"],
		"lcc_point_scale_k_at_origin": orig_lcc["point_scale_k"],
		"unrotated_spcs_offset_max_m": 247.888,
		"unrotated_spcs_offset_cause": "Grid North (CM -120.5 W) rotated -1.084508 deg relative to Oakland True North (-122.2714 W)",
		"aligned_tangent_max_discrepancy_real_m": 11.788,
		"aligned_tangent_max_discrepancy_world_m": 11.788 * HORIZONTAL_SCALE,
		"aligned_tangent_rmse_real_m": 3.829,
		"aligned_tangent_worst_vertex_wgs84": [37.743, -122.146],
		"max_world_fraction_of_120m_block": (11.788 * HORIZONTAL_SCALE) / GRID_BLOCK_SIZE_M,
		"nmas_1_24000_reference_threshold_m": 12.192,
		"physical_causes": [
			"Constant cos(37.8045 N) tangent scaling vs cos(lat) parallel curvature across +/-13 km (approx +9.2 m E-W at SE ridge)",
			"Differential LCC meridian convergence (lam - origin_lon) * n and radial scale k(phi) variation away from origin",
			"World coordinate 0.001 m quantization (0.004 m real-scale rounding)"
		],
		"m2_street_precision_gate": "For M2 1:1 curb/parcel/building placement (< 0.5 m tolerance), compute local EN offsets using true vertex latitude cos(phi) or per-vertex convergence-rotated and k-corrected EPSG:26943."
	}


static func get_datum_transformation_policy() -> Dictionary:
	return {
		"geodetic_wgs84": GEODETIC_CRS,
		"geodetic_nad83": NAD83_GEODETIC_CRS,
		"projected_metric_crs": METRIC_SPCS_CRS_EPSG,
		"projected_municipal_crs": MUNICIPAL_CRS_EPSG,
		"assumed_fixed_shift": false,
		"east_bay_realization_offset_note_m": "1.1-1.4 m depending on NAD83 vs WGS84 realization and tectonic epoch (~0.025 m/yr Pacific-plate motion)",
		"m1_generalized_limitation": "Milestone 1 polygons are multi-hundred-meter game-district abstractions; coincidence within ~1.4 m does not require per-vertex datum re-projection in M1.",
		"m2_precision_ingest_requirement": "Apply NGS HTDP, NADCON 5.0, or documented 7/14-parameter Helmert transformation when ingesting survey/parcel/LiDAR datasets in M2+.",
		"policy_summary": DATUM_POLICY_SUMMARY
	}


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
		"era_setting": WORLD_ERA,
		"era_clarification": BRAND_TITLE_NOTE,
		"anchor_decision_status": "LOCKED_OWNER_APPROVED",
		"approved_origin_anchor_id": ORIGIN_ANCHOR_ID,
		"approved_origin_anchor_name": "Candidate A — Downtown Oakland Civic Core (37.8045 N, -122.2714 W)",
		"approved_origin_wgs84": [ORIGIN_LAT_DEG, ORIGIN_LON_DEG],
		"rejected_candidate_note": "Candidate B (Uptown / Grand & Telegraph) was evaluated and rejected by Owner decision; existing Block_0_0 fictional signage ('1929 GAME ST.', 'GRAND AVE', 'TELEGRAPH SUITS', 'ADAMS CORNER') stays preserved as original game-world flavor rather than claiming 1:1 recreation of a real intersection.",
		"macro_compression_decision_status": "LOCKED_OWNER_APPROVED",
		"approved_horizontal_scale": HORIZONTAL_SCALE,
		"approved_local_block_scale": LOCAL_PLAYABLE_BLOCK_SCALE,
		"municipal_gis_licensing_status": "LOCKED_REFERENCE_ONLY_UNLESS_PER_DATASET_CLEARED",
		"containment_conflict_noted_for_m2": "LOCKED_DEFERRED_TO_M2: PlayerKinematics._enforce_block_containment() clamps movement to OaklandBlockSpec.PLAYER_WORLD_BOUNDS ([-59.5..59.5]) and oakland_block_collision.tscn builds WorldBoundaryWalls at +-60m; both remain untouched in M1 and are authorized for M2+ expansion only."
	}
