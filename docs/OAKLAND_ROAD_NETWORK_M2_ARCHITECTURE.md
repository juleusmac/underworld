# THE UNDERWORLD — Phase 4 Milestone 2: Oakland Road Network Architecture & Implementation Plan

**Status:** Design Checkpoint (Pre-Implementation Blueprint)  
**Branch:** `hydro/phase4-m2-road-network` (isolated worktree off approved M1 commit `5dd23393cf251bc7e105e1ca8d06443c81abe94c`)  
**Engine / Renderer:** Godot `4.7.2.stable` (`gl_compatibility`)  
**World Era Policy:** `modern_day_contemporary` (*"1929"* is strictly the game/brand name, never a historical setting)

---

## 1. Architectural Alignment & Mandatory M2 Requirements

Milestone 2 builds upon the Owner-approved Milestone 1 geographic foundation (`5dd2339`) and implements a connected, streaming, server-authoritative Oakland road network linking **Downtown Oakland**, **West Oakland**, and **Lake Merritt** across all **9 Initial Playable districts**.

### Locked Foundations Inherited from M1
- **Local World Origin (Candidate A):** `(0, 0, 0)` anchored at `37.8045° N, -122.2714° W`, `13.0 m NAVD88` (`downtown_civic_core`).
- **Prototype `Block_0_0` Preserved:** `120 m × 120 m` (`[-60..+60]`), `ROAD_TOP_Y = 0.0`, `SIDEWALK_TOP_Y = 0.18`, existing fictional signage & Phase 3 buildings preserved intact; M2 connects surrounding avenues to `Block_0_0`'s N/S/W/E street expansion sockets (`(0,-60)`, `(0,+60)`, `(-60,0)`, `(+60,0)`).
- **Macro Compression vs. Local `1:1` Scale:** Inter-district macro spacing uses `HORIZONTAL_SCALE = 0.25` (1:4) and `VERTICAL_SCALE = 0.20` (1:5), while every road width (`12–24 m`), travel lane (`3.25–3.75 m`), sidewalk (`3.5–4.2 m`), curb (`0.18 m`), intersection crosswalk, and `120 m × 120 m` modular block runs strictly at **`1:1` gameplay scale**.
- **Data Sourcing Compliance:** Zero uncleared municipal vector dumps or ODbL dumps are bundled; all M2 corridors, nodes, and lanes are newly authored specifications referencing approved M1 `reference_corridors` and public-domain USGS/Census/BART control locations under `EPSG:26943`.

---

## 2. Canonical `EPSG:26943` -> Exact GRS80 ENU Conversion (Replacing Constant-`cos` Tangent Approximation)

M1 documented a max discrepancy of `11.788 m` real (`RMSE = 3.829 m`) between M1's constant-`cos(37.8045°)` tangent linearization and `EPSG:26943`, explicitly gating M2 roads to higher-precision projection math (`< 0.5 m` street placement tolerance).

### M2 Precision Conversion Pipeline
All M2 road centerlines, intersection coordinates, and ramp/bridge vertices store canonical **`NAD83 / California zone 3 (EPSG:26943)` meters**:

1. **Exact Inverse LCC 2SP (`epsg26943_m_to_wgs84_exact`):**  
   Converts 64-bit `(Easting_m, Northing_m)` on GRS80 ($a = 6,378,137.0$, $1/f = 298.257222101$) back to geodetic $(\phi, \lambda)$ to `< 1e-9°` (`< 0.1 mm`).
2. **Exact 3D Ellipsoidal GRS80 ECEF $\leftrightarrow$ Local ENU (`wgs84_to_enu_meters_exact` / `epsg26943_m_to_enu_meters_exact`):**  
   Transforms both the query point $(\phi, \lambda, h)$ and Candidate A origin $(\phi_0 = 37.8045^\circ, \lambda_0 = -122.2714^\circ, h_0 = 13.0\text{ m})$ into 3D GRS80 ECEF $(X, Y, Z)$, computes $\Delta = \text{ECEF} - \text{ECEF}_0$, and rotates by the exact origin ENU orthonormal basis $R(\phi_0, \lambda_0)$ into exact true-north East-North-Up `(east_m, north_m, up_m)`.
