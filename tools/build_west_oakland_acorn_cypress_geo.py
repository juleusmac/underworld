import json
import math
import os
from datetime import datetime, timezone

RAW_OSM = r"C:\Users\shatt\.gemini\antigravity\brain\492eac3d-837b-4afb-8da6-9bc9e4fcd091\scratch\west_oakland_osm_raw.json"
RAW_DEM = r"C:\Users\shatt\.gemini\antigravity\brain\492eac3d-837b-4afb-8da6-9bc9e4fcd091\scratch\west_oakland_usgs_dem.json"
OUT_JSON = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\data\world\west_oakland_acorn_cypress_geo_v1.json"

# Exact M1 OaklandGeoProjection Constants (Candidate A — Downtown Civic Core)
ORIGIN_LAT_DEG = 37.8045
ORIGIN_LON_DEG = -122.2714
ORIGIN_ELEV_NAVD88_M = 13.0
HORIZONTAL_SCALE = 0.25
VERTICAL_SCALE = 0.20

# GRS80 Ellipsoid (exact match to OaklandGeoProjection.wgs84_to_enu_meters_exact)
GRS80_A = 6378137.0
GRS80_F = 1.0 / 298.257222101
GRS80_E2 = GRS80_F * (2.0 - GRS80_F)

LAT0_RAD = math.radians(ORIGIN_LAT_DEG)
LON0_RAD = math.radians(ORIGIN_LON_DEG)
SIN_LAT0 = math.sin(LAT0_RAD)
COS_LAT0 = math.cos(LAT0_RAD)
SIN_LON0 = math.sin(LON0_RAD)
COS_LON0 = math.cos(LON0_RAD)
N0 = GRS80_A / math.sqrt(1.0 - GRS80_E2 * SIN_LAT0 * SIN_LAT0)
ORIG_ECEF_X = (N0 + ORIGIN_ELEV_NAVD88_M) * COS_LAT0 * COS_LON0
ORIG_ECEF_Y = (N0 + ORIGIN_ELEV_NAVD88_M) * COS_LAT0 * SIN_LON0
ORIG_ECEF_Z = (N0 * (1.0 - GRS80_E2) + ORIGIN_ELEV_NAVD88_M) * SIN_LAT0


def wgs84_to_enu_exact(lat_deg: float, lon_deg: float, elev_m: float = ORIGIN_ELEV_NAVD88_M):
    """Exact 64-bit GRS80 3D ECEF -> Local ENU meters matching OaklandGeoProjection."""
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg)
    s_lat = math.sin(phi)
    c_lat = math.cos(phi)
    s_lon = math.sin(lam)
    c_lon = math.cos(lam)
    n_val = GRS80_A / math.sqrt(1.0 - GRS80_E2 * s_lat * s_lat)
    x = (n_val + elev_m) * c_lat * c_lon
    y = (n_val + elev_m) * c_lat * s_lon
    z = (n_val * (1.0 - GRS80_E2) + elev_m) * s_lat
    dx = x - ORIG_ECEF_X
    dy = y - ORIG_ECEF_Y
    dz = z - ORIG_ECEF_Z
    east_m = -SIN_LON0 * dx + COS_LON0 * dy
    north_m = -SIN_LAT0 * COS_LON0 * dx - SIN_LAT0 * SIN_LON0 * dy + COS_LAT0 * dz
    # Godot ENU convention: +X = East, -Z = North (+Z = South)
    return (round(east_m, 3), round(-north_m, 3))


def point_in_poly(lat: float, lon: float, poly):
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        yi, xi = poly[i]
        yj, xj = poly[j]
        if ((yi > lat) != (yj > lat)) and (lon < (xj - xi) * (lat - yi) / (yj - yi + 1e-15) + xi):
            inside = not inside
        j = i
    return inside


