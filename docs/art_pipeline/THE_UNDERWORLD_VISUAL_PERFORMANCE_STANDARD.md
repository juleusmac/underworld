# THE UNDERWORLD — Visual Performance Standard (Godot 4.7.2 Compatibility)

**Test Configuration:** AMD Radeon(TM) Graphics (integrated GPU), `1280×720`, `VSYNC_DISABLED`, OpenGL 3.3 Compatibility (`gl_compatibility`), multi-run `360` sampled frames (`2 × 180` after `40` warmup frames), separate CPU & GPU frame times via `RenderingServer.viewport_set_measure_render_time`.

---

## 1. Proposed Performance Targets (Subject to Owner Approval)

| Metric | Target (`1280×720` AMD iGPU) | Current Measured (Acorn Pipeline Build) | Gap & Root Cause |
| :--- | :---: | :---: | :--- |
| **Average FPS** | `>= 60.0 FPS` (`<= 16.67 ms`) | **52.4 FPS Day / 58.3 FPS Night** | Within `1.1 ms` of 60 FPS at night (`gpu_ms=15.21 ms`); Day `gpu_ms=17.74 ms` due to `172` draws & `242 MB` uncompressed texture bandwidth |
| **True 1% Low FPS** | `>= 50.0 FPS` (proposed review target) | **27.4 FPS Day / 17.2 FPS Night** | Windows DWM / iGPU shader & VRAM paging spikes under `242 MB` texture memory in uncapped windowed mode |
| **CPU Render Time** | `<= 4.0 ms` | **`1.17 ms` Day / `1.06 ms` Night** | **PASS** (huge headroom) |
| **GPU Render Time** | `<= 15.0 ms` | **`17.74 ms` Day / `15.21 ms` Night** | Near target; downscaling CC0 prop textures to `512px` + disabling Sky3D 4K starfield will recover `~3–5 ms` GPU & `~160 MB` VRAM |
| **Draw Calls** | `<= 130` | **172 Day / 107 Night** | Night passes; Day shadow-pass adds ~65 draws from individual prop GLB nodes (batching into MultiMesh recovers this) |
| **VRAM / Texture Mem** | `<= 96 MB` | **256.0 MB VRAM / 242.2 MB TexMem** | Driven by Sky3D 4K starfield + 1K uncompressed textures inside 7 CC0 `.glb` props |

## 2. Measured Optimization Impact Across Pipeline Passes

| Pipeline Pass | Day Avg FPS | Night Avg FPS | CPU / GPU (ms) | Draws (D/N) | Prims (D/N) | VRAM (MB) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| Prior Procedural Reset (`cc4c5d9`, 120f) | 54.2 | 51.1 | Not split | 96 / 96 | 239,433 | 32.30 |
| Initial GLB + Sky3D Volumetric Clouds (360f) | 25.7 | 25.4 | 1.51 / 37.57 | 370 / 371 | 180,459 | 272.57 |
| Joined Blender GLBs + Cirrus-Only Sky3D (360f) | 38.4 | 42.6 | 0.94 / 22.95 | 106 / 107 | 43,485 | 256.57 |
| **Current: + Radiance 64 Incremental + 2-Split Shadows (360f)** | **52.4** | **58.3** | **1.17 / 17.74 (D) · 1.06 / 15.21 (N)** | **172 / 107** | **85,249 / 45,755** | **256.00** |

## 3. Mandatory Compatibility Optimization Rules

1. **Join static sub-meshes in Blender** before `.glb` export (`1` mesh for props/foliage/arch modules, `<= 5` meshes for hero vehicles).
2. **Sky3D iGPU Profile:** Keep `cumulus_visible = false`, `cirrus_visible = true`, `radiance_size = Sky.RADIANCE_SIZE_64`, `process_mode = Sky.PROCESS_MODE_INCREMENTAL`, `glow_enabled = false`.
3. **Shadows:** `SHADOW_PARALLEL_2_SPLITS`, `directional_shadow_blend_splits = false`, `max_distance <= 135m`; disable shadow casting on small street props, fine trim, and alpha-cutout foliage.
4. **Next Optimization Milestone (Pre-Rollout):** Downscale CC0 prop GLB textures from `1024px` to `512px` and strip unused Sky3D 4K starfield textures to drop Texture Memory from `242 MB -> < 80 MB` and push both Day & Night comfortably above `60+ FPS` with improved 1% lows.
