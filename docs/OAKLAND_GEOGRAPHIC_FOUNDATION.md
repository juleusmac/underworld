# 1929 GAME ST. — OAKLAND GEOGRAPHIC FOUNDATION (Phase 4, Milestone 1)

**Status:** Phase 4 Milestone 1 Implementation Complete — Awaiting Owner & ChatGPT Review  
**Project Baseline:** `81ac007` (`phase3-m4-online-movement`)  
**Engine / Renderer:** Godot `4.7.2.stable` (`gl_compatibility`)  
**Code Modules:**
- `scripts/shared/oakland_geo_projection.gd` (`OaklandGeoProjection`)
- `scripts/shared/oakland_neighborhood_registry.gd` (`OaklandNeighborhoodRegistry`)
- `scripts/shared/oakland_world_map.gd` (`OaklandWorldMap`)
- `data/world/oakland_geography_v1.json`

---

## 1. Three-Layer Geographic Architecture

To preserve legal clarity, municipal accuracy, and clean game extensibility, Oakland is represented across **three strictly separated geographic layers**:

1. **Layer 1 — Official Municipal Boundary, Exclusions & Hydrography (`layer_1_official_municipal_boundary`)**
   - Full Oakland municipal bounding envelope anchored to U.S. Census TIGER/Line (`PLACEFP = 0653000`, `GEOID = 1600000US0653000`, `ALAND = 144,943,635 m²`, `AWATER = 57,160,794 m²`) extending across San Francisco Bay / Port of Oakland (`-122.342° W`), Emeryville/Berkeley (`37.885° N`), the Contra Costa Hills Ridge (`-122.116° W`), and Oakland International Airport / San Leandro (`37.708° N`).
   - Explicitly separates **City of Piedmont** (`city_of_piedmont`) as an **independent enclave exclusion** rather than merging Piedmont inside Oakland.
   - Explicitly separates **Lake Merritt (`lake_merritt_lagoon`)** (`37.8040614° N, -122.2591035° W`, USGS GNIS) as a tidal lagoon hydrographic polygon rather than buildable terrain.
2. **Layer 2 — Official Planning Areas (`layer_2_official_planning_areas`)**
   - Reflects the City of Oakland General Plan Land Use & Transportation Element (LUTE), OakDOT Geographic Equity Toolbox Planning Areas, and adopted Specific Plans (Downtown Oakland Specific Plan, West Oakland Specific Plan, Lake Merritt Station Area Plan, Estuary Policy Plan, Coliseum Area Specific Plan, North Oakland Hill Area Specific Plan, East Oakland Neighborhoods Initiative):
     - `pa_downtown`, `pa_west_oakland`, `pa_central_lake_merritt`, `pa_waterfront_port`, `pa_north_oakland`, `pa_san_antonio`, `pa_fruitvale`, `pa_coliseum_elmhurst`, `pa_oakland_hills`.
   - Administrative note: Oakland General Plan historical LUTE tables evaluate 12 analytical sub-areas while OakDOT policy summaries aggregate into macro Planning Areas; exact ArcGIS REST feature IDs remain unbundled until raw dataset licensing is audited before M2.
3. **Layer 3 — Internal Game Neighborhood Registry (`layer_3_game_neighborhood_registry`)**
   - Planar non-overlapping partition of **20 game districts** bounded inside Layer 1 (outside Piedmont Enclave & Lake Merritt water) and each linked to a canonical `planning_area_id` in Layer 2.
   - **Initial Playable Region (9 Connected Districts — West Oakland ↔ Downtown ↔ Lake Merritt + Waterfront):**
     1. `downtown_civic_core` *(Civic Core / hosts Block_0_0)*
     2. `uptown_arts` *(19th St / Fox / Paramount / West Grand)*
     3. `old_oakland_chinatown` *(Old Oakland / Chinatown / OMCA / Lake Merritt BART)*
     4. `jack_london_waterfront` *(Embarcadero West / Oakland Estuary Waterfront)*
     5. `west_oakland_prescott` *(West Oakland BART / 7th St / Prescott / Lower Bottoms)*
     6. `west_oakland_acorn_mcclymonds` *(Mandela Pkwy East to I-980 Corridor)*
     7. `adams_point` *(Lakeside / North-West Lake Merritt Shore)*
     8. `lakeshore_grand_lake` *(North-East Lake Merritt / Grand Lake / Lakeshore)*
     9. `cleveland_heights_eastlake` *(East-South Lake Merritt & Channel Transition)*
   - **Full Citywide Expansion Footprint (11 Expansion Districts):**
     `port_of_oakland`, `hoover_foster_pill_hill`, `temescal_north_oakland`, `rockridge_piedmont_ave`, `montclair_north_hills`, `glenview_dimond_laurel`, `san_antonio_brooklyn_basin`, `fruitvale`, `redwood_heights_south_hills`, `east_oakland_coliseum_elmhurst`, `oakland_international_airport`.
   - Zero invented negative social or criminal neighborhood attributes: every entry captures physical streets, architectural eras, urban activity rhythm weights, business archetypes, and simulation streaming/budget profiles cleanly.

