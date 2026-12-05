# 1929 GAME ST. — OAKLAND GEOGRAPHIC FOUNDATION (Phase 4, Milestone 1)

**Status:** Phase 4 Milestone 1 Corrected & Ready for Verification Review (Branch `hydro/phase4-m1-corrections` off `525411b`)  
**Project Baseline:** `525411b` (`phase4-m1-oakland-geography`)  
**Engine / Renderer:** Godot `4.7.2.stable` (`gl_compatibility`)  
**World Setting / Era (LOCKED):** **`modern_day_contemporary` (Present-Day Modern Oakland).** *THE UNDERWORLD* is a modern urban crime RPGMMO; **`"1929"` is strictly part of the brand/title (`1929 GAME ST.`), NEVER a historical 1920s era.** Zero 1920s vehicles, architecture, wardrobe, street lighting, or technology defaults are permitted in Phase 4+ specs or asset pipelines.
**Code Modules:**
- `scripts/shared/oakland_geo_projection.gd` (`OaklandGeoProjection`)
- `scripts/shared/oakland_neighborhood_registry.gd` (`OaklandNeighborhoodRegistry`)
- `scripts/shared/oakland_world_map.gd` (`OaklandWorldMap`)
- `data/world/oakland_geography_v1.json`

---

## 1A. Owner-Locked World Specification Decisions

1. **Modern-Day Setting Lock (`WORLD_ERA = "modern_day_contemporary"`):**
   - Oakland is built as a **present-day modern city**. Existing preserved civic landmarks (e.g., City Hall, Fox/Paramount theatre marquees, older bay-front houses) exist strictly as surviving adaptive-reuse buildings inside contemporary modern Oakland. All default vehicles, clothing, mobile/commerce technology, LED street lighting, port gantry cranes, BART plazas, and city architecture belong to the modern era.
2. **Prototype Origin Anchor (`Candidate A — Downtown Civic Core`, LOCKED):**
   - Geographic World Origin `(0, 0, 0)` is locked at **`37.8045° N, -122.2714° W`**, **`13.0 m NAVD88`**.
   - Existing Phase 3 **`Block_0_0`** (`[-60.0..+60.0]` m) remains centered at `(0, 0, 0)`. Its fictional signage (`"1929 GAME ST."`, `"GRAND AVE"`, `"Canal Alley"`, `"OAKLAND TRUST & EXCHANGE"`, `"TELEGRAPH SUITS & SUNDRIES"`, `"ADAMS CORNER APOTHECARY"`, `"COPPER KETTLE DINER"`, `"THE UNDERWORLD CLUB"`) stays preserved as original game-world flavor rather than claiming 1:1 recreation of a real intersection. Candidate B (Uptown / Grand & Telegraph) was evaluated and rejected.
3. **Horizontal Macro Compression (`0.25` / `1:4`, LOCKED) + `1:1` Local Playable Blocks (`120m × 120m`):**
   - Inter-district macro distances use `0.25` isotropic scaling (`LOCAL_PLAYABLE_BLOCK_SCALE = 1.0`, `120m × 120m` canonical blocks, `12m` roadways, `4m` sidewalks, `4.4 / 7.6 m/s` character speeds).
4. **Municipal GIS Licensing (`REFERENCE-ONLY`, LOCKED):**
   - City of Oakland, OakDOT, ArcGIS, parcel, and planning GIS datasets remain **reference-only** and are never bundled raw unless individual dataset commercial reuse licenses are explicitly verified.
5. **Containment & Movement Stability (`M2+ GATE`, LOCKED):**
   - Phase 3 `PlayerKinematics._enforce_block_containment()` (`±59.5m`) and `oakland_block_collision.tscn` `±60m` boundary walls remain **unmodified in M1** and are authorized only for Phase 4 M2 expansion.

---

## 1. Three-Layer Geographic Architecture

To preserve legal clarity, municipal accuracy, and clean game extensibility, Oakland is represented across **three strictly separated geographic layers**:

