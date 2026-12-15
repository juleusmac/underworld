import json, os, subprocess, sys, tempfile, unittest
BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, BASE)
import validator

def fc(features, crs="EPSG:4326", meta=None):
    m = {"crs": crs, "source": "synthetic", "license": "CC0"}
    if meta: m.update(meta)
    return {"type": "FeatureCollection", "metadata": m, "features": features}

def pt(fid, lon, lat, props=None):
    return {"type": "Feature", "id": fid, "properties": props if props is not None else {"name": fid},
            "geometry": {"type": "Point", "coordinates": [lon, lat]}}

def poly(fid, ring):
    return {"type": "Feature", "id": fid, "properties": {"name": fid}, "geometry": {"type": "Polygon", "coordinates": [ring]}}

# Real Oakland projected points (EPSG definitions applied to lon/lat -122.27, 37.80)
OAK_M = (1844136, 645749)        # EPSG:26943 metres
OAK_FT = (6050301, 2118596)      # EPSG:2227 US survey feet

class T(unittest.TestCase):
    # --- happy path / polygons ---
    def test_valid_map(self):
        ring = [[-122.30, 37.70], [-122.20, 37.70], [-122.20, 37.80], [-122.30, 37.80], [-122.30, 37.70]]
        r = validator.validate(fc([poly("d", ring)]))
        self.assertIn(r["status"], ("PASS", "WARN"))
    def test_valid_point_pass(self):
        r = validator.validate(fc([pt("p", -122.27, 37.80)]))
        self.assertEqual(r["status"], "PASS")
        self.assertEqual(r["info"]["declared_units"], "degrees")
    def test_gap(self):
        ring = [[-122.30, 37.70], [-122.25, 37.70], [-122.25, 37.75], [-122.30, 37.75], [-122.30, 37.70]]
        r = validator.validate(fc([poly("d", ring)]))
        self.assertTrue(any("gap" in w.lower() or "uncover" in w.lower() for w in r["warnings"]))
    def test_overlap(self):
        r1 = [[-122.30, 37.70], [-122.20, 37.70], [-122.20, 37.80], [-122.30, 37.80], [-122.30, 37.70]]
        r2 = [[-122.25, 37.75], [-122.15, 37.75], [-122.15, 37.85], [-122.25, 37.85], [-122.25, 37.75]]
        r = validator.validate(fc([poly("a", r1), poly("b", r2)]))
        self.assertTrue(any("overlap" in w.lower() for w in r["warnings"]))
    def test_self_intersect(self):
        ring = [[-122.30, 37.70], [-122.20, 37.80], [-122.20, 37.70], [-122.30, 37.80], [-122.30, 37.70]]
        r = validator.validate(fc([poly("s", ring)]))
        self.assertTrue(any("self-intersect" in e.lower() for e in r["errors"]))
    def test_empty_poly(self):
        d = fc([{"type": "Feature", "id": "e", "properties": {"name": "e"}, "geometry": {"type": "Polygon", "coordinates": [[]]}}])
        r = validator.validate(d)
        self.assertTrue(r["errors"])
    def test_two_empty_polys_no_crash(self):
        feats = [{"type": "Feature", "id": x, "properties": {"name": x}, "geometry": {"type": "Polygon", "coordinates": [[]]}} for x in ("a", "b")]
        r = validator.validate(fc(feats))
        self.assertEqual(r["status"], "FAIL")
    def test_unclosed_ring(self):
        ring = [[-122.30, 37.70], [-122.20, 37.70], [-122.20, 37.80], [-122.30, 37.80]]
        r = validator.validate(fc([poly("u", ring)]))
        self.assertTrue(any("not closed" in e for e in r["errors"]))
    # --- CRS ---
    def test_bad_crs(self):
        r = validator.validate(fc([pt("p", -122.27, 37.80)], crs="EPSG:9999"))
        self.assertTrue(any("Unknown CRS" in w for w in r["warnings"]))
    def test_crs_conflict(self):
        d = {"type": "FeatureCollection", "crs": {"properties": {"name": "EPSG:4326"}}, "metadata": {"crs": "EPSG:2227", "source": "s", "license": "l"}, "features": []}
        r = validator.validate(d)
        self.assertTrue(any("conflict" in e.lower() for e in r["errors"]))
    def test_crs_urn_form_no_conflict(self):
        d = {"type": "FeatureCollection", "crs": {"properties": {"name": "urn:ogc:def:crs:EPSG::4326"}},
             "metadata": {"crs": "EPSG:4326", "source": "s", "license": "l"}, "features": [pt("p", -122.27, 37.80)]}
        r = validator.validate(d)
        self.assertEqual(r["status"], "PASS")
        self.assertEqual(r["info"]["declared_crs"], "EPSG:4326")
    def test_missing_crs_fails(self):
        d = fc([pt("p", -122.27, 37.80)], meta={"crs": None})
        d["metadata"].pop("crs")
        r = validator.validate(d)
        self.assertEqual(r["status"], "FAIL")
        self.assertTrue(any("Missing coordinate reference" in e for e in r["errors"]))
    def test_feet_declared_meters(self):
        r = validator.validate(fc([pt("p", *OAK_M)], crs="EPSG:26943"))
        self.assertNotIn("feet", " ".join(r["errors"]).lower())
        self.assertEqual(r["status"], "PASS")
    def test_meters_declared_feet(self):
        r = validator.validate(fc([pt("p", *OAK_M)], crs="EPSG:2227"))
        self.assertTrue(any("appear meters" in e for e in r["errors"]))
        self.assertEqual(r["status"], "FAIL")
    def test_feet_meters(self):
        r = validator.validate(fc([pt("p", *OAK_FT)], crs="EPSG:26943"))
        self.assertTrue(any("appear feet" in e for e in r["errors"]))
        self.assertEqual(r["status"], "FAIL")
        r2 = validator.validate(fc([pt("p", *OAK_FT)], crs="EPSG:2227"))
        self.assertEqual(r2["status"], "PASS")
    def test_lonlat_out_of_range(self):
        r = validator.validate(fc([pt("p", -122.27, 137.80)]))
        self.assertEqual(r["status"], "FAIL")
    def test_no_oakland_coords_warns(self):
        r = validator.validate(fc([pt("p", -0.12, 51.50)]))
        self.assertTrue(any("Oakland bbox" in w for w in r["warnings"]))
    # --- identity / properties / metadata ---
    def test_duplicate_ids(self):
        r = validator.validate(fc([pt("a", -122.27, 37.80), pt("a", -122.26, 37.81)]))
        self.assertEqual(r["status"], "FAIL")
        self.assertEqual(r["info"]["duplicate_ids"], ["a"])
    def test_missing_name(self):
        r = validator.validate(fc([pt("a", -122.27, 37.80, props={})]))
        self.assertEqual(r["status"], "FAIL")
        self.assertIn(("a", "name"), [tuple(x) for x in r["info"]["missing_properties"]])
    def test_missing_id(self):
        f = {"type": "Feature", "properties": {"name": "x"}, "geometry": {"type": "Point", "coordinates": [-122.27, 37.80]}}
        r = validator.validate(fc([f]))
        self.assertEqual(r["status"], "FAIL")
        self.assertTrue(any(p[1] == "id" for p in r["info"]["missing_properties"]))
    def test_missing_source_license_warn(self):
        d = fc([pt("p", -122.27, 37.80)])
        del d["metadata"]["source"]; del d["metadata"]["license"]
        r = validator.validate(d)
        self.assertEqual(r["status"], "WARN")
        self.assertTrue(any("'source'" in w for w in r["warnings"]))
    def test_registry_unknown_and_mismatch(self):
        reg = {"ids": ["downtown"], "names": {"downtown": "Downtown Oakland"}}
        r = validator.validate(fc([pt("downtown", -122.27, 37.80, props={"name": "Wrong Name"}),
                                   pt("mystery", -122.27, 37.80)]), registry=reg)
        self.assertTrue(any("not in registry" in w for w in r["warnings"]))
        self.assertTrue(any("does not match registry" in w for w in r["warnings"]))
    # --- invalid coordinates (must FAIL, never crash) ---
    def _bad(self, coords):
        f = {"type": "Feature", "id": "a", "properties": {"name": "a"}, "geometry": {"type": "Point", "coordinates": coords}}
        return validator.validate(fc([f]))
    def test_string_coordinate(self):
        self.assertEqual(self._bad(["x", 37.80])["status"], "FAIL")
    def test_bool_coordinate(self):
        self.assertEqual(self._bad([True, 37.80])["status"], "FAIL")
    def test_nan_coordinate(self):
        self.assertEqual(self._bad([float("nan"), 37.80])["status"], "FAIL")
    def test_short_position(self):
        self.assertEqual(self._bad([-122.27])["status"], "FAIL")
    def test_3d_point_ok(self):
        f = {"type": "Feature", "id": "a", "properties": {"name": "a"}, "geometry": {"type": "Point", "coordinates": [-122.27, 37.80, 10]}}
        r = validator.validate(fc([f]))
        self.assertEqual(r["status"], "PASS")
        self.assertEqual(r["info"]["extent"]["min_x"], -122.27)
    def test_geometrycollection_extent(self):
        f = {"type": "Feature", "id": "a", "properties": {"name": "a"},
             "geometry": {"type": "GeometryCollection", "geometries": [{"type": "Point", "coordinates": [-122.27, 37.80]}]}}
        r = validator.validate(fc([f]))
        self.assertEqual(r["status"], "PASS")
        self.assertIn("extent", r["info"])
    # --- structure / CLI ---
    def test_empty_dataset_warns(self):
        r = validator.validate(fc([]))
        self.assertEqual(r["status"], "WARN")
        self.assertTrue(any("no features" in w for w in r["warnings"]))
    def test_not_feature_collection(self):
        r = validator.validate({"type": "Feature", "features": []})
        self.assertEqual(r["status"], "FAIL")
    def test_top_level_not_object(self):
        self.assertEqual(validator.validate([1, 2])["status"], "FAIL")
    def _cli(self, text):
        with tempfile.TemporaryDirectory() as td:
            p = os.path.join(td, "in.geojson")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(text)
            out = os.path.join(td, "report.json")
            proc = subprocess.run([sys.executable, os.path.join(BASE, "validator.py"), p, "--json", out],
                                  capture_output=True, text=True)
            report = None
            if os.path.exists(out):
                with open(out, encoding="utf-8") as fh:
                    report = json.load(fh)
            return proc, report
    def test_malformed_json_cli(self):
        proc, report = self._cli("{bad json")
        self.assertEqual(proc.returncode, 1)
        self.assertNotIn("Traceback", proc.stdout + proc.stderr)
        self.assertEqual(report["status"], "FAIL")
    def test_valid_fixture_cli(self):
        proc = subprocess.run([sys.executable, os.path.join(BASE, "validator.py"),
                               os.path.join(BASE, "fixtures", "valid.geojson"),
                               "--registry", os.path.join(BASE, "registry.example.json")],
                              capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("Status: PASS", proc.stdout)
    def test_large_file(self):
        feats = [pt("p%d" % i, -122.27, 37.80) for i in range(5000)]
        r = validator.validate(fc(feats))
        self.assertEqual(r["status"], "PASS")

if __name__ == "__main__":
    unittest.main()