---

## 2. Coordinate Reference Systems & Source vs. Game Separation

Every polygon, corridor, benchmark, and landmark record keeps **`source_geometry`** and **`game_geometry`** in separate sub-objects:

| Coordinate Tier | Identifier / CRS | Units | Axis / Orientation | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Source Geodetic** | `EPSG:4326` (WGS84) | Decimal degrees (`lat`, `lon`) | `+Lat = North`, `+Lon = East` | Primary human/portal interchange reference |
| **Municipal Engineering** | `EPSG:2227` / `ESRI:102643` | **U.S. Survey Feet** (`1200/3937 m`) | Easting, Northing (`ftUS`) | NAD83 / California zone 3 LCC (2SP): `SP1=38°26'`, `SP2=37°04'`, `lat0=36°30'`, `lon0=-120°30'`, `FE=2,000,000 m`, `FN=500,000 m` |
| **Source Tangent Plane** | `wgs84_to_source_local_meters_en` | Uncompressed `1:1` meters | `(+East, +North)` | Intermediate metric frame relative to Local Origin |
| **Game World Space** | `GODOT_LOCAL_METERS` | Godot World Meters (`1 unit = 1m` local block scale) | `+X = East`, `-Z = North` (`+Z = South`), `+Y = Elevation Up` | Matches Godot 3D `Vector3.FORWARD = (0,0,-1)` and all verified Phase 3 M3/M4 movement behavior |

### World Origin
- **Provisional Origin (`(0.0, 0.0, 0.0)`):** **`37.8045° N, -122.2714° W`**, **`13.0 m NAVD88`** (*Downtown Oakland Civic Core — 1 Frank H. Ogawa Plaza / Oakland City Hall*).
- Preserves existing Phase 3 `OaklandBlockSpec` (`Block_0_0`, `[-60m..+60m]`) centered at `(0, 0, 0)` without shifting coordinates or breaking collision/spawn tests.

---

## 3. Elevation Datum & Terrain Relief Conversion

- **Authoritative Source Vertical Datum:** **USGS 3DEP (NAVD88, meters)** across `1-meter LiDAR DEM` and `1/3 arc-second (~10m) DEM`.
- **Legacy Municipal Datum Distinction:** Historical Oakland municipal plans sometimes reference legacy **Oakland City Datum** (`+3.00 ft` above `NGVD29`) or tidal **MLLW** (`NAVD88 ≈ +0.12 ft` vs MLLW at Oakland Inner Harbor per NOAA). Mixing raw legacy City Datum numbers directly with NAVD88 introduces multi-foot elevation error; all M1 elevations are normalized exclusively to **NAVD88 meters**.
- **World Y Conversion (`OaklandGeoProjection.elevation_navd88_to_world_y`):**
  $$Y_{\text{world}} = (E_{\text{NAVD88}} - 13.0) \times 0.20$$
  - Downtown Civic Origin (`13.0m`) maps to **`y = 0.0m`** (matching `OaklandBlockSpec.ROAD_TOP_Y = 0.0`).
  - San Francisco Bay (`0.0m`) maps to `y = -2.6m`; Lake Merritt (`1.0m`) maps to `y = -2.4m`; Jack London Waterfront (`3.0m`) maps to `y = -2.0m`.
  - Grizzly Peak Ridge (`536.0m` USGS GNIS) maps to **`y = +104.6m`**, providing dramatic East Bay hills silhouette without creating steep impassable cliffs.
  - Inside flat Downtown blocks, street/building foundation pads normalize smoothly to block local terrain elevation transitions in M2.

---

## 4. Moderate Compression & Prototype Integration

### How Compression Preserves Playable 1:1 Streets Without Breaking `Block_0_0`
1. **Isotropic Macro Compression (`HORIZONTAL_SCALE = 0.25`, `1:4`):**  
   Compresses real city distances uniformly along East and North axes (zero axis shear — Broadway's diagonal angle, Lake Merritt's V-arms, and the Estuary channel retain true geographic geometry):
   - Full Oakland Footprint (~`20.5 km × 19.6 km` real) → **~`5.12 km × 4.91 km`** compressed world meters.
   - Initial Playable Region (Prescott Waterfront to East Lake Merritt & Jack London to Uptown/Adams Point) → **~`1.5 km × 1.0 km`** compressed world footprint (~12×8 blocks across).