1. **Layer 1 — Official Municipal Boundary, Exclusions & Hydrography (`layer_1_official_municipal_boundary`)**
   - Full Oakland municipal bounding envelope anchored to U.S. Census TIGER/Line (`PLACEFP = 0653000`, `GEOID = 1600000US0653000`, `ALAND = 144,943,635 m²` / `144.94 km²`, `AWATER = 57,160,794 m²` / `57.16 km²`, total `202.10 km²`) extending across San Francisco Bay / Port of Oakland (`-122.342° W`), Emeryville/Berkeley (`37.885° N`), the Contra Costa Hills Ridge (`-122.116° W`), and Oakland International Airport / San Leandro (`37.708° N`).
   - **Planar Mosaic Completeness & Area Accounting:** All 20 game neighborhoods + Piedmont Enclave (`~3.80 km²` real) + Lake Merritt Lagoon (`~0.96 km²` real) tile the `layer_1` outer footprint (`~185.48 km²` real / `11,592,775.68 m²` world) with **`0` unmatched half-edges**, **`0.0 m²` area conservation residual**, and **`0` uncovered buildable grid points**. The `~35.8 km²` difference between generalized 20-district area (`~180.73 km²` real) and Census land-only `ALAND` (`144.94 km²`) reflects simplified Outer/Middle Harbor & San Leandro Bayshore shoreline chords enclosing shallow harbor/tidal basins within Oakland municipal limits (`< 202.10 km²` total land+water), verified strictly without distorting districts to artificially match `ALAND`.
   - Explicitly separates **City of Piedmont** (`city_of_piedmont`) as an **independent enclave exclusion** and **Lake Merritt (`lake_merritt_lagoon`)** (`37.8040614° N, -122.2591035° W`, USGS GNIS) as non-terrestrial water.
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

| Coordinate Tier | Identifier / CRS | Units | Precision & Orientation | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Source Geodetic** | `EPSG:4326` (WGS84) & `EPSG:4269` (NAD83) | Decimal degrees (`lat`, `lon`) | **64-bit `float`**; `+Lat = North`, `+Lon = East` | Distinct geodetic datums; see Datum Policy below |
| **Metric State Plane** | **`EPSG:26943`** (NAD83 / California zone 3) | **Meters (`EPSG:9001`)** | **64-bit `float` `Dictionary`** (`< 1e-6 m` round-trip) | `SP1=38°26'`, `SP2=37°04'`, `lat0=36°30'`, `lon0=-120°30'`, `FE=2,000,000 m`, `FN=500,000 m` |
| **Municipal Engineering** | **`EPSG:2227` / `ESRI:102643`** (NAD83 / CA zone 3 ftUS) | **U.S. Survey Feet** (`1200/3937 m`) | **64-bit `*_exact()`** (`< 1e-6 m` round-trip); legacy `Vector2` quantized `~0.07 m` | Identical GRS80 LCC 2SP constants converted via `3937/1200`; avoids 32-bit `Vector2` mantissa loss at `6.05M ftUS` |
| **Source Tangent Plane** | `wgs84_to_source_local_meters_en` | Uncompressed `1:1` meters | `(+East, +North)` relative to Local Origin | Local tangent linearization valid across Oakland's `±12 km` extent |
| **Game World Space** | `GODOT_LOCAL_METERS` | Godot World Meters (`1 unit = 1m` local block scale) | `+X = East`, `-Z = North` (`+Z = South`), `+Y = Up` | Matches Godot 3D `Vector3.FORWARD = (0,0,-1)` and verified Phase 3 M3/M4 movement |

