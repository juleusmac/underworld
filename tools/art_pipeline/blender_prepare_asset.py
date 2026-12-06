"""
THE UNDERWORLD — Automated Blender 4.5.17 Asset Preparation Pipeline (Part 5)
=============================================================================
Usage (headless):
  blender --background --python tools/art_pipeline/blender_prepare_asset.py -- \
      --input assets/ai_raw/sample.glb \
      --output assets/models/glb/props/sample_ready.glb \
      --blend-out assets/blender_sources/sample_ready.blend \
      --target-height 1.80 \
      --max-tris 12000 \
      --tex-size 512 \
      --collision box \
      --lod1-ratio 0.40 \
      --asset-type prop

Capabilities:
  1. Preserves untouched raw source model (never modifies --input in place).
  2. Imports GLB/GLTF/FBX/OBJ cleanly into `01_Source`.
  3. Normalizes real-world metric dimensions (--target-height in meters),
     grounds min-Z to 0.0, centers X/Y at origin, and normalizes forward axis.
  4. Organizes collections: `02_LOD0_Render`, `03_LOD1_Optimized`, `04_Collision_Jolt`.
  5. Prepares materials to Direction D ("Noir-Painted Urban Realism") Style Bible:
     - Clamps linear albedo luminance into [0.04, 0.82]
     - Ensures physically grounded roughness (no plastic 0.0 or chalky 1.0 extremes)
     - Downscales oversized textures to --tex-size (512px props / 1024px heroes)
     - Auto-generates Smart UV Project if a mesh lacks UVs
  6. Decimates LOD0 if over --max-tris and generates LOD1 (--lod1-ratio) for static assets.
  7. Generates Godot/Jolt-ready `-colonly` collision mesh (box or convex hull).
  8. Saves editable `.blend` source + JSON modification audit log, and exports `.glb`.
"""

import argparse
import json
import math
import os
import sys
import time
import bpy
import bmesh
from mathutils import Vector, Matrix


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    p = argparse.ArgumentParser(description="THE UNDERWORLD Automated Blender Asset Prep")
    p.add_argument("--input", required=True, help="Path to raw .glb/.gltf/.fbx/.obj")
    p.add_argument("--output", required=True, help="Output production .glb path")
    p.add_argument("--blend-out", default="", help="Optional editable .blend archive path")
    p.add_argument("--log-out", default="", help="Optional JSON audit log path")
    p.add_argument("--target-height", type=float, default=0.0, help="Target height in meters (0 = keep)")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Forward alignment Z rotation in degrees")
    p.add_argument("--max-tris", type=int, default=15000, help="Max triangles for LOD0")
    p.add_argument("--tex-size", type=int, default=512, help="Max texture dimension (512 props, 1024 heroes)")
    p.add_argument("--collision", choices=["none", "box", "convex"], default="box", help="Jolt collision hull type")
    p.add_argument("--lod1-ratio", type=float, default=0.40, help="LOD1 decimate ratio (0 = skip LOD1)")
    p.add_argument("--asset-type", choices=["prop", "building", "vehicle", "character"], default="prop")
    p.add_argument("--join-static", action="store_true", help="Join static meshes into 1 draw-call mesh")
    return p.parse_args(argv)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name, parent=None):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def move_to_collection(obj, target_col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    target_col.objects.link(obj)


def import_asset(path):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=path)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=path)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=path)
    else:
        raise ValueError(f"Unsupported input format: {ext}")
    return list(bpy.context.scene.objects)


