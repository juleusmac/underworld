#!/usr/bin/env python3
"""Offline GeoJSON validation utility for Oakland GIS datasets."""

import argparse
import json
import os
import sys
from typing import Any, Dict, List, Tuple

SUPPORTED_GEOMETRY_TYPES = {
    "Point", "MultiPoint", "LineString", "MultiLineString",
    "Polygon", "MultiPolygon", "GeometryCollection",
}

# Expected Oakland coverage by CRS. These are intentionally broad synthetic envelopes.
CRS_EXPECTED_EXTENTS = {
    "EPSG:4326": {"x": (-122.348, -122.115), "y": (37.708, 37.885)},
    "EPSG:2227": {"x": (6000000.0, 6130000.0), "y": (2040000.0, 2170000.0)},
    "EPSG:26943": {"x": (1970000.0, 2090000.0), "y": (500000.0, 660000.0)},
}

CRS_ALIASES = {
    "EPSG:4326": "EPSG:4326",
    "WGS84": "EPSG:4326",
    "EPSG:2227": "EPSG:2227",
    "ESRI:102643": "EPSG:2227",
    "EPSG:26943": "EPSG:26943",
}


def _normalize_crs(value: Any) -> str:
    if value is None:
        return ""
    text = str(value).strip().upper().replace(" ", "")
    return CRS_ALIASES.get(text, text)


def _extract_declared_crs(data: Dict[str, Any]) -> Tuple[str, List[str]]:
    candidates: List[str] = []
    # Legacy GeoJSON CRS object
    if isinstance(data.get("crs"), dict):
        props = data["crs"].get("properties", {})
        if isinstance(props, dict):
            for key in ("name", "code", "href"):
                if props.get(key):
                    candidates.append(str(props[key]))
    # Common metadata fields
    for key in ("crs", "coordinate_system", "coordinateReferenceSystem", "srs", "projection"):
        if data.get(key) is not None and not isinstance(data.get(key), dict):
            candidates.append(str(data[key]))
    if isinstance(data.get("metadata"), dict):
        for key in ("crs", "coordinate_system", "srs", "projection"):
            if data["metadata"].get(key) is not None:
                candidates.append(str(data["metadata"][key]))
    # Feature-level declarations
    features_iter = data.get("features", [])
    if not isinstance(features_iter, list):
        features_iter = []
    for feature in features_iter:
        props = feature.get("properties") if isinstance(feature.get("properties"), dict) else {}
        for key in ("crs", "coordinate_system", "srs", "projection"):
            if isinstance(props, dict) and props.get(key) is not None:
                candidates.append(str(props[key]))
    normalized = [_normalize_crs(c) for c in candidates if c.strip()]
    unique = []
    for c in normalized:
        if c and c not in unique:
            unique.append(c)
    if not unique:
        return "", []
    # Conflict if more than one distinct normalized CRS
    if len(unique) > 1:
        return "CONFLICT", unique
    return unique[0], unique


def _extract_metadata(data: Dict[str, Any], key: str) -> Any:
    if data.get(key) is not None:
        return data.get(key)
    if isinstance(data.get("metadata"), dict) and data["metadata"].get(key) is not None:
        return data["metadata"][key]
    # Check first feature properties as fallback
    features = data.get("features")
    if isinstance(features, list) and features:
        props = features[0].get("properties")
        if isinstance(props, dict) and props.get(key) is not None:
            return props[key]
    return None


def _iter_coordinates(geometry: Any) -> List[List[float]]:
    coords: List[List[float]] = []

    def walk(g: Any) -> None:
        if not isinstance(g, dict):
            return
        gtype = g.get("type")
        if gtype == "GeometryCollection":
            for geom in g.get("geometries", []) or []:
                walk(geom)
            return
        c = g.get("coordinates")
        if c is None:
            return
        # Flatten nested coordinate arrays to leaf [x, y, ...]
        def flatten(node: Any) -> None:
            if isinstance(node, list) and node and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in node):
                coords.append([float(v) for v in node])
                return
            if isinstance(node, list):
                for item in node:
                    flatten(item)
        flatten(c)

    walk(geometry)
    return coords


