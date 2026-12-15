"""Offline Oakland GeoJSON QA validator. Stdlib only. No network.

Validates GeoJSON FeatureCollections for THE UNDERWORLD without ever
assuming a coordinate reference system: coordinates are only checked
against an extent after a CRS has been explicitly declared (metadata
``crs``/``coordinate_reference_system`` or a top-level ``crs`` member).

Recognised CRS declarations (after normalisation, see
``normalize_crs``):
  - EPSG:4326   degrees            (lon/lat)
  - EPSG:2227   US survey feet     (NAD83 / California zone 3 ftUS)
  - EPSG:26943  metres             (NAD83 / California zone 3)

Oakland projected extents below were derived from the EPSG:26943 /
EPSG:2227 definitions (Lambert Conformal Conic 2SP, false easting
2,000,000 m / 6,561,666.667 ftUS, false northing 500,000 m /
1,640,416.667 ftUS) applied to the Oakland lon/lat bbox, with a
deliberate margin. The same computation reproduces the published
San Francisco City Hall EPSG:2227 value (6007035.962, 2111899.109).
"""
import argparse, json, math, os, re, sys

OAKLAND_BBOX_4326 = (-122.35, 37.68, -122.05, 37.89)
CRS_INFO = {
    "EPSG:4326": {"units": "degrees"},
    "EPSG:2227": {"units": "us_survey_feet"},
    "EPSG:26943": {"units": "meters"},
}
# Generous Oakland envelopes (xmin, ymin, xmax, ymax), per declared CRS.
# EPSG:26943 (m):    bbox corners compute to x 1836829..1863672, y 632570..655393
# EPSG:2227 (ftUS):  bbox corners compute to x 6026328..6114398, y 2075357..2150235
EXTENTS = {
    "EPSG:2227": (5980000, 2050000, 6165000, 2180000),
    "EPSG:26943": (1820000, 625000, 1880000, 663000),
}
REQUIRED_META = ["crs", "source", "license"]
REQUIRED_PROPS = ["id", "name"]


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def _is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def normalize_crs(value):
    """Return a canonical CRS string, or None if absent/unusable.

    Accepts "EPSG:4326", "epsg:4326", "EPSG::4326",
    "urn:ogc:def:crs:EPSG::4326", "4326", 4326, and dict forms
    {"properties": {"name": ...}}, {"name": ...}, {"crs_code": ...}.
    Unrecognised strings are returned stripped/upper-cased-as-is so the
    caller can warn about them instead of silently dropping them.
    """
    if value is None:
        return None
    if isinstance(value, dict):
        for key in ("crs_code", "crs_name", "name"):
            if value.get(key):
                return normalize_crs(value[key])
        props = value.get("properties")
        if isinstance(props, dict) and props.get("name"):
            return normalize_crs(props["name"])
        return None
    if isinstance(value, int) and not isinstance(value, bool):
        return "EPSG:%d" % value
    if isinstance(value, str):
        s = value.strip()
        if not s:
            return None
        m = re.search(r"EPSG[: ]*[: ]*(\d+)", s, re.IGNORECASE)
        if m:
            return "EPSG:%s" % m.group(1)
        if s.isdigit():
            return "EPSG:%s" % s
        return s
    return str(value)


def flatten_coords(c, out):
    if isinstance(c, (int, float)) and not isinstance(c, bool):
        out.append(c)
    elif isinstance(c, list):
        for x in c:
            flatten_coords(x, out)


def collect_polys(geom, polys):
    if not isinstance(geom, dict):
        return
    t = geom.get("type")
    coords = geom.get("coordinates")
    if t == "Polygon":
        if isinstance(coords, list) and coords:
            polys.append(coords)
    elif t == "MultiPolygon":
        if isinstance(coords, list):
            for p in coords:
                if isinstance(p, list) and p:
                    polys.append(p)
    elif t == "GeometryCollection":
        geoms = geom.get("geometries")
        if isinstance(geoms, list):
            for g in geoms:
                collect_polys(g, polys)


