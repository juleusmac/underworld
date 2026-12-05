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

## 3. Godot 4.7.2 Compatibility Performance Benchmarks

Measured via `res://tools/benchmark_west_oakland_acorn_block.gd` on AMD Radeon(TM) Graphics (`1280×720`, `VSYNC_DISABLED`, `120` sampled frames per mode):

| Mode (`1280×720`, VSync Off) | Load (ms) | Avg FPS | 1% Low FPS | Avg (ms) | p50 (ms) | p99 (ms) | Draws | Visible Objs | Prims | VRAM (MB) | Mats | Texs | Lights |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Acorn Production Block (Day)** | 79.8 | **58.5** | 37.9 | 17.10 | 16.90 | 26.39 | **108** | **108** | 183,253 | **19.66** | 22 | 9 | 7 |
| **Acorn Production Block (Night / Wet-Road)** | 79.8 | **58.8** | 34.4 | 17.01 | 16.77 | 29.05 | **108** | **108** | 183,253 | **19.66** | 22 | 9 | 7 |

- Meets `VISUAL-001` single-block budgets for draw calls (`108 <= 150`), materials (`22 <= 28`), VRAM (`19.66 <= 25 MB`), and lights (`1` key + `6` shadowless local streetlamps), running right at `~59 FPS` on integrated AMD graphics.

---

## 4. Honest Limitations & Next-Pass Polish Before Full Rollout

1. **Tree Foliage & Vehicle Detail:** Current `MultiMesh` trees use low-poly sphere crowns and sedans use simplified 2-box silhouettes; upgrading to alpha-card leafy tree canopies and articulated wheeled vehicle meshes (keeping `MultiMeshInstance3D` batching) will raise street-level realism with minimal draw-call impact.
2. **Nighttime Window Interior Texture:** Emissive night windows currently use a flat warm emission color (appearing bright white under ACES exposure); adding a textured interior blind/curtain emission map will give natural warm interior depth.
3. **Rollout Readiness:** Once approved by the owner, this same real-footprint batched architectural generator will be extended with distinct architectural palettes and streetscape kits for **Cypress Village** (coastal slate/sand stucco + courtyards), **Peralta Villa** (warm ochre/cream courtyard rows), **Mandela Parkway** (boulevard trees, streetlights, crosswalks, landscaped greenway), and **Northern 12th–14th St** institutional/commercial buildings kept cleanly separate from residential kits.