def _validate_geometry(geometry: Any, errors: List[str], warnings: List[str], path: str) -> str:
    if not isinstance(geometry, dict):
        errors.append(f"{path}: geometry is not an object.")
        return "invalid"
    gtype = geometry.get("type")
    if gtype not in SUPPORTED_GEOMETRY_TYPES:
        errors.append(f"{path}: unsupported or missing geometry type '{gtype}'.")
        return "invalid"
    if gtype == "GeometryCollection":
        geoms = geometry.get("geometries")
        if not isinstance(geoms, list):
            errors.append(f"{path}: GeometryCollection.geometries must be an array.")
            return gtype
        for i, g in enumerate(geoms):
            _validate_geometry(g, errors, warnings, f"{path}.geometries[{i}]")
        return gtype
    coords = geometry.get("coordinates")
    if coords is None:
        errors.append(f"{path}: missing coordinates.")
        return gtype
    leaves = _iter_coordinates(geometry)
    if not leaves:
        errors.append(f"{path}: no coordinate tuples found.")
        return gtype
    for leaf in leaves:
        if len(leaf) < 2:
            errors.append(f"{path}: coordinate has fewer than 2 values.")
            continue
        if any(not isinstance(v, float) for v in leaf[:2]):
            errors.append(f"{path}: coordinate values must be numeric.")
    # Polygon ring closure check
    if gtype in ("Polygon", "MultiPolygon"):
        rings = coords if gtype == "Polygon" else []
        if gtype == "Polygon":
            for ri, ring in enumerate(geometry.get("coordinates", [])):
                if isinstance(ring, list) and len(ring) > 0:
                    if ring[0] != ring[-1]:
                        warnings.append(f"{path}: polygon ring {ri} is not closed.")
    return gtype


