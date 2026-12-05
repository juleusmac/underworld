# Godot 4.7.2 Compatibility Import & Verification Report

**Engine:** `Godot Engine v4.7.2.stable.official.ed1daf0bf`  
**Renderer:** `gl_compatibility` (OpenGL API 3.3.0 Core Profile — AMD Radeon(TM) Graphics)  
**Test Script:** `res://tools/art_pipeline/test_godot_glb_import.gd`  
**Raw JSON Proof:** `docs/art_pipeline/godot_import_verification.json`

---

## 1. Automated GLB Import & Rig Verification Results

- **Result:** **`GODOT_IMPORT_TEST_DONE failures=0`** (`14/14` `.glb` assets loaded and instantiated cleanly).
- **Character Rig Verification (`oakland_player_rigged_v2.glb`):**
  - `skeletons = 1`, `bones = 19`, `animations = ["Idle", "Walk"]`, `rig_and_anim_ok = true`.
  - Actively instantiated in `west_oakland_acorn_production_block.gd` with `AnimationPlayer.play("Idle")`.
- **Vehicle Pivot Verification (`oakland_coupe_v2.glb`):**
  - `wheels_4_pivots_ok = true` (`Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR` verified as separate nodes).
  - `BodyMesh_LOD1` and `CollisionHull` verified present and toggled hidden in LOD0 hero render.
- **Addon Compatibility Verification:**
  - `sky3d_script = true` (`addons/sky_3d/src/Sky3D.gd` active and rendering Golden Hour `16.55h` & Rainy Night `22.6h` in Compatibility).
  - `terrain3d_gdext = true` (`ClassDB.class_exists(&"Terrain3D") == true`, Windows x86_64 GDExtension loaded in Godot 4.7.2).

## 2. Geographic & Scene Verification

- **Verified OSM Footprints:** `ACORN_FOOTPRINTS_VERIFIED=161` (`0` footprints moved, resized, or reshaped).
- **Terrain3D Integration Note:** An unconfigured `Terrain3D` node defaults to `Y = 0.0`, which initially clipped Acorn's real USGS 3DEP NAVD88 streets (`Y = -3.0m to -5.0m`) in the elevated overview. `AcornOutsideTerrain3D` is positioned below the verified USGS terrain mesh until an authored `.res` heightmap matching the exact USGS 3DEP elevation grid is baked for outer Oakland zones.
- **Known Runtime Warning:** `Terrain3D` emits one non-fatal editor warning (`free_editor_textures requires Assets be saved to a file`) until a saved `Terrain3DAssets` `.tres` resource is assigned.
