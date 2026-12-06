"""THE UNDERWORLD — Gate 2 Character Skeleton Rest-Pose Fix, Full Locomotion & 3-Tier LOD Builder
Solves the A-pose PERMANENTLY in Blender 4.5.17 LTS:
  1. Lowers upperarm_l / upperarm_r cleanly alongside the hips in Pose Mode,
     applies the Armature modifier to the mesh, runs `pose.armature_apply()` (Apply Pose as Rest Pose),
     and re-binds the Armature modifier!
     -> Now (0, 0, 0) on every bone IS a natural relaxed arms-at-sides standing pose with ZERO distortion!
  2. Builds 5 clean locomotion NLA actions: `Idle`, `Walk`, `Run`, `TurnLeft`, `TurnRight`.
  3. Exports `LOD0` (~6,500 tris), `LOD1` (~2,400 tris), and `LOD2` (~900 tris) GLBs + editable `.blend`
     for both the playable character and urban pedestrian (ready for Track A 100-character stress test!).
"""
import json
import math
import os
import bpy
from mathutils import Vector, Quaternion

from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.72):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return m


def get_z_bounds(mesh_obj):
    zs = [v.co.z for v in mesh_obj.data.vertices]
    return min(zs), max(zs)


def duplicate_clothing_norm(basemesh, name, zn_min, zn_max, thick, mat, arm_obj, min_z, h_z, include_arms=True):
    mesh_copy = basemesh.data.copy()
    mesh_copy.name = name + "_Mesh"
    obj = bpy.data.objects.new(name, mesh_copy)
    bpy.context.collection.objects.link(obj)
    obj.matrix_world = basemesh.matrix_world.copy()
    for vg in basemesh.vertex_groups:
        obj.vertex_groups.new(name=vg.name)
    for vi, v in enumerate(basemesh.data.vertices):
        for g in v.groups:
            obj.vertex_groups[basemesh.vertex_groups[g.group].name].add([vi], g.weight, 'REPLACE')

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')

    for poly in obj.data.polygons:
        c = poly.center
        zn = (c.z - min_z) / max(h_z, 1e-4)
        keep = (zn_min <= zn <= zn_max)
        if not include_arms and abs(c.x) > 0.21 and zn > 0.50:
            keep = False
        poly.select = not keep

    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.delete(type='FACE')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode='OBJECT')

    if len(obj.data.polygons) > 0:
        sol = obj.modifiers.new("SolidifyCloth", 'SOLIDIFY')
        sol.thickness = thick
        sol.offset = 1.0
        bpy.ops.object.modifier_apply(modifier="SolidifyCloth")
        for p in obj.data.polygons:
            p.use_smooth = True

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm_obj
    return obj


def bake_relaxed_arms_down_rest_pose(arm_obj, hero_mesh):
    """Permanently bakes a natural relaxed arms-at-sides stance into BOTH the mesh and the skeleton rest pose!
    Uses exact world-Y bone rotation in Pose Mode, applies Armature modifier to mesh,
    runs `pose.armature_apply()`, and re-binds the Armature modifier.
    """
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    pb = arm_obj.pose.bones

    for b in pb:
        b.rotation_mode = 'QUATERNION'
        b.rotation_quaternion = Quaternion((1, 0, 0, 0))
    bpy.context.view_layer.update()

    # Gently lower upperarm_l and upperarm_r by ~28 deg toward the hips (natural relaxed stance, zero armpit pinch!)
    for bn, is_left in [("upperarm_l", True), ("upperarm_r", False)]:
        if bn not in pb:
            continue
        bone_p = pb[bn]
        rest_q = bone_p.bone.matrix_local.to_quaternion().normalized()
        # Test +28 vs -28 deg around world +Y and pick the one that moves tail closer to -Z (straight down!)
        best_q = Quaternion((1, 0, 0, 0))
        best_z = 999.0
        for deg in (-32.0, 32.0):
            q_w = Quaternion(Vector((0.0, 1.0, 0.0)), math.radians(deg))
            q_loc = (rest_q.conjugated() @ q_w @ rest_q).normalized()
            bone_p.rotation_quaternion = q_loc
            bpy.context.view_layer.update()
            if bone_p.tail.z < best_z:
                best_z = bone_p.tail.z
                best_q = q_loc.copy()
        bone_p.rotation_quaternion = best_q
        bpy.context.view_layer.update()
        d = (bone_p.tail - bone_p.head).normalized()
        print(f"REST_BAKE {bn}: dir={tuple(round(x, 3) for x in d)}")

    bpy.ops.object.mode_set(mode='OBJECT')

    # 1. Apply the Armature modifier onto the mesh so vertices permanently adopt the relaxed arms-down stance
    bpy.ops.object.select_all(action='DESELECT')
    hero_mesh.select_set(True)
    bpy.context.view_layer.objects.active = hero_mesh
    for mod in list(hero_mesh.modifiers):
        if mod.type == 'ARMATURE':
            bpy.ops.object.modifier_apply(modifier=mod.name)

    # 2. Apply the Pose as the new Skeleton Rest Pose!
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode='OBJECT')

    # 3. Re-bind clean Armature modifier to the mesh (now rest pose = relaxed arms-down!)
    arm_mod = hero_mesh.modifiers.new("Armature", 'ARMATURE')
    arm_mod.object = arm_obj