### Datum Transformation Policy (`EPSG:4269` NAD83 vs `EPSG:4326` WGS84)
- Projection equations for `EPSG:26943` and `EPSG:2227` operate on the **GRS80 ellipsoid** (`a = 6,378,137.0 m`, `1/f = 298.257222101`) referenced to **`NAD83 (EPSG:4269)`**.
- In California / San Francisco Bay Area, modern realizations of `NAD83` (e.g., `NAD83(2011)`) and `WGS84`/`ITRF` differ horizontally by **`~1.1–1.4 m`** depending on realization and tectonic epoch (~`0.025 m/yr` Pacific-plate motion). **M1 does NOT assume a fixed universal constant shift**, and never silently relabels surveyed points.
- Treating `EPSG:4269` and `EPSG:4326` as coincident in M1 is explicitly bounded as a generalized macro approximation (multi-hundred-meter neighborhood boundaries tolerate `~1.4 m` datum variance). When ingesting survey-grade LiDAR DEMs or OakDOT parcel vectors in M2+, pipelines must apply explicit epoch/realization transforms (**NGS `HTDP`**, **`NADCON 5.0`**, or documented **7/14-parameter Helmert** parameters).

### World Origin (Owner-Locked Candidate A)
- **Approved Origin (`(0.0, 0.0, 0.0)`):** **`37.8045° N, -122.2714° W`**, **`13.0 m NAVD88`** (*Candidate A — Downtown Oakland Civic Core*).
- Preserves existing Phase 3 `OaklandBlockSpec` (`Block_0_0`, `[-60m..+60m]`) centered at `(0, 0, 0)` without relocating the prototype or breaking collision/spawn invariants.

### Tangent Plane vs. `EPSG:26943` Alignment & Mapping Standard Validation (`11.788 m` Residual)
- **Raw SPCS Grid North vs. Local True North:** Relative to City Hall Origin (`1,844,021.743 m E, 646,251.005 m N`), raw unrotated `EPSG:26943` grid axes differ by up to **`247.888 m`** (`RMSE = 111.392 m` at `37.810° N, -122.116° W`) solely because State Plane California Zone 3 Grid North (`CM = -120.5° W`) has a meridian convergence angle of **`-1.084508°`** relative to Oakland's longitude (`-122.2714° W`).
- **Convergence- & Scale-Aligned Residual (`11.788 m` max, `3.829 m` RMSE):** After rotating `EPSG:26943` offsets by `-1.084508°` onto Oakland True North and dividing by origin point scale `k0 = 0.99992961`, the maximum coordinate discrepancy across all `72` unique vertices drops to **`11.788 m` real (`2.947 m` in Godot compressed world units)** at `37.743° N, -122.146° W` (~`13 km` SE of Origin), with **`RMSE = 3.829 m` real (`0.957 m` world)** and a citywide 20-district planar area difference of `+5,125.785 m²` (`+0.002836%`, `180.726240 km²` vs `180.721114 km²`). This comes smoothly from holding `meters/deg_lon` constant at `cos(37.8045° N)` across north/south latitudes (~`+9.2 m` E-W curvature at `37.743° N`), differential convergence/scale across `13 km`, and `0.001 m` world quantization.
- **Mapping Standard Decision (M1 Approved vs. M2+ Road Precision Gate):**
  - **M1 Approved (`VALIDATED`):** `11.788 m` real (`2.947 m` world = `2.46%` of a `120 m` block) stays inside the 1:24,000 NMAS regional planning benchmark (`12.192 m` / `40 ft`) and introduces zero mosaic gaps/overlaps (`0.0 m²` residual) across M1's multi-hundred-meter district envelopes.
  - **M2+ Road/Curb Precision Rule (`REQUIRED`):** Because Milestone 2 `1:1` road centerlines, intersections, sidewalks (`3.5–4.2 m`), and building pads require `< 0.5 m` placement fidelity citywide, M2+ street/parcel ingestion must apply true-latitude `cos(phi)` local ENU or per-vertex convergence-rotated/scale-corrected `EPSG:26943` rather than raw unrotated State Plane offsets (`247.9 m`) or constant-`cos(lat_origin)` tangent scaling (`11.79 m`).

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
2. **Playable 1:1 Block Lattice (`LOCAL_PLAYABLE_BLOCK_SCALE = 1.0`, `120m × 120m` grid) & Seam Continuity:**  
   Individual city blocks (`120m × 120m` per `OaklandBlockSpec`, `12m` streets, `4m` sidewalks, `1.76m` character capsule) stay **1:1 human scale** via urban **block consolidation** (one `120m` game block consolidates ~3–4 real Oakland blocks along `1:4` compressed inter-district avenues), preventing doorways, vehicles, and players from shrinking. Adjacent `120m` cells snap seamlessly edge-to-edge (`Block_x_z` meets `Block_{x+1}_z` at `±60m` local seam sockets with identical `12m` roadbed / `0.18m` curb heights and zero floating-point gap).
