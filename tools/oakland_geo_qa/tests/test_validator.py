import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/..")
import validator  # noqa: E402


class TestValidator(unittest.TestCase):
    def _write(self, obj):
        fd, path = tempfile.mkstemp(suffix=".geojson")
        with os.fdopen(fd, "w") as f:
            json.dump(obj, f)
        return path

    def test_valid(self):
        data = {
            "type": "FeatureCollection",
            "crs": "EPSG:4326",
            "source": "x",
            "license": "y",
            "features": [{
                "type": "Feature",
                "id": "a",
                "geometry": {"type": "Point", "coordinates": [-122.27, 37.80]},
                "properties": {"id": "a"}
            }]
        }
        path = self._write(data)
        report = validator.validate_dataset(json.load(open(path)), required_properties=["id"])
        self.assertEqual(report["status"], "PASS")
        os.remove(path)

    def test_invalid_coords(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:4326", "source": "x", "license": "y",
                "features": [{"type": "Feature", "geometry": {"type": "Point", "coordinates": [999, 999]},
                              "properties": {"id": "a"}}]}
        report = validator.validate_dataset(data)
        self.assertEqual(report["status"], "FAIL")

    def test_duplicate_ids(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:4326", "source": "x", "license": "y",
                "features": [
                    {"type": "Feature", "geometry": {"type": "Point", "coordinates": [-122.27, 37.80]}, "properties": {"id": "a"}},
                    {"type": "Feature", "geometry": {"type": "Point", "coordinates": [-122.26, 37.81]}, "properties": {"id": "a"}},
                ]}
        report = validator.validate_dataset(data)
        self.assertIn("a", report["duplicate_ids"])

    def test_missing_metadata(self):
        data = {"type": "FeatureCollection", "features": []}
        report = validator.validate_dataset(data)
        self.assertEqual(report["status"], "FAIL")

    def test_missing_properties(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:4326", "source": "x", "license": "y",
                "features": [{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-122.27, 37.80]}, "properties": {}}]}
        report = validator.validate_dataset(data, required_properties=["id", "name"])
        self.assertIn("id", report["missing_fields"])
        self.assertIn("name", report["missing_fields"])

    def test_conflicting_crs(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:4326", "source": "x", "license": "y",
                "features": [{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-122.27, 37.80]},
                              "properties": {"id": "a", "crs": "EPSG:2227"}}]}
        report = validator.validate_dataset(data)
        self.assertEqual(report["declared_crs"], "CONFLICT")

    def test_feet_vs_meters(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:2227", "source": "x", "license": "y",
                "features": [{"type": "Feature", "geometry": {"type": "Point", "coordinates": [2000000.0, 500000.0]},
                              "properties": {"id": "a"}}]}
        report = validator.validate_dataset(data)
        self.assertEqual(report["status"], "FAIL")

    def test_empty_dataset(self):
        data = {"type": "FeatureCollection", "crs": "EPSG:4326", "source": "x", "license": "y", "features": []}
        report = validator.validate_dataset(data)
        self.assertTrue(len(report["warnings"]) > 0)

    def test_malformed_geojson(self):
        import io
        # simulate via validate_dataset non-dict
        report = validator.validate_dataset("not a dict")
        self.assertEqual(report["status"], "FAIL")


if __name__ == "__main__":
    unittest.main()