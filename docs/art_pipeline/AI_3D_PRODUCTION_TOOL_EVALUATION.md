# THE UNDERWORLD — AI-First 3D Graphics Production Tool Evaluation
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Assignment:** VISUAL-DIRECTION-RESET-001 (Part 4)  
**Target Pipeline:** AI Asset Generation → Blender 4.5.17 LTS Automation → Godot 4.7.2 (GL Compatibility + Jolt Physics)  
**Policy:** Zero unauthorized purchases or subscriptions. Verified capabilities strictly separated from marketing claims.  
**Date:** 2026-12-05

---

## 1. Evaluation Methodology

To avoid hype-driven tool selection, every tool below is evaluated against our **actual production constraints**:
- **Hardware Reality:** Local workstation runs Windows + AMD Radeon integrated GPU (not a 24 GB NVIDIA H100/A100), so heavy local CUDA diffusion models cannot run locally without cloud hosting.
- **Engine Reality:** Godot 4.7.2 GL Compatibility + Jolt Physics requires clean `.glb` exports, sane triangle counts (`2k–15k` props/vehicles, `10k–25k` characters), non-overlapping UVs, and PBR metallic/roughness textures.
- **Owner Philosophy:** AI performs the bulk of modeling, texturing, and Blender prep via API/CLI automation; owner reviews and approves finished results.
- **Commercial Safety:** Assets must be legally cleared for a future commercial game release without attribution traps or regional license exclusions.

---

## 2. Master Comparison Matrix — AI 3D Generation Platforms

