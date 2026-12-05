# WEST OAKLAND GEOGRAPHIC RECREATION — ACORN & CYPRESS VILLAGE / PERALTA VILLA

**Branch:** `neon/west-oakland-acorn-cypress-geo` (isolated worktree off M2/M1 base `30c5b9a`)  
**Engine & Renderer:** Godot `4.7.2.stable` — Compatibility (`gl_compatibility` / OpenGL 3.3)  
**World Setting (LOCKED):** Modern-Day Contemporary West Oakland

---

## 1. Source Datasets & Provenance

| Dataset | Agency / Source | Endpoint / Reference | Native CRS / Datum | License / Policy |
| :--- | :--- | :--- | :--- | :--- |
| **Building Footprints, Street Network, Parking, Courtyards, Parks** | OpenStreetMap Contributors | `https://overpass-api.de/api/interpreter` (queried `2026-12-05`) | `EPSG:4326` (WGS84 decimal degrees) | ODbL (attribution required) |
| **Terrain Elevation Grid (117/117 verified points)** | U.S. Geological Survey (USGS) National Map 3DEP | `https://epqs.nationalmap.gov/v1/json` (queried `2026-12-05`) | `EPSG:4326` horizontal, **`NAVD88`** meters vertical | Public Domain (`17 U.S.C. § 105`) |

### Verified Key OSM Features Used
- **Town Center At Acorn (Acorn Redevelopment Site):** `OSM way/43919803` — Bounded by **Adeline St (W), Filbert St (E), 8th St (S), 10th St (N)** (`161` surveyed building footprints, `9` parking lots, `22` internal walkways/access roads, `50,354.7 m²`).
- **Cypress Village / Kirkham Corridor (10th–14th St):** Derived from verified OSM street intersections (`10th & Mandela`, `14th & Mandela`, `10th & Kirkham`, `12th & Kirkham`, `Kirkham Ct`) — Bounded by **Mandela Pkwy (W), Kirkham St / Union Corridor (E), 10th St (S), 14th St (N)** (`116` surveyed building footprints, `70,710.1 m²`).
- **Peralta Villa (Adjacent Housing Community):** `OSM way/28714774` — Bounded by **Mandela Pkwy (W), Union St (E), 8th St (S), 12th St (N)** (`188` surveyed building footprints, `25` parking lots, `68,543.0 m²`).
- **Cypress Freeway Memorial Park:** `OSM way/25001705` — West side of **Mandela Pkwy & 14th St** (`4,411.5 m²`).
- **Surrounding West Oakland Context:** `938` additional real OSM building footprints, `1,012` real road/sidewalk/access-road polylines, `73` parking lots, and `445` park/courtyard/green polygons across the study envelope (`37.8039–37.8116° N`, `-122.2942–-122.2828° W`).

---

## 2. Coordinate System, M1 Projection Standard & Terrain Datum

All coordinates use the **approved Phase 4 M1 `OaklandGeoProjection`** standard (`scripts/shared/oakland_geo_projection.gd`) — **zero arbitrary local origins**:
- **Approved World Origin (Candidate A — Downtown Civic Core):** `37.8045° N, -122.2714° W`, `13.0 m NAVD88` → Godot `(0, 0, 0)`.
- **Forward Projection:** Exact 64-bit GRS80 3D ECEF → Local Tangent ENU (`OaklandGeoProjection.wgs84_to_enu_meters_exact`), Godot axes `+X = East`, `-Z = North`, `+Y = elev_navd88_m - 13.0`.
- **Both `1:1` Real ENU Meters and `0.25 / 0.20` M1 Macro Coordinates** are stored in `data/world/west_oakland_acorn_cypress_geo_v1.json`:

| Site | WGS84 Center (`lat, lon`) | USGS 3DEP Elevation (NAVD88) | Exact `1:1` ENU Meters (`X, Y, Z`) | M1 Macro (`0.25 / 0.20`) |
| :--- | :---: | :---: | :---: | :---: |
| **Acorn (`Town Center At Acorn`)** | `37.805375, -122.285889` | `7.956 m` | `(-1276.17, -5.04, -97.12)` | `(-319.04, -1.01, -24.28)` |
| **Cypress Village (`10th–14th St`)** | `37.809131, -122.290923` | `6.481 m` | `(-1718.57, -6.52, -514.22)` | `(-429.64, -1.30, -128.55)` |
| **Peralta Villa (`way/28714774`)** | `37.807291, -122.291167` | `6.514 m` | `(-1740.31, -6.49, -309.94)` | `(-435.08, -1.30, -77.49)` |
| **Cypress Freeway Memorial Park** | `37.810427, -122.292524` | `5.803 m` | `(-1859.07, -7.20, -657.98)` | `(-464.77, -1.44, -164.49)` |

- **Verified West Oakland Terrain Relief (`117/117` USGS 3DEP NAVD88 points):** Ranges from **`3.013 m`** (western bay-plain edge) to **`11.757 m`** (eastern Adeline/Market side), sloping naturally downward from Acorn (`7.96 m`) → Peralta Villa (`6.51 m`) → Cypress Village (`6.48 m`) → Cypress Freeway Memorial Park (`5.80 m`). No invented hills; no artificial flattening.

---

## 3. Historic Cypress Freeway Corridor vs. Present-Day Mandela Parkway

- **Present-Day Roadway (Modeled):** **Mandela Parkway** is modeled strictly as its modern-day divided surface boulevard (separate northbound and southbound asphalt carriageways flanking a wide landscaped central greenway median, bordered by **Cypress Freeway Memorial Park** at 14th St).
- **Historic Cypress Street Viaduct (I-880, 1957–1989):** Collapsed in the 1989 Loma Prieta earthquake and was replaced by modern Mandela Parkway. Its historical alignment is documented exclusively as non-intrusive metadata in `west_oakland_acorn_cypress_geo_v1.json` (`historic_vs_modern_corridor`) and is **never** rendered as an elevated freeway.

---

## 4. Documented Uncertainties & Limitations

1. **NAD83 vs. WGS84 Horizontal Realization Offset (`~1.1–1.4 m`):** OSM vectors are `EPSG:4326` (WGS84) while USGS 3DEP/State Plane references `NAD83`. Consistent with M1's documented datum policy, this `~1.1–1.4 m` regional offset is acknowledged and not hidden behind a fabricated constant shift.
2. **Building Height Provenance:** While all **`1,403` building footprints** come directly from real OSM polygons (`0` invented footprints), OSM explicitly tags `height` on `257` buildings and `building:levels` on `8` buildings in the study area. The remaining footprints (`161` in Acorn, `52` in Cypress/Peralta, `925` context) use clearly tagged residential defaults (`8.8 m` Acorn 2–3 story townhouses, `8.2 m` Cypress/Peralta 2–3 story housing, `7.6 m` context) recorded in each building's `height_source` field so future LiDAR DSM/nDSM height ingestion can replace defaults cleanly.
3. **Northern 12th–14th St Block Classification:** Between 12th and 14th St east of Mandela Parkway, OSM includes large commercial/school/industrial footprints alongside Kirkham Ct / Cypress Village residential parcels; the boundary polygon captures the full owner-specified `10th–14th St, Kirkham–Mandela Pkwy` study envelope for owner inspection prior to parcel-level architectural detailing.
4. **Architectural Detailing Deferred Pending Geographic Approval:** Footprints are intentionally rendered as clean, color-coded massing extrusions (`Acorn` terracotta/orange outline, `Cypress Village` blue-slate/cyan outline, `Peralta Villa` sand/gold outline, `Context` neutral gray) so street relationships, courtyards, parking, and footprints can be verified first per owner instructions.
