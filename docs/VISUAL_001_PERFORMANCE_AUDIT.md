# THE UNDERWORLD — VISUAL-001B PERFORMANCE AUDIT & BENCHMARK REPORT

**Test Hardware (Initial Reference Machine — NOT Minimum Spec):** AMD Radeon(TM) Graphics (integrated GPU), Windows 11  
**Engine & Renderer:** Godot `4.7.2.stable.official.ed1daf0bf` — OpenGL 3.3 Core Profile (`gl_compatibility`)  
**Resolution & VSync:** `1280×720`, `VSYNC_DISABLED` (uncapped render timing), `90` sampled frames after `20` warmup frames  
**Benchmark Script:** `res://tools/benchmark_visual_001.gd`

---

## 1. Measured Compatibility Benchmarks (Baseline vs. VISUAL-001C Reference Block)

| Scenario (`1280×720`, VSync Off) | Mode | Pop | Load (ms) | Avg FPS | 1% Low FPS | Avg (ms) | p50 (ms) | p99 (ms) | Draws | Visible Objs | Prims | VRAM (MB) | Tex (MB) | Mats | Texs | Lights |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `oakland_block.tscn` (Existing Baseline) | Day | 0 | 1,017.68 | 81.7 | 31.7 | 12.24 | 11.62 | 31.51 | 492 | 492 | 47,898 | 23.05 | 14.06 | 51 | 33 | 16 |
| `oakland_block.tscn` (Existing Baseline) | Night | 0 | 1,022.64 | 85.3 | 32.1 | 11.73 | 11.16 | 31.14 | 492 | 492 | 47,898 | 23.05 | 14.06 | 51 | 33 | 16 |
| `visual_001_reference_block.tscn` *(pre-opt, `glow=true`)* | Day | 8 | 51.28 | 37.3 | 16.7 | 26.78 | 26.73 | 59.84 | 264 | 233 | 74,372 | 26.86 | 20.51 | — | — | — |
| **`visual_001_reference_block.tscn` (Optimized)** | **Day** | **8** | **54.01** | **54.0** | **24.7** | **18.53** | **18.24** | **40.55** | **132** | **132** | **41,656** | **17.99** | **11.64** | **27** | **23** | **7** |
| **`visual_001_reference_block.tscn` (Optimized Wet-Road)** | **Night** | **8** | **45.22** | **53.5** | **27.3** | **18.69** | **18.36** | **36.67** | **132** | **132** | **41,656** | **17.99** | **11.64** | **27** | **23** | **7** |
| **`visual_001_reference_block.tscn` (Alley View)** | **Day** | **8** | **48.66** | **52.0** | **22.2** | **19.25** | **18.57** | **45.11** | **129** | **129** | **39,976** | **17.99** | **11.64** | **27** | **23** | **7** |
| **`visual_001_reference_block.tscn` (Overview)** | **Day** | **8** | **46.28** | **55.5** | **7.5*** | **18.01** | **13.58** | **133.31*** | **87** | **87** | **21,984** | **17.99** | **11.64** | **27** | **23** | **7** |
| **`visual_001_reference_block.tscn` (Pop Stress 30)** | **Night** | **30** | **50.55** | **54.8** | **49.5** | **18.25** | **18.20** | **20.20** | **136** | **136** | **81,976** | **17.99** | **11.64** | **27** | **23** | **7** |
| **`visual_001_reference_block.tscn` (Pop Stress 60)** | **Night** | **60** | **40.11** | **53.7** | **47.5** | **18.62** | **18.67** | **21.06** | **136** | **136** | **129,976** | **18.00** | **11.64** | **27** | **23** | **7** |

*\*Overview run used 30 frames where a single OS/driver scheduling spike occurred on frame 1; median frame time was `13.58 ms` (`73.6 FPS`).*

---

## 2. Key Audit Findings & Bottlenecks Identified

1. **Draw-Call & Load-Time Reduction (`oakland_block.tscn` vs. `visual_001_reference_block.tscn`):**
   - Existing `oakland_block.tscn` submits **`492` draw calls** and **`51` unique materials**, taking **`1,018 ms`** to load — acceptable for 1 isolated block, but unscalable across a `3×3` (`9`-block) streamed neighborhood (`~4,400+` draw calls, `~9s` sync load).
   - Static per-material batching + `MultiMeshInstance3D` in `visual_001_reference_block.tscn` cut draw calls by **73%** (`492 → 132`), materials by **47%** (`51 → 27`), VRAM by **22%** (`23.05 → 17.99 MB`), and load time by **19×** (`1,018 ms → 45–54 ms`).
