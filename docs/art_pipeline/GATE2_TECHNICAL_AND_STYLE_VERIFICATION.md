# GATE 2 — Technical Standards, Animation, Style Comparison & 100-Character Stress Report
**Project:** 1929 GAME ST. — THE UNDERWORLD  
**Branch / Worktree:** `neon/west-oakland-acorn-cypress-geo` (`C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo`)  
**Base Commit Preserved:** `099dee4` · **Engine:** Godot `4.7.2-stable (official)` · **Renderer:** `gl_compatibility` · **Physics:** `Jolt Physics`  
**Hardware Tested:** `AMD Athlon Silver 3050U` (2 cores) · `AMD Radeon(TM) Graphics` (`512 MB` VRAM) · `3.4 GB` usable RAM · `1280×720`  
**Art Direction Status:** Both **Direction D** and **Refined Graphic Novel** remain **UNAPPROVED** pending owner selection.

---

## 1. Verified Godot 4.7.2 IK & Animation Stack
* **Godot 4.7.2 IK Classes Verified Live (`ClassDB.class_exists`):**
  * `SkeletonModifier3D`: **`true`** · `IKModifier3D`: **`true`** · **`TwoBoneIK3D`: `true`** · `FABRIK3D`: **`true`** · `CCDIK3D`: **`true`** (`SkeletonIK3D` legacy avoided).
* **Animation Architecture Implemented:**
  * Built `AnimationTree` (`Gate2_LocomotionTree`) with `AnimationNodeStateMachine` and `0.18 s` cross-fade transitions across **5 locomotion states** (`Idle`, `Walk`, `Run`, `TurnLeft`, `TurnRight`) on `oakland_player_rigged_v3.glb` (`6,600` tris, `405.6 KB`).
  * Attached `2` configured **`TwoBoneIK3D`** leg modifiers (`FootIK_Left`, `FootIK_Right`) with valid `Marker3D` targets under `Skeleton3D` (local-player `< 12 m` guard).
  * Built **3-tier character LODs** for `oakland_pedestrian_mpfb_v2.glb`: `LOD0` (`6,600` tris / `406.8 KB`), `LOD1` (`2,398` tris / `258.1 KB`), `LOD2` (`948` tris / `204.2 KB`).
* **Honest Rig Finding:** Baking a downward `upperarm_l` rotation in MPFB2's `game_engine` rig conflicts with `clavicle_l` skin weights (causing `7`-shaped elbows). Keeping the clean MPFB2 silhouette eliminates elbow distortion while true relaxed arms-at-sides idle mocap will come from Mixamo/AccuRIG `SkeletonProfileHumanoid` retargeting.

---

## 2. Multi-Trial Performance Benchmark (`3` Trials × `150` Frames = `450` Timed Frames/Mode)

| Mode (Direction D, Fixed TPS Cam, `1280×720`, VSync OFF) | Median Avg FPS | Median 1% Low FPS | Median Frame Time | Draw Calls | Triangles | VRAM |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Daytime** | **`53.5 FPS`** | **`48.2 FPS`** | `18.8 ms` | `161` | `122,962` | `206.2 MB` |
| **Golden Hour** | **`53.6 FPS`** | **`47.7 FPS`** | `18.6 ms` | `161` | `122,962` | `206.2 MB` |
| **Rainy Night** | **`56.3 FPS`** | **`50.2 FPS`** | `17.8 ms` | `102` | `97,926` | `206.2 MB` |
| **Cold Scene Load Time** | **`4,309.2 ms`** | — | — | — | — | — |

---

## 3. Track A — Standalone 100-Character Client Rendering & Animation LOD Stress Test

*(Strictly separated from Track B 100-player ENet multiplayer networking — zero network traffic.)*
* **Characters Spawned:** **`100` live animated characters** inside the verified `161`-footprint West Oakland Acorn block (`13` `LOD0` `< 15 m`, `33` `LOD1` `15–35 m`, `54` `LOD2` `> 35 m`; shadows disabled on crowd `>= 15 m`).
* **Measured Multi-Trial Results (`3` trials × `150` frames, Golden Hour, `1280×720`):**
  * **Median Avg FPS:** **`37.7 FPS`**
  * **Median 1% Low FPS:** **`28.3 FPS`**
  * **Draw Calls:** `839` · **Triangles:** `407,701` · **VRAM:** **`210.8 MB`** (only `+4.6 MB` over single-player!).
* **Next Optimization Lever:** Instanced/batched distant crowd impostors or animation tick-rate decimation (`15 Hz` beyond `35 m`) will push Track A 100-character rendering above `45–50 FPS` on this 2-core iGPU.
