"""Blender 4.5.17 LTS + MPFB2 Automated Pedestrian Builder (Direction D — THE UNDERWORLD)
Creates `assets/models/glb/characters/oakland_pedestrian_mpfb_v1.glb` and `.blend` archive:
- Real anatomically proportioned MPFB2 human (~1.76m, zero boxy geometry)
- Real MPFB2 `game_engine` humanoid skeleton + automatic vertex skin weights
- Direction D Noir-Painted Urban Realism streetwear: weathered olive-slate jacket,
  dark heather hoodie collar, charcoal jeans, matte leather boots/sneakers
- Embedded relaxed Idle animation exported cleanly to GLB for Godot 4.7.2 Compatibility!
"""
import os
import json
import math
import bpy
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
OUT_GLB = os.path.join(ROOT, "assets", "models", "glb", "characters", "oakland_pedestrian_mpfb_v1.glb")
OUT_BLEND = os.path.join(ROOT, "assets", "blender_sources", "oakland_pedestrian_mpfb_v1.blend")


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


def duplicate_clothing(basemesh, name, z_min, z_max, thick, mat, arm_obj, include_arms=True):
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
        keep = (z_min <= c.z <= z_max)
        if not include_arms and abs(c.x) > 0.23 and c.z > 0.90:
            keep = False
        poly.select = not keep

    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.delete(type='FACE')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode='OBJECT')

    sol = obj.modifiers.new("Solidify", 'SOLIDIFY')
    sol.thickness = thick
    sol.offset = 1.0
    bpy.ops.object.modifier_apply(modifier="Solidify")
    for p in obj.data.polygons:
        p.use_smooth = True

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm_obj
    return obj


def main():
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    clear_scene()

    macro = TargetService.get_default_macro_info_dict()
    macro["gender"] = 0.85
    macro["age"] = 0.35
    macro["muscle"] = 0.55
    macro["weight"] = 0.52
    macro["height"] = 0.50
    macro["african"] = 0.65
    macro["caucasian"] = 0.20
    macro["asian"] = 0.15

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

    # Bake shape keys and mask modifiers cleanly so no MakeHuman helper skirt leaks
    bpy.context.view_layer.objects.active = basemesh
    if basemesh.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for mod in list(basemesh.modifiers):
        if mod.type == "MASK":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    for p in basemesh.data.polygons:
        p.use_smooth = True

    mat_skin = make_mat("Ped_Skin", (0.28, 0.17, 0.11), 0.0, 0.62)
    mat_jacket = make_mat("Ped_OliveBomber", (0.14, 0.18, 0.15), 0.04, 0.78)
    mat_jeans = make_mat("Ped_DarkDenim", (0.09, 0.11, 0.15), 0.02, 0.84)
    mat_shoes = make_mat("Ped_Sneakers", (0.12, 0.12, 0.13), 0.05, 0.55)
    mat_beanie = make_mat("Ped_Beanie", (0.24, 0.10, 0.09), 0.0, 0.88)

    basemesh.data.materials.clear()
    basemesh.data.materials.append(mat_skin)

    # Tailored clothing shells directly from MPFB2 body
    duplicate_clothing(basemesh, "Ped_Jacket", 0.86, 1.46, 0.014, mat_jacket, arm_obj, include_arms=True)
    duplicate_clothing(basemesh, "Ped_Jeans", 0.09, 0.94, 0.010, mat_jeans, arm_obj, include_arms=False)
    duplicate_clothing(basemesh, "Ped_Shoes", 0.00, 0.11, 0.012, mat_shoes, arm_obj, include_arms=False)
    duplicate_clothing(basemesh, "Ped_Beanie", 1.62, 1.82, 0.014, mat_beanie, arm_obj, include_arms=False)

    # Natural relaxed standing pose (arms down from T-pose) + subtle breathing Idle clip
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    for bname, rot_deg in [
        ("upperarm_l", (0, 0, -68)),
        ("upperarm_r", (0, 0, 68)),
        ("lowerarm_l", (10, 0, -8)),
        ("lowerarm_r", (10, 0, 8)),
    ]:
        pb = arm_obj.pose.bones.get(bname)
        if pb:
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = tuple(math.radians(a) for a in rot_deg)
            pb.keyframe_insert(data_path="rotation_euler", frame=1)
            pb.keyframe_insert(data_path="rotation_euler", frame=48)
    spine = arm_obj.pose.bones.get("spine_02")
    if spine:
        spine.rotation_mode = 'XYZ'
        spine.rotation_euler = (0.0, 0.0, 0.0)
        spine.keyframe_insert(data_path="rotation_euler", frame=1)
        spine.rotation_euler = (math.radians(1.8), 0.0, 0.0)
        spine.keyframe_insert(data_path="rotation_euler", frame=24)
        spine.rotation_euler = (0.0, 0.0, 0.0)
        spine.keyframe_insert(data_path="rotation_euler", frame=48)
    bpy.ops.object.mode_set(mode='OBJECT')

    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 48

    # Archive .blend source
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

    # Export GLB
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format='GLB',
        export_yup=True,
        export_skins=True,
        export_animations=True,
        export_materials='EXPORT',
    )
    print("MPFB_PEDESTRIAN_OK:", json.dumps({
        "glb": OUT_GLB,
        "blend": OUT_BLEND,
        "size_kb": round(os.path.getsize(OUT_GLB) / 1024.0, 1),
    }))


if __name__ == "__main__":
    main()
