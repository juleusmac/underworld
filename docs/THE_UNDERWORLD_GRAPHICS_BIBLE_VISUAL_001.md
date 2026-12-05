# THE UNDERWORLD — GRAPHICS BIBLE (VISUAL-001A)

**Status:** Owner Review Draft (Branch `neon/visual-001-graphics-standard`)  
**Engine & Renderer (LOCKED):** Godot `4.7.2.stable` — Compatibility (`gl_compatibility` / OpenGL 3.3)  
**Visual Target:** High-End Game Realism  
**Engineering Priority:** **Performance First** (100 concurrent players per shard)  
**Setting Era (LOCKED):** Modern-Day Contemporary Oakland & Chicago (`"1929"` is brand/title only — never 1920s era)

---

## 1. Visual Identity & Aesthetic Pillars

THE UNDERWORLD targets grounded, atmospheric modern open-world realism inspired by:
- **Environmental Scale & Immersion (GTA standard):** 1:1 human proportions, authentic street widths (`12m` roadways, `4m` sidewalks), readable silhouettes, and lived-in urban variation.
- **Dense Urban Infrastructure (Watch Dogs Oakland standard):** Weathered concrete sidewalk panels, grass verge strips, wooden utility poles with overhead lines, awnings, AC condensers, recycling bins, street trees, and neighborhood-authentic storefronts.
- **Cinematic Lighting & Depth (Unreal-inspired presentation within Compatibility):** Crisp California golden-afternoon sunlight, deep blue-teal twilight skies, warm amber streetlights reflecting off damp asphalt at night, and atmospheric distance fog.
- **Original THE UNDERWORLD Brand Palette:** Restrained **matte black**, **concrete gray**, **off-white/limestone**, and **electric gold/amber** signage and UI accents.

---

## 2. Asset Quality Tiers

| Tier | Scope | Geometry & Material Standard | Draw-Call Rule | Distance Culling |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 0 — Hero Landmarks & Enterable Interiors** | Major Oakland/Chicago landmarks, geographically authentic **Acorn** & **Cypress Village** developments, enterable lobbies/interiors | Modular articulated architecture, recessed glazing, real hollow doorway/courtyard collision, shared 1024px–2048px tiled PBR maps | Statically merged per material (`<= 12` draw calls/building); interiors culled when outside portal radius | Full detail `0–85m`; simplified exterior shell `85–260m` |
| **Tier 1 — Standard Playable Block Buildings** | Street-front retail, brick mid-rises, contemporary apartments, residential townhouses | Multi-story modular massing, recessed window reveals, cornices, awnings, rooftop HVAC | Statically batched per block/material (`<= 16` draw calls for all buildings in a 120m block) | Full facade `0–120m`; simplified silhouette `120–320m` |
| **Tier 2 — Repeated Street Infrastructure & Props** | Streetlights, utility poles, trees, parked vehicles, bins, bollards, AC units, benches, fences | Low-poly clean silhouettes (`80–400` tris/prop) sharing pooled materials | **Mandatory `MultiMeshInstance3D`** per block/chunk (`1–2` draw calls per prop class) | Micro-props (`bins/AC/clutter`): `65–75m`; Poles/trees/cars: `120–160m` |
| **Tier 3 — Background Skyline & Distant Districts** | Non-playable distant skyline silhouettes & outer city districts | Low-poly extruded massing (`<= 60` tris/building), single batched mesh per district | `<= 4` draw calls per distant district | Visible `150–650m` |

---

## 3. Domain Standards (A–F)

### A. Architecture
- **Scale:** Strict `1:1` human scale (`1 unit = 1m`; ground retail `4.0–4.6m`, upper floors `3.2–3.6m`, doorways `2.2–2.7m` tall).
- **Neighborhood Specificity:**
  - *Downtown Oakland / Uptown:* Basalt/concrete retail podiums, warm limestone/brick mid-rises, recessed curtain-wall glazing, restrained electric-gold storefront bands.
  - *West Oakland Residential:* Raised foundations, covered porches, 2-story bay windows, clapboard siding, pitched roofs.
  - *Lake Merritt:* Contemporary stucco/terracotta/charcoal mid-rises with cantilevered glass balconies and rooftop pergolas.
  - *Gritty Service Alleys:* Weathered brick walls with mortar normal maps, mounted AC condensers, fire-escape platforms, iron fencing, utility poles, and damp puddle strips.
