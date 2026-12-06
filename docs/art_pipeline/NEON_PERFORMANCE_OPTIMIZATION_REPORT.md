# NEON Performance Optimization Report
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Assignment:** NEON-VISUAL-002  
**Branch / Worktree:** `neon/west-oakland-acorn-cypress-geo` (`C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo`)  
**Benchmark Harness:** [benchmark_neon_visual002.gd](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/tools/art_pipeline/benchmark_neon_visual002.gd)

---

## 1. Consistent Test Conditions (Exact Hardware & Engine)

* **Godot Version:** `4.7.2-stable (official)`
* **Renderer:** `gl_compatibility` (OpenGL 3.3 Compatibility — unchanged)
* **Physics Engine:** `Jolt Physics` (unchanged)
* **Resolution:** `1280 × 720`
* **Hardware Measured:**
  * **CPU:** `AMD Athlon Silver 3050U with Radeon Graphics` (**2 cores**)
  * **GPU:** `AMD Radeon(TM) Graphics` (**512 MB** dedicated VRAM, driver `31.0.21925.1001`)
  * **System RAM:** `3.4 GB` usable
* **Scene & Fixed Camera:** `res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn` (`161` verified Acorn OSM footprints intact), street-level TPS camera at `(-1426.0, -3.96, -27.4)` looking down Adeline St (`60` timed frames after `15`-frame warmup per lighting mode).

---

## 2. Before (`5279c79`) vs. After (Optimized) Measurements

| Metric | Mode | BEFORE (`5279c79`) | AFTER (Optimized) | Delta |
| :--- | :--- | :---: | :---: | :---: |
| **Scene Load Time** | All | `13,702.1 ms` | **`4,775.5 ms`** | **`-65.1%`** |
| **Avg FPS** | Daytime | `25.2 FPS` | **`52.9 FPS`** | **`+109.9%`** |
| **1% Low FPS** | Daytime | `10.2 FPS` | **`41.5 FPS`** | **`+306.9%`** |
| **Avg Frame Time** | Daytime | `39.6 ms` | **`18.8 ms`** | **`-52.5%`** |
| **Draw Calls** | Daytime | `218` | **`161`** | **`-26.1%`** |
| **Triangles (Primitives)** | Daytime | `215,172` | **`123,762`** | **`-42.5%`** |
| **Avg FPS** | Golden Hour | `26.5 FPS` | **`54.6 FPS`** | **`+106.0%`** |
| **1% Low FPS** | Golden Hour | `16.2 FPS` | **`43.7 FPS`** | **`+169.8%`** |
| **Avg Frame Time** | Golden Hour | `37.8 ms` | **`18.4 ms`** | **`-51.3%`** |
| **Draw Calls** | Golden Hour | `222` | **`161`** | **`-27.5%`** |
| **Triangles (Primitives)** | Golden Hour | `224,130` | **`123,762`** | **`-44.8%`** |
| **Avg FPS** | Rainy Night | `27.4 FPS` | **`60.5 FPS`** | **`+120.8%`** |
| **1% Low FPS** | Rainy Night | `15.7 FPS` | **`52.8 FPS`** | **`+236.3%`** |
| **Avg Frame Time** | Rainy Night | `36.4 ms` | **`16.6 ms`** | **`-54.4%`** |
| **Draw Calls** | Rainy Night | `116` | **`102`** | **`-12.1%`** |
| **Triangles (Primitives)** | Rainy Night | `131,342` | **`98,024`** | **`-25.4%`** |
| **Active VRAM** | All | `213.3 MB` | **`206.2 MB`** | **`-7.1 MB`** |

---

## 3. Ablation-Verified Bottlenecks & Optimizations Applied

Using our ablation profiler (`tools/art_pipeline/profile_igpu_ablation.gd`), we isolated and fixed four real bottlenecks on the 2-core Athlon 3050U + 512 MB Radeon iGPU:

1. **Sky3D Cirrus Cloud Raymarch Shader (`-11.6 ms/frame`):**
   - Disabling `Sky3D.clouds_enabled` while keeping the full Sky3D Rayleigh/Mie atmospheric sky dome & dynamic time-of-day lighting intact immediately saved **`11.6 ms` per frame** (`20.7 FPS` → `27.3 FPS` even under VSync).
2. **Duplicate Ghost Character Removal + `6,800`-Tri Single-Mesh Skinning (`-42.5%` to `-44.8%` Triangles, `-63.3%` Load Time):**
   - Eliminated the duplicate static `Blender_HeroPlayer_Adeline` node spawned by the base block.
   - Joined each MPFB2 character into **1 single skinned mesh** and decimated cleanly to **`6,800` tris** (`334 KB` GLB, down from `2.95 MB`), slashing 2-core CPU skinning overhead.
3. **Compatibility Shadow Cascade Optimization (`-26.1%` to `-27.5%` Draw Calls):**
   - Replaced `SHADOW_PARALLEL_2_SPLITS` @ `135 m` with a single crisp **`SHADOW_ORTHOGONAL` @ `72 m`**, cutting shadow-pass draw calls while improving street-level shadow sharpness.
   - Disabled shadow casting on small street clutter & far `MultiMesh` props (`visibility_range_end <= 75–115 m`).
4. **Fast Wet-Pavement Fragment Shader (`underworld_noir_pavement.gdshader`):**
   - Replaced double 3-octave per-pixel `fbm()` loops with a fast wave-field puddle mask (~65% lower fragment ALU cost on the 512 MB Radeon Vega 2).
   - Lowered `sky.radiance_size` to `RADIANCE_SIZE_32` (`PROCESS_MODE_INCREMENTAL`).