2. **Playable 1:1 Block Lattice (`LOCAL_PLAYABLE_BLOCK_SCALE = 1.0`, `120m × 120m` grid):**  
   Individual city blocks (`120m × 120m` per `OaklandBlockSpec`, `12m` streets, `1.76m` character capsule) stay **1:1 human scale** via urban **block consolidation** (one `120m` game block represents 3–4 consolidated historic downtown blocks), preventing doorways, sidewalks, and vehicles from shrinking.
3. **Existing Prototype Inspection (`OaklandBlockSpec` & `generate_oakland_block.gd`):**
   - Inspection confirmed **zero WGS84 or `EPSG:2227` metadata existed anywhere in Phase 3**.
   - Existing signage references `"1929 GAME ST."`, `"GRAND AVE"` (`"Grand/Adams Aves"`), `"Canal Alley"`, `"TELEGRAPH SUITS & SUNDRIES"`, and `"ADAMS CORNER APOTHECARY"`.
   - `Block_0_0` spans `X, Z in [-60.0..+60.0]`, connecting at four cardinal street centerlines (`North (0,0,-60)`, `South (0,0,+60)`, `West (-60,0,0)`, `East (+60,0,0)`, width `12.0m`) to neighbor cells `(0,-1)`, `(0,1)`, `(-1,0)`, `(1,0)`.
   - **Conflict Identified & Left Untouched in M1:** `PlayerKinematics._enforce_block_containment()` (`scripts/shared/player_kinematics.gd:220`) clamps player positions to `OaklandBlockSpec.PLAYER_WORLD_BOUNDS` (`[-59.5..59.5]`), and `oakland_block_collision.tscn` closes `±60m` with `WorldBoundaryWalls`. Both remain **unmodified in M1** and are gated for controlled expansion in Milestone 2+.

---

## 5. Implementation Status Matrix & Decisions Requiring Approval

### Scope Accounting
- **Implemented & Tested:** Projection (`WGS84` / `EPSG:2227 ftUS` / `NAVD88` / `GODOT_LOCAL_METERS`), 3-layer `oakland_geography_v1.json`, `OaklandNeighborhoodRegistry`, `OaklandWorldMap`, planar non-overlap/connectivity/containment automated suite, Compatibility blueprint map preview (`oakland_geo_map_preview.tscn`).
- **Documented Only (Deferred to M2+):** Live ArcGIS `EPSG:2227` street/parcel vector ingest, USGS 3DEP DEM heightfield sampling meshes, M2 road network generation, M3 building library, M4+ pedestrian/traffic/district simulation, widening `PlayerKinematics._enforce_block_containment()`.

### Unresolved Decisions Requiring Owner & ChatGPT Approval
1. **Exact Prototype Real-World Placement (`DECISION_M1_PROTOTYPE_ANCHOR`):**
   - *Candidate A (Provisional M1 Origin):* Downtown Civic Core (`14th & Broadway / 1 Frank H. Ogawa Plaza`, `37.8045° N, -122.2714° W`), preserving `(0,0,0)` cleanly in `downtown_civic_core`.
   - *Candidate B:* Uptown / Grand Ave & Telegraph-Broadway corridor (`~37.8115° N, -122.2680° W`), aligning more literally with prototype sign text `"GRAND AVE"`, `"TELEGRAPH SUITS"`, and `"ADAMS CORNER"` if Block_0_0 represents Uptown/Grand rather than 14th St.
2. **Macro Horizontal Scale Confirmation (`DECISION_M1_MACRO_COMPRESSION_RATIO`):**  
   Confirm `0.25` (`1:4`, ~`5.1 × 4.9 km` full Oakland) vs slightly larger `0.30` / `0.333` before M2 roads freeze inter-district spacing.
3. **Raw Municipal Dataset License Confirmation (`DECISION_M1_MUNICIPAL_DATASET_INGEST`):**  
   Audit individual `data.oaklandca.gov` / ArcGIS REST dataset metadata before ingesting raw city street centerlines or parcel vectors into commercial asset pipelines (current M1 polygons are newly authored game abstractions).
4. **M2 Protected Movement Bounds Unlock (`DECISION_M2_CONTAINMENT_BOUNDS_UPDATE`):**  
   Approve transitioning `PlayerKinematics._enforce_block_containment()` and `CitySimWorld` bounds from single-block `OaklandBlockSpec` to multi-block streamed bounds when M2 connects adjacent blocks.