| Criterion | **Meshy AI** | **Tripo 3D** | **Hyper3D Rodin (Deemos)** | **Microsoft TRELLIS.2 (Open Source)** | **Tencent Hunyuan3D 2.x (Open Weights + Cloud)** |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Geometry Quality** | **Verified:** Strong organic & hard-surface props, vehicles, stylized characters (Meshy-6/7.x). Still needs Blender cleanup for crisp architectural edges. | **Verified:** Very fast, strong silhouettes for props, street furniture, and characters (H3.5 / Smart Mesh P2.0). | **Verified:** Best-in-class fine geometric fidelity & hard-surface sharpness (Gen-2/2.5). | **Verified (Research/GitHub):** 4B O-Voxel handles open surfaces (clothing, leaves, non-manifold) better than older SDF models. | **Verified (GitHub/Cloud):** Strong two-stage DiT shape + multi-view texture quality. |
| **Texture Quality (PBR)** | **Verified:** Outputs Albedo, Normal, Roughness, Metallic. Good painterly/stylized consistency via style prompts. | **Verified:** Full PBR maps; good stylized/realistic balance. | **Verified:** High-res PBR with baked normal maps from high-poly to low-poly. | **Verified:** Native Base Color, Roughness, Metallic, Opacity in GLB. | **Verified:** 2K/4K PBR maps (Albedo, Normal, Roughness, Metallic). |
| **Topology** | **Verified vs Advertised:** Advertises "quad remesh / game-ready"; **Reality:** Raw meshes are dense triangles or messy auto-quads — always requires Blender decimation + collision hull generation. | **Verified vs Advertised:** Smart Low-Poly option helps, but vehicles/buildings still require Blender cleanup & separate wheel pivots. | **Verified:** Strongest quad-dominant & Smart Low-Poly options (High-Poly Quad requires Business tier). | **Verified:** Dense voxel-extracted mesh; **requires** Blender decimation + UV baking for real-time Godot Compatibility. | **Verified:** Dense raw mesh unless using paid Pro API smart-topology tier. |
| **UV Quality** | **Verified:** Automated UV unwrap works in Godot GLB, though island packing can waste texel space. | **Verified:** Automated UV unwrap works cleanly in GLB. | **Verified:** Clean automated UVs + high-to-low normal baking. | **Verified:** Auto-baked UV PBR in GLB; heavy texel density needs 512/1K resize. | **Verified:** Good multi-view UV baking; needs resize for iGPU VRAM budget. |
| **Rigging & Animation** | **Verified:** Built-in humanoid auto-rigging (Mixamo/Rigify/UE/Unity compatible, `<380k` tris) + basic animation library exported directly in GLB. | **Verified:** Built-in auto-rigging + basic walk/idle animations via Tripo Studio/API. | **Limited:** Primarily static mesh/avatar focused (ChatAvatar is separate). | **None:** Static meshes only (requires AccuRIG / Mixamo / Blender Rigify). | **None (core model):** Static meshes only. |
| **GLB/glTF & Blender/Godot** | **Verified:** Native `.glb` export; imports directly into Blender 4.5 and Godot 4.7.2. | **Verified:** Native `.glb` export; official Blender & Godot plugins advertised. | **Verified:** Native `.glb`, `.fbx`, `.obj`. | **Verified:** Native `.glb` export with embedded PBR. | **Verified:** Native `.glb`, `.fbx`, `.obj`. |
| **API & Automation** | **Verified:** Full REST API unlocked on **Pro ($20/mo)** + **Antigravity Meshy Plugin is ALREADY INSTALLED (currently disabled)**! | **Verified:** Pay-as-you-go REST API (`~$0.30–$0.40/model`) — great for batch Python automation. | **Verified:** Native REST API gated behind **Business ($120/mo)**; available pay-per-use via third-party hosts (Runware/Leap). | **Verified:** Python CLI / Hugging Face / cloud GPU API — **cannot run locally on our AMD iGPU** (requires Linux + `>= 24 GB` NVIDIA VRAM). | **Verified:** Cloud API (`~$0.08–$0.65/model` via Tencent Cloud / aggregators); local run requires heavy NVIDIA GPU. |
| **Commercial License** | **Free tier = CC BY 4.0 (public, attribution required).** **Paid Pro ($20/mo+) = Full private commercial ownership, no attribution.** | **Free tier = Tripo owns output (non-commercial).** **Paid / API = Full private commercial ownership.** | **Free tier = Non-commercial.** **Creator ($30/mo) & Business ($120/mo) = Commercial rights.** | **MIT License (Open Source):** 100% free commercial ownership, zero royalties, no geographic restrictions. | **CAUTION:** Open-weights Community License **explicitly excludes EU, UK, and South Korea** — unacceptable legal risk for a global Steam/commercial release unless using cleared cloud terms. |
| **Cost & Limits** | Free: 100 cr/mo. **Pro: $20/mo (1,000 cr, ~40–50 models + API).** Premium: $40/mo (3,000 cr). | Free: 200 cr/mo (old H2.5, non-commercial). **Starter/Pro: $13–$20/mo (~3,000 cr) or API ~$0.30–$0.40/asset.** | Creator: ~$30/mo (~60 models, no native API). **Business: ~$120/mo (API).** | **$0 license**; cloud GPU rental ~$0.05–$0.15/asset if run on cloud A100/H100, or free limited HF Spaces. | Cloud API: ~$15 for 1,000 cr (~$0.08–$0.65/asset). |

---

## 3. Supporting AI & Free Production Tools Evaluated

### A. AI Texture & PBR Material Generation
1. **Material Maker (Free, MIT Open Source — VERIFIED):**
   - Offline node-based procedural + AI-assisted PBR generator built specifically on Godot's engine! Outputs seamless Albedo, Normal, Roughness, Metallic, AO, and Height maps with **100% commercial ownership at $0 cost**.
2. **Polycam Material Generator (Freemium):**
   - Strong photo-to-seamless PBR materials trained on real scans; good for grime, concrete, and asphalt when Poly Haven/ambientCG lacks a specific Oakland surface.
3. **Poly Haven & ambientCG (CC0 Public Domain — ALREADY VERIFIED IN WORKTREE):**
   - Zero-cost, 100% legally clean commercial PBR textures and real scanned urban props (`18` CC0 GLBs and `10` PBR material sets already integrated in our worktree).

### B. Character Generation, Rigging & Animation
1. **MPFB2 (MakeHuman Plugin for Blender — ALREADY INSTALLED IN OUR BLENDER 4.5.17, CC0/AGPL-free output):**
   - **Verified:** Generates anatomically accurate, game-proportioned human bodies (`1.72–1.86 m`) with clean humanoid rigs directly inside Blender via Python automation — zero boxy torsos, zero cost, 100% commercial-safe.