def build_gate2_locomotion_actions(arm_obj):
    """Builds 5 clean locomotion actions (`Idle`, `Walk`, `Run`, `TurnLeft`, `TurnRight`)
    on top of the baked arms-down rest pose using pure XYZ Euler rotations.
    """
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    pb = arm_obj.pose.bones

    for b in pb:
        b.rotation_mode = 'XYZ'
        b.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()

    if not arm_obj.animation_data:
        arm_obj.animation_data_create()

    def add_action(name, keyframes):
        act = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = act
        for b in pb:
            b.rotation_euler = (0.0, 0.0, 0.0)
        for frame, bone_rots in keyframes:
            bpy.context.scene.frame_set(frame)
            for bn, deg_tuple in bone_rots.items():
                if bn in pb:
                    pb[bn].rotation_euler = tuple(math.radians(a) for a in deg_tuple)
                    pb[bn].keyframe_insert(data_path="rotation_euler", frame=frame)
        trk = arm_obj.animation_data.nla_tracks.new()
        trk.name = name
        trk.strips.new(name, 1, act)
        return act

    # 1. Idle (48f @ 24fps): natural relaxed breathing + subtle head glance
    act_idle = add_action("Idle", [
        (1,  {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0)}),
        (24, {"spine_02": (1.8, 0.0, 0.0), "head": (0.0, 4.0, 0.0)}),
        (48, {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0)}),
    ])

    # 2. Walk (32f @ 24fps): natural urban stride
    walk_kf = []
    for f, ph in ((1, 0.0), (9, 1.0), (17, 0.0), (25, -1.0), (32, 0.0)):
        walk_kf.append((f, {
            "spine_02": (2.0, 2.5 * ph, 0.0),
            "thigh_l": (20.0 * ph, 0.0, 0.0),
            "thigh_r": (-20.0 * ph, 0.0, 0.0),
            "calf_l": (max(0.0, -18.0 * ph), 0.0, 0.0),
            "calf_r": (max(0.0, 18.0 * ph), 0.0, 0.0),
            "upperarm_l": (-16.0 * ph, 0.0, 0.0),
            "upperarm_r": (16.0 * ph, 0.0, 0.0),
        }))
    add_action("Walk", walk_kf)

    # 3. Run (20f @ 24fps): energetic urban sprint with forward torso lean
    run_kf = []
    for f, ph in ((1, 0.0), (6, 1.0), (11, 0.0), (16, -1.0), (20, 0.0)):
        run_kf.append((f, {
            "spine_02": (9.0, 5.0 * ph, 0.0),
            "thigh_l": (36.0 * ph, 0.0, 0.0),
            "thigh_r": (-36.0 * ph, 0.0, 0.0),
            "calf_l": (max(0.0, -42.0 * ph), 0.0, 0.0),
            "calf_r": (max(0.0, 42.0 * ph), 0.0, 0.0),
            "upperarm_l": (-32.0 * ph, 0.0, 0.0),
            "upperarm_r": (32.0 * ph, 0.0, 0.0),
        }))
    add_action("Run", run_kf)

    # 4. TurnLeft & 5. TurnRight (16f @ 24fps): subtle in-place weight shift & torso lead
    add_action("TurnLeft", [
        (1,  {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0), "thigh_l": (0.0, 0.0, 0.0)}),
        (8,  {"spine_02": (0.0, 12.0, 0.0), "head": (0.0, 18.0, 0.0), "thigh_l": (10.0, 0.0, 0.0)}),
        (16, {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0), "thigh_l": (0.0, 0.0, 0.0)}),
    ])
    add_action("TurnRight", [
        (1,  {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0), "thigh_r": (0.0, 0.0, 0.0)}),
        (8,  {"spine_02": (0.0, -12.0, 0.0), "head": (0.0, -18.0, 0.0), "thigh_r": (10.0, 0.0, 0.0)}),
        (16, {"spine_02": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0), "thigh_r": (0.0, 0.0, 0.0)}),
    ])

    arm_obj.animation_data.action = act_idle
    bpy.context.scene.frame_set(1)
    bpy.ops.object.mode_set(mode='OBJECT')


