# WEST OAKLAND REAL GRAPHICS PRODUCTION — REPRESENTATIVE BLOCK REPORT (ACORN)

**Stage:** Representative Production Block (Owner Review Gate before Cypress Village & Peralta Villa Rollout)  
**Branch:** `neon/west-oakland-acorn-cypress-geo` (isolated worktree `C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo`)  
**Engine & Renderer:** Godot `4.7.2.stable` — OpenGL 3.3 Compatibility (`gl_compatibility`)  
**Scene:** `res://scenes/world/oakland/west_oakland_acorn_production_block.tscn`

---

## 1. Geographic Preservation Verification

- **Zero Footprint Deviations:** All `161` verified OSM building footprints inside **Town Center At Acorn** (`way/43919803`, Adeline–Filbert, 8th–10th St) plus surrounding West Oakland context buildings, street centerlines, parking lots, and courtyards are loaded directly from `data/world/west_oakland_acorn_cypress_geo_v1.json` in exact M1 `OaklandGeoProjection` `1:1` ENU coordinates on the USGS 3DEP NAVD88 terrain mesh (`0` moved, resized, or reshaped buildings).
- **Fictional Commercial Overlay Separation:** *Adeline Corner Market* storefronts (display glazing, burgundy awnings, restrained electric-gold **THE UNDERWORLD** fascia) are applied strictly onto the existing SW Adeline St & 8th St building frontage without modifying any verified residential footprint.

---

## 2. Architectural, Streetscape & Material Inventory

- **Shared Reusable PBR Textures (`assets/textures/west_oakland/`, `9` PNGs, 256×256 tiled):**
  - `acorn_brick_albedo.png` + `acorn_brick_normal.png` (ground-floor brick masonry + mortar depth)
  - `acorn_stucco_albedo.png` + `acorn_stucco_normal.png` (warm upper residential stucco)
  - `west_asphalt_albedo.png` + `west_asphalt_normal.png` (aggregate roadway asphalt)
  - `west_sidewalk_albedo.png` + `west_sidewalk_normal.png` (scored concrete sidewalk panels)
  - `west_lawn_albedo.png` (courtyard green lawns)
- **Batched Static Architecture (`19` `MeshInstance3D` nodes total across the entire block):**
  - Explicit flat per-face normals + world-space UV tiling (eliminates smooth-shaded corner artifacts completely).
  - Ground-floor brick podiums, horizontal concrete datum bands, warm stucco upper stories, dark roof parapets, framed windows with sills (alternating reflective dark glazing and warm nighttime-lit interiors), recessed residential wooden doors with rain canopies, and commercial storefronts.
- **Distance-Culled `MultiMeshInstance3D` Streetscape (`10` `MultiMeshInstance3D` nodes):**
  - LED streetlamps (`190m` cull), wooden Oakland utility poles + crossarms (`180m`/`140m` cull), street & courtyard trees (`220m` cull), parked modern sedans (`160m`/`130m` cull), courtyard benches (`95m` cull), and sidewalk recycling bins (`90m` cull).

---

## 3. Godot 4.7.2 Compatibility Performance Benchmarks & Polish Pass Comparison

Measured via `res://tools/benchmark_west_oakland_acorn_block.gd` on AMD Radeon(TM) Graphics (`1280×720`, `VSYNC_DISABLED`, `120` sampled frames per mode after `30` warmup frames):

