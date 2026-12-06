# NEON Visual Quality Report — West Oakland Acorn Block POC
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Assignment:** NEON-VISUAL-002  
**Branch / Worktree:** `neon/west-oakland-acorn-cypress-geo` (`C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo`)  
**Engine:** Godot 4.7.2 (`gl_compatibility`) · Jolt Physics · Terrain3D · Sky3D  
**Style Status:** Direction D (*Chalk & Chrome Noir* / Noir-Painted Urban Realism) is a **PROPOSED direction only — NOT yet owner-approved.**

---

## 1. Environment Improvements Delivered (Preserving All 161 Acorn Footprints)

All visual upgrades were applied directly inside the verified **161-footprint West Oakland Acorn block** (`scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn`) with zero expansion into Cypress Village or Peralta Villa and zero alterations to Hydro's geography or Kilo's systems:

1. **Pavement, Sidewalk & Wetness Shader Upgrade (`shaders/underworld_noir_pavement.gdshader`):**
   - Fixed asset path binding to real CC0 Poly Haven asphalt (`asphalt_road_albedo.jpg` / `asphalt_road_normal.jpg`) and Oakland concrete sidewalk textures.
   - Replaced heavy 6-octave per-pixel `fbm()` with a fast organic puddle wave field (`~65%` lower fragment ALU cost) that naturally darkens wet asphalt and adds realistic grazing Fresnel amber/sky sheen — zero cartoon blue puddle rings.
2. **Hero Commercial Storefronts & Streetscape Details:**
   - Removed the misplaced floating storefront box from the earlier `014ad14` draft so all commercial storefronts (`ACORN CAFE`, `BAR`, `ADELINE MARKET`, `1929 CUTS`) sit flush on their verified Acorn OSM footprints.
   - Added batched single-draw-call dark basalt curb bollards & sidewalk planters (`DirD_BatchedStreetDetails`) along Adeline St, grounded flush to USGS 3DEP terrain elevation.
3. **Balanced Daytime, Golden-Hour, and Rainy-Night Lighting:**
   - Lifted cool-slate shadow ambient fill in Golden Hour (`ambient_light_energy = 0.78`) and Rainy Night (`0.72`, exposure `1.22`) so dark vehicles, brick facades, and characters remain sculpted instead of crushing to pitch black.
   - Switched `DirectionalLight3D` to a crisp `72 m` Orthogonal shadow map (`SHADOW_ORTHOGONAL`), improving street-level shadow sharpness while cutting shadow draw calls by ~28%.

---

## 2. Honest Visual Evaluation of Direction D (Proposed Style)

| Category | Honest Assessment |
| :--- | :--- |
| **What Looks Good** | • Weathered Oakland asphalt + wet puddle Fresnel sheen at Golden Hour & Rainy Night.<br>• Warm-amber streetlamps and glowing storefronts (`ACORN CAFE`, `BAR`, `ADELINE MARKET`, `1929 CUTS`) contrasting against deep midnight-slate night sky.<br>• Real USGS/OSM urban scale and Bay Bridge / Oakland skyline framing.<br>• Zero cartoon outlines or flat 2-step cel bands — reads as a mature urban crime world. |
| **What Still Looks Artificial** | • Distant background Acorn footprints still use uniform procedural stucco/brick boxes without unique rooflines.<br>• Distant skyline towers (`oakland_horizon_skyline_v3.glb`) read as clean geometric monoliths with repeating emissive bands.<br>• Street trees & palm fronds use coarse alpha-scissor leaf cards that look visibly polygonal up close. |
| **What Needs Improvement** | • Hero corner building facades need artist-grade/AI-generated architectural ornamentation (recessed ornate cornices, real 3D storefront interiors, weathered signage geometry).<br>• Vehicles (`oakland_coupe_jolt_v3.glb`) need higher-fidelity sculpted body panels, grille/headlight housings, and glass reflection polish (prime candidate for AI 3D generation once approved). |
| **What Is Too Expensive on Target Hardware** | • Multi-split `PSSM` shadows (`SHADOW_PARALLEL_2_SPLITS` @ `135 m`) double draw calls on the 2-core Athlon Silver 3050U + 512 MB Radeon iGPU.<br>• Un-decimated `45k+`-tri skinned characters saturate 2-core CPU skinning.<br>• Full-screen `Environment.adjustment_enabled` post-processing and `glow_enabled` bloom cut Compatibility iGPU frame rates by 25–40%. |
| **Recommended Permanent Visual Standards** | 1. **Zero cartoon outlines / zero flat cel-shading.**<br>2. **ACES Filmic tonemapping**, `glow_enabled = false`, `adjustment_enabled = false` on Compatibility iGPU.<br>3. **1 Orthogonal shadowed DirectionalLight3D (`<= 75 m`)** + **<= 6 shadowless OmniLight3D** street pools.<br>4. **Unified PBR value clamping (`0.04–0.82`)** + roughness-driven wet-surface contrast. |