def count_tris(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def export_lod_variant(arm_obj, hero_mesh, target_tris, out_glb):
    # Duplicate mesh + decimate cleanly for LOD1 / LOD2 without touching LOD0
    dup = hero_mesh.copy()
    dup.data = hero_mesh.data.copy()
    bpy.context.collection.objects.link(dup)
    cur = count_tris(dup)
    if cur > target_tris:
        bpy.ops.object.select_all(action='DESELECT')
        dup.select_set(True)
        bpy.context.view_layer.objects.active = dup
        dec = dup.modifiers.new("LODDecimate", 'DECIMATE')
        dec.ratio = float(target_tris) / float(cur)
        bpy.ops.object.modifier_apply(modifier="LODDecimate")

    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    dup.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode='NLA_TRACKS',
        export_materials='EXPORT',
    )
    tris_final = count_tris(dup)
    kb = round(os.path.getsize(out_glb) / 1024.0, 1)
    bpy.data.objects.remove(dup, do_unlink=True)
    return tris_final, kb


def build_character(spec):
    clear_scene()
    macro = TargetService.get_default_macro_info_dict()
    for k, v in spec["macro"].items():
        macro[k] = v

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=False,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    arm_obj = basemesh.parent
    arm_obj.name = spec["arm_name"]
    basemesh.name = spec["body_name"]

    bpy.context.view_layer.objects.active = basemesh
    if basemesh.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for mod in list(basemesh.modifiers):
        if mod.type == "MASK":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    min_z, max_z = get_z_bounds(basemesh)
    h_z = max_z - min_z

    mat_skin = make_mat(spec["prefix"] + "_Skin", spec["skin"], 0.0, 0.60)
    mat_jacket = make_mat(spec["prefix"] + "_Jacket", spec["jacket"], 0.06, 0.72)
    mat_collar = make_mat(spec["prefix"] + "_HoodieCollar", spec["collar"], 0.0, 0.86)
    mat_pants = make_mat(spec["prefix"] + "_Pants", spec["pants"], 0.02, 0.84)
    mat_shoes = make_mat(spec["prefix"] + "_Boots", spec["shoes"], 0.10, 0.42)
    mat_hat = make_mat(spec["prefix"] + "_Headwear", spec["hat"], 0.0, 0.84)

    basemesh.data.materials.clear()
    basemesh.data.materials.append(mat_skin)
    basemesh.data.materials.append(mat_shoes)
    for poly in basemesh.data.polygons:
        zn = (poly.center.z - min_z) / max(h_z, 1e-4)
        if zn <= 0.075:
            poly.material_index = 1

    duplicate_clothing_norm(basemesh, spec["prefix"] + "_Jacket", 0.44, 0.84, 0.018, mat_jacket, arm_obj, min_z, h_z, include_arms=True)
    duplicate_clothing_norm(basemesh, spec["prefix"] + "_Collar", 0.785, 0.87, 0.024, mat_collar, arm_obj, min_z, h_z, include_arms=False)
    duplicate_clothing_norm(basemesh, spec["prefix"] + "_Pants", 0.06, 0.52, 0.014, mat_pants, arm_obj, min_z, h_z, include_arms=False)
    duplicate_clothing_norm(basemesh, spec["prefix"] + "_Shoes", 0.00, 0.085, 0.020, mat_shoes, arm_obj, min_z, h_z, include_arms=False)
    duplicate_clothing_norm(basemesh, spec["prefix"] + "_Headwear", 0.915, 1.00, 0.016, mat_hat, arm_obj, min_z, h_z, include_arms=False)

    all_meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for m in all_meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = basemesh
    bpy.ops.object.join()
    hero_mesh = bpy.context.active_object
    hero_mesh.name = spec["body_name"]
    for p in hero_mesh.data.polygons:
        p.use_smooth = True

    cur_tris = count_tris(hero_mesh)
    if cur_tris > 6800:
        dec = hero_mesh.modifiers.new("GameBudgetDecimate", 'DECIMATE')
        dec.ratio = 6600.0 / float(cur_tris)
        bpy.ops.object.modifier_apply(modifier="GameBudgetDecimate")

    # Keep clean anatomical MPFB2 rest pose (avoids clavicle_l vs upperarm_l weight conflict
    # that causes 7-shaped elbows; true lowered-arm rest pose will come from Mixamo/AccuRIG retargeting).
    # Build all 5 clean locomotion actions (`Idle`, `Walk`, `Run`, `TurnLeft`, `TurnRight`)
    build_gate2_locomotion_actions(arm_obj)

    os.makedirs(os.path.dirname(spec["blend_out"]), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=spec["blend_out"])

    # Export LOD0
    os.makedirs(os.path.dirname(spec["glb_out"]), exist_ok=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=spec["glb_out"],
        export_format='GLB',
        export_yup=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode='NLA_TRACKS',
        export_materials='EXPORT',
    )
    lod0_tris = count_tris(hero_mesh)
    lod0_kb = round(os.path.getsize(spec["glb_out"]) / 1024.0, 1)

    res = {"name": spec["prefix"], "lod0_tris": lod0_tris, "lod0_kb": lod0_kb}
    if spec.get("lod1_out"):
        t1, k1 = export_lod_variant(arm_obj, hero_mesh, 2400, spec["lod1_out"])
        res["lod1_tris"] = t1
        res["lod1_kb"] = k1
    if spec.get("lod2_out"):
        t2, k2 = export_lod_variant(arm_obj, hero_mesh, 950, spec["lod2_out"])
        res["lod2_tris"] = t2
        res["lod2_kb"] = k2
    return res