def ring_valid(ring):
    errs = []
    if not isinstance(ring, list) or len(ring) < 4:
        errs.append("ring has fewer than 4 positions")
        return errs
    if ring[0] != ring[-1]:
        errs.append("ring not closed")
    for p in ring:
        if not (isinstance(p, (list, tuple)) and len(p) >= 2
                and all(_is_num(x) for x in p[:2])
                and all(_is_num(x) for x in p[2:])):
            errs.append("non-numeric coord")
            break
    return errs


def _valid_position(p):
    return (isinstance(p, (list, tuple)) and len(p) >= 2
            and all(_is_num(x) for x in p))


def self_intersect(ring):
    segs = [(ring[i], ring[i + 1]) for i in range(len(ring) - 1)]
    for i in range(len(segs)):
        for j in range(i + 2, len(segs)):
            if i == 0 and j == len(segs) - 1:
                continue
            a, b = segs[i]
            c, d = segs[j]
            if segments_intersect(a, b, c, d):
                return True
    return False


def segments_intersect(a, b, c, d):
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    d1 = cross(c, d, a); d2 = cross(c, d, b); d3 = cross(a, b, c); d4 = cross(a, b, d)
    if ((d1 > 0) != (d2 > 0)) and ((d3 > 0) != (d4 > 0)):
        return True
    return False


def point_in_ring(px, py, ring):
    inside = False
    j = len(ring) - 1
    for i in range(len(ring)):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if ((yi > py) != (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi) + xi):
            inside = not inside
        j = i
    return inside


def point_in_poly(px, py, poly):
    if not poly or not poly[0]:
        return False
    if not point_in_ring(px, py, poly[0]):
        return False
    for hole in poly[1:]:
        if hole and point_in_ring(px, py, hole):
            return False
    return True


def polys_overlap(p1, p2):
    # Heuristic: a vertex of either outer ring inside the other polygon,
    # or any proper edge crossing. Touching/collinear overlaps are missed.
    for pt in p1[0]:
        if point_in_poly(pt[0], pt[1], p2):
            return True
    for pt in p2[0]:
        if point_in_poly(pt[0], pt[1], p1):
            return True
    for i in range(len(p1[0]) - 1):
        for j in range(len(p2[0]) - 1):
            if segments_intersect(p1[0][i], p1[0][i + 1], p2[0][j], p2[0][j + 1]):
                return True
    return False


def _poly_usable(poly):
    if not isinstance(poly, list) or not poly:
        return False
    for ring in poly:
        if not isinstance(ring, list) or len(ring) < 4:
            return False
        if not all(_valid_position(p) for p in ring):
            return False
    return True


