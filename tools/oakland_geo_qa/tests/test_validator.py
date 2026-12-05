import json, os, subprocess, sys, tempfile, unittest
BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VAL = os.path.join(BASE, "validator.py")

def run(args):
    return subprocess.run([sys.executable, VAL] + args, capture_output=True, text=True)

class Tests(unittest.TestCase):
    def tmp(self, obj):
        fd, p = tempfile.mkstemp(suffix=".geojson"); 
        with os.fdopen(fd,"w") as f: json.dump(obj, f)
        return p
    def test_valid(self):
        p = os.path.join(BASE, "fixtures", "valid.geojson")
        r = run([p, "--registry", os.path.join(BASE, "registry.example.json")])
        self.assertEqual(r.returncode, 0)
        self.assertIn("PASS", r.stdout)
    def test_malformed(self):
        fd, p = tempfile.mkstemp(suffix=".geojson")
        with os.fdopen(fd,"w") as f: f.write("{bad")
        r = run([p]); self.assertNotEqual(r.returncode, 0)
    def test_empty(self):
        p = self.tmp({"type":"FeatureCollection","metadata":{"crs":"EPSG:4326","source":"s","license":"l"},"features":[]})
        r = run([p]); self.assertIn("WARN", r.stdout)
    def test_dup_ids(self):
        o = {"type":"FeatureCollection","metadata":{"crs":"EPSG:4326","source":"s","license":"l"},"features":[
            {"type":"Feature","id":"a","properties":{"name":"x"},"geometry":{"type":"Point","coordinates":[-122.27,37.80]}},
            {"type":"Feature","id":"a","properties":{"name":"y"},"geometry":{"type":"Point","coordinates":[-122.25,37.80]}}]}
        p = self.tmp(o); r = run([p]); self.assertIn("Duplicate", r.stdout)
    def test_missing_meta(self):
        p = self.tmp({"type":"FeatureCollection","features":[]})
        r = run([p]); self.assertIn("Missing coordinate", r.stdout)
    def test_missing_props(self):
        o = {"type":"FeatureCollection","metadata":{"crs":"EPSG:4326","source":"s","license":"l"},"features":[
            {"type":"Feature","id":"a","properties":{},"geometry":{"type":"Point","coordinates":[-122.27,37.80]}}]}
        p = self.tmp(o); r = run([p]); self.assertIn("Missing properties", r.stdout)
    def test_feet_meters(self):
        o = {"type":"FeatureCollection","metadata":{"crs":"EPSG:26943","source":"s","license":"l"},"features":[
            {"type":"Feature","id":"a","properties":{"name":"x"},"geometry":{"type":"Point","coordinates":[6500000,2000000]}}]}
        p = self.tmp(o); r = run([p]); self.assertIn("feet", r.stdout.lower())
    def test_invalid_coords(self):
        o = {"type":"FeatureCollection","metadata":{"crs":"EPSG:4326","source":"s","license":"l"},"features":[
            {"type":"Feature","id":"a","properties":{"name":"x"},"geometry":{"type":"Point","coordinates":[999,37.80]}}]}
        p = self.tmp(o); r = run([p]); self.assertNotEqual(r.returncode, 0)
    def test_json_output(self):
        p = os.path.join(BASE, "fixtures", "valid.geojson")
        fd, jp = tempfile.mkstemp(suffix=".json")
        os.close(fd)
        r = run([p, "--json", jp])
        self.assertEqual(r.returncode, 0)
        data = json.load(open(jp))
        self.assertIn("status", data)

if __name__ == "__main__":
    unittest.main()