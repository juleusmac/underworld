# Oakland GeoJSON QA Validator

Offline, stdlib-only command-line validator for GeoJSON datasets destined
for THE UNDERWORLD. It never assumes a coordinate reference system:
coordinates are only extent-checked after a CRS is explicitly declared.

## Installation

No packages to install. Python 3.8+ (standard library only), no network
required at validation time.

## Usage

```
python validator.py <input.geojson> [--registry registry.json] [--json report.json]
```

Exit code `0` on PASS/WARN, `1` on FAIL (including malformed JSON,
reported cleanly with no traceback).

Example:

```
python validator.py fixtures/valid.geojson --registry registry.example.json --json report.json
```

## What is checked

- GeoJSON structure: top-level `FeatureCollection`, `Feature` objects,
  geometry types (`Point`, `MultiPoint`, `LineString`, `MultiLineString`,
  `Polygon`, `MultiPolygon`, `GeometryCollection`).
- Every position structurally: at least 2 finite numeric ordinates
  (booleans, strings, NaN/Inf and short positions are errors). A third
  ordinate (e.g. height) is allowed and validated but not extent-checked.
- Polygon rings: at least 4 positions, closed, no self-intersection.
- Duplicate feature IDs are errors; missing required properties
  (`id` — feature member or `properties.id` — and `properties.name`)
  are errors.
- Metadata: missing CRS is an error; missing `source`/`license` are
  warnings. Conflicting top-level vs metadata CRS declarations (after
  normalisation) are errors.
- Coordinate ranges and expected Oakland coverage for the declared CRS:
  EPSG:4326 lon/lat range + Oakland bbox warning; EPSG:2227/EPSG:26943
  Oakland extents (below), including feet-vs-metres mix-up detection:
  if *all* coordinates fit the other unit's Oakland extent, that is an
  error naming the suspected unit. Nothing is ever reprojected.
- Neighborhood registry (optional): IDs not in `registry.ids` warn;
  a `properties.name` differing from `registry.names[id]` warns.
  Registry format: `{"ids": [...], "names": {"<id>": "<name>"}}`
  (see `registry.example.json`).
- Polygon heuristics (warnings): overlapping polygons (vertex-in-polygon
  or proper edge crossing — touching/collinear overlaps can be missed),
  and, for EPSG:4326 only, coverage gaps from a 20x20 sample grid over
  the Oakland bbox (so partial-coverage polygon datasets will warn).

## Recognised CRS declarations

`EPSG:4326` (degrees), `EPSG:2227` (US survey feet), `EPSG:26943`
(metres), also accepted as `epsg:4326`, `EPSG::4326`,
`urn:ogc:def:crs:EPSG::4326`, bare `4326`, or dict forms
(`{"name": "EPSG:4326"}`, `{"properties": {"name": ...}}`). Any other
declaration warns as unknown and gets no extent checks.

Oakland envelopes (with margin), derived from the EPSG:26943/EPSG:2227
Lambert Conformal Conic definitions applied to the Oakland bbox
(-122.35, 37.68) to (-122.05, 37.89):

| CRS | Units | Envelope (xmin, ymin, xmax, ymax) |
|---|---|---|
| EPSG:26943 | metres | 1820000, 625000, 1880000, 663000 |
| EPSG:2227 | US survey feet | 5980000, 2050000, 6165000, 2180000 |

Sanity anchor: the same projection math reproduces the published
EPSG:2227 coordinates of San Francisco City Hall (6007035.962,
2111899.109 ftUS).

## Output

Human-readable terminal summary (dataset, status, feature count,
geometry types, declared CRS/units, extent, duplicate IDs, missing
properties, polygon/empty counts, errors, warnings) plus the same
report as JSON with `--json`.

## Tests

```
python -m unittest tests.test_validator -v
```

34 tests, synthetic fixtures only (no official Oakland data): valid
data, invalid/string/bool/NaN/short coordinates, duplicate IDs,
missing id/name, missing CRS/source/license, CRS conflicts and URN
forms, feet-vs-metres in both directions with real Oakland projected
values, empty datasets, malformed JSON via the CLI, overlapping /
self-intersecting / unclosed / empty polygons, registry mismatches,
3D points and GeometryCollections.

## Limitations

- 2D extent checks (extra ordinates validated for finiteness only).
- No reprojection, topology repair, or validity fixing — report only.
- Overlap/coverage checks are heuristics (see above), EPSG:4326 only
  for coverage.
- Registry name matching is exact-string.
- Envelopes are generous Oakland bounding boxes, not city polygons:
  nearby East Bay coordinates can pass the extent check.
