"""Blender 4.5 LTS Headless Builder: Modular West Oakland Architecture Kit & Hero Palm (.glb)
Exports:
- assets/models/glb/architecture/oakland_window_bay_v2.glb (deeply recessed double-hung sash window + stone sill + lintel + muntins)
- assets/models/glb/architecture/oakland_balcony_unit_v2.glb (concrete slab balcony + wrought-iron balusters + handrail)
- assets/models/glb/architecture/oakland_rooftop_hvac_v2.glb (rooftop HVAC condenser + exhaust duct + roof hatch)
- assets/models/glb/foliage/oakland_palm_hero_v2.glb (curved ringed California Fan Palm trunk + 3D arched palm fronds)
"""
import bpy
import math
import os
import json

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
ARCH_DIR = os.path.join(ROOT, "assets", "models", "glb", "architecture")
FOL_DIR = os.path.join(ROOT, "assets", "models", "glb", "foliage")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.65, emission=None, emission_strength=0.0):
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


def add_box(name, loc, dim, mat, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = dim
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0.0:
        bev = o.modifiers.new("Bevel", 'BEVEL')
        bev.width = bevel
        bev.segments = 1
        bpy.ops.object.modifier_apply(modifier="Bevel")
    o.data.materials.append(mat)
    box_uv(o)
    return o


def export_glb(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # Join all static meshes into ONE multi-material mesh for 1-draw-call GPU efficiency!
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    if len(meshes) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for o in meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    tris = 0
    for o in bpy.data.objects:
        if o.type == 'MESH':
            tris += sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_tangents=True,
        export_materials='EXPORT',
    )
    return {"path": os.path.relpath(path, ROOT).replace("\\", "/"), "triangles": tris, "bytes": os.path.getsize(path)}


def build_window_bay():
    clear_scene()
    m_stone = make_mat("Arch_StoneTrim", (0.74, 0.70, 0.64), 0.0, 0.78)
    m_frame = make_mat("Arch_WindowFrame", (0.16, 0.17, 0.19), 0.25, 0.45)
    m_glass = make_mat("Arch_WindowGlass", (0.14, 0.18, 0.22), 0.15, 0.08)

    # Outer stone sill & lintel (width 1.48m, height 1.72m, recessed along +Y)
    add_box("StoneSill", (0, -0.10, -0.86), (1.58, 0.24, 0.11), m_stone, 0.012)
    add_box("StoneLintel", (0, -0.08, 0.88), (1.56, 0.20, 0.13), m_stone, 0.012)
    # Outer jamb casings
    add_box("JambL", (-0.70, -0.05, 0.0), (0.10, 0.14, 1.66), m_frame, 0.006)
    add_box("JambR", (0.70, -0.05, 0.0), (0.10, 0.14, 1.66), m_frame, 0.006)
    add_box("HeaderBar", (0.0, -0.05, 0.78), (1.36, 0.14, 0.09), m_frame, 0.006)
    add_box("BottomBar", (0.0, -0.05, -0.78), (1.36, 0.14, 0.09), m_frame, 0.006)
    # Double-hung sash meeting rail + vertical muntin
    add_box("MeetingRail", (0.0, -0.02, 0.04), (1.32, 0.07, 0.06), m_frame, 0.004)
    add_box("VerticalMuntin", (0.0, -0.01, 0.0), (0.045, 0.05, 1.50), m_frame, 0.003)
    # Recessed glass pane
    add_box("GlassPane", (0.0, 0.04, 0.0), (1.32, 0.02, 1.50), m_glass)
    return export_glb(os.path.join(ARCH_DIR, "oakland_window_bay_v2.glb"))


def build_balcony_unit():
    clear_scene()
    m_conc = make_mat("Arch_BalconyConcrete", (0.56, 0.54, 0.51), 0.0, 0.84)
    m_iron = make_mat("Arch_WroughtIron", (0.09, 0.10, 0.11), 0.75, 0.38)

    # Cantilevered slab (2.8m wide x 1.15m deep)
    add_box("BalconySlab", (0, -0.58, 0.0), (2.80, 1.16, 0.16), m_conc, 0.015)
    # Top & bottom iron rails
    add_box("RailFrontTop", (0, -1.10, 1.04), (2.76, 0.05, 0.05), m_iron, 0.005)
    add_box("RailFrontBot", (0, -1.10, 0.16), (2.76, 0.04, 0.04), m_iron)
    for sx in (-1.36, 1.36):
        add_box(f"RailSideTop_{sx:.1f}", (sx, -0.56, 1.04), (0.05, 1.12, 0.05), m_iron, 0.005)
        add_box(f"PostCorner_{sx:.1f}", (sx, -1.10, 0.56), (0.06, 0.06, 0.96), m_iron)
        add_box(f"PostWall_{sx:.1f}", (sx, -0.04, 0.56), (0.06, 0.06, 0.96), m_iron)
    # Vertical balusters
    for i in range(13):
        bx = -1.20 + i * 0.20
        add_box(f"Baluster_{i}", (bx, -1.10, 0.60), (0.022, 0.022, 0.86), m_iron)
    return export_glb(os.path.join(ARCH_DIR, "oakland_balcony_unit_v2.glb"))


def build_rooftop_hvac():
    clear_scene()
    m_metal = make_mat("Roof_GalvanizedSteel", (0.58, 0.60, 0.62), 0.65, 0.48)
    m_dark = make_mat("Roof_VentGrille", (0.14, 0.15, 0.17), 0.40, 0.62)
    add_box("HVAC_MainBox", (0.0, 0.0, 0.55), (1.85, 1.25, 1.05), m_metal, 0.02)
    add_box("HVAC_BaseRailL", (-0.75, 0.0, 0.06), (0.14, 1.35, 0.12), m_dark)
    add_box("HVAC_BaseRailR", (0.75, 0.0, 0.06), (0.14, 1.35, 0.12), m_dark)
    add_box("HVAC_LouverFront", (0.0, -0.63, 0.56), (1.45, 0.05, 0.72), m_dark)
    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.38, depth=0.14, location=(-0.35, 0.0, 1.12))
    fan = bpy.context.active_object
    fan.name = "HVAC_FanShroud"
    fan.data.materials.append(m_dark)
    box_uv(fan)
    add_box("DuctElbow", (1.20, 0.0, 0.42), (0.65, 0.42, 0.42), m_metal, 0.01)
    return export_glb(os.path.join(ARCH_DIR, "oakland_rooftop_hvac_v2.glb"))


