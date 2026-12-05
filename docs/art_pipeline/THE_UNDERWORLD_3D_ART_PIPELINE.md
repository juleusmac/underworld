# THE UNDERWORLD — 3D Art Production Pipeline

**Visual Standard:** High-End Game Realism · Performance First  
**Engine & Renderer:** Godot `4.7.2.stable` — OpenGL 3.3 Compatibility (`gl_compatibility`)  
**Primary 3D Authoring Tool:** Blender `4.5.17 LTS` (`C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`, Python `3.11.15`)  
**Delivery Format:** Binary glTF 2.0 (`.glb`) — OBJ is deprecated for animated, rigged, multi-material, or LOD assets.  
**Environment Addons:** `Sky3D 2.1` (MIT, atmospheric sky/day-night in Compatibility) & `Terrain3D 1.1.0` (MIT, outside terrain/grass/foliage authoring).

---

## 1. End-to-End Asset Workflow

```mermaid
flowchart LR
    A["Reference & Geography<br/>(OSM + USGS 3DEP + Oakland Photos)"] --> B["Blender 4.5.17 LTS<br/>(Modeling / CC0 Optimization / Rigging)"]
    B --> C["UVs + PBR Materials<br/>(CC0 Poly Haven 1K Scans)"]
    C --> D["LODs + Collision<br/>(Decimation & Hulls)"]
    D --> E["Export .glb<br/>(glTF 2.0, Y-Up, Meters)"]
    E --> F["Automated pygltflib Gate<br/>(validate_glb_pipeline.py)"]
    F --> G["Godot 4.7.2 --import & Test<br/>(test_godot_glb_import.gd)"]
    G --> H["Multi-Run Compat Benchmark<br/>(CPU/GPU ms, VRAM, 5 Captures)"]
```

## 2. Directory Structure

- `tools/art_pipeline/` — Headless Blender `.py` builders, CC0 Poly Haven fetcher, decimation optimizer, `pygltflib` validator, Godot import test, and isolated Python `.venv` (`numpy`, `Pillow`, `pygltflib`).
- `assets/models/glb/` — Game-ready `.glb` assets organized by domain: `architecture/`, `characters/`, `vehicles/`, `foliage/`, `props/`.
- `assets/third_party/polyhaven/` — Curated CC0 1K scanned PBR texture sets (`textures/`) and machine-readable provenance `manifest.json`.
- `docs/art_pipeline/` — All 6 standards, asset inventory, Blender tooling report, Godot import report, and JSON validation artifacts.

## 3. Strict Asset Status Taxonomy (Never Mixed)

Every asset in THE UNDERWORLD must be classified into exactly one of five categories:
1. **Finished Production Asset** — Artist-authored, sculpted/retopologized, textured, LOD'd, rigged (if applicable), and owner-approved in-engine.
2. **AI-Generated and Cleaned Game Asset** — Generated via AI 3D tooling (e.g., Meshy) and retopologized, UV-unwrapped, decimated, and verified in Blender + Godot.
3. **Procedural Prototype** — Script-generated Blender or GDScript geometry used for blockout, pipeline validation, or early hero iteration (clearly flagged for artist replacement).
4. **Temporary Placeholder** — Scale or functional stand-in pending replacement.
5. **External Licensed Asset** — Verified third-party asset (e.g., Poly Haven CC0 1.0) with logged URL, license, and Blender optimization record.

## 4. Compatibility Renderer Guardrails

Supported and actively used: Standard PBR (`StandardMaterial3D`), normal/roughness/AO maps, `Sky3D` scattering + 2D cirrus clouds (`RADIANCE_SIZE_64`, `PROCESS_MODE_INCREMENTAL`), `Terrain3D`, `MultiMeshInstance3D` batching, visibility-range culling, 2-split directional shadows.  
Explicitly excluded in Compatibility: SSR, volumetric fog, SDFGI, VoxelGI, per-pixel volumetric cloud raymarching (`cumulus_visible = false` on iGPU), and `glow_enabled = true`.