3. **Cross-Validated Simpson Convergence & Scale LCC Offset (`epsg26943_m_to_local_en_lcc_corrected`):**  
   Using analytical per-vertex meridian convergence $\gamma(\lambda) = n(\lambda - \lambda_{\text{CM}})$ and point scale $k(\phi)$ (`get_lcc_convergence_and_scale_at_wgs84`), rotated mid-arc offsets match 3D ECEF-to-ENU to **`< 0.01 m` citywide** (over `1,000×` tighter than M1's `11.788 m` tangent ceiling).
4. **Precise World Transform (`epsg26943_m_to_world_xz_precise`):**  
   $$\mathbf{p}_{\text{world}} = \left(\text{east\_m}_{\text{ENU}} \times 0.25,\ (h_{\text{NAVD88}} - 13.0) \times 0.20 + y_{\text{deck\_offset}},\ -\text{north\_m}_{\text{ENU}} \times 0.25\right)$$

> M1's original `wgs84_to_world_xz()` remains preserved for backward compatibility with M1 polygon boundaries, while all M2 road/intersection APIs operate exclusively via exact `EPSG:26943` $\leftrightarrow$ ENU conversion.

---

## 3. Six Strictly Separated M2 Road Subsystems

| Layer | Module / File | Ownership & Responsibility | Strictly Excluded Dependencies |
| :--- | :--- | :--- | :--- |
| **1. Road Geometry** | `OaklandRoadNetwork` (`corridors`, `segments`, `world_points_xz`, `widths`, `elevations`) | Corridor hierarchy, canonical `EPSG:26943` centerlines, ENU world geometry, grade/viaduct levels (`0` surface, `1` viaduct `+6.0 m`), ramp inclinations, `district_id` | No turn rules, no physics nodes, no visual materials |
| **2. Vehicle Lane Graph** | `OaklandRoadNetwork` (`vehicle_lanes`, `lane_links`, `find_vehicle_lane_path`) | Directed unidirectional lanes (`offset_m`, `width_m` `3.25–3.75 m`, `speed_limit_mps`), arterial/freeway/ramp class, allowed modern vehicle classes, turn-arc connectivity & graph pathfinding | No pedestrian sidewalks, no `StaticBody3D`, no `MeshInstance3D` |
| **3. Pedestrian Navigation** | `OaklandRoadNetwork` (`pedestrian_nodes`, `pedestrian_edges`, `find_pedestrian_path`) | Continuous left/right sidewalks (`>= 3.5 m` wide, `+0.18 m` curb height), signalized intersection crosswalks, bridge walkways (`12th St Dam` / overpasses); strictly prohibited on freeways/ramps | No vehicle lane centerlines or physics shapes |
| **4. Intersections & Control** | `OaklandRoadNetwork` (`intersections`) | Typed nodes (`signalized_4way`, `signalized_3way`, `freeway_interchange`, `ramp_terminal`, `block_portal`), approach headings, conflict-free signal phases, legal lane turn maneuvers, crosswalk groups | No 3D meshes, no collision bodies |
| **5. Collision & Chunk Streaming** | `OaklandRoadCollisionBuilder`, `OaklandRoadStreamer`, `CitySimWorld` | Headless-only `StaticBody3D` chunks partitioned by `120 m × 120 m` `Vector2i` blocks (`GroundAndStreets`, `Sidewalks`, `FreewayDecks`, `RoadBarriersAndWalls`), Sutherland-Hodgman clipped convex prisms, zero-gap seams, dynamic player-cluster streaming | Zero `VisualInstance3D`, zero `Light3D`, zero UI, zero SQLite |
| **6. Client Visual Presentation** | `OaklandRoadVisualBuilder`, `OnlineCityWorld`, `OaklandRoadNetworkPreview` | `gl_compatibility`-safe asphalt surfaces, raised concrete curbs/sidewalks, painted lane markings, continental crosswalks, modern LED lamps, steel/concrete highway barriers, and interactive GIS+3D inspection preview | Zero authoritative server physics or gateway DB dependencies |

---

## 4. Connected Initial Playable Region Network (All 9 Districts)

Every one of the **9 Initial Playable districts** in `OaklandWorldMap` connects bidirectionally on both the **Vehicle Lane Graph** and the **Pedestrian Navigation Graph**, strictly avoiding `city_of_piedmont` and open `lake_merritt_lagoon` water:

1. **`downtown_civic_core`**: `Block_0_0` (`(0,0)` Civic Core Hub, 14th & Broadway), `14th St` (`14th & Castro/MLK`, `14th & Harrison`), `12th St / Broadway`, `Broadway` spine (`8th -> 14th -> 19th`), `Harrison St`.
2. **`uptown_arts`**: `Broadway & 19th St`, `Telegraph Ave & 19th St`, `Telegraph Ave & West Grand`, `Broadway & West Grand`, `San Pablo Ave & West Grand`.
3. **`old_oakland_chinatown`**: `Broadway & 8th St`, `8th St & Oak St (Lake Merritt BART / OMCA)`, `Harrison St & 8th St`, `Oak St & Embarcadero / 5th St`.
4. **`jack_london_waterfront`**: `Broadway & Embarcadero West`, `Embarcadero West & Adeline` (links West Oakland Prescott cleanly beneath/past I-880 Corridor), `Oak St & Embarcadero`.
5. **`west_oakland_prescott`**: `7th St & Pine/Maritime`, `7th St & Mandela Pkwy (West Oakland BART)`, `West Grand & Mandela Pkwy`, `3rd / Adeline Connector`.
6. **`west_oakland_acorn_mcclymonds`**: `14th St & Mandela Pkwy`, `14th St & Market/MLK (crosses I-980 Corridor into Downtown)`, `West Grand & Market (I-980 Ramp Interchange)`.
7. **`adams_point`**: `Grand Ave & Harrison St (Lakeside Park / north shore)`, `Grand Ave & Perkins / Euclid` (strictly south of Piedmont enclave and north of Lake Merritt), `Harrison St & MacArthur / I-580 Interchange`.
8. **`lakeshore_grand_lake`**: `Grand Ave & Lakeshore Ave (Grand Lake)`, `Lakeshore Ave & MacArthur / I-580`, `Lakeshore Ave East Shore` (curves cleanly along land east of the `(493.2, -138.7)` cove).
9. **`cleveland_heights_eastlake`**: `Oak St / Lake Merritt Blvd` via the **12th St Dam / Channel Bridge** (`z ≈ 180`, south of `(246.6, 166.5)` water boundary!) -> `12th St / E 18th St & Lakeshore Ave` -> `International Blvd / E 14th St & 14th Ave` -> loops smoothly along `Lakeshore Ave` to `Grand Lake`!

### Highway & Grade Separation Architecture
- **`I-880 (Nimitz Freeway)`**, **`I-980 (Grove-Shafter)`**, and **`I-580 (MacArthur Freeway)`** operate at viaduct grade (`elevated_offset_m = +6.0 m`, `has_sidewalks = false`) with concrete Jersey barrier colliders and dedicated **on/off-ramps** (`~5.7°` walkable/drivable ramp slope) linking smoothly at named Freeway Interchanges (`I-880 @ 7th St`, `I-880 @ Broadway/Jackson`, `I-980 @ West Grand`, `I-980 @ 12th/14th`, `I-580 @ Harrison`, `I-580 @ Lakeshore/Grand`).
- Surface streets (`Broadway`, `14th St`, `West Grand`, `7th St`, `Embarcadero West`) pass seamlessly **beneath or over** grade-separated freeways with zero illegal mid-highway grade intersections.

---

## 5. `120 m × 120 m` Block Partitioning, Seamless Boundaries & `Block_0_0` Compatibility

- **Analytical Clipping (`Sutherland-Hodgman`):** Every road ribbon, left/right sidewalk, median, viaduct deck, and barrier strip is clipped mathematically against each crossed `120 m × 120 m` block `[bx*120 - 60 .. bx*120 + 60] × [bz*120 - 60 .. bz*120 + 60]`.
- **Convex Prism Colliders:** Intersecting a straight road strip (convex quad) with an axis-aligned block (convex square) yields a **guaranteed convex 3–8 vertex polygon**, extruded into a watertight Godot `ConvexPolygonShape3D` with **exact shared boundary vertices** (`< 0.0001 m` seam delta across neighboring chunks).
- **Persistent Stable IDs:**
  - Block IDs: `block_<bx>_<bz>` (e.g., `block_0_0`, `block_-3_1`)
  - Corridors: `corridor_<slug>` (e.g., `corridor_broadway_spine`, `corridor_i880_nimitz`)
  - Intersections: `ix_<slug>` (e.g., `ix_broadway_14th`, `ix_7th_mandela`)
  - Road Segments: `seg_<corridor>_<seq>`
  - Vehicle Lanes: `lane_<seg>_<dir>_<idx>`
  - Pedestrian Edges: `ped_<seg>_<side>` / `xwalk_<ix>_<idx>`
- **`Block_0_0` Transition Contract:**
  - Standalone Phase 3 scenes (`oakland_block.tscn` / `oakland_block_collision.tscn`) keep their `±60 m` `WorldBoundaryWalls` intact for isolated block tests.
  - When mounted inside connected M2 mode (`CitySimWorld("oakland")` / `OnlineCityWorld`), `Block_0_0` keeps its full interior (`ApothecaryCorner_NE`, `BankCornerBuilding_NW`, sidewalks, `1929 GAME ST.`, `Canal Alley`, spawn `(0, 0.5, 0)`), suppresses ONLY `WorldBoundaryWalls`, and connects its N/S/W/E street expansion portals (`(0,-60)`, `(0,+60)`, `(-60,0)`, `(+60,0)`) cleanly to blocks `(0,-1)`, `(0,1)`, `(-1,0)`, and `(1,0)`.
  - `PlayerKinematics` preserves default `[-59.5..+59.5]` clamping in `"single_block"` mode, and switches dynamically to `"connected_oakland_m2"` network envelope bounds during multi-block server/client traversal.

---

## 6. Streaming, Server Authority & `100-Player-Per-Shard` Performance Budgets

1. **Deterministic Chunk Streaming (`OaklandRoadStreamer`):**
   - Server maintains an active collision chunk window around all simulated player actors (`stream_radius_blocks = 1` -> `3×3 = 9` blocks per isolated actor cluster, guaranteeing `>= 120 m` pre-loaded collision buffer in all directions beyond every seam and `> 75 m` AOI exit horizon, pre-built `ConvexPolygonShape3D` chunk shapes cached in RAM).
   - Client (`OnlineCityWorld`) streams visual + prediction chunks (`visual_radius_blocks = 3` -> `<= 49` active blocks) centered on the local player.
2. **Spatial Filtering (`CityAoiGrid`):**
   - Existing `20 m × 20 m` spatial hash partitions arbitrary multi-kilometer Oakland coordinates cleanly (`enter = 65 m`, `exit = 75 m`, `max_neighbors = 48`), guaranteeing bounded ENet replication packets regardless of road network size.
3. **Measurable M2 Performance Budgets (Automated & Enforced in Tests):**
   - **Road Network Cold Load (`oakland_road_network_m2_v1.json` + graph index build):** `< 250 ms` warm, `< 750 ms` cold uncached JSON parse
   - **Per-Block Collision Chunk Build:** `< 2.5 ms` average (cached once per `Vector2i` block), `< 64` physics shapes per surface block
   - **Server 30 Hz Physics Tick (`100` concurrent actors distributed across Downtown + West Oakland + Lake Merritt + live chunk streaming):**
     - Frame budget = `33.33 ms`; **target M2 simulation+streaming tick budget: `< 15.0 ms` p50, `< 20.0 ms` avg**
     - **Chunk stream update step (100 players):** `< 2.0 ms` avg
     - **AOI rebuild + 100 visibility queries:** `< 3.0 ms` avg
   - **Client Visual Block Mesh Count (`visual_radius = 3`, `<= 49` active blocks):** `< 500` total surface/marking draw calls (`<= 12` batched `MeshInstance3D` materials per block) keeping smooth `gl_compatibility` frame times.

---

## 7. Verification & Deliverables Checklist

1. **Automated M2 Suite (`tests/test_phase4_m2_road_network.gd`):**
   - `EPSG:26943` $\leftrightarrow$ exact GRS80 ENU vs LCC convergence/scale cross-validation (`< 0.025 m` citywide error vs M1's `11.788 m` negative check), plus per-intersection `EPSG:26943` <-> ENU `< 0.005 m` consistency.
   - Five blind-spot runtime validators (`verify_turn_legality`, `verify_grade_separation`, `verify_physical_polygon_seams`, `verify_full_polygon_exclusions`, plus `verify_seam_continuity`) with both **positive** and **negative** adversarial assertions:
     - Vehicle turn legality across `1,134` links (`max_turn <= 118.07°`, `306/306` strongly connected lanes, zero same-segment U-turns/wrong-way bindings/grade jumps).
     - Grade-separated crossing verification (`6` viaduct crossings `>= 6.0 m` vertical separation, `0` false at-grade crossings, multi-intersection dual-level physics raycasts).
     - Physical Sutherland-Hodgman clipped polygon seams (`0` edge mismatches across all non-`Block_0_0` blocks) + `±0.15 m` dual-sided physics surface raycast sweeps + live 6-location `CharacterBody3D` seam traversals (`N/S/W/E` `Block_0_0`, 12th St Dam Bridge, `14th St` under `I-980`).
     - Full polygon boundary checks across all surface road/sidewalk/apron/crosswalk vertices and edge midpoints (`0` Lake Merritt / Piedmont / outside-Oakland violations).
   - Live OS-process Gateway + OaklandCityNode + `OnlineCityWorld` UDP traversal across `Block_0_0` `z = -60 m` portal + `100` simulated server actor performance benchmark (`30 Hz`).
2. **Full Project Regression & Visual Capture (Post-Final-Edit):**
   - `tools/validate_headless.ps1` (`--check-only` on all scripts + ALL test suites across Phase 1–4 M1/M2).
   - `suite_multiprocess_integration.gd` (Gateway + Oakland/Chicago ENet multiplayer regression).
   - `gl_compatibility` boots + screenshots of the connected 2D GIS/corridor view and 3D `1:1` road/intersection/viaduct/seam views in `oakland_road_network_preview.tscn`.
   - Clean commit onto `hydro/phase4-m2-road-network` with proposed milestone tag `phase4-m2-oakland-road-network` (without modifying `main`, M1 branch, or any existing tags).