def build_hero_palm():
    clear_scene()
    m_trunk = make_mat("Palm_Bark", (0.31, 0.25, 0.19), 0.0, 0.90)
    m_frond = make_mat("Palm_FrondGreen", (0.16, 0.27, 0.12), 0.0, 0.66)

    # Ringed gently curved trunk (height 9.2m)
    segs = 11
    for i in range(segs):
        t = i / float(segs)
        z = i * 0.82 + 0.41
        curve_x = math.sin(t * 1.4) * 0.35
        r_bot = 0.28 * (1.0 - 0.35 * t)
        r_top = 0.28 * (1.0 - 0.35 * ((i + 1) / float(segs)))
        bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r_bot, radius2=r_top, depth=0.86, location=(curve_x, 0.0, z))
        seg = bpy.context.active_object
        seg.name = f"TrunkSeg_{i}"
        seg.data.materials.append(m_trunk)
        for p in seg.data.polygons:
            p.use_smooth = True
        box_uv(seg)

    top_x = math.sin(1.4) * 0.35
    top_z = segs * 0.82
    # 16 arched 3D palm fronds in two tiers
    for tier, (cnt, pitch_deg, z_off, length) in enumerate([(8, 22.0, 0.15, 2.7), (8, -14.0, -0.05, 2.4)]):
        for k in range(cnt):
            ang = (k / float(cnt)) * math.tau + tier * 0.38
            # 3-segment arched frond blade
            for s in range(3):
                dist = 0.45 + s * (length / 3.0)
                droop = math.radians(pitch_deg - s * 22.0)
                fx = top_x + math.cos(ang) * dist
                fy = math.sin(ang) * dist
                fz = top_z + z_off + math.sin(math.radians(pitch_deg)) * dist - (s * s) * 0.24
                w = 0.58 * (1.0 - s * 0.24)
                add_box(f"Frond_{tier}_{k}_{s}", (fx, fy, fz), (length / 3.0 + 0.1, w, 0.045), m_frond, rot=(0.0, -droop, ang))

    return export_glb(os.path.join(FOL_DIR, "oakland_palm_hero_v2.glb"))


def main():
    results = [
        build_window_bay(),
        build_balcony_unit(),
        build_rooftop_hvac(),
        build_hero_palm(),
    ]
    out_json = os.path.join(ARCH_DIR, "architecture_kit_stats.json")
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print("ARCH_KIT_GLB_OK:", json.dumps(results))


if __name__ == "__main__":
    main()
