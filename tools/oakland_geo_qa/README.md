# Oakland GeoJSON QA Validator

Offline, stdlib-only command-line validator for GeoJSON datasets.

## Usage

```
python validator.py <input.geojson> [--registry registry.json] [--json report.json]
```

Exit code 0 on PASS/WARN, 1 on FAIL.

## Tests

```
python -m unittest tests.test_validator -v
```

## Dependencies

Python 3.8+ (standard library only). No network required.