2. **Reallusion AccuRIG (Free Desktop App) / Adobe Mixamo (Free Web Tool):**
   - **Verified:** Best free auto-riggers for any AI-generated humanoid character mesh (from Meshy/Tripo/TRELLIS.2). Mixamo also provides hundreds of free commercial-safe idle/walk/run/jump mocap clips importable into Blender/Godot.
3. **Meshy Auto-Rigging (Included in Meshy Pro):**
   - Convenient single-step mesh + rig + GLB export for background pedestrians and NPCs.

### C. Blender Automation & AI Scripting
- **Blender 4.5.17 LTS (`bpy` headless CLI — ALREADY INSTALLED & VERIFIED):**
  - Acts as our **automated factory floor**: ingests any raw AI or CC0 `.glb`, normalizes scale & `-Z` orientation, applies our Direction D Painterly PBR calibration, decimates `LOD0`/`LOD1`, generates Jolt Physics `-colonly` collision hulls, archives `.blend` source, and exports validated `.glb`.

---

## 4. Verified vs. Advertised Reality Check (Critical for Owner)

| Common AI 3D Marketing Claim | Verified Production Reality | How Our Pipeline Solves It |
| :--- | :--- | :--- |
| *"One-click game-ready AAA buildings"* | AI 3D generators struggle with **large multi-story architectural scale, straight 90° corners, and crisp repeatable window grids** — full AI buildings often look melted or warped up close. | Use **Blender modular architectural kits + real CC0 scanned facades** for structural walls/windows, and use **AI 3D** for hero street props, vehicles, unique signage, rooftop details, and characters! |
| *"Clean quad topology ready for engines"* | Auto-remeshed AI assets still have uneven UV texel density, wrong pivot origins, random scales (e.g., 20m tall trash cans), and zero physics collision hulls. | Every AI asset passes through `tools/art_pipeline/blender_prepare_asset.py` automatically before Godot import. |
| *"Instant rigged playable characters"* | AI-generated characters often fuse clothing/limbs or have noisy facial geometry. | Combine **MPFB2** (clean anatomical base + rig) or **Meshy/Tripo** hero meshes cleaned in Blender + **AccuRIG/Mixamo** animation retargeting. |

---

## 5. Recommended Smallest Practical Toolset

We recommend **TWO clear options** — **no paid service has been purchased or enabled without owner approval**:

### Option 1 — Immediate Zero-Cost Production Stack ($0/mo — Ready Today)
1. **Blender 4.5.17 LTS + `blender_prepare_asset.py`** (already installed) — automated assembly, Painterly PBR normalization, LODs, Jolt collision hulls, GLB export.
2. **MPFB2 inside Blender** (already installed) — anatomically proportioned playable & pedestrian characters.
3. **CC0 Poly Haven + ambientCG** (already integrated) — real scanned urban props, architectural facades, and PBR materials.
4. **Material Maker** (free open-source) — custom stylized Oakland/Chicago seamless PBR surfaces.
5. **AccuRIG / Mixamo** (free) — humanoid auto-rigging & locomotion animations.

### Option 2 — Recommended AI-First Commercial Stack (~$20/mo — Requires Owner Approval)
Add **ONE** commercial AI 3D platform to Option 1 — **do NOT subscribe to 3–4 overlapping services**:
* **Primary Recommendation: Meshy Pro ($20/mo)** — **Best single-tool fit for our workflow** because:
  1. The **Meshy plugin (`antigravity-plugins-partners/plugin/meshy`) is ALREADY installed in Antigravity** (currently disabled — owner only needs to enable it and sign in).
  2. Unlocks **full private commercial ownership** (no CC-BY attribution), **API automation**, **PBR texturing**, and **built-in humanoid auto-rigging + GLB export** in one $20/mo plan.
* **Alternative Pay-As-You-Go Recommendation: Tripo 3D API (~$0.30–$0.40/asset)** — ideal if the owner prefers **no monthly subscription** and wants to pay only per generated hero vehicle/prop/character via automated Python API calls.
* **Skip for Now:** Hyper3D Rodin Business ($120/mo is overkill for indie API access) and Hunyuan3D local open-weights (EU/UK/KR license exclusion + 24 GB NVIDIA GPU requirement).