def compute_world_bounds(mesh_objs):
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    for obj in mesh_objs:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def count_tris(mesh_objs):
    total = 0
    for obj in mesh_objs:
        if obj.type == "MESH" and obj.data:
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def normalize_transform(objs, target_height, rotate_z_deg, audit):
    mesh_objs = [o for o in objs if o.type == "MESH"]
    if not mesh_objs:
        return

    # Find top-level roots so armatures/hierarchies stay intact
    roots = [o for o in objs if o.parent is None]
    min_v, max_v = compute_world_bounds(mesh_objs)
    size = max_v - min_v
    audit["source_bounds_m"] = [round(size.x, 4), round(size.y, 4), round(size.z, 4)]

    scale_factor = 1.0
    if target_height > 0.0 and size.z > 1e-4:
        scale_factor = target_height / size.z
        for r in roots:
            r.scale *= scale_factor
        bpy.context.view_layer.update()

    if abs(rotate_z_deg) > 1e-3:
        rad = math.radians(rotate_z_deg)
        for r in roots:
            r.rotation_euler.z += rad
        bpy.context.view_layer.update()

    min_v2, max_v2 = compute_world_bounds(mesh_objs)
    cx = 0.5 * (min_v2.x + max_v2.x)
    cy = 0.5 * (min_v2.y + max_v2.y)
    shift = Vector((-cx, -cy, -min_v2.z))
    for r in roots:
        r.location += shift
    bpy.context.view_layer.update()

    # Apply transforms cleanly on non-armature static meshes
    has_armature = any(o.type == "ARMATURE" for o in objs)
    if not has_armature:
        bpy.ops.object.select_all(action="DESELECT")
        for o in mesh_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    min_f, max_f = compute_world_bounds(mesh_objs)
    size_f = max_f - min_f
    audit["normalized_bounds_m"] = [round(size_f.x, 4), round(size_f.y, 4), round(size_f.z, 4)]
    audit["scale_applied"] = round(scale_factor, 5)


def ensure_uvs_and_materials(mesh_objs, max_tex_size, audit):
    uv_fixed = 0
    mats_calibrated = 0
    tex_resized = 0

    for obj in mesh_objs:
        if not obj.data.uv_layers:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
            bpy.ops.object.mode_set(mode="OBJECT")
            uv_fixed += 1

    # Calibrate materials to Direction D Value & Roughness Discipline
    for mat in bpy.data.materials:
        if not mat.use_nodes or not mat.node_tree:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                # Clamp base color if not texture-driven
                bc = node.inputs.get("Base Color")
                if bc and not bc.is_linked:
                    r, g, b, a = bc.default_value
                    bc.default_value = (
                        max(0.04, min(0.82, r)),
                        max(0.04, min(0.82, g)),
                        max(0.04, min(0.82, b)),
                        a,
                    )
                rough = node.inputs.get("Roughness")
                if rough and not rough.is_linked:
                    rough.default_value = max(0.08, min(0.94, rough.default_value))
                mats_calibrated += 1

    # Downscale oversized packed/loaded images to VRAM budget
    for img in bpy.data.images:
        if img.size[0] > max_tex_size or img.size[1] > max_tex_size:
            scale = min(max_tex_size / float(img.size[0]), max_tex_size / float(img.size[1]))
            nw = max(64, int(round(img.size[0] * scale)))
            nh = max(64, int(round(img.size[1] * scale)))
            try:
                img.scale(nw, nh)
                img.pack()
                tex_resized += 1
            except Exception:
                pass

    audit["uv_maps_generated"] = uv_fixed
    audit["materials_calibrated"] = mats_calibrated
    audit["textures_resized"] = tex_resized


def decimate_if_needed(mesh_objs, max_tris, audit):
    tri_before = count_tris(mesh_objs)
    audit["tris_before"] = tri_before
    if tri_before <= max_tris or tri_before == 0:
        audit["tris_after_lod0"] = tri_before
        return
    ratio = max(0.08, float(max_tris) / float(tri_before))
    for obj in mesh_objs:
        # Never decimate rigged meshes with shapekeys/weights automatically unless static
        if any(m.type == "ARMATURE" for m in obj.modifiers):
            continue
        mod = obj.modifiers.new(name="UW_Decimate_LOD0", type="DECIMATE")
        mod.ratio = ratio
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    audit["tris_after_lod0"] = count_tris(mesh_objs)