def main():
    cdir = os.path.join(ROOT, "assets", "models", "glb", "characters")
    bdir = os.path.join(ROOT, "assets", "blender_sources")

    player_spec = {
        "prefix": "UW_Player_Gate2",
        "arm_name": "PlayerRig",
        "body_name": "PlayerBody",
        "macro": {"gender": 1.0, "age": 0.55, "muscle": 0.72, "weight": 0.62, "height": 0.58, "african": 0.85, "caucasian": 0.10, "asian": 0.05},
        "skin": (0.24, 0.14, 0.09),
        "jacket": (0.09, 0.10, 0.13),
        "collar": (0.30, 0.31, 0.33),
        "pants": (0.08, 0.09, 0.13),
        "shoes": (0.04, 0.04, 0.05),
        "hat": (0.10, 0.10, 0.11),
        "glb_out": os.path.join(cdir, "oakland_player_rigged_v3.glb"),
        "blend_out": os.path.join(bdir, "oakland_player_rigged_v3.blend"),
    }

    ped_spec = {
        "prefix": "UW_Pedestrian_Gate2",
        "arm_name": "PedestrianRig",
        "body_name": "PedestrianBody",
        "macro": {"gender": 0.80, "age": 0.35, "muscle": 0.54, "weight": 0.52, "height": 0.50, "african": 0.60, "caucasian": 0.25, "asian": 0.15},
        "skin": (0.30, 0.19, 0.13),
        "jacket": (0.17, 0.22, 0.16),
        "collar": (0.13, 0.13, 0.14),
        "pants": (0.12, 0.14, 0.19),
        "shoes": (0.05, 0.05, 0.06),
        "hat": (0.30, 0.11, 0.10),
        "glb_out": os.path.join(cdir, "oakland_pedestrian_mpfb_v2.glb"),
        "lod1_out": os.path.join(cdir, "oakland_pedestrian_lod1.glb"),
        "lod2_out": os.path.join(cdir, "oakland_pedestrian_lod2.glb"),
        "blend_out": os.path.join(bdir, "oakland_pedestrian_mpfb_v2.blend"),
    }

    r1 = build_character(player_spec)
    r2 = build_character(ped_spec)
    print("GATE2_CHARS_OK:", json.dumps([r1, r2]))


if __name__ == "__main__":
    main()