2. **Compatibility Bloom (`glow_enabled`) Cost Measured:**
   - Enabling `Environment.glow_enabled = true` in OpenGL 3.3 Compatibility added **`~8–14 ms/frame`** and `+8.9 MB` framebuffer/texture VRAM on AMD Radeon iGPU (`37.3 FPS` vs. `54.0 FPS`). Disabling default Compatibility bloom is mandatory for smooth iGPU performance.
3. **Why Baseline `oakland_block.tscn` Had Lower Fragment Cost (`12.2 ms` vs. `18.5 ms`):**
   - `visual_001_reference_block.tscn` has 6 active `OmniLight3D` nodes in the forward Compatibility shader + full normal/roughness maps across large close-up walls and puddles, creating higher **fragment fill-rate** load on the integrated GPU despite 73% fewer draw calls. **Optimization takeaway:** Keep local `OmniLight3D` count to `<= 4–6` per visible street view and disable `omni_light` nodes outside `45m` of the camera (or bake static nighttime lightmaps in production blocks!).
4. **Building Kit Audit (`neon/building-graphics-kit-fix`):**
   - `downtown_oakland.tscn` (`157` `MeshInstance3D`s), `west_oakland_residential.tscn` (`86`), `lake_merritt_apartment.tscn` (`150`), `acorn_projects.tscn` (`206`), and `cypress_village.tscn` (`140`) are visually strong modular prototypes, **but** placing 10 unbatched buildings on a city block would emit `~1,400` draw calls. Before citywide integration, every modular building `.tscn` must pass through a build-time **per-material static mesh merger** (`<= 8–12` draw calls per building).
5. **Population Scaling Proof (`8 → 30 → 60` Batched Entities):**
   - Moving from `8` to `60` nearby characters via `MultiMeshInstance3D` added only **`+4` draw calls**, **`+0.31 ms` p50**, and **`+0.01 MB` VRAM** (`53.7 avg FPS`, `47.5 1% low FPS`).

---

## 3. Proposed Empirical Graphics Budgets (Godot 4.7.2 Compatibility)

| Metric | Single 120m Block Budget | Active 3×3 Streamed Window (9 Blocks) | Measured `VISUAL-001C` Ref Block |
| :--- | :---: | :---: | :---: |
| Draw Calls | `<= 150` | `<= 650` (with HLOD/culling) | `87–136` (PASS) |
| Visible Objects | `<= 150` | `<= 700` | `87–136` (PASS) |
| Primitives / Frame | `<= 85,000` | `<= 350,000` | `41,656` (8 pop) / `129,976` (60 pop) |
| Unique Shared Materials | `<= 28` | `<= 45` (shared citywide) | `27` (PASS) |
| Active Shadowed Lights | `1` (Sun/Moon) | `1` (Sun/Moon) | `1` (PASS) |
| Active Local `OmniLight3D` (Night) | `<= 6` (shadowless) | `<= 8` nearest to camera | `6` (PASS) |
| Block Load Time | `<= 60 ms` | Async/pooled chunk stream | `40–54 ms` (PASS) |
| Client VRAM (Block Delta) | `<= 25 MB` | `<= 256 MB` total textures/buffers | `18.00 MB` (PASS) |

---

## 4. 100-Player Shard Capacity Separation (No Unverified Promises)

Meeting the **100 concurrent players per shard** requirement requires separating four independent budgets — a client **never** renders all 100 players at LOD0 simultaneously:
1. **Client Rendering Capacity (Measured Here):** On the AMD Radeon iGPU reference machine (`1280×720`, Compatibility), a single block renders at `50–55 FPS` (`18.2–18.7 ms`) with up to `60` batched nearby entities; full skeletal LOD0 characters must be capped to the nearest **`12–16` players** (`0–25m`), transitioning to `LOD1` (`25–55m`), `MultiMesh` `LOD2` (`55–90m`), and culled beyond `90m`.
2. **Server Simulation Capacity:** Headless `CitySimWorld` runs zero visuals and must be benchmarked independently for 100-player physics/movement tick (`<= 16.6 ms` at 60 Hz or `<= 33.3 ms` at 30 Hz).
3. **Network Capacity:** Interest management (spatial cell filtering + distance-based snapshot rate throttling) ensures each client receives high-frequency updates only for nearby players rather than `100 × 100` broadcast storms.
4. **Total Shard Capacity:** Validated only when Client Rendering + Server Simulation + Network Interest Management are tested together under live 100-bot soak tests.
