# THE UNDERWORLD — Human Character Asset Standard

**Format:** Binary glTF 2.0 (`.glb`) with embedded `Skeleton3D` (`Armature`), vertex skin weights, and NLA animation clips.

---

## 1. Scale, Rig & Skeleton Requirements

- **Real-World Height:** `1.78 m` standing (`Y = 0` at sneaker sole contact plane, forward `-Z` in Godot).
- **Minimum Core Humanoid Bone Hierarchy (19 Bones Verified in `oakland_player_rigged_v2.glb`):**
  - `Hips -> Spine -> Chest -> Neck -> Head`
  - `Chest -> Shoulder.L/R -> UpperArm.L/R -> ForeArm.L/R -> Hand.L/R`
  - `Hips -> Thigh.L/R -> Shin.L/R -> Foot.L/R`
- **Production Upgrade Path (Modular Customization):**
  - Shared canonical humanoid skeleton (`MakeHuman / MPFB2` or artist-authored base mesh) so jackets, hoodies, pants, footwear, hairstyles, and accessories swap onto the same `Skeleton3D` without re-rigging.
  - Gameplay attachment sockets (`BoneAttachment3D`): `Hand.R` (held items/weapons), `Chest` (holster/pack), `Head` (hats/glasses), plus a separate `CapsuleShape3D` (`r=0.32m, h=1.78m`) physics collider.
- **Multiplayer LOD Budgets:**
  - `LOD0 (0–18m)`: `12,000–20,000` tris (`oakland_player_rigged_v2.glb` is `19,168` tris, 1 skinned mesh).
  - `LOD1 (18–45m)`: `5,000–8,000` tris.
  - `LOD2 (45–90m)`: `1,500–2,500` tris.

## 2. Honest Current Status

- `assets/models/glb/characters/oakland_player_rigged_v2.glb` is classified as a **Procedural Prototype (Blender-rigged & skinned)**.
- **Verified in Godot 4.7.2:** `1` `Skeleton3D`, `19` bones, skin weights bound, `AnimationPlayer` with `"Idle"` and `"Walk"` clips actively playing in-engine (`test_godot_glb_import.gd` passed).
- **Not Yet Finished Production Art:** The current geometry is scripted `bmesh` streetwear clothing, not an artist-sculpted/MakeHuman anatomical mesh. Final character production requires an artist-authored or MakeHuman/MPFB2 anatomical base mesh + baked clothing normals bound to this exact skeleton convention.
