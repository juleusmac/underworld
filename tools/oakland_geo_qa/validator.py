"""Offline Oakland GeoJSON data quality validator.

Stdlib only. No network access. Deterministic.
"""
import argparse, json, math, os, sys

OAKLAND_BBOX_4326 = {"min_lon": -122.35, "max_lon": -122.05, "min_lat": 37.68, "max_lat": 37.89}
CRS_INFO = {
    "EPSG:4326": {"units": "degrees", "kind": "geographic"},
    "EPSG:2227": {"units": "us_survey_feet", "kind": "projected"},
    "EPSG:26943": {"units": "meters", "kind": "projected"},
}
# Oakland approximate extents in projected CRS (conservative)
EXTENTS = {
    "EPSG:2227": {"xmin": 6400000, "xmax": 6600000, "ymin": 1900000, "ymax": 2200000},
    "EPSG:26943": {"xmin": 1950000, "xmax": 2015000, "ymin": 580000, "ymax": 670000},
}
REQUIRED_FIELDS = ["id", "name"]
REQUIRED_META = ["crs", "source", "license"]

def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)

def validate(data, registry=None):
    errors=[]; warnings=[]; info={}
    # JSON/GeoJSON structure
    if not isinstance(data, dict):
        return {"status":"FAIL","errors":["Top-level JSON is not an object"],"warnings":[],"info":{}}
    if data.get("type") != "FeatureCollection":
        errors.append("Top-level type is not 'FeatureCollection'")
    features = data.get("features")
    if not isinstance(features, list):
        errors.append("'features' is missing or not an array")
        features = []
    # metadata
    meta = data.get("metadata") or data.get("properties") or {}
    # CRS detection
    crs = None
    if isinstance(meta, dict):
        crs = meta.get("crs") or meta.get("coordinate_reference_system")
    # also check top-level crs (legacy)
    if crs is None and isinstance(data.get("crs"), dict):
        crs = data["crs"].get("properties",{}).get("name")
    if crs is None:
        errors.append("Missing coordinate reference metadata (CRS)")
    else:
        if crs not in CRS_INFO:
            warnings.append(f"Unknown CRS declaration: {crs}")
    # source/license
    for f in ["source","license"]:
        if not (isinstance(meta, dict) and meta.get(f)):
            warnings.append(f"Missing '{f}' metadata")
    # feature validation
    ids=set(); dup_ids=[]
    geom_types=set()
    coords_all=[]
    missing_props=[]
    invalid_geom=[]
    for i,feat in enumerate(features):
        if not isinstance(feat, dict) or feat.get("type") != "Feature":
            errors.append(f"Feature {i} is not a valid Feature object"); continue
        fid = feat.get("id")
        props = feat.get("properties") or {}
        if not isinstance(props, dict):
            errors.append(f"Feature {i} properties not an object"); props={}
        # required props
        for rf in REQUIRED_FIELDS:
            if rf not in props and fid is None and rf!="id":
                pass
        if "name" not in props:
            missing_props.append((fid if fid is not None else i, "name"))
        # id handling
        if fid is None:
            fid = props.get("id")
        if fid is not None:
            if fid in ids:
                dup_ids.append(fid)
            ids.add(fid)
        # registry check
        if registry and fid is not None:
            if fid not in registry.get("ids", []):
                warnings.append(f"Feature id '{fid}' not in neighborhood registry")
        geom = feat.get("geometry")
        if not isinstance(geom, dict):
            errors.append(f"Feature {i} missing geometry"); continue
        gtype = geom.get("type")
        geom_types.add(gtype)
        coords = geom.get("coordinates")
        if coords is None:
            errors.append(f"Feature {i} missing coordinates"); continue
        # flatten
        def flatten(c):
            if isinstance(c, (int,float)) and not isinstance(c,bool):
                yield c
            elif isinstance(c, list):
                for x in c: yield from flatten(x)
        flat = list(flatten(coords))
        if len(flat) < 2 or len(flat)%2 != 0:
            errors.append(f"Feature {i} has malformed coordinate array"); continue
        # numeric check
        bad=False
        for v in flat:
            if not isinstance(v,(int,float)) or isinstance(v,bool) or math.isnan(v) or math.isinf(v):
                bad=True; break
        if bad:
            errors.append(f"Feature {i} has non-numeric/invalid coordinate"); continue
        for j in range(0,len(flat),2):
            coords_all.append((flat[j], flat[j+1]))
    # coordinate range validation based on CRS
    if coords_all:
        xs=[c[0] for c in coords_all]; ys=[c[1] for c in coords_all]
        extent={"min_x":min(xs),"max_x":max(xs),"min_y":min(ys),"max_y":max(ys)}
        info["extent"]=extent
        if crs == "EPSG:4326":
            for (x,y) in coords_all:
                if not (-180<=x<=180 and -90<=y<=90):
                    errors.append("Coordinate outside valid lon/lat range"); break
            # Oakland coverage check
            in_oak = any(OAKLAND_BBOX_4326["min_lon"]<=x<=OAKLAND_BBOX_4326["max_lon"] and OAKLAND_BBOX_4326["min_lat"]<=y<=OAKLAND_BBOX_4326["max_lat"] for x,y in coords_all)
            if not in_oak:
                warnings.append("No coordinates fall within expected Oakland bbox (EPSG:4326)")
            # feet-vs-meters mistake: lon/lat values look like projected meters
            if any(abs(x)>180 or abs(y)>90 for x,y in coords_all):
                errors.append("Coordinates exceed geographic range but CRS says EPSG:4326 (possible CRS mismatch)")
        elif crs in ("EPSG:2227","EPSG:26943"):
            e = EXTENTS[crs]
            out = [ (x,y) for x,y in coords_all if not (e["xmin"]<=x<=e["xmax"] and e["ymin"]<=y<=e["ymax"]) ]
            if out:
                # could be meters/feet confusion
                if crs == "EPSG:2227":
                    # if values look like meters range, flag
                    if all(1900000<=x<=2020000 and 570000<=y<=680000 for x,y in coords_all):
                        errors.append("Coordinates appear to be meters but CRS declared EPSG:2227 (feet) — units mismatch")
                if crs == "EPSG:26943":
                    if all(6300000<=x<=6650000 and 1800000<=y<=2250000 for x,y in coords_all):
                        errors.append("Coordinates appear to be US survey feet but CRS declared EPSG:26943 (meters) — units mismatch")
                if len(out) == len(coords_all):
                    warnings.append("No coordinates fall within expected Oakland extent for declared CRS")
                else:
                    warnings.append(f"{len(out)} of {len(coords_all)} coordinates outside expected Oakland extent")
        elif crs is None:
            pass
        else:
            warnings.append(f"Cannot range-check unknown CRS: {crs}")

    # empty dataset
    if len(features)==0:
        warnings.append("Dataset contains no features")

    # invalid geometry types
    allowed = {"Point","LineString","Polygon","MultiPoint","MultiLineString","MultiPolygon","GeometryCollection"}
    for gt in geom_types:
        if gt not in allowed:
            errors.append(f"Unsupported geometry type: {gt}")

    info["feature_count"]=len(features)
    info["geometry_types"]=sorted(geom_types)
    info["declared_crs"]=crs
    info["duplicate_ids"]=dup_ids
    info["missing_properties"]=missing_props

    status = "FAIL" if errors else ("WARN" if warnings else "PASS")
    return {"status":status,"errors":errors,"warnings":warnings,"info":info}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("input")
    ap.add_argument("--registry", help="Neighborhood registry JSON")
    ap.add_argument("--json", dest="json_out", help="Write JSON report to path")
    args = ap.parse_args()
    data = load(args.input)
    registry = None
    if args.registry:
        registry = json.load(open(args.registry, encoding="utf-8"))
    rep = validate(data, registry)
    # terminal summary
    print(f"Dataset: {os.path.basename(args.input)}")
    print(f"Status: {rep['status']}")
    print(f"Features: {rep['info'].get('feature_count')}")
    print(f"Geometry types: {rep['info'].get('geometry_types')}")
    print(f"CRS: {rep['info'].get('declared_crs')}")
    if "extent" in rep["info"]:
        print(f"Extent: {rep['info']['extent']}")
    print(f"Duplicate IDs: {rep['info'].get('duplicate_ids')}")
    print(f"Missing properties: {rep['info'].get('missing_properties')}")
    print("Errors:")
    for e in rep["errors"]: print("  - "+e)
    print("Warnings:")
    for w in rep["warnings"]: print("  - "+w)
    if args.json_out:
        with open(args.json_out,"w",encoding="utf-8") as f:
            json.dump(rep, f, indent=2, sort_keys=True)
    sys.exit(0 if rep["status"]!="FAIL" else 1)

if __name__=="__main__":
    main()
PYEOF