def create_jolt_collision(mesh_objs, mode, col_target, base_name):
    if mode == "none" or not mesh_objs:
        return None
    min_v, max_v = compute_world_bounds(mesh_objs)
    center = 0.5 * (min_v + max_v)
    size = max_v - min_v

    mesh = bpy.data.meshes.new(f"{base_name}_ColMesh")
    col_obj = bpy.data.objects.new(f"{base_name}-colonly", mesh)
    col_target.objects.link(col_obj)

    bm = bmesh.new()
    if mode == "box":
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co.x = v.co.x * max(size.x, 0.1) + center.x
            v.co.y = v.co.y * max(size.y, 0.1) + center.y
            v.co.z = v.co.z * max(size.z, 0.1) + center.z
    elif mode == "convex":
        for obj in mesh_objs:
            for v in obj.data.vertices:
                bm.verts.new(obj.matrix_world @ v.co)
        bm.verts.ensure_lookup_table()
        if len(bm.verts) >= 4:
            bmesh.ops.convex_hull(bm, input=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    return col_obj


def main():
    args = parse_args()
    t0 = time.time()
    audit = {
        "pipeline": "THE_UNDERWORLD_BLENDER_PREP_V1",
        "input": os.path.abspath(args.input),
        "output": os.path.abspath(args.output),
        "asset_type": args.asset_type,
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S"),
    }

    clear_scene()
    col_lod0 = get_or_create_collection("02_LOD0_Render")
    col_lod1 = get_or_create_collection("03_LOD1_Optimized")
    col_jolt = get_or_create_collection("04_Collision_Jolt")

    objs = import_asset(args.input)
    normalize_transform(objs, args.target_height, args.rotate_z_deg, audit)

    mesh_objs = [o for o in objs if o.type == "MESH"]
    has_armature = any(o.type == "ARMATURE" for o in objs)

    if args.join_static and not has_armature and len(mesh_objs) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in mesh_objs:
            m.select_set(True)
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.join()
        mesh_objs = [bpy.context.view_layer.objects.active]
        audit["joined_static_meshes"] = True

    for o in list(bpy.context.scene.objects):
        move_to_collection(o, col_lod0)

    ensure_uvs_and_materials(mesh_objs, args.tex_size, audit)
    decimate_if_needed(mesh_objs, args.max_tris, audit)

    base_name = os.path.splitext(os.path.basename(args.output))[0]

    # Optional LOD1 for static assets (kept in 03_LOD1_Optimized collection for .blend archival)
    if args.lod1_ratio > 0.0 and not has_armature and mesh_objs:
        lod1_src = mesh_objs[0]
        lod1_obj = lod1_src.copy()
        lod1_obj.data = lod1_src.data.copy()
        lod1_obj.name = f"{base_name}_LOD1"
        col_lod1.objects.link(lod1_obj)
        mod = lod1_obj.modifiers.new(name="UW_Decimate_LOD1", type="DECIMATE")
        mod.ratio = args.lod1_ratio
        bpy.ops.object.select_all(action="DESELECT")
        lod1_obj.select_set(True)
        bpy.context.view_layer.objects.active = lod1_obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        audit["lod1_tris"] = count_tris([lod1_obj])
        # Hide LOD1 from default GLB export unless explicitly needed; preserved in .blend
        lod1_obj.hide_viewport = True

    # Jolt Physics collision mesh (-colonly)
    if args.collision != "none" and not has_armature:
        col_obj = create_jolt_collision(mesh_objs, args.collision, col_jolt, base_name)
        audit["jolt_collision_node"] = col_obj.name if col_obj else None

    # Save editable .blend archive
    if args.blend_out:
        os.makedirs(os.path.dirname(os.path.abspath(args.blend_out)), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend_out))
        audit["blend_archive"] = os.path.abspath(args.blend_out)

    # Export production GLB (excluding hidden LOD1 unless static multi-LOD desired)
    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in col_lod0.objects:
        o.select_set(True)
    for o in col_jolt.objects:
        o.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(args.output),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=not has_armature,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=85,
        export_skins=has_armature,
        export_animations=has_armature,
    )

    audit["elapsed_sec"] = round(time.time() - t0, 2)
    audit["output_size_kb"] = round(os.path.getsize(args.output) / 1024.0, 1)

    if args.log_out:
        os.makedirs(os.path.dirname(os.path.abspath(args.log_out)), exist_ok=True)
        with open(args.log_out, "w", encoding="utf-8") as f:
            json.dump(audit, f, indent=2)

    print("BLENDER_PREP_OK:", json.dumps(audit))


if __name__ == "__main__":
    main()
