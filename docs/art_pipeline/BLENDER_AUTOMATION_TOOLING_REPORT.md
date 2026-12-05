# Blender 4.5.17 LTS Automation & Tooling Report

**Executable:** `C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`  
**Version:** `Blender 4.5.17 LTS` (Embedded Python `3.11.15`, native glTF 2.0 exporter verified `GLTF_EXPORT_OK True`)  
**Companion Python Environment:** `tools/art_pipeline/.venv` (`numpy 2.5.5`, `Pillow 13.0.0`, `pygltflib 1.16.5`)

---

## 1. Automated Pipeline Scripts Built & Executed

| Script | Purpose | Verified Output |
| :--- | :--- | :--- |
| `tools/art_pipeline/fetch_polyhaven_cc0.py` | Downloads curated CC0 1K PBR texture sets & 3D glTF models from Poly Haven API and writes provenance `manifest.json` | 8 texture sets (32 maps) + 8 models fetched (`EXIT=0`) |
| `tools/art_pipeline/blender_build_vehicle_glb.py` | Headless Blender builder for `oakland_coupe_v2.glb` (subdivided body, 4 separate wheel pivots, glass, interior, LOD1, collision hull, joined to 5 render meshes) | `5,328` tris, `5` render meshes, `198 KB` (`EXIT=0`) |
| `tools/art_pipeline/blender_build_character_glb.py` | Headless Blender builder for `oakland_player_rigged_v2.glb` (1.78m streetwear mesh, 19-bone Armature, skin weights, NLA `Idle` + `Walk` clips) | `19,168` tris, `19` bones, `2` anims, `956 KB` (`EXIT=0`) |
| `tools/art_pipeline/blender_build_architecture_kit_glb.py` | Headless Blender builder for modular window bay, balcony, rooftop HVAC, and hero California palm (joined to 1 mesh each) | 4 `.glb` assets (`192–972` tris each, `EXIT=0`) |
| `tools/art_pipeline/blender_optimize_cc0_props.py` | Imports raw Poly Haven high-poly scans, decimates to real-time triangle budgets while preserving UVs/PBR materials, exports `.glb` | 7 CC0 props decimated by **`63.7%–97.8%`** (`1,600–3,500` tris each, `EXIT=0`) |
| `tools/art_pipeline/validate_glb_pipeline.py` | `pygltflib` gate validating glTF 2.0 header, tris, normals, UVs, skins, animations, and bounds | `14/14` `.glb` assets **PASS** (`glb_validation_report.json`) |

## 2. Key Real-World Pipeline Catch

`validate_glb_pipeline.py` caught that Poly Haven's raw `tree_small_02_1k.gltf` contained **2,062,487 triangles** (`98 MB`) and `shrub_01` contained **156,012 triangles**. The raw high-poly scans were automatically decimated in Blender (`shrub_01 -> 3,500 tris`, `fire_hydrant 86k -> 2,190 tris`, `street_lamp 30.6k -> 3,200 tris`) and the 2M-tri raw tree was removed and replaced by a `1,296`-tri Blender tree `.glb`.
