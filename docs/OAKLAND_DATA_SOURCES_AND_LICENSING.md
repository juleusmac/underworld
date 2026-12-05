# Oakland Geographic Data Sources, Coordinate References & Commercial Redistribution Audit

**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Milestone:** Phase 4 — Milestone 1 (Oakland Geographic Foundation)  
**Policy Rule:** Primary municipal, county, state, and federal geographic agencies only. Wikipedia and unverified community crowd-edits are **not** used as boundary or licensing authorities.

---

## 1. Source Registry, Spatial References & Units

| Source ID | Agency / Publisher | Dataset / Reference | Native CRS & Datum | Native Units | Vertical Datum |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `src_census_tiger_0653000` | U.S. Census Bureau (`census.gov`) | TIGER/Line Incorporated Place — Oakland city, CA (`PLACEFP=0653000`, `GEOID=1600000US0653000`, `ALAND=144,943,635 m²`, `AWATER=57,160,794 m²`, internal point `+37.7698464, -122.2256900`) | `NAD83` (`EPSG:4269`) | Decimal degrees & `m²` | N/A |
| `src_usgs_3dep_gnis` | U.S. Geological Survey (`usgs.gov`) | 3D Elevation Program (`3DEP`: `1-meter LiDAR DEM` & `1/3 arc-sec ~10m DEM`) & Geographic Names Information System (`GNIS`: Lake Merritt `37.8040614, -122.2591035`; Oakland Harbor `37.7893726, -122.2663581`; Grizzly Peak `37.8821477, -122.2335794`; San Leandro Bay `37.7507623, -122.2244126`) | `NAD83` UTM / Geographic (`EPSG:4269`) | **Meters** | **NAVD88** |
| `src_noaa_tidal_bay` | NOAA / National Ocean Service (`noaa.gov`) | San Francisco Bay `1/3 arc-second` Coastal DEM, Oakland Inner Harbor Tidal Station (`NAVD88 ≈ +0.12 ft` vs MLLW, local MHHW `~1.94–1.98m` above MLLW), NOAA Station KOAK (`~37.7213, -122.2207`) | `NAD83` | **Meters** / Tidal Feet notes | **NAVD88 / MLLW** |
| `src_oakland_gis_2227` | City of Oakland (`oaklandca.gov`, `data.oaklandca.gov`, OakDOT, Planning & Building) | General Plan LUTE, Downtown Oakland Specific Plan (DOSP), West Oakland Specific Plan, Lake Merritt Station Area Plan, Estuary Policy Plan, Coliseum Area Specific Plan, City Limits / Parcels / OakDOT Planning Areas Layer | **`NAD83 / California zone 3` (`EPSG:2227` / `ESRI:102643` ftUS; metric equivalent `EPSG:26943` m)**; Portal exports also served in `EPSG:4326` | **U.S. Survey Feet** (`1 ftUS = 1200/3937 m`) on enterprise ArcGIS services (**Meters** on `EPSG:26943`) | Legacy municipal drawings note **Oakland City Datum** (`+3.00 ft` vs `NGVD29`); **distinct from NAVD88** |
| `src_bart_transit` | BART / 511 Regional (`bart.gov`) | Official Oakland transit station civic addresses (`12th St / City Center`, `19th St`, `West Oakland`, `Lake Merritt`, `Fruitvale`, `Rockridge`) | WGS84 / SPCS83 Regional Index | Meters / Decimal Degrees | Surface station level |

---

## 1A. Geodetic Datum & Precision Policy

- **`EPSG:4269` (`NAD83`) vs `EPSG:4326` (`WGS84`):** `EPSG:2227` (`ftUS`) and `EPSG:26943` (`meters`) both use the GRS80 ellipsoid (`a = 6,378,137.0 m`, `1/f = 298.257222101`) over **NAD83**. In the San Francisco Bay Area, modern realizations of `NAD83` and `WGS84`/`ITRF` differ horizontally by `~1.1–1.4 m` depending on realization and epoch (`~0.025 m/yr`). M1 does **not** assume a fixed universal shift; generalized district polygons tolerate this offset within multi-hundred-meter bounds, whereas M2+ survey-grade ingest must apply NGS `HTDP`, `NADCON 5.0`, or explicit Helmert transforms.
- **64-Bit Precision Requirement:** Forward/inverse State Plane routines (`wgs84_to_epsg26943_m_exact`, `wgs84_to_epsg2227_ftus_exact`, and inverses) compute and return **64-bit IEEE-754 `float` Dictionaries** (`< 1e-6 m` round-trip error) because 32-bit `Vector2` coordinates suffer `~0.07 m` ULP quantization around `~6.05M ftUS`.

---

## 2. Commercial Game Redistribution & Legal Compliance Audit

1. **U.S. Census Bureau TIGER/Line & USGS 3DEP / GNIS & NOAA Coastal DEMs:**
   - **Copyright Status:** Works of the U.S. Federal Government (**17 U.S.C. § 105**) are **not subject to copyright protection in the United States** and reside cleanly in the **Public Domain**.
   - **Commercial Game Policy:** **Approved** for derivation, transformation, offline processing, and commercial game distribution with standard agency attribution (`U.S. Census Bureau`, `USGS 3DEP / GNIS`, `NOAA`).
2. **City of Oakland Open Data (`data.oaklandca.gov`) & Municipal GIS Services (LOCKED: STRICTLY REFERENCE-ONLY):**
   - **Owner Policy Lock:** City of Oakland, OakDOT, ArcGIS, parcel, and planning GIS datasets are **strictly reference-only** unless specific dataset licensing and commercial reuse rights are independently verified.
   - **Milestone 1 Compliance:** **Zero raw City of Oakland shapefiles, ArcGIS REST dumps, parcels, or Esri basemap tiles are bundled or ingested into this repository.** All vector boundary rings inside `data/world/oakland_geography_v1.json` are **newly authored, generalized game-world abstractions** guided by public planning policy documents and public-domain federal/transit reference coordinates.
   - **Milestone 2 Gate:** Before automated bulk ingestion of `OakDOT Street Centerlines` or municipal GIS layers in M2, each dataset's exact commercial redistribution clearance must be audited and documented first.
3. **OpenStreetMap (OSM / ODbL 1.0) & World Setting Policy:**
   - Crowdsourced OSM databases carry **ODbL share-alike** terms if raw vector extracts are bundled inside game assets, so **raw OSM extracts are excluded**.
   - Per Owner mandate, all data schemas and downstream art/asset guidance target a **modern-day contemporary (`modern_day_contemporary`)** Oakland RPGMMO (`"1929"` is brand/title only).
