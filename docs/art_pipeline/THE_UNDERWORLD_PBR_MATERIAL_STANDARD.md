# THE UNDERWORLD — PBR Material & Texture Standard

**Renderer:** Godot `4.7.2` OpenGL 3.3 Compatibility (`StandardMaterial3D` Metallic-Roughness PBR workflow).

---

## 1. Required Map Channels

| Channel | Format / Packing | Notes |
| :--- | :--- | :--- |
| **Albedo / Base Color** | sRGB `.jpg` / `.png` (VRAM compressed `.ctex`) | Physically plausible reflectance; avoid crushed blacks on asphalt/sidewalks under low sunset angles. |
| **Normal** | OpenGL `+Y` (`nor_gl`) linear | Normal scale `0.45–1.15`; never over-sharpened. |
| **Roughness / AO / Metallic** | Packed ARM (`R=AO`, `G=Roughness`, `B=Metallic`) or scalar | Keep `ao_light_affect <= 0.45` so outdoor concrete doesn't black out in shadow. |
| **Emission** | Additive (`EMISSION_OP_ADD`) over black cabinet | Used for storefront signs, window interiors, vehicle LEDs, and traffic signals. |

## 2. Resolution & Texel Density Budgets

| Asset Class | Max Texture Size | Target Resolution (Compat iGPU) | Current Status |
| :--- | :---: | :---: | :--- |
| World-tiled architecture (brick, stucco, siding, concrete, asphalt, grass) | `1024×1024` | `512×512`–`1024×1024` (VRAM compressed) | 8 CC0 Poly Haven 1K sets active |
| Hero vehicle / Hero character | `1024×1024` | `1024×1024` | PBR Principled BSDF materials exported in GLB |
| Small street props (hydrant, trash can, bench, utility box) | `512×512` | `512×512` | Currently 1K JPEG inside CC0 GLBs (downscale to 512px recommended to cut `242 MB` texture memory by ~60%) |
| Storefront signs | `640×128` | `640×128` | 4 unique crisp signs active |

## 3. Real-World Provenance

All 8 world-tiled scanned PBR sets are sourced from **Poly Haven** under **CC0 1.0 Universal** (`red_brick_03`, `worn_plaster_wall`, `concrete_panels`, `blue_painted_planks`, `asphalt_02`, `concrete_pavement`, `sparse_grass`, `rusty_corrugated_iron`) and logged in `assets/third_party/polyhaven/manifest.json`.