def bilinear_elev(lat: float, lon: float, dem):
    b = dem["bbox"]
    rows = dem["rows"]
    cols = dem["cols"]
    grid = dem["grid"]
    u = max(0.0, min(1.0, (lon - b["west"]) / (b["east"] - b["west"]))) * (cols - 1)
    v = max(0.0, min(1.0, (lat - b["south"]) / (b["north"] - b["south"]))) * (rows - 1)
    c0 = min(int(math.floor(u)), cols - 2)
    r0 = min(int(math.floor(v)), rows - 2)
    fc = u - c0
    fr = v - r0
    z00 = grid[r0][c0]["elev_navd88_m"]
    z10 = grid[r0][c0 + 1]["elev_navd88_m"]
    z01 = grid[r0 + 1][c0]["elev_navd88_m"]
    z11 = grid[r0 + 1][c0 + 1]["elev_navd88_m"]
    z0 = z00 * (1.0 - fc) + z10 * fc
    z1 = z01 * (1.0 - fc) + z11 * fc
    return round(z0 * (1.0 - fr) + z1 * fr, 3)


def poly_area_m2(pts_xz):
    area = 0.0
    n = len(pts_xz)
    for i in range(n):
        x1, z1 = pts_xz[i]
        x2, z2 = pts_xz[(i + 1) % n]
        area += x1 * z2 - x2 * z1
    return abs(area) * 0.5


def infer_height_m(tags, zone):
    if "height" in tags:
        try:
            s = str(tags["height"]).lower().replace("m", "").strip()
            h = float(s)
            if 2.5 <= h <= 45.0:
                return (round(h, 2), "osm_height_tag")
        except Exception:
            pass
    if "building:levels" in tags:
        try:
            lv = float(tags["building:levels"])
            if 1.0 <= lv <= 12.0:
                return (round(lv * 3.2 + 0.6, 2), "osm_building_levels_tag")
        except Exception:
            pass
    btype = tags.get("building", "yes")
    if btype in ("garage", "shed", "carport", "hut"):
        return (3.2, "inferred_accessory_structure")
    if zone == "acorn":
        return (8.8, "inferred_acorn_2_to_3_story_townhouse_default")
    if zone in ("cypress_village", "peralta_villa"):
        return (8.2, "inferred_cypress_peralta_2_to_3_story_default")
    return (7.6, "inferred_west_oakland_context_default")


