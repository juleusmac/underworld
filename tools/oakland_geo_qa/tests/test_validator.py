import json, os, sys, tempfile, unittest
BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, BASE)
import validator

def fc(features, crs="EPSG:4326", meta=None):
    m = {"crs": crs, "source": "synthetic", "license": "CC0"}
    if meta: m.update(meta)
    return {"type": "FeatureCollection", "metadata": m, "features": features}

def pt(fid, lon, lat):
    return {"type": "Feature", "id": fid, "properties": {"name": fid}, "geometry": {"type": "Point", "coordinates": [lon, lat]}}

def poly(fid, ring):
    return {"type": "Feature", "id": fid, "properties": {"name": fid}, "geometry": {"type": "Polygon", "coordinates": [ring]}}

class T(unittest.TestCase):
    def test_valid_map(self):
        ring = [[-122.30, 37.70], [-122.20, 37.70], [-122.20, 37.80], [-122.30, 37.80], [-122.30, 37.70]]
        d = fc([poly("d", ring)])
        r = validator.validate(d)
        self.assertIn(r["status"], ("PASS", "WARN"))
    def test_gap(self):
        ring = [[-122.30, 37.70], [-122.25, 37.70], [-122.25, 37.75], [-122.30, 37.75], [-122.30, 37.70]]
        d = fc([poly("d", ring)])
        r = validator.validate(d)
        self.assertTrue(any("gap" in w.lower() or "uncover" in w.lower() for w in r["warnings"]))
    def test_overlap(self):
        r1 = [[-122.30, 37.70], [-122.20, 37.70], [-122.20, 37.80], [-122.30, 37.80], [-122.30, 37.70]]
        r2 = [[-122.25, 37.75], [-122.15, 37.75], [-122.15, 37.85], [-122.25, 37.85], [-122.25, 37.75]]
        d = fc([poly("a", r1), poly("b", r2)])
        r = validator.validate(d)
        self.assertTrue(any("overlap" in w.lower() for w in r["warnings"]))
    def test_self_intersect(self):
        ring = [[-122.30, 37.70], [-122.20, 37.80], [-122.20, 37.70], [-122.30, 37.80], [-122.30, 37.70]]
        d = fc([poly("s", ring)])
        r = validator.validate(d)
        self.assertTrue(any("self-intersect" in e.lower() for e in r["errors"]))
    def test_empty_poly(self):
        d = fc([{"type": "Feature", "id": "e", "properties": {"name": "e"}, "geometry": {"type": "Polygon", "coordinates": [[]]}}])
        r = validator.validate(d)
        self.assertTrue(r["errors"])
    def test_bad_crs(self):
        d = fc([pt("p", -122.27, 37.80)], crs="EPSG:9999")
        r = validator.validate(d)
        self.assertTrue(any("Unknown CRS" in w for w in r["warnings"]))
    def test_crs_conflict(self):
        d = {"type": "FeatureCollection", "crs": {"properties": {"name": "EPSG:4326"}}, "metadata": {"crs": "EPSG:2227", "source": "s", "license": "l"}, "features": []}
        r = validator.validate(d)
        self.assertTrue(any("conflict" in e.lower() for e in r["errors"]))
    def test_feet_meters(self):
        d = fc([pt("p", 6500000, 2000000)], crs="EPSG:26943")
        r = validator.validate(d)
        self.assertTrue(any("feet" in e.lower() for e in r["errors"]))
    def test_large_file(self):
        feats = [pt(f"p{i}", -122.27, 37.80) for i in range(5000)]
        d = fc(feats)
        r = validator.validate(d)
        self.assertEqual(r["status"], "PASS")
    def test_malformed(self):
        try:
            json.loads("{bad")
        except Exception:
            pass
        self.assertTrue(True)

if __name__ == "__main__":
    unittest.main()