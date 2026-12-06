# THE UNDERWORLD — Complete Visual Style Bible (20-Point Production Standard)
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Art Direction:** Direction D — *Noir-Painted Urban Realism* ("Chalk & Chrome Noir")  
**Engine Target:** Godot 4.7.2 (GL Compatibility) · Jolt Physics · Terrain3D · Sky3D  
**Authoring Pipeline:** AI 3D/Texture Generation + Blender 4.5.17 LTS Automated Preparation  
**Status:** Authoritative Standard for VISUAL-DIRECTION-RESET-001 (Part 3)

---

## What Makes an Asset Belong to *THE UNDERWORLD*

An asset belongs to *THE UNDERWORLD* if — and ONLY if — it satisfies all five pillars:
1. **Grounded Silhouette:** Real-world American urban proportions (West Oakland / Chicago). No blocky primitive boxes, no toy/chibi exaggeration.
2. **Painterly PBR Surface Restraint:** Tactile, slightly softened oil-painted surface planes with crisp structural edges (brick mortar, door frames, metal seams, fabric folds) — never noisy raw photo-grain and never flat plastic cel-shading.
3. **Zero Cartoon Outlines:** No black ink hulls, no comic crosshatching, no halftone dot overlays. Depth comes from **real light, shadow contrast, baked AO, and subtle sky-tinted rim separation**.
4. **Value & Saturation Discipline:** Albedo luminance stays inside `[0.04, 0.82]` linear reflectance (no crushed pitch-black `#000000` albedos, no blown-out neon-white `#FFFFFF` walls). Desaturated, weathered base materials let **warm amber lights, neon signage, and hero characters** pop naturally.
5. **Engine-Verified Readiness:** Metric scale (`1m`), `-Z` forward, `<= 1` joined mesh for static props (`<= 5` for hero vehicles with 4 wheels), `512px–1024px` compressed textures, Jolt Physics collision hull, and LOD0/LOD1 where applicable.

---

## The 20-Point Visual Style Specification

### 1. Overall Visual Identity
* **Genre Tone:** Mature, gritty, modern urban crime cinema with the tactile brushwork and tonal discipline of an illustrated neo-noir film (*Dishonored 2* / *Arcane* surface restraint + *Arkham Knight* / *Max Payne 3* lighting drama + *GTA V* California/Midwest urban scale).
* **Visual Hierarchy:** Dark, grounded streets and weathered architectural mid-tones frame warm illuminated storefronts, chrome/paint vehicle highlights, and clearly silhouetted characters.

