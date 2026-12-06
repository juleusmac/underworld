# NEON Character Presentation Report
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Assignment:** NEON-VISUAL-002  
**Source Script:** [blender_build_characters_v3.py](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/tools/art_pipeline/blender_build_characters_v3.py)  
**Production GLBs:**
- Playable Character: [oakland_player_rigged_v3.glb](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/assets/models/glb/characters/oakland_player_rigged_v3.glb) (`.blend`: [oakland_player_rigged_v3.blend](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/assets/blender_sources/oakland_player_rigged_v3.blend))
- Urban Pedestrian: [oakland_pedestrian_mpfb_v2.glb](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/assets/models/glb/characters/oakland_pedestrian_mpfb_v2.glb) (`.blend`: [oakland_pedestrian_mpfb_v2.blend](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1_west_oakland_geo/assets/blender_sources/oakland_pedestrian_mpfb_v2.blend))

---

## 1. Root-Cause Diagnosis of Prior Character Defects (`5279c79`)

1. **Playable Character Stuck in A-Pose & Stretched Back Graphic:** `oakland_player_rigged_v2.glb` left the MPFB2 `game_engine` skeleton in its default outstretched A-pose, had a stretched honeycomb texture on the lower back, and lacked clean grounded footwear.
2. **Duplicate Ghost Player:** The base Acorn block spawned a static `Blender_HeroPlayer_Adeline` alongside our playable `PlayerController`, wasting ~45k skinned triangles and placing a second clone on the right sidewalk.
3. **Pedestrian Bone-Axis Twist:** Rotating MPFB2 `upperarm_l`/`upperarm_r` via un-normalized local Euler/matrix transforms caused severe arm twisting/stretching because MPFB2 applies `scale=0.1` to the armature (`matrix_local` was non-orthonormal).

---

## 2. Technical Fixes Implemented in `v3` Characters

1. **Pure Unit-Quaternion Armature Pose Math:**
   - Replaced raw Euler/matrix bone rotations with `point_bone_to_world_dir()` using `rest_dir.rotation_difference(target_dir)` conjugated by `pb.bone.matrix_local.to_quaternion().normalized()`.
   - Strips armature scale completely (zero Gumby/rubber stretching) and drops both characters' arms naturally alongside their hips with a relaxed `10°` forward elbow bend.
2. **Dual Embedded NLA Animations (`Idle` & `Walk`):**
   - Both `oakland_player_rigged_v3.glb` and `oakland_pedestrian_mpfb_v2.glb` export clean GLB NLA tracks (`Idle`: subtle breathing + head micro-glance; `Walk`: opposite arm/leg urban stride with knee bend on swing-through).
   - `WestOaklandUnderworldDirDPOC` automatically blends the playable character between `Idle` and `Walk` based on `PlayerController.velocity`, while the pedestrian patrols smoothly along the Adeline St sidewalk.
3. **Tailored Streetwear, Ground Contact & Skinning Optimization:**
   - Replaced the stretched back texture with clean Direction D streetwear materials (dark charcoal street jacket, heather-grey hoodie collar, dark jeans, solid grounded leather boots/sneakers flush at `Z=0.0`, knit beanie/cap).
   - Eliminated the duplicate static player node and decimated body/clothing shells while preserving bone weights (`2.95 MB` → `1.26–1.28 MB` GLBs).

---

## 3. Honest Remaining Gaps Before Mass Character Production

- **No mass character production has been started** (strictly 1 playable character + 1 pedestrian for approval).
- MPFB2 shell-duplicated clothing is anatomically proportioned and cleanly animated, but still lacks sculpted folds, jacket zippers, pockets, and facial hair/eye detail compared to AI-generated or sculpted AAA characters.
- Once the owner approves the AI 3D toolset (e.g., Meshy Pro or Tripo + AccuRIG/Mixamo), hero character silhouettes and clothing detail can be elevated rapidly through the same automated Blender → Godot pipeline.