class _GeomWalker(object):
    """Structurally walk one geometry, collecting (x, y) pairs.

    Never raises on malformed input: problems are recorded (once per
    feature) in ``errors`` and the offending position is skipped.
    """

    def __init__(self, errors, label):
        self.errors = errors
        self.label = label
        self.pairs = []
        self.reported = False
        self.saw_position = False

    def _error(self, msg):
        if not self.reported:
            self.errors.append("Feature %s %s" % (self.label, msg))
            self.reported = True

    def position(self, pos):
        self.saw_position = True
        if not isinstance(pos, (list, tuple)) or len(pos) < 2:
            self._error("invalid/short position %r" % (pos,))
            return
        if not all(_is_num(x) for x in pos):
            self._error("non-numeric/invalid coordinate")
            return
        self.pairs.append((pos[0], pos[1]))

    def positions(self, seq):
        if not isinstance(seq, list):
            self._error("coordinates not an array")
            return
        for pos in seq:
            self.position(pos)

    def rings(self, seq):
        if not isinstance(seq, list):
            self._error("coordinates not an array")
            return
        for ring in seq:
            self.positions(ring)

    def polygons(self, seq):
        if not isinstance(seq, list):
            self._error("coordinates not an array")
            return
        for poly in seq:
            self.rings(poly)

    def generic(self, coords):
        if isinstance(coords, (list, tuple)) and coords and all(_is_num(x) for x in coords):
            self.position(coords)
        elif isinstance(coords, list):
            for item in coords:
                self.generic(item)
        else:
            self._error("coordinates not an array")

    def geometry(self, geom):
        if not isinstance(geom, dict):
            self._error("missing geometry")
            return
        t = geom.get("type")
        if t == "GeometryCollection":
            geoms = geom.get("geometries")
            if not isinstance(geoms, list):
                self._error("GeometryCollection geometries not an array")
                return
            for g in geoms:
                self.geometry(g)
            return
        coords = geom.get("coordinates")
        if coords is None:
            self._error("missing coordinates")
            return
        if t == "Point":
            self.position(coords)
        elif t in ("MultiPoint", "LineString"):
            self.positions(coords)
        elif t in ("MultiLineString", "Polygon"):
            self.rings(coords)
        elif t == "MultiPolygon":
            self.polygons(coords)
        else:
            self.generic(coords)