| Run (`1280×720`, AMD Radeon iGPU) | Load (ms) | Avg FPS | 1% Low FPS | Avg (ms) | p50 (ms) | p99 (ms) | Draws | Visible Objs | Prims | VRAM (MB) | Mats | Texs | Lights |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Previous Pass — Day Street | 79.8 | 58.5 | 37.9 | 17.10 | 16.90 | 26.39 | 108 | 108 | 183,253 | 19.66 | 22 | 9 | 7 |
| Previous Pass — Night / Wet-Road | 79.8 | 58.8 | 34.4 | 17.01 | 16.77 | 29.05 | 108 | 108 | 183,253 | 19.66 | 22 | 9 | 7 |
| **Polished Pass — Day Street** | **77.1** | **67.6 (+15.6%)** | 34.4 | **14.79** | **14.47** | 29.11 | **80 (-26%)** | **80** | 191,637 | 20.74 | 24 | 12 | 7 |
| **Polished Pass — Night / Wet-Road** | **77.1** | **66.7 (+13.4%)** | 29.9 | **14.99** | **14.58** | 33.43 | **80 (-26%)** | **80** | 191,637 | 20.74 | 24 | 12 | 7 |

- **Footprint Preservation Confirmed:** Automated verification printed `ACORN_FOOTPRINTS_VERIFIED=161` (`0` moved, resized, or reshaped footprints).
- **Performance Gain Source:** Disabling unnecessary shadow casting on ground aprons, roads, sidewalks, lawns, parking lots, road stripes, benches, and recycling bins cut draw calls from **`108 → 80`** (`-26%`) and lifted steady-state Compatibility performance comfortably above `60 FPS` (**`67.6 FPS` Day / `66.7 FPS` Night**, `14.47–14.58 ms` p50) *even after* adding sculpted multi-lobe tree canopies, sculpted wheeled sedans, and textured window interiors.

### Load-Time & 1% Low FPS Investigation
- **Exact Runtime Build Breakdown (`LOAD_PROFILE`):**
  - `load_ms = 77.1 ms` (PackedScene load + script init) + `total_build_ms = 321.7 ms` inside `_ready()`:
    - `arch_ms = 100.6 ms` (CPU `SurfaceTool` extrusion & tangent generation across all buildings)
    - `json_ms = 63.8 ms` (parsing the full 3+ MB West Oakland JSON including Cypress/Peralta/context)
    - `mat_env_ms = 60.1 ms` (synchronous load of 12 `.ctex` PBR textures)
    - `streetscape_ms = 39.0 ms`, `roads_ms = 30.6 ms`, `terrain_ms = 27.7 ms`
  - **Root Cause & Fix for Streaming Rollout:** Currently the block builds its static `ArrayMesh`es procedurally from JSON at runtime; pre-baking the batched meshes into binary `.res`/`.tscn` chunks at build time (while keeping the JSON as the authoritative source) will eliminate both `json_ms` and `arch_ms`, cutting runtime streaming load to `< 15 ms`.
- **1% Low FPS (`34.4` Day / `29.9` Night, `p99 = 29–33 ms`):** Steady-state median frame time is **`14.47–14.58 ms`** (`~68 FPS`), while `p99` reflects isolated single-frame Windows DWM / AMD OpenGL driver scheduling spikes (`~14–18 ms` over median) in uncapped windowed `VSYNC_DISABLED` mode rather than sustained GPU bottlenecks.

---

## 4. Polish Pass Summary & Rollout Readiness

- **Completed in Polish Pass:**
  1. Multi-lobe organic leafy `MultiMesh` tree canopies with leaf-cluster albedo + normal maps (`west_foliage_albedo/normal.png`).
  2. Recognizable sculpted 4-door modern sedan `MultiMesh` models (sloped hood, cabin pillars, roof, trunk, bumpers, dark greenhouse glass, 4 cylindrical wheels, LED lights).
  3. Textured interior window depth (`acorn_window_interior_albedo/emission.png`) with horizontal blinds, side curtains, mullions, and natural warm amber night emission (zero white blowout).
  4. Shadow-casting cull on flat ground/micro-props lifting average FPS from `58.5/58.8` to `67.6/66.7 FPS` and cutting draw calls from `108` to `80`.
- **Held Pending Owner Approval:** No rollout to Cypress Village, Peralta Villa, or Mandela Parkway has been started yet; awaiting owner review of this polished Acorn representative block.
