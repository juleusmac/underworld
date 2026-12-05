#!/usr/bin/env python3
"""
Deterministic Phase 4 M2 Oakland Road Network Generator & Validator.

Generates `data/world/oakland_road_network_m2_v1.json` from newly authored
modern-day Oakland corridor specifications anchored in canonical NAD83 / California
Zone 3 (EPSG:26943, meters) and transformed to Godot world coordinates via exact
64-bit GRS80 ECEF <-> Local ENU projection (sub-centimeter precision citywide),
strictly separated into:
  1. Road Geometry (`corridors`, `segments`)
  2. Vehicle Lane Graph (`vehicle_lanes`, `lane_links`)
  3. Pedestrian Navigation Graph (`pedestrian_nodes`, `pedestrian_edges`)
  4. Intersections & Signal/Ramp Control (`intersections`)
  5. 120m x 120m Block Manifest & Seam Contracts (`block_manifests`)

Zero third-party proprietary or ODbL vector datasets are bundled. All anchor
points are verified against `data/world/oakland_geography_v1.json` boundaries:
inside Oakland municipal limits, outside Lake Merritt water & City of Piedmont,
and covering/connecting all 9 Initial Playable districts.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

# GRS80 Ellipsoid & Official EPSG:2227 / EPSG:26943 Constants (matches OaklandGeoProjection)
GRS80_A = 6378137.0
GRS80_F_INV = 298.257222101
GRS80_F = 1.0 / GRS80_F_INV
GRS80_E2 = GRS80_F * (2.0 - GRS80_F)
GRS80_E = math.sqrt(GRS80_E2)

LCC_LAT0 = math.radians(36.5)
LCC_LON0 = math.radians(-120.5)
LCC_PHI1 = math.radians(38.43333333333333)
LCC_PHI2 = math.radians(37.06666666666667)
LCC_FE = 2000000.0
LCC_FN = 500000.0

ORIGIN_LAT_DEG = 37.8045
ORIGIN_LON_DEG = -122.2714
ORIGIN_ELEV_M = 13.0
HORIZONTAL_SCALE = 0.25
VERTICAL_SCALE = 0.20
BLOCK_SIZE_M = 120.0
BLOCK_HALF_M = 60.0
SIDEWALK_HEIGHT_M = 0.18
VIADUCT_HEIGHT_M = 6.0


def _lcc_m(phi: float) -> float:
    s = math.sin(phi)
    return math.cos(phi) / math.sqrt(1.0 - GRS80_E2 * s * s)


def _lcc_t(phi: float) -> float:
    s = math.sin(phi)
    es = GRS80_E * s
    return math.tan(math.pi * 0.25 - phi * 0.5) / (((1.0 - es) / (1.0 + es)) ** (GRS80_E * 0.5))


_M1 = _lcc_m(LCC_PHI1)
_M2 = _lcc_m(LCC_PHI2)
_T0 = _lcc_t(LCC_LAT0)
_T1 = _lcc_t(LCC_PHI1)
_T2 = _lcc_t(LCC_PHI2)
_LCC_N = (math.log(_M1) - math.log(_M2)) / (math.log(_T1) - math.log(_T2))
_LCC_F = _M1 / (_LCC_N * (_T1 ** _LCC_N))
_LCC_RHO0 = GRS80_A * _LCC_F * (_T0 ** _LCC_N)


def wgs84_to_epsg26943(lat_deg: float, lon_deg: float) -> Tuple[float, float]:
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg)
    t = _lcc_t(phi)
    rho = GRS80_A * _LCC_F * (t ** _LCC_N)
    theta = _LCC_N * (lam - LCC_LON0)
    return (
        LCC_FE + rho * math.sin(theta),
        LCC_FN + (_LCC_RHO0 - rho * math.cos(theta)),
    )


def epsg26943_to_wgs84(easting_m: float, northing_m: float) -> Tuple[float, float]:
    x = easting_m - LCC_FE
    y = northing_m - LCC_FN
    rho_prime = _LCC_RHO0 - y
    rho = (1.0 if _LCC_N >= 0.0 else -1.0) * math.hypot(x, rho_prime)
    theta = math.atan2(x, rho_prime) if _LCC_N > 0.0 else math.atan2(-x, -rho_prime)
    t = (rho / (GRS80_A * _LCC_F)) ** (1.0 / _LCC_N)
    phi = math.pi * 0.5 - 2.0 * math.atan(t)
    for _ in range(10):
        s = GRS80_E * math.sin(phi)
        nxt = math.pi * 0.5 - 2.0 * math.atan(t * (((1.0 - s) / (1.0 + s)) ** (GRS80_E * 0.5)))
        if abs(nxt - phi) < 1e-14:
            phi = nxt
            break
        phi = nxt
    lam = LCC_LON0 + (theta / _LCC_N)
    return (math.degrees(phi), math.degrees(lam))


def _geodetic_to_ecef(lat_deg: float, lon_deg: float, h_m: float) -> Tuple[float, float, float]:
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg)
    sp, cp = math.sin(phi), math.cos(phi)
    sl, cl = math.sin(lam), math.cos(lam)
    n = GRS80_A / math.sqrt(1.0 - GRS80_E2 * sp * sp)
    return (
        (n + h_m) * cp * cl,
        (n + h_m) * cp * sl,
        (n * (1.0 - GRS80_E2) + h_m) * sp,
    )


_ORIG_ECEF = _geodetic_to_ecef(ORIGIN_LAT_DEG, ORIGIN_LON_DEG, ORIGIN_ELEV_M)
_O_LAT_R = math.radians(ORIGIN_LAT_DEG)
_O_LON_R = math.radians(ORIGIN_LON_DEG)
_O_SLAT, _O_CLAT = math.sin(_O_LAT_R), math.cos(_O_LAT_R)
_O_SLON, _O_CLON = math.sin(_O_LON_R), math.cos(_O_LON_R)


def epsg26943_to_world_xz_precise(easting_m: float, northing_m: float) -> Tuple[float, float]:
    lat_deg, lon_deg = epsg26943_to_wgs84(easting_m, northing_m)
    x, y, z = _geodetic_to_ecef(lat_deg, lon_deg, ORIGIN_ELEV_M)
    dx, dy, dz = x - _ORIG_ECEF[0], y - _ORIG_ECEF[1], z - _ORIG_ECEF[2]
    east_m = -_O_SLON * dx + _O_CLON * dy
    north_m = -_O_SLAT * _O_CLON * dx - _O_SLAT * _O_SLON * dy + _O_CLAT * dz
    return (east_m * HORIZONTAL_SCALE, -north_m * HORIZONTAL_SCALE)


def world_xz_to_epsg26943_precise(wx: float, wz: float) -> Tuple[float, float]:
    east_m = wx / HORIZONTAL_SCALE
    north_m = -wz / HORIZONTAL_SCALE
    up_horizon = -(east_m * east_m + north_m * north_m) / (2.0 * GRS80_A)
    dx = -_O_SLON * east_m - _O_SLAT * _O_CLON * north_m + _O_CLAT * _O_CLON * up_horizon
    dy = _O_CLON * east_m - _O_SLAT * _O_SLON * north_m + _O_CLAT * _O_SLON * up_horizon
    dz = _O_CLAT * north_m + _O_SLAT * up_horizon
    x, y, z = _ORIG_ECEF[0] + dx, _ORIG_ECEF[1] + dy, _ORIG_ECEF[2] + dz
    p = math.hypot(x, y)
    lam = math.atan2(y, x)
    phi = math.atan2(z, p * (1.0 - GRS80_E2))
    for _ in range(8):
        sp = math.sin(phi)
        n = GRS80_A / math.sqrt(1.0 - GRS80_E2 * sp * sp)
        nxt = math.atan2(z + GRS80_E2 * n * sp, p)
        if abs(nxt - phi) < 1e-13:
            phi = nxt
            break
        phi = nxt
    return wgs84_to_epsg26943(math.degrees(phi), math.degrees(lam))


def point_in_poly(pt: Tuple[float, float], poly: Sequence[Sequence[float]]) -> bool:
    px, pz = pt
    inside = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i][0], poly[i][1]
        x2, z2 = poly[(i + 1) % n][0], poly[(i + 1) % n][1]
        if (z1 > pz) != (z2 > pz):
            x_int = (x2 - x1) * (pz - z1) / (z2 - z1) + x1
            if px < x_int:
                inside = not inside
    return inside


def sutherland_hodgman_clip_rect(
    poly: List[Tuple[float, float]], min_x: float, max_x: float, min_z: float, max_z: float
) -> List[Tuple[float, float]]:
    """Clips a 2D convex polygon against axis-aligned rectangle [min_x, max_x] x [min_z, max_z]."""
    def clip_edge(pts: List[Tuple[float, float]], inside_fn, intersect_fn) -> List[Tuple[float, float]]:
        if not pts:
            return []
        out: List[Tuple[float, float]] = []
        prev = pts[-1]
        prev_in = inside_fn(prev)
        for curr in pts:
            curr_in = inside_fn(curr)
            if curr_in:
                if not prev_in:
                    out.append(intersect_fn(prev, curr))
                out.append(curr)
            elif prev_in:
                out.append(intersect_fn(prev, curr))
            prev, prev_in = curr, curr_in
        return out

    def lerp_x(a: Tuple[float, float], b: Tuple[float, float], x_val: float) -> Tuple[float, float]:
        denom = b[0] - a[0]
        t = 0.0 if abs(denom) < 1e-12 else (x_val - a[0]) / denom
        return (x_val, a[1] + t * (b[1] - a[1]))

    def lerp_z(a: Tuple[float, float], b: Tuple[float, float], z_val: float) -> Tuple[float, float]:
        denom = b[1] - a[1]
        t = 0.0 if abs(denom) < 1e-12 else (z_val - a[1]) / denom
        return (a[0] + t * (b[0] - a[0]), z_val)

    res = list(poly)
    res = clip_edge(res, lambda p: p[0] >= min_x, lambda a, b: lerp_x(a, b, min_x))
    res = clip_edge(res, lambda p: p[0] <= max_x, lambda a, b: lerp_x(a, b, max_x))
    res = clip_edge(res, lambda p: p[1] >= min_z, lambda a, b: lerp_z(a, b, min_z))
    res = clip_edge(res, lambda p: p[1] <= max_z, lambda a, b: lerp_z(a, b, max_z))

    # Deduplicate near-coincident vertices while preserving CCW/CW winding
    cleaned: List[Tuple[float, float]] = []
    for p in res:
        if not cleaned or math.hypot(p[0] - cleaned[-1][0], p[1] - cleaned[-1][1]) > 1e-4:
            cleaned.append((round(p[0], 5), round(p[1], 5)))
    if len(cleaned) >= 2 and math.hypot(cleaned[0][0] - cleaned[-1][0], cleaned[0][1] - cleaned[-1][1]) <= 1e-4:
        cleaned.pop()
    return cleaned if len(cleaned) >= 3 else []


def make_strip_quad(
    p0: Tuple[float, float], p1: Tuple[float, float], lateral_a: float, lateral_b: float
) -> List[Tuple[float, float]]:
    """Creates a rectangle quad offset from centerline p0->p1 between lateral_a and lateral_b (+right normal)."""
    dx = p1[0] - p0[0]
    dz = p1[1] - p0[1]
    length = math.hypot(dx, dz)
    if length < 1e-6:
        return []
    tx, tz = dx / length, dz / length
    rx, rz = -tz, tx  # Right-hand perpendicular vector in XZ
    return [
        (p0[0] + rx * lateral_a, p0[1] + rz * lateral_a),
        (p1[0] + rx * lateral_a, p1[1] + rz * lateral_a),
        (p1[0] + rx * lateral_b, p1[1] + rz * lateral_b),
        (p0[0] + rx * lateral_b, p0[1] + rz * lateral_b),
    ]


def build_network(repo_root: Path) -> Dict:
    m1_path = repo_root / "data" / "world" / "oakland_geography_v1.json"
    m1_doc = json.loads(m1_path.read_text(encoding="utf-8"))

    outer_poly = m1_doc["layer_1_official_municipal_boundary"]["oakland_city_footprint"]["game_geometry"]["polygon_world_xz"]
    lake_poly = m1_doc["layer_1_official_municipal_boundary"]["hydrography"][0]["game_geometry"]["polygon_world_xz"]
    piedmont_poly = m1_doc["layer_1_official_municipal_boundary"]["enclave_exclusions"][0]["game_geometry"]["polygon_world_xz"]
    district_polys = {
        d["id"]: d["game_geometry"]["polygon_world_xz"]
        for d in m1_doc["layer_3_game_neighborhood_registry"]
    }
    initial_districts = [
        d["id"] for d in m1_doc["layer_3_game_neighborhood_registry"] if d.get("initial_playable", False)
    ]

    # Node table keyed by persistent intersection_id.
    # Specified as exact world anchor offsets in ENU-projected game frame OR exact WGS84/EPSG:26943,
    # then canonically stamped with exact EPSG:26943 meters & world XZ via GRS80 ENU <-> EPSG:26943!
    # Every surface node is strictly outside Block_0_0 interior except the 4 exact Block_0_0 seam portals.
    raw_nodes: Dict[str, Dict] = {
        # --- Block_0_0 (Downtown Civic Core Origin Block) N/S/W/E boundary seam portals ---
        "ix_block0_north": {"name": "1929 Game St & Civic North Portal", "wx": 0.0, "wz": -60.0, "y": 0.0, "level": 0, "type": "block_portal", "district": "downtown_civic_core"},
        "ix_block0_south": {"name": "1929 Game St & Civic South Portal", "wx": 0.0, "wz": 60.0, "y": 0.0, "level": 0, "type": "block_portal", "district": "downtown_civic_core"},
        "ix_block0_west":  {"name": "14th / Canal Alley West Portal",   "wx": -60.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "block_portal", "district": "downtown_civic_core"},
        "ix_block0_east":  {"name": "14th / Canal Alley East Portal",   "wx": 60.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "block_portal", "district": "downtown_civic_core"},

        # --- Downtown Civic Core ---
        "ix_broadway_17th": {"name": "Broadway & 17th St", "wx": 0.0, "wz": -78.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "downtown_civic_core"},
        "ix_14th_mlk":      {"name": "14th St & MLK Jr Way", "wx": -102.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "downtown_civic_core"},
        "ix_san_pablo_14th":{"name": "San Pablo Ave & 16th St", "wx": -102.0, "wz": -78.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "downtown_civic_core"},
        "ix_harrison_14th": {"name": "Harrison St & 14th St", "wx": 152.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "downtown_civic_core"},

        # --- Uptown Arts ---
        "ix_broadway_19th":       {"name": "Broadway & 19th St (Fox / Paramount)", "wx": 22.0, "wz": -125.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_telegraph_19th":      {"name": "Telegraph Ave & 19th St", "wx": -28.0, "wz": -125.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_telegraph_west_grand":{"name": "Telegraph Ave & West Grand Ave", "wx": -12.0, "wz": -212.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_broadway_west_grand": {"name": "Broadway & West Grand Ave", "wx": 88.0, "wz": -205.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_san_pablo_west_grand":{"name": "San Pablo Ave & West Grand Ave", "wx": -105.0, "wz": -212.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_27th_san_pablo":      {"name": "San Pablo Ave & 27th St", "wx": -102.0, "wz": -305.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "uptown_arts"},
        "ix_telegraph_27th":      {"name": "Telegraph Ave & 27th St", "wx": 4.0, "wz": -305.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "uptown_arts"},
        "ix_harrison_19th":       {"name": "Harrison St & 20th St (Lakeside)", "wx": 164.0, "wz": -115.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "uptown_arts"},

        # --- Old Oakland / Chinatown ---
        "ix_broadway_8th":  {"name": "Broadway & 8th St (Old Oakland)", "wx": 0.0, "wz": 120.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "old_oakland_chinatown"},
        "ix_mlk_8th":       {"name": "MLK Jr Way & 8th St", "wx": -105.0, "wz": 122.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "old_oakland_chinatown"},
        "ix_oak_8th":       {"name": "Oak St & 8th St (Lake Merritt BART)", "wx": 148.0, "wz": 125.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "old_oakland_chinatown"},
        "ix_oak_12th":      {"name": "Oak St & 12th St Dam Approach", "wx": 162.0, "wz": 176.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "old_oakland_chinatown"},
        "ix_oak_embarcadero":{"name": "Oak St & Embarcadero", "wx": 152.0, "wz": 265.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "jack_london_waterfront"},

        # --- Jack London Waterfront ---
        "ix_broadway_embarcadero":{"name": "Broadway & Embarcadero West", "wx": -20.0, "wz": 275.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "jack_london_waterfront"},
        "ix_embarcadero_mlk":     {"name": "Embarcadero West & MLK Jr Way", "wx": -125.0, "wz": 272.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "jack_london_waterfront"},
        "ix_adeline_embarcadero": {"name": "Embarcadero West & Adeline St", "wx": -295.0, "wz": 260.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "jack_london_waterfront"},

        # --- West Oakland Acorn / McClymonds ---
        "ix_14th_market_i980":    {"name": "14th St & Market St (Under I-980)", "wx": -212.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_acorn_mcclymonds"},
        "ix_wgrand_market_i980":  {"name": "West Grand Ave & Market St (I-980 Ramp)", "wx": -212.0, "wz": -212.0, "y": 0.0, "level": 0, "type": "ramp_terminal", "district": "west_oakland_acorn_mcclymonds"},
        "ix_7th_market":          {"name": "7th St & Market St", "wx": -212.0, "wz": 122.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_acorn_mcclymonds"},
        "ix_14th_mandela":        {"name": "14th St & Mandela Pkwy", "wx": -345.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_acorn_mcclymonds"},
        "ix_wgrand_mandela_east": {"name": "West Grand Ave & Filbert / Acorn", "wx": -315.0, "wz": -212.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "west_oakland_acorn_mcclymonds"},
        "ix_mandela_32nd":        {"name": "Mandela Pkwy & 32nd St", "wx": -318.0, "wz": -412.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "west_oakland_acorn_mcclymonds"},

        # --- West Oakland Prescott / BART ---
        "ix_wgrand_mandela":      {"name": "West Grand Ave & Mandela Pkwy", "wx": -415.0, "wz": -212.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_prescott"},
        "ix_7th_mandela":         {"name": "7th St & Mandela Pkwy (West Oakland BART)", "wx": -435.0, "wz": 115.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_prescott"},
        "ix_14th_wood_prescott":  {"name": "14th St & Wood St (Prescott)", "wx": -555.0, "wz": 0.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "west_oakland_prescott"},
        "ix_7th_pine":            {"name": "7th St & Pine / Maritime", "wx": -595.0, "wz": 112.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "west_oakland_prescott"},
        "ix_wgrand_maritime":     {"name": "West Grand Ave & Maritime St", "wx": -580.0, "wz": -215.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "west_oakland_prescott"},
        "ix_adeline_prescott":    {"name": "Mandela Pkwy & 3rd St (Prescott South)", "wx": -412.0, "wz": 225.0, "y": 0.0, "level": 0, "type": "ramp_terminal", "district": "west_oakland_prescott"},

        # --- Adams Point (North of Lake Merritt, West/South of Piedmont) ---
        "ix_harrison_grand":      {"name": "Grand Ave & Harrison St (Lakeside Park)", "wx": 228.0, "wz": -188.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "adams_point"},
        "ix_grand_perkins":       {"name": "Grand Ave & Perkins St", "wx": 385.0, "wz": -192.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "adams_point"},
        "ix_harrison_i580_ramp":  {"name": "Harrison / Oakland Ave & I-580 Ramp", "wx": 355.0, "wz": -255.0, "y": 0.0, "level": 0, "type": "ramp_terminal", "district": "adams_point"},

        # --- Lakeshore / Grand Lake (East Shore, Strictly Outside Lake Cove & Piedmont) ---
        "ix_grand_lakeshore":     {"name": "Grand Ave & Lakeshore Ave (Grand Lake)", "wx": 532.0, "wz": -168.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "lakeshore_grand_lake"},
        "ix_lakeshore_macarthur": {"name": "Lakeshore Ave & MacArthur Blvd (I-580 Ramp)", "wx": 585.0, "wz": -115.0, "y": 0.0, "level": 0, "type": "ramp_terminal", "district": "lakeshore_grand_lake"},
        "ix_lakeshore_beacon":    {"name": "Lakeshore Ave & Beacon St (East Shore)", "wx": 515.0, "wz": -35.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "lakeshore_grand_lake"},

        # --- Cleveland Heights / Eastlake & 12th St Dam Bridge ---
        "ix_channel_12th_east":   {"name": "12th St Dam Bridge & E 18th St", "wx": 302.0, "wz": 184.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "cleveland_heights_eastlake"},
        "ix_lakeshore_e18th":     {"name": "Lakeshore Ave & E 18th St", "wx": 438.0, "wz": 105.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "cleveland_heights_eastlake"},
        "ix_park_eastlake":       {"name": "Park Blvd & E 21st St (Cleveland Heights)", "wx": 605.0, "wz": 185.0, "y": 0.0, "level": 0, "type": "signalized_3way", "district": "cleveland_heights_eastlake"},
        "ix_intl_14th_ave":       {"name": "International Blvd & 14th Ave (Eastlake)", "wx": 525.0, "wz": 325.0, "y": 0.0, "level": 0, "type": "signalized_4way", "district": "cleveland_heights_eastlake"},

        # --- Grade-Separated Viaduct Freeway Interchanges (level = 1, y = +6.0m) ---
        "ix_i880_7th_viaduct":    {"name": "I-880 Elevated @ 7th St / West Oakland", "wx": -505.0, "wz": 55.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "west_oakland_prescott"},
        "ix_i880_adeline_viaduct":{"name": "I-880 Elevated @ Adeline St", "wx": -365.0, "wz": 175.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "west_oakland_prescott"},
        "ix_i880_i980_jct":       {"name": "I-880 / I-980 Junction Viaduct", "wx": -165.0, "wz": 225.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "jack_london_waterfront"},
        "ix_i880_broadway_viaduct":{"name": "I-880 Elevated @ Broadway / Oak", "wx": 165.0, "wz": 235.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "old_oakland_chinatown"},
        "ix_i880_eastlake_viaduct":{"name": "I-880 Elevated @ Eastlake / E 12th", "wx": 365.0, "wz": 345.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "cleveland_heights_eastlake"},
        "ix_i980_14th_viaduct":   {"name": "I-980 Viaduct @ 14th St Overpass", "wx": -165.0, "wz": 25.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "west_oakland_acorn_mcclymonds"},
        "ix_i980_wgrand_viaduct": {"name": "I-980 Viaduct @ West Grand Overpass", "wx": -165.0, "wz": -212.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "west_oakland_acorn_mcclymonds"},
        "ix_i580_i980_jct":       {"name": "I-580 / I-980 MacArthur Maze East", "wx": -155.0, "wz": -385.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "west_oakland_acorn_mcclymonds"},
        "ix_i580_broadway_viaduct":{"name": "I-580 Elevated @ Broadway / Pill Hill", "wx": 85.0, "wz": -350.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "uptown_arts"},
        "ix_i580_harrison_viaduct":{"name": "I-580 Elevated @ Harrison / Adams Point", "wx": 295.0, "wz": -315.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "adams_point"},
        "ix_i580_lakeshore_viaduct":{"name": "I-580 Elevated @ Lakeshore / Grand Lake", "wx": 620.0, "wz": -150.0, "y": VIADUCT_HEIGHT_M, "level": 1, "type": "freeway_interchange", "district": "lakeshore_grand_lake"},
    }

    # Validate surface containment (surface nodes must be in Oakland city limits and outside Piedmont & Lake Merritt)
    # Note elevated viaducts at +6m may bridge shoreline corners safely; check all surface nodes strictly!
    for nid, nd in raw_nodes.items():
        pt = (nd["wx"], nd["wz"])
        assert point_in_poly(pt, outer_poly), f"Node {nid} outside Oakland municipal boundary: {pt}"
        assert not point_in_poly(pt, lake_poly), f"Node {nid} inside Lake Merritt water: {pt}"
        assert not point_in_poly(pt, piedmont_poly), f"Node {nid} inside Piedmont enclave: {pt}"
        if nd["level"] == 0 and nd["district"] in district_polys:
            assert point_in_poly(pt, district_polys[nd["district"]]), (
                f"Surface node {nid} ({pt}) not inside declared district polygon {nd['district']}!"
            )

    corridors = [
        {"id": "corridor_block0_portals", "name": "Downtown Civic Core Connectors", "road_class": "local_connector", "speed_limit_mps": 13.4},
        {"id": "corridor_broadway", "name": "Broadway Spine", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_telegraph", "name": "Telegraph Avenue", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_san_pablo", "name": "San Pablo Avenue", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_west_grand", "name": "West Grand / Grand Avenue", "road_class": "major_arterial", "speed_limit_mps": 17.9},
        {"id": "corridor_14th_st", "name": "14th Street", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_7th_st", "name": "7th Street (West Oakland)", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_mandela", "name": "Mandela Parkway", "road_class": "major_arterial", "speed_limit_mps": 17.9},
        {"id": "corridor_embarcadero", "name": "Embarcadero West (Jack London)", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_harrison_oak", "name": "Harrison St / Oak St (Lakeside)", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_lakeshore", "name": "Lake Merritt Blvd & Lakeshore Ave", "road_class": "major_arterial", "speed_limit_mps": 15.6},
        {"id": "corridor_international", "name": "International Blvd (E 14th St)", "road_class": "major_arterial", "speed_limit_mps": 17.9},
        {"id": "corridor_i880", "name": "I-880 (Nimitz Freeway)", "road_class": "freeway", "speed_limit_mps": 29.1},
        {"id": "corridor_i980", "name": "I-980 (Grove-Shafter Freeway)", "road_class": "freeway", "speed_limit_mps": 29.1},
        {"id": "corridor_i580", "name": "I-580 (MacArthur Freeway)", "road_class": "freeway", "speed_limit_mps": 29.1},
        {"id": "corridor_ramps", "name": "Freeway On/Off Ramps", "road_class": "ramp", "speed_limit_mps": 17.9},
    ]
    corridor_map = {c["id"]: c for c in corridors}

    # Segment definitions: (id, corridor_id, start_node, end_node, road_class, road_width_m, lanes_per_dir, sidewalk_width_m)
    raw_segments = [
        # --- Block_0_0 Street Seam Portals (preserve exact 12m N/S, 8m->12m E/W seams at +-60m!) ---
        ("seg_b0_north", "corridor_block0_portals", "ix_block0_north", "ix_broadway_17th", "local_connector", 12.0, 1, 4.0),
        ("seg_b0_south", "corridor_block0_portals", "ix_block0_south", "ix_broadway_8th",  "local_connector", 12.0, 1, 4.0),
        ("seg_b0_west",  "corridor_block0_portals", "ix_block0_west",  "ix_14th_mlk",      "local_connector", 12.0, 1, 4.0),
        ("seg_b0_east",  "corridor_block0_portals", "ix_block0_east",  "ix_harrison_14th", "local_connector", 12.0, 1, 4.0),

        # --- Broadway Spine ---
        ("seg_bwy_17_19",  "corridor_broadway", "ix_broadway_17th", "ix_broadway_19th",        "major_arterial", 16.0, 2, 4.0),
        ("seg_bwy_19_wg",  "corridor_broadway", "ix_broadway_19th", "ix_broadway_west_grand",  "major_arterial", 16.0, 2, 4.0),
        ("seg_bwy_8_jls",  "corridor_broadway", "ix_broadway_8th",  "ix_broadway_embarcadero", "major_arterial", 16.0, 2, 4.0),

        # --- Telegraph Avenue & 19th Cross Streets ---
        ("seg_19th_bwy_tel", "corridor_telegraph", "ix_broadway_19th", "ix_telegraph_19th",       "major_arterial", 14.0, 2, 4.0),
        ("seg_tel_19_wg",    "corridor_telegraph", "ix_telegraph_19th","ix_telegraph_west_grand", "major_arterial", 16.0, 2, 4.0),
        ("seg_tel_wg_27",    "corridor_telegraph", "ix_telegraph_west_grand", "ix_telegraph_27th","major_arterial", 16.0, 2, 4.0),

        # --- San Pablo Avenue & 27th St Northern Loop ---
        ("seg_sp_14_16",   "corridor_san_pablo", "ix_14th_mlk",       "ix_san_pablo_14th",       "major_arterial", 14.0, 2, 4.0),
        ("seg_sp_16_bwy17","corridor_san_pablo", "ix_san_pablo_14th", "ix_broadway_17th",        "major_arterial", 14.0, 2, 4.0),
        ("seg_sp_16_wg",   "corridor_san_pablo", "ix_san_pablo_14th", "ix_san_pablo_west_grand", "major_arterial", 16.0, 2, 4.0),
        ("seg_sp_wg_27",   "corridor_san_pablo", "ix_san_pablo_west_grand", "ix_27th_san_pablo", "major_arterial", 16.0, 2, 4.0),
        ("seg_27_sp_tel",  "corridor_telegraph", "ix_27th_san_pablo", "ix_telegraph_27th",       "major_arterial", 14.0, 2, 4.0),
        ("seg_man_27th",   "corridor_mandela",   "ix_mandela_32nd",   "ix_27th_san_pablo",       "major_arterial", 14.0, 2, 4.0),
        ("seg_mlk_8_14",   "corridor_san_pablo", "ix_mlk_8th",        "ix_14th_mlk",             "major_arterial", 14.0, 2, 4.0),

        # --- West Grand / Grand Avenue (West Oakland -> Uptown -> Adams Point -> Lakeshore) ---
        ("seg_wg_mar_man",  "corridor_west_grand", "ix_wgrand_maritime",     "ix_wgrand_mandela",      "major_arterial", 18.0, 2, 4.0),
        ("seg_wg_man_aco",  "corridor_west_grand", "ix_wgrand_mandela",      "ix_wgrand_mandela_east", "major_arterial", 18.0, 2, 4.0),
        ("seg_wg_aco_mkt",  "corridor_west_grand", "ix_wgrand_mandela_east", "ix_wgrand_market_i980",  "major_arterial", 18.0, 2, 4.0),
        ("seg_wg_mkt_sp",   "corridor_west_grand", "ix_wgrand_market_i980",  "ix_san_pablo_west_grand","major_arterial", 18.0, 2, 4.0),
        ("seg_wg_sp_tel",   "corridor_west_grand", "ix_san_pablo_west_grand","ix_telegraph_west_grand","major_arterial", 18.0, 2, 4.0),
        ("seg_wg_tel_bwy",  "corridor_west_grand", "ix_telegraph_west_grand","ix_broadway_west_grand", "major_arterial", 18.0, 2, 4.0),
        ("seg_gr_bwy_har",  "corridor_west_grand", "ix_broadway_west_grand", "ix_harrison_grand",      "major_arterial", 18.0, 2, 4.0),
        ("seg_gr_har_perk", "corridor_west_grand", "ix_harrison_grand",      "ix_grand_perkins",       "major_arterial", 16.0, 2, 4.0),
        ("seg_gr_perk_lsh", "corridor_west_grand", "ix_grand_perkins",       "ix_grand_lakeshore",     "major_arterial", 16.0, 2, 4.0),

        # --- 14th Street West (Prescott -> Acorn -> Under I-980 -> Downtown) ---
        ("seg_14_wood_man", "corridor_14th_st", "ix_14th_wood_prescott", "ix_14th_mandela",     "major_arterial", 14.0, 2, 4.0),
        ("seg_14_man_mkt",  "corridor_14th_st", "ix_14th_mandela",       "ix_14th_market_i980", "major_arterial", 14.0, 2, 4.0),
        ("seg_14_mkt_mlk",  "corridor_14th_st", "ix_14th_market_i980",   "ix_14th_mlk",         "major_arterial", 14.0, 2, 4.0),

        # --- 7th Street & 8th Street Spine (Prescott -> BART -> Old Oakland -> Lake Merritt BART) ---
        ("seg_7_pine_man", "corridor_7th_st", "ix_7th_pine",    "ix_7th_mandela", "major_arterial", 16.0, 2, 4.0),
        ("seg_7_man_mkt",  "corridor_7th_st", "ix_7th_mandela", "ix_7th_market",  "major_arterial", 16.0, 2, 4.0),
        ("seg_7_mkt_mlk",  "corridor_7th_st", "ix_7th_market",  "ix_mlk_8th",     "major_arterial", 16.0, 2, 4.0),
        ("seg_8_mlk_bwy",  "corridor_7th_st", "ix_mlk_8th",     "ix_broadway_8th","major_arterial", 14.0, 2, 4.0),
        ("seg_8_bwy_oak",  "corridor_7th_st", "ix_broadway_8th","ix_oak_8th",     "major_arterial", 14.0, 2, 4.0),

        # --- Mandela Parkway (N-S West Oakland Spine) ---
        ("seg_man_ade_7",  "corridor_mandela", "ix_adeline_prescott", "ix_7th_mandela",       "major_arterial", 16.0, 2, 4.0),
        ("seg_man_7_14",   "corridor_mandela", "ix_7th_mandela",      "ix_14th_mandela",      "major_arterial", 16.0, 2, 4.0),
        ("seg_man_14_wg",  "corridor_mandela", "ix_14th_mandela",     "ix_wgrand_mandela",    "major_arterial", 16.0, 2, 4.0),
        ("seg_man_wg_32",  "corridor_mandela", "ix_wgrand_mandela_east", "ix_mandela_32nd",   "major_arterial", 16.0, 2, 4.0),
        ("seg_wood_7_14",  "corridor_mandela", "ix_7th_pine",         "ix_14th_wood_prescott","local_connector",12.0, 1, 3.8),
        ("seg_wood_14_wg", "corridor_mandela", "ix_14th_wood_prescott","ix_wgrand_maritime",  "local_connector",12.0, 1, 3.8),

        # --- Embarcadero West (Port / West Oakland <-> Jack London <-> Old Oakland) ---
        ("seg_emb_pre_ade", "corridor_embarcadero", "ix_adeline_prescott",    "ix_adeline_embarcadero",  "major_arterial", 16.0, 2, 4.0),
        ("seg_emb_ade_mlk", "corridor_embarcadero", "ix_adeline_embarcadero", "ix_embarcadero_mlk",      "major_arterial", 16.0, 2, 4.0),
        ("seg_emb_mlk_bwy", "corridor_embarcadero", "ix_embarcadero_mlk",     "ix_broadway_embarcadero", "major_arterial", 16.0, 2, 4.0),
        ("seg_emb_bwy_oak", "corridor_embarcadero", "ix_broadway_embarcadero","ix_oak_embarcadero",      "major_arterial", 16.0, 2, 4.0),
        ("seg_mlk_emb_8",   "corridor_embarcadero", "ix_embarcadero_mlk",     "ix_mlk_8th",              "major_arterial", 14.0, 2, 4.0),

        # --- Harrison St & Oak St (Lakeside West Bank Spine) ---
        ("seg_oak_emb_12",  "corridor_harrison_oak", "ix_oak_embarcadero", "ix_oak_12th",           "major_arterial", 16.0, 2, 4.0),
        ("seg_oak_12_8",    "corridor_harrison_oak", "ix_oak_12th",        "ix_oak_8th",            "major_arterial", 16.0, 2, 4.0),
        ("seg_har_8_14",    "corridor_harrison_oak", "ix_oak_8th",         "ix_harrison_14th",      "major_arterial", 16.0, 2, 4.0),
        ("seg_har_14_19",   "corridor_harrison_oak", "ix_harrison_14th",   "ix_harrison_19th",      "major_arterial", 16.0, 2, 4.0),
        ("seg_har_19_gr",   "corridor_harrison_oak", "ix_harrison_19th",      "ix_harrison_grand",     "major_arterial", 16.0, 2, 4.0),
        ("seg_har_gr_i580", "corridor_harrison_oak", "ix_harrison_grand",     "ix_harrison_i580_ramp", "major_arterial", 14.0, 2, 4.0),
        ("seg_oak_per_i580","corridor_harrison_oak", "ix_harrison_i580_ramp", "ix_grand_perkins",      "major_arterial", 14.0, 2, 4.0),
        ("seg_19_bwy_har",  "corridor_harrison_oak", "ix_broadway_19th",      "ix_harrison_19th",      "major_arterial", 14.0, 2, 4.0),

        # --- Lake Merritt Dam Bridge, Lakeshore Ave & International Blvd ---
        ("seg_bridge_12th",   "corridor_lakeshore", "ix_oak_12th",         "ix_channel_12th_east",   "major_arterial", 16.0, 2, 4.0),
        ("seg_lsh_18_beacon", "corridor_lakeshore", "ix_channel_12th_east","ix_lakeshore_e18th",     "major_arterial", 16.0, 2, 4.0),
        ("seg_lsh_e18_bea",   "corridor_lakeshore", "ix_lakeshore_e18th",  "ix_lakeshore_beacon",    "major_arterial", 16.0, 2, 4.0),
        ("seg_lsh_bea_mac",   "corridor_lakeshore", "ix_lakeshore_beacon", "ix_lakeshore_macarthur", "major_arterial", 16.0, 2, 4.0),
        ("seg_lsh_mac_gr",    "corridor_lakeshore", "ix_lakeshore_macarthur","ix_grand_lakeshore",   "major_arterial", 16.0, 2, 4.0),
        ("seg_intl_e12_14",   "corridor_international", "ix_channel_12th_east", "ix_intl_14th_ave",  "major_arterial", 18.0, 2, 4.0),
        ("seg_eastlake_park_intl", "corridor_international", "ix_intl_14th_ave", "ix_park_eastlake",  "major_arterial", 14.0, 2, 4.0),
        ("seg_eastlake_park_e18",  "corridor_international", "ix_park_eastlake", "ix_lakeshore_e18th","major_arterial", 14.0, 2, 4.0),

        # --- Freeways (Grade-Separated Viaducts y=+6.0m, has_sidewalks=False) ---
        ("seg_i880_1", "corridor_i880", "ix_i880_7th_viaduct",      "ix_i880_adeline_viaduct",  "freeway", 24.0, 3, 0.0),
        ("seg_i880_2", "corridor_i880", "ix_i880_adeline_viaduct",  "ix_i880_i980_jct",         "freeway", 24.0, 3, 0.0),
        ("seg_i880_3", "corridor_i880", "ix_i880_i980_jct",         "ix_i880_broadway_viaduct", "freeway", 24.0, 3, 0.0),
        ("seg_i880_4", "corridor_i880", "ix_i880_broadway_viaduct", "ix_i880_eastlake_viaduct", "freeway", 24.0, 3, 0.0),

        ("seg_i980_1", "corridor_i980", "ix_i880_i980_jct",       "ix_i980_14th_viaduct",   "freeway", 24.0, 3, 0.0),
        ("seg_i980_2", "corridor_i980", "ix_i980_14th_viaduct",   "ix_i980_wgrand_viaduct", "freeway", 24.0, 3, 0.0),
        ("seg_i980_3", "corridor_i980", "ix_i980_wgrand_viaduct", "ix_i580_i980_jct",       "freeway", 24.0, 3, 0.0),

        ("seg_i580_1", "corridor_i580", "ix_i580_i980_jct",         "ix_i580_broadway_viaduct",  "freeway", 24.0, 3, 0.0),
        ("seg_i580_2", "corridor_i580", "ix_i580_broadway_viaduct", "ix_i580_harrison_viaduct",  "freeway", 24.0, 3, 0.0),
        ("seg_i580_3", "corridor_i580", "ix_i580_harrison_viaduct", "ix_i580_lakeshore_viaduct", "freeway", 24.0, 3, 0.0),

        # --- Freeway Ramps Connecting Viaduct Interchanges <-> Surface Arterials ---
        ("seg_ramp_i880_7th_west", "corridor_ramps", "ix_i880_7th_viaduct",      "ix_14th_wood_prescott", "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i880_west",     "corridor_ramps", "ix_i880_adeline_viaduct",  "ix_adeline_prescott",   "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i880_east",     "corridor_ramps", "ix_i880_broadway_viaduct", "ix_oak_12th",           "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i880_eastlake", "corridor_ramps", "ix_i880_eastlake_viaduct", "ix_intl_14th_ave",      "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i980_wgrand",   "corridor_ramps", "ix_i980_wgrand_viaduct",   "ix_wgrand_market_i980", "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i580_har",      "corridor_ramps", "ix_i580_harrison_viaduct", "ix_harrison_i580_ramp", "ramp", 10.0, 1, 0.0),
        ("seg_ramp_i580_lsh",      "corridor_ramps", "ix_i580_lakeshore_viaduct","ix_lakeshore_macarthur","ramp", 10.0, 1, 0.0),
    ]

    # Sample every surface segment to guarantee ZERO Lake Merritt water & ZERO Piedmont enclave intrusion!
    for sid, cid, na, nb, rclass, rw, lpd, sw in raw_segments:
        pa = (raw_nodes[na]["wx"], raw_nodes[na]["wz"])
        pb = (raw_nodes[nb]["wx"], raw_nodes[nb]["wz"])
        for step in range(21):
            t = step / 20.0
            sx = pa[0] + (pb[0] - pa[0]) * t
            sz = pa[1] + (pb[1] - pa[1]) * t
            assert point_in_poly((sx, sz), outer_poly), f"Segment {sid} leaves Oakland municipal bounds at t={t}: {(sx, sz)}"
            if rclass not in ("freeway", "ramp"):
                assert not point_in_poly((sx, sz), lake_poly), f"Surface segment {sid} crosses Lake Merritt water at t={t}: {(sx, sz)}"
                assert not point_in_poly((sx, sz), piedmont_poly), f"Surface segment {sid} crosses Piedmont at t={t}: {(sx, sz)}"
            else:
                # Even elevated highways stay outside Piedmont enclave
                assert not point_in_poly((sx, sz), piedmont_poly), f"Freeway segment {sid} crosses Piedmont at t={t}: {(sx, sz)}"
                assert not point_in_poly((sx, sz), lake_poly), f"Freeway segment {sid} crosses Lake Merritt at t={t}: {(sx, sz)}"

    # Stamp canonical EPSG:26943 meters & WGS84 coordinates onto every intersection
    intersections: List[Dict] = []
    connected_segs_by_node: Dict[str, List[str]] = {nid: [] for nid in raw_nodes}
    for sid, _c, na, nb, *_ in raw_segments:
        connected_segs_by_node[na].append(sid)
        connected_segs_by_node[nb].append(sid)

    for nid, nd in raw_nodes.items():
        e_m, n_m = world_xz_to_epsg26943_precise(nd["wx"], nd["wz"])
        lat_deg, lon_deg = epsg26943_to_wgs84(e_m, n_m)
        # Re-verify roundtrip forward projection consistency to < 0.001 m
        rx, rz = epsg26943_to_world_xz_precise(e_m, n_m)
        assert math.hypot(rx - nd["wx"], rz - nd["wz"]) < 1e-4
        intersections.append({
            "id": nid,
            "name": nd["name"],
            "district_id": nd["district"],
            "intersection_type": nd["type"],
            "grade_level": nd["level"],
            "source_geometry": {
                "crs": "EPSG:26943",
                "easting_m": round(e_m, 4),
                "northing_m": round(n_m, 4),
                "wgs84_lat": round(lat_deg, 7),
                "wgs84_lon": round(lon_deg, 7),
                "elev_navd88_m": round(ORIGIN_ELEV_M + (nd["y"] / VERTICAL_SCALE), 3),
            },
            "game_geometry": {
                "crs": "GODOT_LOCAL_METERS",
                "world_pos": [round(nd["wx"], 4), round(nd["y"], 4), round(nd["wz"], 4)],
                "apron_radius_m": 12.0 if nd["level"] == 0 and nd["type"] != "block_portal" else (8.0 if nd["type"] == "block_portal" else 14.0),
            },
            "connected_segment_ids": connected_segs_by_node[nid],
            "signal_phases": [],
            "turn_movements": [],
        })
    ix_map = {ix["id"]: ix for ix in intersections}

    # Compute trim distance at each segment endpoint so intersecting sidewalks don't block cross streets
    segments_out: List[Dict] = []
    vehicle_lanes: List[Dict] = []
    lane_links: List[Dict] = []
    ped_nodes_dict: Dict[str, Dict] = {}
    ped_edges: List[Dict] = []

    lanes_entering_ix: Dict[str, List[Dict]] = {nid: [] for nid in raw_nodes}
    lanes_leaving_ix: Dict[str, List[Dict]] = {nid: [] for nid in raw_nodes}
    ped_nodes_at_ix: Dict[str, List[str]] = {nid: [] for nid in raw_nodes}

    for sid, cid, na, nb, rclass, rw, lpd, sw in raw_segments:
        na_obj, nb_obj = raw_nodes[na], raw_nodes[nb]
        pa = (na_obj["wx"], na_obj["wz"])
        pb = (nb_obj["wx"], nb_obj["wz"])
        ya, yb = na_obj["y"], nb_obj["y"]
        dx, dz = pb[0] - pa[0], pb[1] - pa[1]
        length_m = math.hypot(dx, dz)
        tx, tz = dx / length_m, dz / length_m
        rx, rz = -tz, tx  # Right normal (+right of A->B)

        ea_m, na_m = ix_map[na]["source_geometry"]["easting_m"], ix_map[na]["source_geometry"]["northing_m"]
        eb_m, nb_m = ix_map[nb]["source_geometry"]["easting_m"], ix_map[nb]["source_geometry"]["northing_m"]

        def calc_trim(nid: str) -> float:
            n_type = raw_nodes[nid]["type"]
            if n_type == "block_portal":
                # Keep [0..60..64] clear right outside Block_0_0's perimeter roadway
                return 4.0
            max_w = max(
                next(s[5] for s in raw_segments if s[0] == csid)
                for csid in connected_segs_by_node[nid]
            )
            return min(length_m * 0.25, max(8.5, max_w * 0.5 + 3.5))

        trim_a = calc_trim(na)
        trim_b = calc_trim(nb)

        # Layer 1: Road Geometry record
        segments_out.append({
            "id": sid,
            "corridor_id": cid,
            "start_intersection_id": na,
            "end_intersection_id": nb,
            "district_ids": sorted({na_obj["district"], nb_obj["district"]}),
            "road_class": rclass,
            "grade_level": max(na_obj["level"], nb_obj["level"]),
            "start_y": round(ya, 4),
            "end_y": round(yb, 4),
            "road_width_m": rw,
            "lanes_per_direction": lpd,
            "lane_width_m": 3.5 if rclass != "ramp" else 4.0,
            "sidewalk_width_m": sw,
            "has_sidewalks": sw > 0.0,
            "length_world_m": round(length_m, 4),
            "trim_start_m": round(trim_a, 4),
            "trim_end_m": round(trim_b, 4),
            "speed_limit_mps": corridor_map[cid]["speed_limit_mps"],
            "source_geometry": {
                "crs": "EPSG:26943",
                "centerline_epsg26943_m": [[ea_m, na_m], [eb_m, nb_m]],
            },
            "game_geometry": {
                "crs": "GODOT_LOCAL_METERS",
                "centerline_world_pos": [
                    [round(pa[0], 4), round(ya, 4), round(pa[1], 4)],
                    [round(pb[0], 4), round(yb, 4), round(pb[1], 4)],
                ],
                "tangent_xz": [round(tx, 6), round(tz, 6)],
                "right_normal_xz": [round(rx, 6), round(rz, 6)],
            },
        })

        # Layer 2: Vehicle Lane Graph (unidirectional lanes in both +fwd and -rev directions)
        lane_w = 3.5 if rclass != "ramp" else 4.0
        for dir_sign, dir_tag, s_node, e_node in ((1, "fwd", na, nb), (-1, "rev", nb, na)):
            for li in range(lpd):
                # Right-hand traffic: forward travels at +right_offset, reverse travels at -right_offset
                lat_offset = dir_sign * (2.0 + li * lane_w)
                if rclass == "local_connector":
                    lat_offset = dir_sign * 3.0
                elif rclass == "ramp":
                    lat_offset = dir_sign * 2.5
                p_start = na_obj if dir_sign == 1 else nb_obj
                p_end = nb_obj if dir_sign == 1 else na_obj
                lane_id = f"lane_{sid}_{dir_tag}_{li}"
                lane_rec = {
                    "id": lane_id,
                    "segment_id": sid,
                    "corridor_id": cid,
                    "road_class": rclass,
                    "grade_level": max(na_obj["level"], nb_obj["level"]),
                    "direction": dir_tag,
                    "lane_index": li,
                    "from_intersection_id": s_node,
                    "to_intersection_id": e_node,
                    "lateral_offset_m": round(lat_offset, 3),
                    "width_m": lane_w,
                    "speed_limit_mps": corridor_map[cid]["speed_limit_mps"],
                    "allowed_vehicle_classes": ["modern_sedan", "city_bus", "commercial_truck", "emergency"],
                    "world_waypoints": [
                        [round(p_start["wx"] + rx * lat_offset, 4), round(p_start["y"], 4), round(p_start["wz"] + rz * lat_offset, 4)],
                        [round(p_end["wx"] + rx * lat_offset, 4), round(p_end["y"], 4), round(p_end["wz"] + rz * lat_offset, 4)],
                    ],
                    "cost_seconds": round(length_m / corridor_map[cid]["speed_limit_mps"], 3),
                }
                vehicle_lanes.append(lane_rec)
                lanes_leaving_ix[s_node].append(lane_rec)
                lanes_entering_ix[e_node].append(lane_rec)

        # Layer 3: Pedestrian Navigation Graph (ONLY on surface segments with sidewalks!)
        if sw > 0.0:
            half_r = rw * 0.5
            for side_tag, side_sign in (("L", -1.0), ("R", 1.0)):
                lat = side_sign * (half_r + sw * 0.5)
                # Anchor sidewalk endpoints just outside the intersection apron
                p_a_sw = (
                    pa[0] + tx * trim_a + rx * lat,
                    ya + SIDEWALK_HEIGHT_M,
                    pa[1] + tz * trim_a + rz * lat,
                )
                p_b_sw = (
                    pb[0] - tx * trim_b + rx * lat,
                    yb + SIDEWALK_HEIGHT_M,
                    pb[1] - tz * trim_b + rz * lat,
                )
                node_a_id = f"ped_{sid}_{side_tag}_a"
                node_b_id = f"ped_{sid}_{side_tag}_b"
                ped_nodes_dict[node_a_id] = {
                    "id": node_a_id,
                    "intersection_id": na,
                    "segment_id": sid,
                    "district_id": na_obj["district"],
                    "world_pos": [round(p_a_sw[0], 4), round(p_a_sw[1], 4), round(p_a_sw[2], 4)],
                }
                ped_nodes_dict[node_b_id] = {
                    "id": node_b_id,
                    "intersection_id": nb,
                    "segment_id": sid,
                    "district_id": nb_obj["district"],
                    "world_pos": [round(p_b_sw[0], 4), round(p_b_sw[1], 4), round(p_b_sw[2], 4)],
                }
                ped_nodes_at_ix[na].append(node_a_id)
                ped_nodes_at_ix[nb].append(node_b_id)

                sw_len = max(1.0, length_m - trim_a - trim_b)
                ped_edges.append({
                    "id": f"ped_edge_{sid}_{side_tag}",
                    "edge_type": "sidewalk",
                    "segment_id": sid,
                    "from_node": node_a_id,
                    "to_node": node_b_id,
                    "width_m": sw,
                    "length_m": round(sw_len, 4),
                    "bidirectional": True,
                })

    # Add Block_0_0 interior pedestrian connectors (through 1929 Game St & Canal Alley perimeter)
    # so walking through Block_0_0 seamlessly bridges ix_block0_north/south/west/east!
    block0_portal_nodes = []
    for portal_id in ("ix_block0_north", "ix_block0_south", "ix_block0_west", "ix_block0_east"):
        block0_portal_nodes.extend(ped_nodes_at_ix[portal_id])
    for i in range(len(block0_portal_nodes)):
        for j in range(i + 1, len(block0_portal_nodes)):
            u, v = block0_portal_nodes[i], block0_portal_nodes[j]
            pu = ped_nodes_dict[u]["world_pos"]
            pv = ped_nodes_dict[v]["world_pos"]
            ped_edges.append({
                "id": f"ped_block0_xwalk_{u}_{v}",
                "edge_type": "crosswalk",
                "segment_id": "block_0_0_interior",
                "from_node": u,
                "to_node": v,
                "width_m": 4.0,
                "length_m": round(math.dist(pu, pv), 4),
                "bidirectional": True,
            })

    # Connect Block_0_0 interior vehicle traffic paths between its 4 boundary portals with genuine geometric turns
    for in_lane in [l for p in ("ix_block0_north", "ix_block0_south", "ix_block0_west", "ix_block0_east") for l in lanes_entering_ix[p]]:
        il_pts = in_lane["world_waypoints"]
        v_in = (il_pts[1][0] - il_pts[0][0], il_pts[1][2] - il_pts[0][2])
        ang_in = math.atan2(v_in[1], v_in[0])
        for out_lane in [l for p in ("ix_block0_north", "ix_block0_south", "ix_block0_west", "ix_block0_east") for l in lanes_leaving_ix[p]]:
            if in_lane["segment_id"] != out_lane["segment_id"]:
                ol_pts = out_lane["world_waypoints"]
                v_out = (ol_pts[1][0] - ol_pts[0][0], ol_pts[1][2] - ol_pts[0][2])
                ang_out = math.atan2(v_out[1], v_out[0])
                diff = math.atan2(math.sin(ang_out - ang_in), math.cos(ang_out - ang_in))
                if abs(diff) > math.radians(122.0):
                    continue
                maneuver = "straight" if abs(diff) < math.radians(35.0) else ("right_turn" if diff > 0.0 else "left_turn")
                phase_group = 0 if abs(math.cos(ang_in)) >= abs(math.sin(ang_in)) else 1
                lane_links.append({
                    "id": f"link_{in_lane['id']}_to_{out_lane['id']}_via_block0",
                    "intersection_id": "block_0_0_civic_hub",
                    "from_lane_id": in_lane["id"],
                    "to_lane_id": out_lane["id"],
                    "maneuver": maneuver,
                    "phase_group": phase_group,
                    "yield_required": maneuver == "left_turn",
                })

    # Build Intersection Turn Movements, Signal Phases & Crosswalk Edges
    for ix in intersections:
        nid = ix["id"]
        in_lanes = lanes_entering_ix[nid]
        out_lanes = lanes_leaving_ix[nid]
        for il in in_lanes:
            il_pts = il["world_waypoints"]
            v_in = (il_pts[1][0] - il_pts[0][0], il_pts[1][2] - il_pts[0][2])
            ang_in = math.atan2(v_in[1], v_in[0])
            for ol in out_lanes:
                # Allow non-U-turn connections (different segments, valid turn geometry <= 122 deg)
                if il["segment_id"] == ol["segment_id"]:
                    continue
                ol_pts = ol["world_waypoints"]
                v_out = (ol_pts[1][0] - ol_pts[0][0], ol_pts[1][2] - ol_pts[0][2])
                ang_out = math.atan2(v_out[1], v_out[0])
                diff = math.atan2(math.sin(ang_out - ang_in), math.cos(ang_out - ang_in))
                if abs(diff) > math.radians(122.0):
                    continue
                maneuver = "straight" if abs(diff) < math.radians(35.0) else ("right_turn" if diff > 0.0 else "left_turn")
                phase_group = 0 if abs(math.cos(ang_in)) >= abs(math.sin(ang_in)) else 1
                lane_links.append({
                    "id": f"link_{il['id']}_to_{ol['id']}",
                    "intersection_id": nid,
                    "from_lane_id": il["id"],
                    "to_lane_id": ol["id"],
                    "maneuver": maneuver,
                    "phase_group": phase_group,
                    "yield_required": maneuver == "left_turn" and ix["intersection_type"].startswith("signalized"),
                })
                ix["turn_movements"].append(f"{il['id']}->{ol['id']}:{maneuver}")

        if ix["grade_level"] == 0:
            ix["signal_phases"] = [
                {"phase_id": 0, "green_axes": "east_west", "duration_s": 24.0},
                {"phase_id": 1, "green_axes": "north_south", "duration_s": 24.0},
            ]
            # Connect all corner sidewalk nodes arriving at this surface intersection via crosswalks
            p_nodes = sorted(ped_nodes_at_ix[nid])
            # Sort circularly around intersection center so adjacent corner pairs become clean perimeter crosswalks!
            cx, cz = raw_nodes[nid]["wx"], raw_nodes[nid]["wz"]
            p_nodes.sort(key=lambda k: math.atan2(ped_nodes_dict[k]["world_pos"][2] - cz, ped_nodes_dict[k]["world_pos"][0] - cx))
            m = len(p_nodes)
            if m >= 2:
                for i in range(m):
                    u = p_nodes[i]
                    v = p_nodes[(i + 1) % m]
                    pu = ped_nodes_dict[u]["world_pos"]
                    pv = ped_nodes_dict[v]["world_pos"]
                    ped_edges.append({
                        "id": f"xwalk_{nid}_{i}",
                        "edge_type": "crosswalk",
                        "intersection_id": nid,
                        "segment_id": "",
                        "from_node": u,
                        "to_node": v,
                        "width_m": 4.0,
                        "length_m": round(math.dist(pu, pv), 4),
                        "bidirectional": True,
                    })

    # Verify Full Strong Connectivity & Zero Sink/Source Lanes Across ALL Vehicle Lanes
    adj_lanes: Dict[str, List[str]] = {l["id"]: [] for l in vehicle_lanes}
    rev_adj_lanes: Dict[str, List[str]] = {l["id"]: [] for l in vehicle_lanes}
    lane_by_id = {l["id"]: l for l in vehicle_lanes}
    for lnk in lane_links:
        adj_lanes[lnk["from_lane_id"]].append(lnk["to_lane_id"])
        rev_adj_lanes[lnk["to_lane_id"]].append(lnk["from_lane_id"])
        la = lane_by_id[lnk["from_lane_id"]]
        lb = lane_by_id[lnk["to_lane_id"]]
        assert not (la["grade_level"] != lb["grade_level"] and la["road_class"] != "ramp" and lb["road_class"] != "ramp"), (
            f"Illegal grade jump without ramp: {lnk['id']}"
        )

    zero_out = [lid for lid in adj_lanes if len(adj_lanes[lid]) == 0]
    zero_in = [lid for lid in rev_adj_lanes if len(rev_adj_lanes[lid]) == 0]
    assert not zero_out and not zero_in, f"Found dead-end lanes zero_out={zero_out} zero_in={zero_in}"

    seed_lane = next(l["id"] for l in vehicle_lanes if l["from_intersection_id"] == "ix_block0_north")
    visited_lanes = {seed_lane}
    queue = [seed_lane]
    while queue:
        cur = queue.pop(0)
        for nxt in adj_lanes[cur]:
            if nxt not in visited_lanes:
                visited_lanes.add(nxt)
                queue.append(nxt)
    assert len(visited_lanes) == len(vehicle_lanes), f"Forward unreachable lanes: {len(vehicle_lanes) - len(visited_lanes)}"

    visited_rev = {seed_lane}
    rqueue = [seed_lane]
    while rqueue:
        cur = rqueue.pop(0)
        for nxt in rev_adj_lanes[cur]:
            if nxt not in visited_rev:
                visited_rev.add(nxt)
                rqueue.append(nxt)
    assert len(visited_rev) == len(vehicle_lanes), f"Reverse unreachable lanes: {len(vehicle_lanes) - len(visited_rev)}"

    reached_vehicle_districts = {
        raw_nodes[l["to_intersection_id"]]["district"]
        for l in vehicle_lanes
        if l["id"] in visited_lanes
    }
    assert set(initial_districts).issubset(reached_vehicle_districts), (
        f"Unreachable vehicle districts: {set(initial_districts) - reached_vehicle_districts}"
    )

    adj_ped: Dict[str, List[str]] = {k: [] for k in ped_nodes_dict}
    for pe in ped_edges:
        adj_ped[pe["from_node"]].append(pe["to_node"])
        if pe.get("bidirectional", True):
            adj_ped[pe["to_node"]].append(pe["from_node"])

    seed_ped = sorted(ped_nodes_at_ix["ix_block0_north"])[0]
    visited_ped = {seed_ped}
    p_queue = [seed_ped]
    while p_queue:
        cur = p_queue.pop(0)
        for nxt in adj_ped[cur]:
            if nxt not in visited_ped:
                visited_ped.add(nxt)
                p_queue.append(nxt)

    reached_ped_districts = {ped_nodes_dict[k]["district_id"] for k in visited_ped}
    assert set(initial_districts).issubset(reached_ped_districts), (
        f"Unreachable pedestrian districts: {set(initial_districts) - reached_ped_districts}"
    )
    assert len(visited_ped) == len(ped_nodes_dict), (
        f"Disconnected pedestrian nodes: {len(ped_nodes_dict) - len(visited_ped)}"
    )

    # Layer 5/6 Partitioning: Sutherland-Hodgman Clipping into 120m x 120m Modular Blocks
    # Ensure a full navigable corridor bbox grid around all populated road blocks so seamless
    # walking & sightlines exist with 0 void holes along active blocks.
    block_data: Dict[Tuple[int, int], Dict] = {}

    def ensure_block(bx: int, bz: int) -> Dict:
        key = (bx, bz)
        if key not in block_data:
            block_data[key] = {
                "block_coords": [bx, bz],
                "block_id": f"block_{bx}_{bz}",
                "world_center_xz": [bx * BLOCK_SIZE_M, bz * BLOCK_SIZE_M],
                "is_prototype_block": (bx == 0 and bz == 0),
                "road_surfaces": [],
                "sidewalk_surfaces": [],
                "viaduct_decks": [],
                "viaduct_barriers": [],
                "ramp_surfaces": [],
                "aprons": [],
                "crosswalks": [],
                "seams": {},
            }
        return block_data[key]

    def clip_into_blocks(quad: List[Tuple[float, float]], target_list_key: str, meta: Dict, skip_block0: bool = False) -> None:
        if not quad:
            return
        xs = [p[0] for p in quad]
        zs = [p[1] for p in quad]
        bx_min = math.floor((min(xs) + BLOCK_HALF_M) / BLOCK_SIZE_M)
        bx_max = math.floor((max(xs) + BLOCK_HALF_M) / BLOCK_SIZE_M)
        bz_min = math.floor((min(zs) + BLOCK_HALF_M) / BLOCK_SIZE_M)
        bz_max = math.floor((max(zs) + BLOCK_HALF_M) / BLOCK_SIZE_M)
        for bx in range(bx_min, bx_max + 1):
            for bz in range(bz_min, bz_max + 1):
                if skip_block0 and bx == 0 and bz == 0:
                    continue
                b_min_x = bx * BLOCK_SIZE_M - BLOCK_HALF_M
                b_max_x = bx * BLOCK_SIZE_M + BLOCK_HALF_M
                b_min_z = bz * BLOCK_SIZE_M - BLOCK_HALF_M
                b_max_z = bz * BLOCK_SIZE_M + BLOCK_HALF_M
                clipped = sutherland_hodgman_clip_rect(quad, b_min_x, b_max_x, b_min_z, b_max_z)
                if not clipped:
                    continue
                # Keep any non-zero positive area clipped polygon so corner triangles stay exact across seams
                area2 = sum(
                    clipped[i][0] * clipped[(i + 1) % len(clipped)][1] - clipped[(i + 1) % len(clipped)][0] * clipped[i][1]
                    for i in range(len(clipped))
                )
                if abs(area2) * 0.5 < 1e-4:
                    continue
                rec = dict(meta)
                rec["polygon_xz"] = [[p[0], p[1]] for p in clipped]
                ensure_block(bx, bz)[target_list_key].append(rec)

    # Clip roadbeds, trimmed sidewalks, viaduct decks, barriers, and ramps into blocks!
    for seg in segments_out:
        sid = seg["id"]
        c_pts = seg["game_geometry"]["centerline_world_pos"]
        pa = (c_pts[0][0], c_pts[0][2])
        pb = (c_pts[1][0], c_pts[1][2])
        ya, yb = c_pts[0][1], c_pts[1][1]
        rclass = seg["road_class"]
        rw = seg["road_width_m"]
        sw = seg["sidewalk_width_m"]
        trim_a = seg["trim_start_m"]
        trim_b = seg["trim_end_m"]
        dx, dz = pb[0] - pa[0], pb[1] - pa[1]
        length_m = math.hypot(dx, dz)
        tx, tz = dx / length_m, dz / length_m

        if rclass in ("major_arterial", "local_connector"):
            road_quad = make_strip_quad(pa, pb, -rw * 0.5, rw * 0.5)
            clip_into_blocks(road_quad, "road_surfaces", {
                "segment_id": sid,
                "road_class": rclass,
                "y": round(ya, 4),
                "centerline_xz": [[pa[0], pa[1]], [pb[0], pb[1]]],
                "road_width_m": rw,
            }, skip_block0=True)

            if sw > 0.0 and length_m > trim_a + trim_b + 0.5:
                sa = (pa[0] + tx * trim_a, pa[1] + tz * trim_a)
                sb = (pb[0] - tx * trim_b, pb[1] - tz * trim_b)
                sw_left = make_strip_quad(sa, sb, -(rw * 0.5 + sw), -rw * 0.5)
                sw_right = make_strip_quad(sa, sb, rw * 0.5, rw * 0.5 + sw)
                clip_into_blocks(sw_left, "sidewalk_surfaces", {"segment_id": sid, "side": "L", "top_y": SIDEWALK_HEIGHT_M}, skip_block0=True)
                clip_into_blocks(sw_right, "sidewalk_surfaces", {"segment_id": sid, "side": "R", "top_y": SIDEWALK_HEIGHT_M}, skip_block0=True)

        elif rclass == "freeway":
            deck_quad = make_strip_quad(pa, pb, -rw * 0.5, rw * 0.5)
            clip_into_blocks(deck_quad, "viaduct_decks", {
                "segment_id": sid,
                "deck_top_y": VIADUCT_HEIGHT_M,
                "deck_thickness_m": 1.2,
                "centerline_xz": [[pa[0], pa[1]], [pb[0], pb[1]]],
                "road_width_m": rw,
            }, skip_block0=True)
            # Outer concrete Jersey barriers + center divider barrier
            for b_side, b_a, b_b in (
                ("left", -rw * 0.5 - 0.5, -rw * 0.5),
                ("center", -0.45, 0.45),
                ("right", rw * 0.5, rw * 0.5 + 0.5),
            ):
                bq = make_strip_quad(pa, pb, b_a, b_b)
                clip_into_blocks(bq, "viaduct_barriers", {
                    "segment_id": sid,
                    "barrier_side": b_side,
                    "bottom_y": VIADUCT_HEIGHT_M,
                    "top_y": VIADUCT_HEIGHT_M + 1.15,
                }, skip_block0=True)

        elif rclass == "ramp":
            # Split sloped ramp [ya=6.0 -> yb=0.0] into 8 monotonic short slices so blocks clip ramp elevation cleanly!
            steps = 8
            for k in range(steps):
                t0, t1 = k / steps, (k + 1) / steps
                p_k0 = (pa[0] + dx * t0, pa[1] + dz * t0)
                p_k1 = (pa[0] + dx * t1, pa[1] + dz * t1)
                y0 = ya + (yb - ya) * t0
                y1 = ya + (yb - ya) * t1
                rq = make_strip_quad(p_k0, p_k1, -rw * 0.5, rw * 0.5)
                clip_into_blocks(rq, "ramp_surfaces", {
                    "segment_id": sid,
                    "start_xz": [round(p_k0[0], 4), round(p_k0[1], 4)],
                    "end_xz": [round(p_k1[0], 4), round(p_k1[1], 4)],
                    "start_y": round(y0, 4),
                    "end_y": round(y1, 4),
                    "width_m": rw,
                }, skip_block0=True)

    # Clip surface intersection aprons + crosswalk bars cleanly into blocks
    for ix in intersections:
        if ix["intersection_type"] == "block_portal":
            continue
        wp = ix["game_geometry"]["world_pos"]
        r = ix["game_geometry"]["apron_radius_m"]
        cx, cy, cz = wp[0], wp[1], wp[2]
        apron_quad = [(cx - r, cz - r), (cx + r, cz - r), (cx + r, cz + r), (cx - r, cz + r)]
        if ix["grade_level"] == 0:
            clip_into_blocks(apron_quad, "aprons", {"intersection_id": ix["id"], "y": round(cy, 4)}, skip_block0=True)
        else:
            clip_into_blocks(apron_quad, "viaduct_decks", {
                "intersection_id": ix["id"],
                "deck_top_y": round(cy, 4),
                "deck_thickness_m": 1.2,
                "road_width_m": r * 2.0,
            }, skip_block0=True)

    for pe in ped_edges:
        if pe["edge_type"] != "crosswalk" or pe.get("segment_id", "") == "block_0_0_interior":
            continue
        p0 = ped_nodes_dict[pe["from_node"]]["world_pos"]
        p1 = ped_nodes_dict[pe["to_node"]]["world_pos"]
        xw_q = make_strip_quad((p0[0], p0[2]), (p1[0], p1[2]), -2.0, 2.0)
        clip_into_blocks(xw_q, "crosswalks", {
            "ped_edge_id": pe["id"],
            "from_xz": [p0[0], p0[2]],
            "to_xz": [p1[0], p1[2]],
            "y": 0.015,
        }, skip_block0=True)

    # Ensure Block_0_0 manifest is explicitly present
    ensure_block(0, 0)

    # Compute exact symmetric boundary seam manifests across every pair of adjacent blocks!
    # Every segment crossing x = bx*120 + 60 or z = bz*120 + 60 creates identical seam contracts
    # on BOTH Block(bx, bz) east/south and Block(bx+1, bz) west / Block(bx, bz+1) north.
    min_bx = min(k[0] for k in block_data)
    max_bx = max(k[0] for k in block_data)
    min_bz = min(k[1] for k in block_data)
    max_bz = max(k[1] for k in block_data)

    for seg in segments_out:
        sid = seg["id"]
        c_pts = seg["game_geometry"]["centerline_world_pos"]
        pa = (c_pts[0][0], c_pts[0][2])
        pb = (c_pts[1][0], c_pts[1][2])
        ya, yb = c_pts[0][1], c_pts[1][1]
        rw = seg["road_width_m"]
        dx, dz = pb[0] - pa[0], pb[1] - pa[1]

        # Vertical grid lines x = (bx + 0.5) * 120
        if abs(dx) > 1e-6:
            k_min = math.ceil((min(pa[0], pb[0]) - BLOCK_HALF_M) / BLOCK_SIZE_M)
            k_max = math.floor((max(pa[0], pb[0]) - BLOCK_HALF_M) / BLOCK_SIZE_M)
            for k in range(k_min, k_max + 1):
                x_line = k * BLOCK_SIZE_M + BLOCK_HALF_M
                t = (x_line - pa[0]) / dx
                if -1e-6 <= t <= 1.0 + 1e-6:
                    t_clamped = max(0.0, min(1.0, t))
                    z_cross = pa[1] + dz * t_clamped
                    y_cross = ya + (yb - ya) * t_clamped
                    bz = math.floor((z_cross + BLOCK_HALF_M) / BLOCK_SIZE_M)
                    local_coord = round(z_cross - bz * BLOCK_SIZE_M, 4)
                    seam_item = {
                        "segment_id": sid,
                        "road_class": seg["road_class"],
                        "world_pos": [round(x_line, 4), round(y_cross, 4), round(z_cross, 4)],
                        "local_offset_m": local_coord,
                        "road_width_m": rw,
                        "sidewalk_width_m": seg["sidewalk_width_m"],
                    }
                    ensure_block(k, bz)["seams"].setdefault("east", []).append(dict(seam_item))
                    ensure_block(k + 1, bz)["seams"].setdefault("west", []).append(dict(seam_item))

        # Horizontal grid lines z = (bz + 0.5) * 120
        if abs(dz) > 1e-6:
            k_min = math.ceil((min(pa[1], pb[1]) - BLOCK_HALF_M) / BLOCK_SIZE_M)
            k_max = math.floor((max(pa[1], pb[1]) - BLOCK_HALF_M) / BLOCK_SIZE_M)
            for k in range(k_min, k_max + 1):
                z_line = k * BLOCK_SIZE_M + BLOCK_HALF_M
                t = (z_line - pa[1]) / dz
                if -1e-6 <= t <= 1.0 + 1e-6:
                    t_clamped = max(0.0, min(1.0, t))
                    x_cross = pa[0] + dx * t_clamped
                    y_cross = ya + (yb - ya) * t_clamped
                    bx = math.floor((x_cross + BLOCK_HALF_M) / BLOCK_SIZE_M)
                    local_coord = round(x_cross - bx * BLOCK_SIZE_M, 4)
                    seam_item = {
                        "segment_id": sid,
                        "road_class": seg["road_class"],
                        "world_pos": [round(x_cross, 4), round(y_cross, 4), round(z_line, 4)],
                        "local_offset_m": local_coord,
                        "road_width_m": rw,
                        "sidewalk_width_m": seg["sidewalk_width_m"],
                    }
                    ensure_block(bx, k)["seams"].setdefault("south", []).append(dict(seam_item))
                    ensure_block(bx, k + 1)["seams"].setdefault("north", []).append(dict(seam_item))

    # Deterministic seam sorting per edge
    for b_rec in block_data.values():
        for dkey in b_rec["seams"]:
            b_rec["seams"][dkey].sort(key=lambda s: (s["segment_id"], s["local_offset_m"]))

    # Serialize block_manifests keyed deterministically by "bx,bz"
    sorted_keys = sorted(block_data.keys())
    block_manifests_out = {f"{bx},{bz}": block_data[(bx, bz)] for (bx, bz) in sorted_keys}

    # Compute tight walkable world bounds around populated Initial Playable road network
    all_wx = [ix["game_geometry"]["world_pos"][0] for ix in intersections]
    all_wz = [ix["game_geometry"]["world_pos"][2] for ix in intersections]
    walkable_bounds = {
        "min": [round(min(all_wx) - BLOCK_HALF_M, 1), -8.0, round(min(all_wz) - BLOCK_HALF_M, 1)],
        "max": [round(max(all_wx) + BLOCK_HALF_M, 1), 64.0, round(max(all_wz) + BLOCK_HALF_M, 1)],
    }

    return {
        "schema_version": "oakland_road_network_m2_v1",
        "milestone": "phase4_m2_oakland_road_network",
        "era_and_setting_policy": m1_doc["era_and_setting_policy"],
        "projection_spec": {
            "canonical_source_crs": "EPSG:26943",
            "canonical_source_units": "meter",
            "conversion_method": "epsg26943_m_to_enu_meters_exact (64-bit GRS80 ECEF <-> Local ENU at Candidate A 37.8045N, -122.2714W, 13.0m NAVD88)",
            "horizontal_macro_scale": HORIZONTAL_SCALE,
            "local_block_scale": 1.0,
            "block_size_m": BLOCK_SIZE_M,
            "prototype_block_coords": [0, 0],
            "walkable_world_bounds": walkable_bounds,
        },
        "initial_playable_districts_covered": sorted(initial_districts),
        "road_geometry": {
            "corridors": corridors,
            "segments": segments_out,
        },
        "vehicle_lane_graph": {
            "vehicle_lanes": vehicle_lanes,
            "lane_links": lane_links,
        },
        "pedestrian_navigation_graph": {
            "pedestrian_nodes": [ped_nodes_dict[k] for k in sorted(ped_nodes_dict)],
            "pedestrian_edges": ped_edges,
        },
        "intersections": intersections,
        "block_manifests": block_manifests_out,
        "summary": {
            "corridor_count": len(corridors),
            "segment_count": len(segments_out),
            "intersection_count": len(intersections),
            "vehicle_lane_count": len(vehicle_lanes),
            "lane_link_count": len(lane_links),
            "pedestrian_node_count": len(ped_nodes_dict),
            "pedestrian_edge_count": len(ped_edges),
            "populated_block_count": len(block_manifests_out),
            "reached_vehicle_districts": sorted(reached_vehicle_districts),
            "reached_pedestrian_districts": sorted(reached_ped_districts),
        },
    }


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    doc = build_network(repo_root)
    out_path = repo_root / "data" / "world" / "oakland_road_network_m2_v1.json"
    out_path.write_text(json.dumps(doc, separators=(",", ":")), encoding="utf-8")
    print(f"Wrote {out_path}")
    print(json.dumps(doc["summary"], indent=2))


if __name__ == "__main__":
    main()