def main():
    with open(RAW_OSM, "r", encoding="utf-8") as f:
        osm = json.load(f)
    with open(RAW_DEM, "r", encoding="utf-8") as f:
        dem = json.load(f)

    nodes = {e["id"]: (e["lat"], e["lon"]) for e in osm["elements"] if e["type"] == "node"}
    ways = [e for e in osm["elements"] if e["type"] == "way"]

    # Extract verified OSM site polygons
    acorn_poly_ll = None
    peralta_poly_ll = None
    memorial_park_ll = None
    for w in ways:
        wid = w["id"]
        if wid == 43919803:
            acorn_poly_ll = [nodes[nid] for nid in w["nodes"] if nid in nodes]
        elif wid == 28714774:
            peralta_poly_ll = [nodes[nid] for nid in w["nodes"] if nid in nodes]
        elif wid == 25001705:
            memorial_park_ll = [nodes[nid] for nid in w["nodes"] if nid in nodes]

    assert acorn_poly_ll is not None, "Missing Town Center At Acorn way/43919803"
    assert peralta_poly_ll is not None, "Missing Peralta Villa way/28714774"
    assert memorial_park_ll is not None, "Missing Cypress Freeway Memorial Park way/25001705"

    # Verified Cypress Village (10th-14th St, Kirkham St/Ct - Mandela Pkwy) boundary polygon
    # Derived directly from OSM verified intersections:
    # SW: 10th & Mandela (37.807854, -122.292582)
    # SE: 10th & Kirkham (37.807580, -122.291396) -> extended to Union/Kirkham corridor (37.807420, -122.290350)
    # NE: 14th & Kirkham/Union (37.810400, -122.289250)
    # NW: 14th & Mandela (37.810811, -122.291542)
    cypress_village_poly_ll = [
        (37.807854, -122.292582),
        (37.807440, -122.290320),
        (37.810420, -122.289220),
        (37.810811, -122.291542),
        (37.807854, -122.292582),
    ]

    # Focused study envelope covering both Acorn (east) and Cypress Village / Peralta Villa (west)
    # plus Mandela Parkway corridor & connecting West Oakland streets (7th-14th St, Mandela-Market)
    STUDY_S, STUDY_N = 37.8039, 37.8116
    STUDY_W, STUDY_E = -122.2942, -122.2828

    def in_study(lat, lon):
        return STUDY_S <= lat <= STUDY_N and STUDY_W <= lon <= STUDY_E

    def convert_poly(ll_pts):
        out_xz = []
        for lat, lon in ll_pts:
            ex, ez = wgs84_to_enu_exact(lat, lon, ORIGIN_ELEV_NAVD88_M)
            out_xz.append([ex, ez])
        if len(out_xz) > 1 and out_xz[0] == out_xz[-1]:
            out_xz.pop()
        return out_xz

    # Build Terrain Grid in exact ENU coordinates covering the study envelope
    t_rows = 19
    t_cols = 25
    terrain_points = []
    for r in range(t_rows):
        lat = STUDY_S + (STUDY_N - STUDY_S) * (r / (t_rows - 1))
        row_pts = []
        for c in range(t_cols):
            lon = STUDY_W + (STUDY_E - STUDY_W) * (c / (t_cols - 1))
            elev = bilinear_elev(lat, lon, dem)
            ex, ez = wgs84_to_enu_exact(lat, lon, elev)
            row_pts.append({
                "x": ex,
                "z": ez,
                "elev_navd88_m": elev,
                "y_1to1": round(elev - ORIGIN_ELEV_NAVD88_M, 3),
                "y_m1": round((elev - ORIGIN_ELEV_NAVD88_M) * VERTICAL_SCALE, 3),
            })
        terrain_points.append(row_pts)

    buildings = []
    roads = []
    parking_lots = []
    parks_and_greens = []

    height_source_counts = {}
    zone_counts = {"acorn": 0, "cypress_village": 0, "peralta_villa": 0, "context": 0}

    for w in ways:
        tags = w.get("tags", {})
        pts = [nodes[nid] for nid in w.get("nodes", []) if nid in nodes]
        if len(pts) < 2:
            continue
        clat = sum(p[0] for p in pts) / len(pts)
        clon = sum(p[1] for p in pts) / len(pts)
        if not in_study(clat, clon):
            continue

        # Classify buildings
        if "building" in tags and len(pts) >= 4:
            if point_in_poly(clat, clon, acorn_poly_ll):
                zone = "acorn"
            elif point_in_poly(clat, clon, cypress_village_poly_ll):
                zone = "cypress_village"
            elif point_in_poly(clat, clon, peralta_poly_ll):
                zone = "peralta_villa"
            else:
                zone = "context"

            poly_xz = convert_poly(pts)
            if len(poly_xz) < 3:
                continue
            area = poly_area_m2(poly_xz)
            if area < 12.0:
                continue
            elev = bilinear_elev(clat, clon, dem)
            h_m, h_src = infer_height_m(tags, zone)
            height_source_counts[h_src] = height_source_counts.get(h_src, 0) + 1
            zone_counts[zone] += 1
            cx, cz = wgs84_to_enu_exact(clat, clon, elev)
            buildings.append({
                "osm_id": w["id"],
                "zone": zone,
                "name": tags.get("name", ""),
                "building_type": tags.get("building", "yes"),
                "levels_tag": tags.get("building:levels", ""),
                "height_m": h_m,
                "height_source": h_src,
                "area_m2": round(area, 1),
                "elev_navd88_m": elev,
                "center_wgs84": [round(clat, 6), round(clon, 6)],
                "center_enu": [cx, cz],
                "footprint_enu": poly_xz,
            })

        # Classify roads, Mandela Parkway, access roads, sidewalks/footways
        elif "highway" in tags:
            hwy = tags["highway"]
            if hwy not in ("primary", "secondary", "tertiary", "residential", "unclassified", "service", "footway", "path", "cycleway"):
                continue
            name = tags.get("name", "")
            width_m = 10.0
            road_cat = "local_street"
            if "Mandela Parkway" in name:
                width_m = 11.0
                road_cat = "mandela_parkway"
            elif hwy in ("primary", "secondary"):
                width_m = 12.5
                road_cat = "arterial"
            elif hwy == "tertiary":
                width_m = 11.0
                road_cat = "collector"
            elif hwy == "service":
                width_m = 5.5
                road_cat = "service_access"
            elif hwy in ("footway", "path", "cycleway"):
                width_m = 2.2
                road_cat = "walkway_sidewalk"

            line_enu = []
            for lat, lon in pts:
                elev = bilinear_elev(lat, lon, dem)
                ex, ez = wgs84_to_enu_exact(lat, lon, elev)
                line_enu.append([ex, round(elev - ORIGIN_ELEV_NAVD88_M, 3), ez])

            roads.append({
                "osm_id": w["id"],
                "name": name,
                "highway": hwy,
                "category": road_cat,
                "width_m": width_m,
                "points_enu": line_enu,
            })

        # Classify parking lots
        elif tags.get("amenity") == "parking" and len(pts) >= 4:
            poly_xz = convert_poly(pts)
            if len(poly_xz) >= 3 and poly_area_m2(poly_xz) >= 20.0:
                elev = bilinear_elev(clat, clon, dem)
                zone = "acorn" if point_in_poly(clat, clon, acorn_poly_ll) else (
                    "cypress_village" if point_in_poly(clat, clon, cypress_village_poly_ll) else (
                        "peralta_villa" if point_in_poly(clat, clon, peralta_poly_ll) else "context"
                    )
                )
                parking_lots.append({
                    "osm_id": w["id"],
                    "zone": zone,
                    "elev_navd88_m": elev,
                    "polygon_enu": poly_xz,
                })

        # Classify parks, courtyards, Mandela greenway, recreation grounds
        elif (tags.get("leisure") in ("park", "playground", "garden", "pitch") or tags.get("landuse") in ("grass", "recreation_ground")) and len(pts) >= 4:
            poly_xz = convert_poly(pts)
            if len(poly_xz) >= 3 and poly_area_m2(poly_xz) >= 25.0:
                elev = bilinear_elev(clat, clon, dem)
                parks_and_greens.append({
                    "osm_id": w["id"],
                    "name": tags.get("name", ""),
                    "kind": tags.get("leisure", tags.get("landuse", "green")),
                    "elev_navd88_m": elev,
                    "polygon_enu": poly_xz,
                })

    def site_summary(name, osm_ref, streets, poly_ll):
        poly_xz = convert_poly(poly_ll)
        clat = sum(p[0] for p in poly_ll[:-1]) / max(1, len(poly_ll) - 1)
        clon = sum(p[1] for p in poly_ll[:-1]) / max(1, len(poly_ll) - 1)
        elev = bilinear_elev(clat, clon, dem)
        cx, cz = wgs84_to_enu_exact(clat, clon, elev)
        return {
            "name": name,
            "osm_reference": osm_ref,
            "bounding_streets": streets,
            "center_wgs84": [round(clat, 6), round(clon, 6)],
            "center_elev_navd88_m": elev,
            "center_enu_1to1": [cx, round(elev - ORIGIN_ELEV_NAVD88_M, 3), cz],
            "center_m1_macro_world": [round(cx * HORIZONTAL_SCALE, 3), round((elev - ORIGIN_ELEV_NAVD88_M) * VERTICAL_SCALE, 3), round(cz * HORIZONTAL_SCALE, 3)],
            "area_m2": round(poly_area_m2(poly_xz), 1),
            "polygon_wgs84": [[round(p[0], 6), round(p[1], 6)] for p in poly_ll[:-1]],
            "polygon_enu": poly_xz,
        }

    # Historic Cypress Street Viaduct (I-880, 1957-1989) corridor reference vs modern Mandela Parkway
    # Runs directly along the central median of modern Mandela Parkway (between 7th St and 14th St)
    historic_cypress_corridor_ll = [
        (37.80515, -122.29354),
        (37.80606, -122.29322),
        (37.80785, -122.29258),
        (37.80913, -122.29213),
        (37.81081, -122.29154),
        (37.81150, -122.29130),
    ]
    historic_corridor_enu = []
    for lat, lon in historic_cypress_corridor_ll:
        elev = bilinear_elev(lat, lon, dem)
        ex, ez = wgs84_to_enu_exact(lat, lon, elev)
        historic_corridor_enu.append([ex, round(elev - ORIGIN_ELEV_NAVD88_M, 3), ez])

    output = {
        "schema_version": "1.0",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "projection": {
            "standard": "OaklandGeoProjection (Phase 4 M1 Approved)",
            "origin_anchor": "Candidate A — Downtown Civic Core",
            "origin_wgs84": [ORIGIN_LAT_DEG, ORIGIN_LON_DEG],
            "origin_elev_navd88_m": ORIGIN_ELEV_NAVD88_M,
            "ellipsoid": "GRS80 (3D ECEF -> Local Tangent ENU)",
            "godot_axes": "+X = East, -Z = North, +Y = Up (NAVD88 - 13.0m)",
            "scene_scale_mode": "1:1 real ENU meters anchored to Candidate A Origin (M1 macro 0.25/0.20 coordinates also stored per site)",
            "datum_note": "OSM vectors are WGS84 (EPSG:4326); USGS 3DEP elevations are NAVD88 meters. NAD83 vs WGS84 horizontal realization offset in East Bay is ~1.1-1.4m."
        },
        "sources": {
            "osm": {
                "api": "https://overpass-api.de/api/interpreter",
                "license": "ODbL (OpenStreetMap Contributors)",
                "key_way_ids": {
                    "town_center_at_acorn": 43919803,
                    "peralta_villa": 28714774,
                    "cypress_freeway_memorial_park": 25001705,
                }
            },
            "elevation": {
                "api": "https://epqs.nationalmap.gov/v1/json",
                "dataset": "USGS National Map 3DEP",
                "vertical_datum": "NAVD88",
                "units": "meters",
                "sampled_points": dem["valid_points"],
                "min_elev_navd88_m": dem["min_elev_m"],
                "max_elev_navd88_m": dem["max_elev_m"],
            }
        },
        "study_bbox_wgs84": {"south": STUDY_S, "west": STUDY_W, "north": STUDY_N, "east": STUDY_E},
        "sites": {
            "acorn": site_summary(
                "Town Center At Acorn (Acorn Redevelopment Site)",
                "OSM way/43919803",
                "Adeline St (W), Filbert St (E), 8th St (S), 10th St (N)",
                acorn_poly_ll
            ),
            "cypress_village": site_summary(
                "Cypress Village / Kirkham Corridor (10th-14th St)",
                "OSM verified street intersections (10th-14th St, Kirkham Way/Ct - Mandela Pkwy)",
                "Mandela Pkwy (W), Kirkham St/Union Corridor (E), 10th St (S), 14th St (N)",
                cypress_village_poly_ll
            ),
            "peralta_villa": site_summary(
                "Peralta Villa (Adjacent West Oakland Housing Community)",
                "OSM way/28714774",
                "Mandela Pkwy (W), Union St (E), 8th St (S), 12th St (N)",
                peralta_poly_ll
            ),
            "cypress_freeway_memorial_park": site_summary(
                "Cypress Freeway Memorial Park",
                "OSM way/25001705",
                "Mandela Pkwy & 14th St (west side)",
                memorial_park_ll
            ),
        },
        "historic_vs_modern_corridor": {
            "modern_roadway": "Mandela Parkway (present-day divided surface boulevard with central landscaped greenway median)",
            "historic_corridor_note": "Former Cypress Street Viaduct (I-880 double-deck freeway, 1957-1989) occupied this alignment prior to the 1989 Loma Prieta earthquake; replaced in the 1990s-2000s by present-day Mandela Parkway. Modeled strictly as present-day Mandela Parkway; historic alignment kept as non-intrusive metadata reference only.",
            "centerline_enu": historic_corridor_enu,
        },
        "stats": {
            "buildings_by_zone": zone_counts,
            "height_sources": height_source_counts,
            "roads_count": len(roads),
            "parking_lots_count": len(parking_lots),
            "parks_and_greens_count": len(parks_and_greens),
        },
        "terrain_grid": {
            "rows": t_rows,
            "cols": t_cols,
            "points": terrain_points,
        },
        "buildings": buildings,
        "roads": roads,
        "parking_lots": parking_lots,
        "parks_and_greens": parks_and_greens,
    }

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(output, f)

    print("COMPILED_GEO_JSON_OK:", OUT_JSON)
    print("BUILDINGS_BY_ZONE:", zone_counts)
    print("HEIGHT_SOURCES:", height_source_counts)
    print("ROADS:", len(roads), "PARKING:", len(parking_lots), "PARKS:", len(parks_and_greens))
    for k, s in output["sites"].items():
        print(f"  SITE {k:30s} center_enu={s['center_enu_1to1']} m1_macro={s['center_m1_macro_world']} area={s['area_m2']}m2")


if __name__ == "__main__":
    main()
