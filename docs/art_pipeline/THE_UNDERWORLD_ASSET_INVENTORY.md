# THE UNDERWORLD — Asset Inventory & License Provenance

Every asset is strictly classified into one of five non-overlapping categories: **Finished Production Asset**, **AI-Generated and Cleaned Game Asset**, **Procedural Prototype**, **Temporary Placeholder**, or **External Licensed Asset**.

---

## 1. 3D Models (`assets/models/glb/`, All 14 Verified via `pygltflib` + Godot 4.7.2)

| Asset Path | Source & License | Format | Tris | Tex Size | LODs / Rig / Collision | Strict Production Status |
| :--- | :--- | :---: | ---: | :---: | :--- | :--- |
| `assets/models/glb/props/ph_street_lamp_opt.glb` | Poly Haven [`street_lamp_01`](https://polyhaven.com/a/street_lamp_01) · **CC0 1.0** (Blender decimated `-89.5%`) | `.glb` | 3,200 | 1K JPEG | Static prop, `140m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_fire_hydrant_opt.glb` | Poly Haven [`fire_hydrant`](https://polyhaven.com/a/fire_hydrant) · **CC0 1.0** (`-97.5%`) | `.glb` | 2,190 | 1K JPEG | Static prop, `80m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_metal_trash_can_opt.glb` | Poly Haven [`metal_trash_can`](https://polyhaven.com/a/metal_trash_can) · **CC0 1.0** (`-87.2%`) | `.glb` | 1,792 | 1K JPEG | Static prop, `85m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_street_bench_opt.glb` | Poly Haven [`modular_street_seating`](https://polyhaven.com/a/modular_street_seating) · **CC0 1.0** (`-89.7%`) | `.glb` | 2,591 | 1K JPEG | Static prop, `95m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_utility_box_opt.glb` | Poly Haven [`utility_box_01`](https://polyhaven.com/a/utility_box_01) · **CC0 1.0** (`-63.7%`) | `.glb` | 1,600 | 1K JPEG | Static prop, `95m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_aircon_unit_opt.glb` | Poly Haven [`exterior_aircon_unit`](https://polyhaven.com/a/exterior_aircon_unit) · **CC0 1.0** (`-87.4%`) | `.glb` | 2,400 | 1K JPEG | Static prop | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/props/ph_shrub_opt.glb` | Poly Haven [`shrub_01`](https://polyhaven.com/a/shrub_01) · **CC0 1.0** (`-97.8%`) | `.glb` | 3,500 | 1K JPEG | Foliage prop, `95m` cull | **External Licensed Asset** (CC0, Blender-optimized) |
| `assets/models/glb/vehicles/oakland_coupe_v2.glb` | In-house Blender `4.5.17` script (`blender_build_vehicle_glb.py`) · Project-owned | `.glb` | 5,328 | Procedural PBR | LOD0 + LOD1 + 4 wheel pivots + CollisionHull | **Procedural Prototype** |
| `assets/models/glb/characters/oakland_player_rigged_v2.glb` | In-house Blender `4.5.17` script (`blender_build_character_glb.py`) · Project-owned | `.glb` | 19,168 | Procedural PBR | 19-bone `Skeleton3D`, skin weights, `Idle` & `Walk` | **Procedural Prototype** |
| `assets/models/glb/architecture/oakland_window_bay_v2.glb` | In-house Blender `4.5.17` script · Project-owned | `.glb` | 364 | Procedural PBR | 1-mesh modular kit | **Procedural Prototype** |
| `assets/models/glb/architecture/oakland_balcony_unit_v2.glb` | In-house Blender `4.5.17` script · Project-owned | `.glb` | 392 | Procedural PBR | 1-mesh modular kit | **Procedural Prototype** |
| `assets/models/glb/architecture/oakland_rooftop_hvac_v2.glb` | In-house Blender `4.5.17` script · Project-owned | `.glb` | 192 | Procedural PBR | 1-mesh roof prop, `150m` cull | **Procedural Prototype** |
| `assets/models/glb/foliage/oakland_palm_hero_v2.glb` | In-house Blender `4.5.17` script · Project-owned | `.glb` | 972 | Procedural PBR | 1-mesh hero palm, `190m` cull | **Procedural Prototype** |
| `assets/models/glb/foliage/oakland_street_tree_v2.glb` | In-house Blender `4.5.17` script · Project-owned | `.glb` | 1,296 | Procedural PBR | Branching tree kit | **Procedural Prototype** |

## 2. Scanned PBR Texture Sets (`assets/third_party/polyhaven/textures/`)

All 8 sets include `1024×1024` Albedo, Normal (`nor_gl`), ARM (AO/Roughness/Metallic), and Roughness maps from **Poly Haven (CC0 1.0 Universal)** — logged in `assets/third_party/polyhaven/manifest.json`:
- `red_brick` (`red_brick_03`), `stucco_warm` (`worn_plaster_wall`), `concrete_panel` (`concrete_panels`), `slate_siding` (`blue_painted_planks`), `asphalt_road` (`asphalt_02`), `sidewalk_concrete` (`concrete_pavement`), `courtyard_grass` (`sparse_grass`), `metal_roof_trim` (`rusty_corrugated_iron`).
- **Status:** **External Licensed Asset (CC0 1.0)**.

## 3. Godot Addons Integrated in Worktree

- `addons/sky_3d` (**Sky3D v2.1**, MIT License; star map attribution note in addon `README.md`) — **External Licensed Asset**.
- `addons/terrain_3d` (**Terrain3D v1.1.0**, MIT License, C++ GDExtension) — **External Licensed Asset**.
- `addons/godot-sqlite` (existing project addon, MIT License).

## 4. Legacy / Prototype Assets Retained for Fallback

- `assets/models/west_oakland/*.obj` (13 files) & `assets/textures/west_oakland/*.png`: **Procedural Prototype** (retained for distant MultiMesh batching & storefront signs; superseded by `.glb` for hero assets).
- **Finished Production Assets Count:** `0` (awaiting owner approval + artist/MakeHuman hero pass).
- **AI-Generated and Cleaned Game Assets Count:** `0` (no paid AI-3D account connected yet).