def validate_dataset(data: Any, registry: Dict[str, Any] = None, required_properties: List[str] = None) -> Dict[str, Any]:
    report: Dict[str, Any] = {
        "dataset_name": None,
        "feature_count": 0,
        "geometry_types": [],
        "declared_crs": None,
        "crs_candidates": [],
        "coordinate_extent": None,
        "duplicate_ids": [],
        "missing_fields": [],
        "invalid_geometries": [],
        "warnings": [],
        "errors": [],
        "status": "FAIL",
    }

    if required_properties is None:
        required_properties = ["id"]

    errors = report["errors"]
    warnings = report["warnings"]

    if not isinstance(data, dict):
        errors.append("Top-level JSON value must be an object.")
        return _finalize(report)

    report["dataset_name"] = data.get("name") or data.get("dataset_name") or data.get("title")

    # GeoJSON structure
    if data.get("type") not in ("FeatureCollection", "Feature"):
        errors.append("Missing or invalid GeoJSON 'type' (expected FeatureCollection or Feature).")

    features = data.get("features")
    if data.get("type") == "Feature":
        features = [data]
    if not isinstance(features, list):
        errors.append("'features' must be an array.")
        features = []

    report["feature_count"] = len(features)
    if len(features) == 0:
        warnings.append("Dataset contains no features.")

    # CRS
    crs, candidates = _extract_declared_crs(data)
    report["declared_crs"] = crs if crs else None
    report["crs_candidates"] = candidates
    if not crs:
        errors.append("Missing coordinate reference metadata (CRS).")
    elif crs == "CONFLICT":
        errors.append(f"Conflicting CRS declarations: {candidates}.")

    # Source/licensing metadata
    source = _extract_metadata(data, "source")
    license_ = _extract_metadata(data, "license")
    if source is None:
        errors.append("Missing source metadata.")
    if license_ is None:
        errors.append("Missing license metadata.")

    # Registry
    registry = registry or {}

    geom_types = []
    all_coords: List[List[float]] = []
    ids_seen: Dict[str, int] = {}
    duplicate_ids = []
    missing_fields_set = set()
    invalid_geoms = []

    for idx, feature in enumerate(features):
        if not isinstance(feature, dict) or feature.get("type") != "Feature":
            errors.append(f"features[{idx}] is not a GeoJSON Feature.")
            continue
        geometry = feature.get("geometry")
        gtype = _validate_geometry(geometry, errors, warnings, f"features[{idx}].geometry")
        if gtype and gtype != "invalid":
            if gtype not in geom_types:
                geom_types.append(gtype)
        leaves = _iter_coordinates(geometry) if isinstance(geometry, dict) else []
        all_coords.extend(leaves)
        # Invalid geometry if coordinate leaves invalid? already errors
        # Check coordinate numeric
        for leaf in leaves:
            if len(leaf) < 2 or not all(isinstance(v, float) for v in leaf[:2]):
                invalid_geoms.append(f"features[{idx}]")
        # Properties
        props = feature.get("properties")
        if not isinstance(props, dict):
            errors.append(f"features[{idx}].properties must be an object.")
            props = {}
        for rp in required_properties:
            if props.get(rp) is None:
                missing_fields_set.add(rp)
                # record per feature? report missing_fields as field names
        # ID
        fid = feature.get("id")
        if fid is None:
            fid = props.get("id")
        if fid is not None:
            key = str(fid)
            ids_seen[key] = ids_seen.get(key, 0) + 1
        # Neighborhood registry consistency
        nid = props.get("neighborhood_id")
        if nid is not None and registry:
            if str(nid) not in registry:
                errors.append(f"features[{idx}]: unknown neighborhood_id '{nid}'.")
            else:
                expected_name = registry.get(str(nid))
                actual_name = props.get("neighborhood_name") or props.get("name")
                if actual_name is not None and str(actual_name) != str(expected_name):
                    errors.append(
                        f"features[{idx}]: neighborhood name mismatch for '{nid}' "
                        f"(expected '{expected_name}', got '{actual_name}')."
                    )
        # geometry invalid marker
        if isinstance(geometry, dict) and geometry.get("type") not in SUPPORTED_GEOMETRY_TYPES:
            if f"features[{idx}].geometry" not in invalid_geoms:
                invalid_geoms.append(f"features[{idx}].geometry")

    for kid, count in ids_seen.items():
        if count > 1:
            duplicate_ids.append(kid)
    report["duplicate_ids"] = duplicate_ids
    if duplicate_ids:
        errors.append(f"Duplicate feature IDs: {duplicate_ids}.")

    report["missing_fields"] = sorted(missing_fields_set)
    if missing_fields_set:
        errors.append(f"Missing required properties: {sorted(missing_fields_set)}.")

    report["geometry_types"] = sorted(geom_types)
    report["invalid_geometries"] = sorted(set(invalid_geoms))

    # Coordinate extent and range checks
    if all_coords:
        xs = [c[0] for c in all_coords]
        ys = [c[1] for c in all_coords]
        extent = {
            "min_x": min(xs),
            "max_x": max(xs),
            "min_y": min(ys),
            "max_y": max(ys),
            "point_count": len(all_coords),
        }
        report["coordinate_extent"] = extent

        crs_norm = crs if crs not in ("", "CONFLICT") else ""
        # Range sanity by CRS
        if crs_norm in CRS_EXPECTED_EXTENTS:
            exp = CRS_EXPECTED_EXTENTS[crs_norm]
            if min(xs) < exp["x"][0] or max(xs) > exp["x"][1] or min(ys) < exp["y"][0] or max(ys) > exp["y"][1]:
                # Could be outside Oakland coverage; warning if slightly outside, error if wildly
                errors.append(
                    f"Coordinate extent outside expected {crs_norm} Oakland coverage envelope."
                )
        # Feet-vs-meters heuristic
        if crs_norm == "EPSG:2227":
            if max(abs(v) for v in xs + ys) < 100000:
                errors.append("EPSG:2227 declared but coordinates look like meters, not US survey feet.")
        if crs_norm == "EPSG:26943":
            if max(abs(v) for v in xs + ys) > 1000000:
                errors.append("EPSG:26943 declared but coordinates look like feet, not meters.")
        if crs_norm == "EPSG:4326":
            if max(abs(v) for v in xs + ys) > 360:
                errors.append("EPSG:4326 declared but coordinates are not valid longitude/latitude.")
    else:
        if features:
            warnings.append("No coordinates found in dataset.")

    # Unexpected geographic extent (global sanity)
    if crs == "EPSG:4326" and all_coords:
        if min(c[0] for c in all_coords) < -180 or max(c[0] for c in all_coords) > 180:
            errors.append("Longitude outside [-180, 180].")
        if min(c[1] for c in all_coords) < -90 or max(c[1] for c in all_coords) > 90:
            errors.append("Latitude outside [-90, 90].")

    return _finalize(report)


