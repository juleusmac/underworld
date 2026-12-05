# THE UNDERWORLD — Vehicle Asset Standard

**Format:** Binary glTF 2.0 (`.glb`), `1 unit = 1 meter`, ground-aligned at `Y = 0` (tire contact plane), forward `-Z` in Godot.

---

## 1. Required Node & Pivot Hierarchy (Verified in `oakland_coupe_v2.glb`)

```text
VehicleRoot (ground center 0,0,0)
├── BodyMesh_LOD0        (joined multi-material body, bumpers, grille, mirrors, glass, interior, LEDs)
├── BodyMesh_LOD1        (35% decimated LOD1 body mesh)
├── Wheel_FL / Wheel_FR  (separate front axle pivots at Z/Y=0.34m for steering + spin)
├── Wheel_RL / Wheel_RR  (separate rear axle pivots at Z/Y=0.34m for spin)
└── CollisionHull        (simplified convex hull for VehicleBody3D physics, hidden from render)
```

## 2. Triangle, Draw-Call & Material Budgets

- **LOD0 Hero Budget:** `5,000–18,000` triangles, `<= 5` render meshes (1 combined body + 4 separate wheels). `oakland_coupe_v2.glb` is **`5,328` tris** across **5 render meshes** (`198 KB`).
- **LOD1 Budget:** `<= 2,500` tris (`BodyMesh_LOD1` included in `.glb`).
- **Materials:** Metallic clearcoat paint (`metallic 0.82, roughness 0.20`), tinted semi-transparent cabin glass (`alpha 0.48`), matte trim, chrome alloy rims, rubber tires, emissive LED headlights/taillights, and dark interior seats/dashboard/steering wheel.

## 3. Driving, Steering & Damage Integration Path

1. **Wheel Rotation & Steering:** Bind `Wheel_FL/FR/RL/RR` directly to `VehicleWheel3D` nodes (pivots already centered on exact axle centers).
2. **LOD Switching:** Toggle `BodyMesh_LOD0` (`0–45m`) and `BodyMesh_LOD1` (`45–150m`), or batch distant parked cars via `MultiMeshInstance3D`.
3. **Future Vehicle Damage:** Separate removable/deformable bumper & hood sub-meshes or blend-shape morph targets in Blender exported in `.glb`, plus emissive headlight/taillight material toggle.

## 4. Honest Current Status

- `assets/models/glb/vehicles/oakland_coupe_v2.glb` is classified as a **Procedural Prototype (Blender 4.5.17 LTS)**. It verifies the full vehicle `.glb` pipeline (contours, 4 wheel pivots, glass, interior, LOD1, collision hull), but final commercial-grade hero vehicles should be artist-authored or licensed (non-branded) base meshes cleaned in Blender.