def validate(data, registry=None):
    errors = []
    warnings = []
    info = {}
    if not isinstance(data, dict):
        return {"status": "FAIL", "errors": ["Top-level JSON not object"], "warnings": [], "info": {}}
    if data.get("type") != "FeatureCollection":
        errors.append("Top-level type not 'FeatureCollection'")
    features = data.get("features")
    if not isinstance(features, list):
        errors.append("'features' missing/not array")
        features = []
    # --- CRS / metadata (never assume units) ---
    meta = data.get("metadata") if isinstance(data.get("metadata"), dict) else (
        data.get("properties") if isinstance(data.get("properties"), dict) else {})
    top_crs = normalize_crs(data.get("crs"))
    meta_crs = normalize_crs(meta.get("crs") or meta.get("coordinate_reference_system"))
    crs = meta_crs or top_crs
    if meta_crs and top_crs and meta_crs != top_crs:
        errors.append("CRS conflict: metadata '%s' vs top-level '%s'" % (meta_crs, top_crs))
    if crs is None:
        errors.append("Missing coordinate reference metadata (CRS)")
    elif crs not in CRS_INFO:
        warnings.append("Unknown CRS declaration: %s" % crs)
    for f in ("source", "license"):
        if not meta.get(f):
            warnings.append("Missing '%s' metadata" % f)
    # --- features ---
    ids = set()
    dup = []
    geom_types = set()
    coords_all = []
    missing_props = []
    polys = []
    empty_geom = 0
    registry_ids = registry.get("ids") if isinstance(registry, dict) else None
    registry_names = registry.get("names") if isinstance(registry, dict) else None
    for i, feat in enumerate(features):
        if not isinstance(feat, dict) or feat.get("type") != "Feature":
            errors.append("Feature %d invalid Feature" % i)
            continue
        props = feat.get("properties") or {}
        if not isinstance(props, dict):
            errors.append("Feature %d properties not object" % i)
            props = {}
        fid = feat.get("id")
        if fid is None:
            fid = props.get("id")
        label = fid if fid is not None else i
        if fid is None:
            missing_props.append((i, "id"))
            errors.append("Feature %s missing required property 'id'" % label)
        if not props.get("name"):
            missing_props.append((label, "name"))
            errors.append("Feature %s missing required property 'name'" % label)
        if fid is not None:
            if fid in ids:
                dup.append(fid)
                errors.append("Duplicate feature id: %r" % (fid,))
            ids.add(fid)
        if isinstance(registry_ids, list) and fid is not None and fid not in registry_ids:
            warnings.append("Feature id '%s' not in registry" % fid)
        if isinstance(registry_names, dict) and fid is not None and fid in registry_names:
            if props.get("name") != registry_names[fid]:
                warnings.append(
                    "Feature id '%s' name '%s' does not match registry name '%s'"
                    % (fid, props.get("name"), registry_names[fid]))
        geom = feat.get("geometry")
        if not isinstance(geom, dict):
            errors.append("Feature %s missing geometry" % label)
            empty_geom += 1
            continue
        gtype = geom.get("type")
        geom_types.add(gtype)
        collect_polys(geom, polys)
        walker = _GeomWalker(errors, label)
        walker.geometry(geom)
        if gtype == "GeometryCollection":
            geoms = geom.get("geometries")
            if isinstance(geoms, list):
                for g in geoms:
                    if isinstance(g, dict):
                        geom_types.add(g.get("type"))
        if not walker.saw_position:
            empty_geom += 1
            if not walker.reported:
                errors.append("Feature %s empty geometry" % label)
        coords_all.extend(walker.pairs)
        # Polygon ring structure / self-intersection (valid rings only)
        if gtype in ("Polygon", "MultiPolygon") and isinstance(geom.get("coordinates"), list):
            p_list = [geom["coordinates"]] if gtype == "Polygon" else geom["coordinates"]
            for poly in p_list if isinstance(p_list, list) else []:
                if not isinstance(poly, list):
                    continue
                for ri, ring in enumerate(poly):
                    ring_errs = ring_valid(ring)
                    for e in ring_errs:
                        errors.append("Feature %s ring %d: %s" % (label, ri, e))
                    if ri == 0 and not ring_errs and self_intersect(ring):
                        errors.append("Feature %s polygon self-intersects" % label)
    # --- coordinate ranges / extents, only for a declared CRS ---
    if coords_all:
        xs = [c[0] for c in coords_all]
        ys = [c[1] for c in coords_all]
        info["extent"] = {"min_x": min(xs), "max_x": max(xs), "min_y": min(ys), "max_y": max(ys)}
        if crs == "EPSG:4326":
            if any(not (-180 <= x <= 180 and -90 <= y <= 90) for x, y in coords_all):
                errors.append("Coordinates exceed geographic range but CRS says EPSG:4326")
            in_oak = any(OAKLAND_BBOX_4326[0] <= x <= OAKLAND_BBOX_4326[2]
                         and OAKLAND_BBOX_4326[1] <= y <= OAKLAND_BBOX_4326[3]
                         for x, y in coords_all)
            if not in_oak:
                warnings.append("No coordinates in expected Oakland bbox (EPSG:4326)")
        elif crs in ("EPSG:2227", "EPSG:26943"):
            other = "EPSG:26943" if crs == "EPSG:2227" else "EPSG:2227"
            oxmin, oymin, oxmax, oymax = EXTENTS[other]
            if all(oxmin <= x <= oxmax and oymin <= y <= oymax for x, y in coords_all):
                if crs == "EPSG:2227":
                    errors.append("Coordinates appear meters but CRS declared EPSG:2227 (feet)")
                else:
                    errors.append("Coordinates appear feet but CRS declared EPSG:26943 (meters)")
            xmin, ymin, xmax, ymax = EXTENTS[crs]
            out = [(x, y) for x, y in coords_all if not (xmin <= x <= xmax and ymin <= y <= ymax)]
            if len(out) == len(coords_all):
                warnings.append("No coordinates in expected Oakland extent for declared CRS")
            elif out:
                warnings.append("%d of %d coordinates outside expected extent" % (len(out), len(coords_all)))
    if len(features) == 0:
        warnings.append("Dataset contains no features")
    allowed = {"Point", "LineString", "Polygon", "MultiPoint", "MultiLineString", "MultiPolygon", "GeometryCollection"}
    for gt in sorted(geom_types, key=lambda v: str(v)):
        if gt not in allowed:
            errors.append("Unsupported geometry type: %s" % gt)
    # --- polygon overlap + coverage (usable polygons only) ---
    poly_list = [p for p in polys if _poly_usable(p)]
    overlap_pairs = []
    for a in range(len(poly_list)):
        for b in range(a + 1, len(poly_list)):
            if polys_overlap(poly_list[a], poly_list[b]):
                overlap_pairs.append((a, b))
    if overlap_pairs:
        warnings.append("Polygon overlaps detected: %d pair(s)" % len(overlap_pairs))
    if poly_list and crs == "EPSG:4326":
        gaps = 0
        total = 0
        for ii in range(20):
            for jj in range(20):
                lon = OAKLAND_BBOX_4326[0] + (OAKLAND_BBOX_4326[2] - OAKLAND_BBOX_4326[0]) * ii / 19
                lat = OAKLAND_BBOX_4326[1] + (OAKLAND_BBOX_4326[3] - OAKLAND_BBOX_4326[1]) * jj / 19
                total += 1
                if not any(point_in_poly(lon, lat, p) for p in poly_list):
                    gaps += 1
        if gaps > 0:
            warnings.append("Coverage gaps: %d/%d sampled points uncovered" % (gaps, total))
    info["feature_count"] = len(features)
    info["geometry_types"] = sorted(geom_types, key=lambda v: str(v))
    info["declared_crs"] = crs
    info["declared_units"] = CRS_INFO[crs]["units"] if crs in CRS_INFO else None
    info["duplicate_ids"] = dup
    info["missing_properties"] = missing_props
    info["polygon_count"] = len(poly_list)
    info["empty_geometries"] = empty_geom
    info["overlap_pairs"] = overlap_pairs
    status = "FAIL" if errors else ("WARN" if warnings else "PASS")
    return {"status": status, "errors": errors, "warnings": warnings, "info": info}


