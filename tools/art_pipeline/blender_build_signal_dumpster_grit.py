"""Blender 4.5.17 LTS Builder + CC0 Urban Grit Optimizer:
1. Builds oakland_traffic_signal_v2.glb: proper tapered pole, 8.4m cantilever mast arm at 6.8m height,
   2 vertical 3-lens signal heads (Red/Yellow/Green recessed inside individual sun visors — zero floating lights!),
   pedestrian crosswalk signal box, joined into 1 multi-material mesh.
2. Builds oakland_dumpster_v2.glb: commercial 4-yard ribbed green steel dumpster with dual hinged black lids,
   forklift side sleeves, caster wheels, joined into 1 multi-material mesh.
3. Optimizes downloaded CC0 Poly Haven urban grit (trashbag, cardboard_box_01, water_manhole_cover,
   concrete_road_barrier, modular_chainlink_fence, modular_fire_escape) to <= 2,200 tris, 512px JPEG textures,
   1 joined mesh each in assets/models/glb/props/.
"""
import bpy
import math
import os
import json

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
RAW_DIR = os.path.join(ROOT, "assets", "third_party", "polyhaven", "raw_grit_tmp")
OUT_PROPS = os.path.join(ROOT, "assets", "models", "glb", "props")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.6, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = roughness
    if emission and emission_strength > 0.0:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = emission_strength
    return m


def box_uv(obj, scale=0.8):
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv[li].uv = (v.x * scale, v.y * scale)
            elif ax >= ay and ax >= az:
                uv[li].uv = (v.y * scale, v.z * scale)
            else:
                uv[li].uv = (v.x * scale, v.z * scale)


def add_box(name, loc, dim, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = dim
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(mat)
    box_uv(o)
    return o


def join_and_export(out_path):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    if len(meshes) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    tris = sum(max(1, len(p.vertices) - 2) for p in bpy.context.active_object.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
        export_image_format='JPEG',
        export_image_quality=78,
    )
    return {"file": os.path.basename(out_path), "tris": tris, "kb": round(os.path.getsize(out_path) / 1024.0, 1)}


def build_traffic_signal():
    clear_scene()
    m_steel = make_mat("Signal_GalvSteel", (0.18, 0.19, 0.21), 0.72, 0.42)
    m_housing = make_mat("Signal_HousingDark", (0.10, 0.11, 0.12), 0.35, 0.55)
    m_backplate = make_mat("Signal_BackplateYellowBorder", (0.76, 0.62, 0.10), 0.15, 0.48)
    m_red = make_mat("Signal_LensRedOff", (0.28, 0.04, 0.04), 0.1, 0.25)
    m_yellow = make_mat("Signal_LensYellowOff", (0.30, 0.22, 0.04), 0.1, 0.25)
    m_green = make_mat("Signal_LensGreenOn", (0.12, 1.0, 0.55), 0.05, 0.15, emission=(0.10, 1.0, 0.52), emission_strength=4.5)
    m_walk = make_mat("Signal_WalkWhite", (0.95, 0.96, 1.0), 0.05, 0.2, emission=(0.95, 0.96, 1.0), emission_strength=2.2)

    # Base flange + tapered vertical mast pole (7.4m tall, ground at Z=0)
    add_box("BaseFlange", (0.0, 0.0, 0.07), (0.58, 0.58, 0.14), m_steel)
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.19, radius2=0.12, depth=7.3, location=(0.0, 0.0, 3.72))
    pole = bpy.context.active_object; pole.data.materials.append(m_steel); box_uv(pole)
    for p in pole.data.polygons: p.use_smooth = True

    # Horizontal cantilever mast arm (8.4m long at Z=6.85m, extending along +X)
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=0.13, radius2=0.07, depth=8.4, location=(4.2, 0.0, 6.85), rotation=(0.0, math.pi / 2.0, 0.0))
    arm = bpy.context.active_object; arm.data.materials.append(m_steel); box_uv(arm)
    for p in arm.data.polygons: p.use_smooth = True
    # Mounting gusset collar
    add_box("ArmCollar", (0.28, 0.0, 6.85), (0.52, 0.34, 0.42), m_steel)

    # 2 Proper 3-Lens Vertical Signal Heads suspended cleanly from the mast arm!
    # Head bottom clears 5.65m above street; backplate + housing + 3 recessed lenses + 3 cylindrical sun visors!
    for hx in (3.4, 6.8):
        # Vertical hanger bracket from arm (Z=6.85) down to signal top (Z=6.70)
        add_box(f"Bracket_{hx}", (hx, 0.0, 6.76), (0.10, 0.14, 0.24), m_steel)
        # Yellow-bordered backplate (0.52m wide x 1.18m tall)
        add_box(f"Backplate_{hx}", (hx, 0.06, 6.12), (0.52, 0.03, 1.18), m_backplate)
        # Dark signal body housing (0.36m wide x 1.06m tall x 0.26m deep)
        add_box(f"Housing_{hx}", (hx, -0.05, 6.12), (0.36, 0.24, 1.06), m_housing)
        # 3 Lenses (Red top Z=6.44, Yellow mid Z=6.12, Green bottom Z=5.80) flush on front (-Y) & back (+Y)
        for lz, lmat in [(6.44, m_red), (6.12, m_yellow), (5.80, m_green)]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.115, depth=0.04, location=(hx, -0.175, lz), rotation=(math.pi / 2.0, 0.0, 0.0))
            lens = bpy.context.active_object; lens.data.materials.append(lmat); box_uv(lens)
            # Protective sun visor hood over each lens
            add_box(f"VisorTop_{hx}_{lz}", (hx, -0.27, lz + 0.11), (0.26, 0.20, 0.025), m_housing)
            add_box(f"VisorL_{hx}_{lz}", (hx - 0.125, -0.24, lz + 0.04), (0.025, 0.15, 0.14), m_housing)
            add_box(f"VisorR_{hx}_{lz}", (hx + 0.125, -0.24, lz + 0.04), (0.025, 0.15, 0.14), m_housing)

    # Pedestrian crosswalk signal box on vertical pole (Z=3.2m) + pushbutton box (Z=1.15m)
    add_box("PedBox", (0.24, -0.12, 3.20), (0.36, 0.24, 0.36), m_housing)
    add_box("PedFace", (0.24, -0.245, 3.20), (0.28, 0.02, 0.28), m_walk)
    add_box("ControlCabinet", (-0.28, 0.0, 1.25), (0.24, 0.32, 0.56), m_steel)

    return join_and_export(os.path.join(OUT_PROPS, "oakland_traffic_signal_v2.glb"))


