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
| `src_oakland_gis_2227` | City of Oakland (`oaklandca.gov`, `data.oaklandca.gov`, OakDOT, Planning & Building) | General Plan LUTE, Downtown Oakland Specific Plan (DOSP), West Oakland Specific Plan, Lake Merritt Station Area Plan, Estuary Policy Plan, Coliseum Area Specific Plan, City Limits / Parcels / OakDOT Planning Areas Layer | **`NAD83 / California zone 3` (`EPSG:2227` / `ESRI:102643`)**; Portal exports also served in `EPSG:4326` | **U.S. Survey Feet** (`1 ftUS = 1200/3937 m`) on enterprise ArcGIS services | Legacy municipal drawings note **Oakland City Datum** (`+3.00 ft` vs `NGVD29`); **distinct from NAVD88** |
| `src_bart_transit` | BART / 511 Regional (`bart.gov`) | Official Oakland transit station civic addresses (`12th St / City Center`, `19th St`, `West Oakland`, `Lake Merritt`, `Fruitvale`, `Rockridge`) | WGS84 / SPCS83 Regional Index | Meters / Decimal Degrees | Surface station level |

---

## 2. Commercial Game Redistribution & Legal Compliance Audit

1. **U.S. Census Bureau TIGER/Line & USGS 3DEP / GNIS & NOAA Coastal DEMs:**
   - **Copyright Status:** Works of the U.S. Federal Government (**17 U.S.C. § 105**) are **not subject to copyright protection in the United States** and reside cleanly in the **Public Domain**.
   - **Commercial Game Policy:** **Approved** for derivation, transformation, offline processing, and commercial game distribution with standard agency attribution (`U.S. Census Bureau`, `USGS 3DEP / GNIS`, `NOAA`).
2. **City of Oakland Open Data (`data.oaklandca.gov`) & Enterprise ArcGIS Services:**
   - **Status Nuance:** While several individual portal datasets (including specific Oakland zoning metadata entries) designate **"Public Domain"** with broad `"as-is / no warranty"` terms, individual geospatial datasets across Open Data / ArcGIS Experience Builder vary (some marked `"unspecified"`, or relying on third-party Esri basemap tiles/imagery which are **non-redistributable**).
   - **Milestone 1 Policy:** **No raw City of Oakland shapefile, Esri basemap tile, or third-party vendor vector dump is bundled into this repository.** All vector boundary rings inside `data/world/oakland_geography_v1.json` are **newly authored, simplified polygonal abstractions** guided by public planning documents and factual coordinates (`oaklandca.gov`, Census TIGER, USGS GNIS, BART), eliminating ODbL share-alike obligations and proprietary tile infringement.
   - **Milestone 2 Gate:** Before running automated bulk ingestion on `OakDOT Street Centerlines` or `City Parcels` (`EPSG:2227` REST endpoints), inspect and record the exact per-dataset license tag from the live metadata page.
3. **OpenStreetMap (OSM / ODbL 1.0) Explicit Exclusion as Primary Redistribution Data:**
   - Crowdsourced OSM databases carry **ODbL share-alike** terms if raw vector extracts are bundled inside game assets, and therefore **raw OSM extracts are not used or embedded** in M1.