def print_report(rep, dataset_name):
    info = rep.get("info") or {}
    print("Dataset: %s" % dataset_name)
    print("Status: %s" % rep.get("status"))
    print("Features: %s" % info.get("feature_count"))
    print("Geometry types: %s" % info.get("geometry_types"))
    print("CRS: %s" % info.get("declared_crs"))
    if "extent" in info:
        print("Extent: %s" % info["extent"])
    print("Duplicate IDs: %s" % (info.get("duplicate_ids") or []))
    print("Missing properties: %s" % (info.get("missing_properties") or []))
    print("Polygons: %s  Empty geom: %s" % (info.get("polygon_count", 0), info.get("empty_geometries", 0)))
    print("Errors:")
    for e in rep.get("errors", []):
        print("  - " + e)
    print("Warnings:")
    for w in rep.get("warnings", []):
        print("  - " + w)


def main():
    ap = argparse.ArgumentParser(description="Offline Oakland GeoJSON QA validator")
    ap.add_argument("input")
    ap.add_argument("--registry")
    ap.add_argument("--json", dest="json_out")
    args = ap.parse_args()
    dataset = os.path.basename(args.input)
    try:
        data = load(args.input)
        registry = load(args.registry) if args.registry else None
    except FileNotFoundError as exc:
        rep = {"status": "FAIL", "errors": ["Input file not found: %s" % exc.filename], "warnings": [], "info": {}}
    except json.JSONDecodeError as exc:
        rep = {"status": "FAIL", "errors": ["Malformed JSON: %s (line %s column %s)" % (exc.msg, exc.lineno, exc.colno)], "warnings": [], "info": {}}
    except OSError as exc:
        rep = {"status": "FAIL", "errors": ["Cannot read input: %s" % exc], "warnings": [], "info": {}}
    else:
        rep = validate(data, registry)
    print_report(rep, dataset)
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8") as f:
            json.dump(rep, f, indent=2, sort_keys=True)
    sys.exit(0 if rep["status"] != "FAIL" else 1)


if __name__ == "__main__":
    main()