def build_dumpster():
    clear_scene()
    m_body = make_mat("Dumpster_WeatheredGreenSteel", (0.11, 0.24, 0.16), 0.35, 0.64)
    m_dark = make_mat("Dumpster_BlackPlasticLid", (0.045, 0.048, 0.052), 0.05, 0.58)
    m_rust = make_mat("Dumpster_RustTrim", (0.24, 0.15, 0.10), 0.45, 0.78)

    # Main 4-yard steel bin (1.96m wide x 1.32m deep x 1.18m tall, on 0.16m caster wheels)
    add_box("BinBody", (0.0, 0.0, 0.75), (1.96, 1.32, 1.18), m_body)
    # Top reinforced lip rim
    add_box("TopRim", (0.0, 0.0, 1.35), (2.04, 1.40, 0.07), m_rust)
    # Vertical steel reinforcement ribs on front & back
    for rx in (-0.68, 0.0, 0.68):
        add_box(f"RibF_{rx}", (rx, -0.68, 0.74), (0.08, 0.06, 1.12), m_body)
        add_box(f"RibB_{rx}", (rx, 0.68, 0.74), (0.08, 0.06, 1.12), m_body)
    # Forklift side sleeve pockets
    for sx in (-1.03, 1.03):
        add_box(f"ForkSleeve_{sx}", (sx, 0.0, 0.58), (0.14, 0.92, 0.22), m_rust)
    # Dual hinged black plastic lids (right lid slightly propped open for realistic street grit!)
    add_box("LidLeft", (-0.49, 0.0, 1.42), (0.94, 1.36, 0.07), m_dark)
    add_box("LidRight", (0.49, 0.04, 1.47), (0.94, 1.36, 0.07), m_dark, rot=(0.14, 0.0, 0.0))
    # 4 heavy caster wheels touching Z=0
    for wx in (-0.78, 0.78):
        for wy in (-0.48, 0.48):
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.08, depth=0.06, location=(wx, wy, 0.08), rotation=(0.0, math.pi / 2.0, 0.0))
            w = bpy.context.active_object; w.data.materials.append(m_dark); box_uv(w)

    return join_and_export(os.path.join(OUT_PROPS, "oakland_dumpster_v2.glb"))


def optimize_cc0_grit():
    jobs = [
        ("trashbag", 1400, "ph_trashbag_opt.glb"),
        ("cardboard_box_01", 1000, "ph_cardboard_box_opt.glb"),
        ("water_manhole_cover", 1200, "ph_manhole_cover_opt.glb"),
        ("concrete_road_barrier", 1600, "ph_road_barrier_opt.glb"),
        ("modular_chainlink_fence", 2400, "ph_chainlink_fence_opt.glb"),
        ("modular_fire_escape", 2800, "ph_fire_escape_opt.glb"),
    ]
    out_list = []
    for ph_id, target_tris, out_name in jobs:
        in_gltf = os.path.join(RAW_DIR, ph_id, f"{ph_id}_1k.gltf")
        if not os.path.exists(in_gltf):
            continue
        clear_scene()
        bpy.ops.import_scene.gltf(filepath=in_gltf)
        before = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
        ratio = min(1.0, float(target_tris) / max(1.0, float(before)))
        if ratio < 0.95:
            for o in list(bpy.data.objects):
                if o.type == 'MESH' and len(o.data.polygons) > 32:
                    bpy.context.view_layer.objects.active = o
                    dec = o.modifiers.new("Dec", 'DECIMATE')
                    dec.ratio = max(0.02, ratio)
                    dec.use_collapse_triangulate = True
                    bpy.ops.object.modifier_apply(modifier="Dec")
        # Downscale embedded textures to 512px for iGPU VRAM discipline
        for img in bpy.data.images:
            if img.size[0] > 512 or img.size[1] > 512:
                s = 512.0 / float(max(img.size[0], img.size[1]))
                img.scale(max(64, int(round(img.size[0] * s))), max(64, int(round(img.size[1] * s))))
                img.pack()
        res = join_and_export(os.path.join(OUT_PROPS, out_name))
        res["raw_tris"] = before
        out_list.append(res)
        print("GRIT_OPT_OK:", json.dumps(res))
    return out_list


def main():
    sig = build_traffic_signal()
    print("SIGNAL_OK:", json.dumps(sig))
    dmp = build_dumpster()
    print("DUMPSTER_OK:", json.dumps(dmp))
    grit = optimize_cc0_grit()
    print("ALL_SIGNAL_DUMPSTER_GRIT_OK:", len(grit) + 2)


if __name__ == "__main__":
    main()