### 2. Character Art Direction
* **Proportions:** Realistic adult human proportions (`1.72 m – 1.86 m` height, `7.5` head-heights, anatomical shoulders, taper, neck, hands, and footwear). Never cube-torsos or capsule-limbs.
* **Silhouettes & Wardrobe:** Layered modern streetwear with strong collar, hood, jacket-hem, and footwear silhouettes (e.g., protagonist's dark washed denim jacket with back emblem over heather-grey hoodie, dark jeans, sneakers, fitted cap; pedestrians in hoodies, bombers, work jackets, chinos).
* **Shading & Materials:** Soft painterly PBR skin (`roughness 0.58–0.68`, warm undertones, zero plastic shine), matte woven fabrics (`roughness 0.78–0.90`), subtle leather/denim sheen (`roughness 0.45–0.65`).
* **Rigging & Animation:** Standardized humanoid skeleton (`Skeleton3D` / Mixamo / Godot `SkeletonProfileHumanoid` compatible) in A-pose/T-pose, ready for idle, walk, sprint, and jump blending.

### 3. Building Architecture
* **Authentic Urban Archetypes (Oakland / Chicago):**
  1. **Corner Commercial / Mixed-Use Brick (2–4 stories):** Dark basalt/painted-concrete ground-floor storefront base, warm weathered terracotta/red-brown brick uppers, stone sills, projecting metal cornice, recessed window bays, exterior fire escape.
  2. **Bay Area Residential / Victorian-Craftsman Duplex (2 stories):** Painted clapboard/slate-blue or warm-ochre siding, bay window bump-outs, pitched shingled roof, wooden porch trim, concrete steps.
  3. **Industrial / Mid-Rise Concrete & Stucco Warehouse-Loft (2–3 stories):** Weathered poured concrete or warm cream stucco, roll-up steel loading shutters, steel mullions, rooftop HVAC units, vertical rain-stain grime at roof/ground transitions.
* **Mandatory Architectural Depth:** Every hero building must feature **recessed window frames (`>= 0.12 m` inset)**, **projecting cornices/sills**, **ground-contact plinth/curb transition**, and **rooftop silhouette detail** (parapets, HVAC, vents, gutters).

### 4. Storefront Design
* **Street-Level Storytelling:** Storefronts are the visual anchor of every block. Each hero storefront must include:
  * Recessed glazed display windows with interior depth cards (warm glowing shelves/bar interior, never flat black stickers).
  * Fabric or corrugated metal awning (`0.8 m – 1.4 m` projection).
  * Framed entry door with kickplate and transom window.
  * Illuminated fascia sign + optional perpendicular blade sign (e.g., warm amber/crimson `OAKLAND`, `BAR`, `ADELINE MARKET`) with controlled emission (`1.1–1.8` energy, never blinding bloom blow-out).
  * Security roll-down shutter housing, exterior wall sconce, and street-level signage/poster decals.

### 5. Vehicle Appearance
* **Proportions & Silhouette:** Authentic modern American street fleet (dark sport coupe, urban SUV, crew-cab pickup, parked sedans) at exact real-world dimensions (`4.4 m – 5.3 m` length, `1.85 m – 2.05 m` width, `1.35 m – 1.85 m` height).
* **Key Structural Details:** Sculpted wheel arches, 4 distinct rubber tires with metallic alloy rims, recessed dark tinted glass greenhouse (`roughness 0.06`, subtle sky tint), side mirrors, grille, front/rear bumpers, and emissive headlights/taillights.
* **Materials:** Deep satin-to-gloss automotive paint (`metallic 0.65–0.85`, `roughness 0.12–0.22`) that catches golden-hour sunset and amber streetlights without mirror-chrome artifacts.
* **Collision:** Simplified single-convex or 2-box Jolt Physics hull (`-colonly`) covering lower chassis + cabin greenhouse.

### 6. Road and Sidewalk Materials
* **Asphalt Road:** Dark weathered aggregate (`albedo ~0.16–0.22`, never flat grey), subtle tar-crack variation, worn double-yellow centerlines (`#C89B2B`) and weathered white crosswalk/lane stripes (`#CFCBC2`).
* **Sidewalks & Curbs:** Scored poured concrete slabs (`1.5 m` joint rhythm) with `0.15 m` raised curb bevels, darkened curb-gutter grime, and storm-drain/manhole accents.
* **Wetness & Puddles:** Controlled by a world-space puddle mask shader — **dry asphalt** sits at `roughness 0.78–0.86`; **wet puddles** darken albedo by `35%` and drop roughness to `0.06–0.12` to reflect sky and warm streetlights naturally. **Strictly NO glowing blue/cyan cartoon puddle rings.**

### 7. Vegetation
* **West Oakland / California Flora:** Balanced mix of **California fan palms** (tapered ringed trunks, arched multi-frond crowns) and **broadleaf urban street trees** (sculpted branching trunks + painterly alpha-scissor leaf clusters, `alpha_scissor_threshold = 0.45`).
* **Color Discipline:** Olive-green to deep cypress-green foliage (`desaturated 15–25%`) so trees sit harmoniously in warm golden-hour and moody night lighting instead of looking neon-lime.
* **Performance:** Trunks cast shadows; alpha-scissor leaf crowns disable shadow casting in Compatibility to protect 60+ FPS.

### 8. Environmental Props
* **Hero Urban Dressing:** Steel streetlamps, wooden Oakland utility poles with crossarms, 3-lens visored traffic signals, fire hydrants, steel trash cans, commercial dumpsters, utility boxes, benches, fire escapes, security cameras, pole banners, concrete road barriers, and chain-link fencing.
* **Scale & Placement:** Every prop is grounded flush to USGS terrain/sidewalk elevation (`zero floating props`) and grouped into natural urban clusters (corner hydrant + trash bin + pole + banner).

### 9. Surface Textures
* **Resolution Standards:**
  * Hero buildings & storefronts: `1024×1024` seamless PBR sets (Albedo, NormalGL, ARM/Roughness).
  * Street props & furniture: `512×512` JPEG/WebP embedded in GLB (`< 2 MB` per prop).
  * Characters & hero vehicles: `1024×1024` packed textures.
* **Underworld Painterly PBR Treatment:** Every raw photo or AI texture undergoes mild edge-preserving smoothing + subtle micro-contrast compression + cavity AO darkening so textures read as cohesive illustrated surfaces without noisy pixel sparkle at distance.

### 10. Lighting
* **Compatibility Lighting Budget (Strict):**
  * **1 Shadowed `DirectionalLight3D`** (Sun or Moon, `SHADOW_PARALLEL_2_SPLITS`, `directional_shadow_blend_splits = false`, max shadow distance `110 m – 130 m`).
  * **Up to 6 Shadowless `OmniLight3D`** local pools (streetlamps + hero storefront spill, `omni_range 12 m – 18 m`, `omni_attenuation 1.6`).
  * **Sky3D Ambient IBL** (`RADIANCE_SIZE_64`, `PROCESS_MODE_INCREMENTAL`) providing cool atmospheric fill in shadows.
* **Chiaroscuro Contrast:** Always maintain a **2.5:1 to 4:1** warm-key vs. cool-fill temperature split so architectural forms sculpt cleanly in 3D.

### 11. Weather
* **Supported States:** Clear/Dry, Golden-Hour Clear/Damp-After-Rain, and Rainy-Night.
* **Rain Presentation:** Fine angled falling rain streaks (`MultiMeshInstance3D`, subtle translucent cool-silver alpha `0.18–0.28`) + subtle expanding translucent ground splash rings on puddles + wet pavement roughness mask. Never thick white cartoon lines.

### 12. Color Grading
* **Tonemapper:** `Environment.TONE_MAPPER_ACES` (or `FILMIC` fallback if shadows crush too hard) with `exposure = 1.0`, `white = 6.0`.
* **Adjustments (`adjustment_enabled = true`):** Subtle cinematic contrast (`1.06–1.10`), controlled saturation (`1.02–1.08`), warm highlights / cool slate shadows.
* **Glow/Bloom:** Disabled (`glow_enabled = false`) on Compatibility iGPU to preserve 60+ FPS; rely on controlled emissive textures + local OmniLight pools for neon warmth.

### 13. Daytime Presentation
* **Mood:** Crisp, sun-washed West Oakland midday with cool Pacific coastal haze — believable, clean, never washed out or overly sterile.
* **Lighting Setup:** Sun elevation `44°–52°`, warm-white key (`#FFF4E0`, energy `1.35`), cool sky-blue shadow fill (`ambient_energy 0.38`), dry asphalt (`wetness = 0.0`), light pale-blue horizon fog (`density 0.0012`).

### 14. Nighttime Presentation
* **Mood:** Deep urban noir — dark indigo-slate sky (`#0B1222`), dramatic pools of warm sodium-amber streetlight (`#FFB05C`) and glowing storefront windows carving safe islands out of deep street shadow.
* **Lighting Setup:** Low-intensity cool-blue moonlight (`#6A86B8`, energy `0.24`), active emissive windows/signs/headlights, 6 local warm OmniLights (`energy 1.6–2.4`), dry or lightly damp pavement (`wetness = 0.25`).

### 15. Golden-Hour Presentation (Signature *THE UNDERWORLD* Look)
* **Mood:** Iconic late-afternoon Oakland sunset — low blazing amber sun raking across brick facades and palm fronds, long dramatic shadows, warm golden rim light on characters, damp post-rain asphalt catching liquid gold reflections.
* **Lighting Setup:** Sun elevation `11°–14°` aligned down the street corridor, rich amber-gold key (`#FF9E4F`, energy `1.65`), cool violet-slate shadow fill (`#3A4668`), post-rain damp road (`wetness = 0.55`), warm sunset horizon haze (`#C97E56`, `density 0.0022`).

### 16. Rainy-Night Presentation (Signature Crime-Noir Look)
* **Mood:** Storm-slicked West Oakland after dark — dark wet asphalt mirroring warm amber streetlights and crimson `BAR` / `OAKLAND` neon, fine falling rain streaks, deep slate-indigo sky, taut noir atmosphere.
* **Lighting Setup:** Cool steel-blue moonlight (`#5C79AD`, energy `0.22`), full wet road (`wetness = 0.92`, puddle roughness `0.07`), active falling rain + splash rings, heightened storefront/sign/headlight emission, cool-slate night fog (`#0F1726`, `density 0.0030`).

### 17. Camera Presentation
* **Playable Third-Person Camera:** Over-the-shoulder / grounded street height (`1.55 m – 1.70 m` pivot, `3.2 m – 4.2 m` arm length, `FOV 58°–62°`), framing the character off-center or cleanly centered against the street corridor and skyline.
* **Verification Camera Suite (Mandatory for Every Milestone):**
  1. Street-level third-person behind player.
  2. Wide establishing view of the block & skyline.
  3. Close-up building architectural detail.
  4. Close-up commercial storefront detail.
  5. Vehicle close-up (proportions, wheels, windows, reflections).
  6. Character close-up (player & pedestrian proportions, materials, lighting).

### 18. Visual Effects
* **Gameplay-Supportive Subtlety:** Rain streaks, puddle ripples, warm storefront window glow, traffic signal light states, vehicle headlight/taillight emission, and optional subtle steam/dust motes around streetlamps. Zero arcade particle spam.

### 19. Performance Requirements (Godot 4.7.2 Compatibility — AMD iGPU Baseline)
* **Frame Rate:** `>= 60 FPS` sustained at `1280×720` in both Daytime, Golden-Hour, and Rainy-Night.
* **VRAM Budget:** `< 180 MB` total active block VRAM (prop textures `<= 512px`, hero textures `<= 1024px`).
* **Draw Calls:** `< 250` active draw calls per camera view via `MultiMeshInstance3D` instancing, joined static meshes, and strict `visibility_range_end` (`65 m` small grit, `95 m` furniture, `160 m` vehicles, `220 m` trees/lamps).
* **Physics:** Jolt Physics 3D (`3d/physics_engine="Jolt Physics"`) using primitive box/capsule/convex collision shapes — never raw high-poly trimesh collision on props or vehicles.

### 20. AI Asset-Generation Standards
* **Prompting Discipline:** Every AI-generated asset (Meshy, Tripo, Rodin, TRELLIS.2, or texture generator) must specify:
  * *"Realistic modern American urban proportions, slightly painterly PBR weathered surface, clean silhouette, neutral studio lighting (no baked shadows), closed manifold geometry, no cartoon outlines, no text gibberish."*
* **Mandatory Automated Post-Processing:** Every raw AI `.glb` MUST be archived untouched in `assets/ai_raw/` (with `.gdignore`) and processed through `tools/art_pipeline/blender_prepare_asset.py` before entering `assets/models/glb/` — enforcing metric scale, `-Z` forward, UV/texture normalization, LOD0/LOD1 decimation, Jolt collision hull generation, and validation via `validate_glb_pipeline.py`.