3. **Existing Prototype Inspection (`OaklandBlockSpec` & `generate_oakland_block.gd`):**
   - Inspection confirmed **zero WGS84 or `EPSG:2227` metadata existed anywhere in Phase 3**.
   - Existing prototype signage (`"1929 GAME ST."`, `"GRAND AVE"`, `"Grand/Adams Aves"`, `"Canal Alley"`, `"TELEGRAPH SUITS & SUNDRIES"`, `"ADAMS CORNER APOTHECARY"`, `"OAKLAND TRUST & EXCHANGE"`) stays intact inside `Block_0_0` as **original game-world brand flavor** under Candidate A rather than claiming 1:1 literal recreation of an intersection.
   - `Block_0_0` spans `X, Z in [-60.0..+60.0]`, connecting at four cardinal street centerlines (`North (0,0,-60)`, `South (0,0,+60)`, `West (-60,0,0)`, `East (+60,0,0)`, width `12.0m`) to neighbor cells `(0,-1)`, `(0,1)`, `(-1,0)`, `(1,0)`.
   - **M2+ Gate Unmodified in M1:** `PlayerKinematics._enforce_block_containment()` (`scripts/shared/player_kinematics.gd:220`) clamps player positions to `[-59.5..59.5]`, and `oakland_block_collision.tscn` closes `±60m` with `WorldBoundaryWalls`. Both remain **unmodified in M1** and are gated for Milestone 2+ expansion.

---

## 5. Implementation Status Matrix & Open M2 Decisions

### Scope Accounting
- **Implemented & Verified in M1:** Modern-day setting policy, 64-bit `EPSG:26943` (`m`) & `EPSG:2227` (`ftUS`) projection APIs, `NAD83`/`WGS84` datum policy, corrected zero-gap/zero-mismatch 3-layer `oakland_geography_v1.json` (NW + Temescal + Lake Channel defects resolved), `OaklandNeighborhoodRegistry` symmetry validation, `OaklandWorldMap` half-edge mosaic + area conservation + grid regression validator, automated M1 suite (`tests/test_phase4_m1_oakland_geography.gd`), and multi-view `gl_compatibility` preview (`oakland_geo_map_preview.tscn`).
- **Deferred to M2+:** Per-dataset municipal license clearance before ArcGIS/OakDOT vector ingest, NGS `HTDP`/`NADCON 5.0` datum alignment for USGS 3DEP/survey vectors, M2 street network & block-consolidation table, M3 contemporary building/interior kits, M4+ modern traffic & pedestrian simulation, widening `PlayerKinematics._enforce_block_containment()`.

### Open Technical & Architecture Decisions for Milestone 2
1. **Raw Municipal Dataset License Confirmation (`DECISION_M2_MUNICIPAL_DATASET_INGEST`):** Municipal GIS layers remain strictly **reference-only** until individual dataset reuse licenses are verified before automated street/parcel ingest.
2. **Survey-Grade Datum Epoch Alignment (`DECISION_M2_DATUM_EPOCH_ALIGNMENT`):** Select `HTDP` / `NADCON 5.0` / Helmert workflow when M2 imports high-precision municipal centerlines alongside 3DEP LiDAR DEMs.
3. **Block Consolidation Mapping Table (`DECISION_M2_BLOCK_CONSOLIDATION_TABLE`):** Define how real Oakland arterial intersections fold onto the `1:4` macro-compressed `120m` (`1:1`) block grid.
4. **M2 Controlled Movement Bounds Unlock (`DECISION_M2_CONTAINMENT_BOUNDS_UPDATE`):** Authorized for M2 only when `Block_0_0` connects to adjacent `120m` blocks.
