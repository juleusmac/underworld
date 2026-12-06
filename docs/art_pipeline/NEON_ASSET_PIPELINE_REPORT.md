# NEON Asset Pipeline Report
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Assignment:** NEON-VISUAL-002  
**Authoring Tool:** Blender 4.5.17 LTS (Headless Python `bpy` + MPFB2)  
**Target Engine:** Godot 4.7.2 (`gl_compatibility` + `Jolt Physics`)  
**Licensing Policy:** 100% Free / CC0 / MIT / Original Procedural — ZERO paid tools or subscriptions purchased.

---

## 1. Standardized Production Pipeline Architecture

Every production asset in *THE UNDERWORLD* follows a deterministic, automated pipeline:

1. **Source Archival:** Original editable `.blend` files are archived in `assets/blender_sources/` (protected by `.gdignore` so Godot never attempts headless `.blend` imports).
2. **Automated Normalization & Prep ([blender_prepare_asset.py](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/tools/art_pipeline/blender_prepare_asset.py)):**
   - Imports `.glb` / `.gltf` / `.fbx` / `.obj` cleanly without modifying the original source.
   - Normalizes metric height (`1 unit = 1 meter`), grounds `min Z = 0.0`, centers X/Y, aligns `-Z` forward.
   - Organizes Blender collections: `02_LOD0_Render`, `03_LOD1_Optimized`, `04_Collision_Jolt`.
   - Calibrates materials to Direction D luminance `[0.04, 0.82]` and roughness `[0.08, 0.94]`, resizes textures (`<= 512px` props, `<= 1024px` heroes), and generates Smart UVs if absent.
   - Decimates `LOD0` to target budget, builds `LOD1` (`~40–45%`), and generates Jolt-ready `-colonly` box/convex collision hulls.
   - Outputs JSON modification audit logs (e.g., [blender_prep_coupe_v3_log.json](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/docs/art_pipeline/blender_prep_coupe_v3_log.json)).
3. **Automated Character Pipeline ([blender_build_characters_v3.py](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/tools/art_pipeline/blender_build_characters_v3.py)):**
   - Builds MPFB2 anatomical humanoids with unit-quaternion natural standing pose, embedded `Idle` & `Walk` NLA animations, decimated clothing shells, and `.blend` archival.
4. **Automated Validation ([validate_glb_pipeline.py](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/tools/art_pipeline/validate_glb_pipeline.py)):**
   - Inspects every `.glb` in `assets/models/glb/` using `pygltflib` (triangle count, material count, skinning, animation tracks) and writes [glb_validation_report.json](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/docs/art_pipeline/glb_validation_report.json).
   - Verified status: **42 / 42 GLB assets PASS** + zero Godot `--import` errors.

---

## 2. Active Asset Inventory Summary (NEON-VISUAL-002 Additions & Core Set)

| Asset File | Category | Editable `.blend` Source | Collision / Rig | Animations | Source & License |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `oakland_player_rigged_v3.glb` | Playable Character | `oakland_player_rigged_v3.blend` | `PlayerRig` (`game_engine` skin) + Capsule Jolt | `Idle`, `Walk` | Blender 4.5 + MPFB2 (CC0 output) |
| `oakland_pedestrian_mpfb_v2.glb` | Urban Pedestrian | `oakland_pedestrian_mpfb_v2.blend` | `PedestrianRig` (`game_engine` skin) | `Idle`, `Walk` | Blender 4.5 + MPFB2 (CC0 output) |
| `oakland_coupe_jolt_v3.glb` | Hero Vehicle | `oakland_coupe_jolt_v3.blend` | `-colonly` Jolt Box + LOD1 (`1,662` tris) | Static | Original Blender 4.5 (Project-owned) |
| `oakland_suv_v2.glb`, `oakland_pickup_v2.glb` | Street Vehicles | `oakland_visual003_assets.blend` | Jolt `StaticBody3D` Box | Static | Original Blender 4.5 (Project-owned) |
| `ph_*_opt.glb` (18 street props & facades) | Urban Props & Facades | `assets/blender_sources/` | Visibility-culled / Static | Static | Poly Haven CC0 1.0 Public Domain |
| `acg_*` / `polyhaven/textures/*` | PBR Surface Sets | N/A (Texture library) | N/A | N/A | Poly Haven & ambientCG CC0 1.0 |