- **Geographic-First Rule (Acorn & Cypress Village):** Real West Oakland housing communities (**Acorn** at Adeline/Filbert/8th–10th St; **Cypress Village / Peralta Villa** at 10th–14th St, Kirkham–Mandela Pkwy) **must** establish verified OSM footprints, street alignments, courtyards, parking, Mandela Parkway vs. historic Cypress Freeway corridor, and USGS 3DEP NAVD88 terrain in the approved M1 `OaklandGeoProjection` coordinate system *before* architectural detailing.

### B. Streets & Environment
- Canonical `120m × 120m` playable blocks with `12m` asphalt roadways, `0.18m` raised concrete curbs, `4m` tiled sidewalks, optional `1.15m` grass verge strips, double-gold centerlines, white crosswalks, wooden utility poles, LED streetlights, street trees, and district-varied props.

### C. Characters & NPCs
- Realistic human proportions (`1.75–1.82m` height, `0.28m` capsule radius) and contemporary modern Oakland/Chicago streetwear, workwear, and uniforms (zero 1920s period defaults).
- **Distance LOD & Throttling:**
  - `LOD0 (0–25m):` Full skeletal mesh, normal/roughness material, 60 Hz animation.
  - `LOD1 (25–55m):` Reduced-bone mesh, shared clothing atlas, 30 Hz animation.
  - `LOD2 (55–90m):` Batched `MultiMeshInstance3D` simplified silhouette (`<= 2` draw calls for all distant pedestrians/players), 10–15 Hz transform update.
  - `> 90m:` Culled from client rendering (replicated only as lightweight interest/map state if needed).

### D. Vehicles
- Realistic modern sedan, SUV, van, delivery truck, and city bus proportions (`~4.4–4.8m` sedan length, `1.88m` width).
- **LOD Policy:**
  - `LOD0 (0–35m):` Articulated body, separate rotating wheels, emissive LED headlights/taillights, dark tinted glass, subtle interior cabin depth.
  - `LOD1 (35–95m):` Merged body+cabin mesh, non-rotating wheel cylinders, no interior geometry.
  - `LOD2 (95–150m):` `MultiMeshInstance3D` silhouette; `> 150m` culled.

### E. Lighting & Atmosphere (Compatibility-First)
- **Day Mode:** Single shadow-casting `DirectionalLight3D` (`directional_shadow_max_distance = 135m`, **`directional_shadow_blend_splits = false`** to avoid 2× fragment shadow sampling on OpenGL 3.3 iGPUs), `ProceduralSkyMaterial`, `TONE_MAPPER_ACES`, subtle atmospheric distance fog (`fog_density = 0.0018`).
- **Night / Dusk Mode:** Cool low-energy moonlight (`0.28`), strictly budgeted **<= 6 shadowless `OmniLight3D` streetlamps per active block** (`omni_range <= 24m`), emissive lamp heads & warm interior windows, and **Wet-Road PBR Roughness Modulation** (`roughness = 0.06–0.20`, `metallic = 0.16–0.32` on asphalt and puddle strips) to achieve realistic amber streetlamp reflections at zero extra reflection-pass cost.
- **Compatibility Post-Processing Rule:** Full-screen `Environment.glow_enabled` is **disabled by default** in Compatibility (measured `~14 ms` multi-pass bloom tax on AMD Radeon iGPU; may be offered only as an opt-in High-tier desktop setting).

### F. Materials & Textures
- **Shared Material Library:** All blocks draw from `res://assets/materials/oakland/` (`<= 28` shared materials per block, `<= 24` shared textures).
- **Texture Resolution Caps:**
  - World-tiled surfaces (asphalt, brick, concrete, limestone, metal): `512×512` to `1024×1024` (VRAM-compressed S3TC/BC).
  - Hero signage / UI / character atlases: `1024×1024`.
  - Micro-props / distant silhouettes: `256×256` or untextured PBR roughness/albedo.

---

## 4. Performance Engineering & Server/Client Separation

1. **Strict Headless Server Separation:** `CitySimWorld` and headless city servers load **zero** meshes, textures, `WorldEnvironment`, lights, or decorative props — only authoritative collision shells, road graph, and simulation state.
2. **12 Mandatory Client Optimizations:** Static per-material batching, `MultiMeshInstance3D` for all repeated props/trees/vehicles/distant NPCs, `visibility_range_end` distance culling, chunk-based streaming (`3×3` active neighborhood window), LOD0–LOD2 character/vehicle tiers, shared PBR material pooling, simplified box/trimesh collision shells, interior portal culling, shadow-split blend off, shadowless local night lights (`<= 6`/block), Compatibility bloom off by default, and distance-throttled animation/replication updates.
