# THE UNDERWORLD — Architecture Asset Standard

**Geographic Invariant:** Verified OSM building footprints (e.g., all `161` Town Center At Acorn footprints) and USGS 3DEP NAVD88 terrain elevations are strictly immutable. Modular architecture fits onto exact verified polygons without moving, resizing, or reshaping footprints.

---

## 1. Architectural Families (West Oakland)

| Family | Ground Floor | Upper Stories | Roofline & Trim | Target Context |
| :--- | :--- | :--- | :--- | :--- |
| **Older West Oakland Residential** | Red brick masonry (`red_brick_03` CC0) + recessed wood doors + rain canopies | Warm weathered plaster/stucco (`worn_plaster_wall` CC0) | Dark metal parapet + stone sill/lintel trim | Acorn & Cypress residential blocks |
| **Modernized / Townhouse Residential** | Red brick podium + concrete datum band | Coastal painted horizontal clapboard siding (`blue_painted_planks` CC0) | Raised cornice parapet + stone corner pilasters | Acorn courtyard townhomes |
| **Commercial Storefronts & Businesses** | Dark basalt podium + recessed display glazing + awnings + unique illuminated fascia signs (`ADELINE MARKET`, `ACORN CAFE`, `1929 CUTS`, `WEST END DELI`) | Stucco/brick residential apartments above | Deep parapet + wrought-iron balconies + rooftop HVACs | Adeline St & 8th St corridor |
| **Institutional / Large Multi-Family** | Precast concrete panels (`concrete_panels` CC0) | Precast concrete bays + taller parapet | Mechanical penthouses / HVAC units | Footprints `>= 450 m²` or `>= 12.5 m` tall |

## 2. Modular GLB Kit Standards (`assets/models/glb/architecture/`)

- **Scale & Pivot:** `1 unit = 1 meter`, Y-up in Godot, origin at bottom-center or wall-mount backplane (`Y = 0` ground/mount plane).
- **Draw-Call Discipline:** Static modular attachments (window bays, wrought-iron balconies, rooftop HVAC units) are joined into **1 multi-material mesh** in Blender before `.glb` export so each kit piece costs 1 draw call (or batches into `MultiMeshInstance3D`).
- **LOD & Shadow Rules:**
  - Hero corridor (`<= 105m`): Full 3D pilasters, sills, lintels, balconies, rooftop HVACs.
  - Outer district (`> 105m`): Batched LOD1 walls + recessed window quads; fine trim/sills/awnings/signs set to `SHADOW_CASTING_SETTING_OFF` and culled via `visibility_range_end` (`105–175m`).
  - Rooftop props must be placed exclusively on computed building roof centroids (`top_y`), never hardcoded heights.