def _finalize(report: Dict[str, Any]) -> Dict[str, Any]:
    if report["errors"]:
        report["status"] = "FAIL"
    elif report["warnings"]:
        report["status"] = "PASS_WITH_WARNINGS"
    else:
        report["status"] = "PASS"
    return report


def _print_summary(report: Dict[str, Any]) -> None:
    print("=" * 60)
    print("OAKLAND GIS DATA QUALITY REPORT")
    print("=" * 60)
    print(f"Dataset: {report['dataset_name']}")
    print(f"Features: {report['feature_count']}")
    print(f"Geometry types: {', '.join(report['geometry_types']) if report['geometry_types'] else 'none'}")
    print(f"Declared CRS: {report['declared_crs']}")
    if report["coordinate_extent"]:
        e = report["coordinate_extent"]
        print(f"Extent: x=[{e['min_x']}, {e['max_x']}], y=[{e['min_y']}, {e['max_y']}] ({e['point_count']} points)")
    print(f"Duplicate IDs: {report['duplicate_ids']}")
    print(f"Missing fields: {report['missing_fields']}")
    print(f"Invalid geometries: {report['invalid_geometries']}")
    print(f"Warnings ({len(report['warnings'])}):")
    for w in report["warnings"]:
        print(f"  - {w}")
    print(f"Errors ({len(report['errors'])}):")
    for e in report["errors"]:
        print(f"  - {e}")
    print(f"Status: {report['status']}")
    print("=" * 60)


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate Oakland GeoJSON datasets.")
    parser.add_argument("input", help="Path to GeoJSON file")
    parser.add_argument("--registry", help="Path to neighborhood registry JSON", default=None)
    parser.add_argument("--required-properties", nargs="*", default=["id"], help="Required feature properties")
    parser.add_argument("--json-out", help="Write JSON report to path", default=None)
    args = parser.parse_args()

    with open(args.input, "r", encoding="utf-8") as f:
        try:
            data = json.load(f)
        except json.JSONDecodeError as exc:
            report = {
                "dataset_name": os.path.basename(args.input),
                "feature_count": 0,
                "geometry_types": [],
                "declared_crs": None,
                "crs_candidates": [],
                "coordinate_extent": None,
                "duplicate_ids": [],
                "missing_fields": [],
                "invalid_geometries": [],
                "warnings": [],
                "errors": [f"Malformed JSON: {exc}"],
                "status": "FAIL",
            }
            _print_summary(report)
            if args.json_out:
                with open(args.json_out, "w", encoding="utf-8") as out:
                    json.dump(report, out, indent=2)
            return 1

    registry = {}
    if args.registry:
        with open(args.registry, "r", encoding="utf-8") as f:
            registry = json.load(f)

    report = validate_dataset(data, registry=registry, required_properties=args.required_properties)
    if report["dataset_name"] is None:
        report["dataset_name"] = os.path.basename(args.input)

    _print_summary(report)
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8") as out:
            json.dump(report, out, indent=2)

    return 0 if report["status"] != "FAIL" else 1


if __name__ == "__main__":
    sys.exit(main())