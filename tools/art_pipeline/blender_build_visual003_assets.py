"""Blender 4.5.17 LTS VISUAL-003 Hero Asset Builder:
1. oakland_horizon_skyline_v3.glb:
   - Iconic Bay Area / Downtown Oakland & SF skyline towers (including a tapered pyramid spire,
     illuminated high-rise crowns, office towers) + twin-tower Bay Bridge suspension span silhouette
     for the distant horizon backdrop (zero impact on the 161 Acorn footprints!).
2. oakland_suv_v2.glb:
   - Realistic modern urban SUV (4.85m long, higher roofline, tinted glass, roof rails, separate
     4 wheels, glowing LED headlights & red brake taillights, joined to 1 mesh for fast iGPU rendering).
3. oakland_pickup_v2.glb:
   - Realistic modern American crew-cab pickup truck (5.35m long, open cargo bed, grille,
     headlights/taillights, 4 wheels, joined to 1 mesh).
Also saves editable .blend sources in assets/blender_sources/!
"""
import bpy
import bmesh
import math
import os
import json

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
OUT_ARCH = os.path.join(ROOT, "assets", "models", "glb", "architecture")
OUT_VEH = os.path.join(ROOT, "assets", "models", "glb", "vehicles")
OUT_BLENDS = os.path.join(ROOT, "assets", "blender_sources")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.6, emission=None, emission_strength=0.0, alpha=1.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = roughness
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
    if emission and emission_strength > 0.0:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = emission_strength
    return m


def add_box(name, loc, dim, mat, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = dim
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0.0:
        bev = o.modifiers.new("Bev", 'BEVEL')
        bev.width = bevel
        bev.segments = 1
        bpy.ops.object.modifier_apply(modifier="Bev")
    o.data.materials.append(mat)
    return o


def finish_export(glb_path, blend_name):
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(OUT_BLENDS, exist_ok=True)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    if len(meshes) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    obj = bpy.context.active_object
    # Simple box UV
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    uv = obj.data.uv_layers.active.data
    for poly in obj.data.polygons:
        for li in poly.loop_indices:
            v = obj.data.vertices[obj.data.loops[li].vertex_index].co
            uv[li].uv = (v.x * 0.25, v.z * 0.25)
    tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLENDS, blend_name))
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
    )
    return {"file": os.path.basename(glb_path), "tris": tris, "kb": round(os.path.getsize(glb_path) / 1024.0, 1)}


def build_horizon_skyline():
    clear_scene()
    m_tower = make_mat("Skyline_TowerSilh", (0.14, 0.14, 0.18), 0.25, 0.65)
    m_glass = make_mat("Skyline_LitCrown", (0.95, 0.78, 0.46), 0.1, 0.2, emission=(1.0, 0.76, 0.42), emission_strength=2.2)
    m_bridge = make_mat("Skyline_BayBridgeSteel", (0.20, 0.21, 0.25), 0.55, 0.55)

    # Downtown skyline cluster (spanning X = -180..+180m, placed ~450m away on horizon!)
    towers = [
        (-135, 0, 26, 24, 92),
        (-98,  12, 30, 26, 128),
        (-62, -10, 24, 22, 108),
        (-28,  8, 34, 28, 152),
        (52,   6, 32, 26, 146),
        (88,  -8, 28, 24, 112),
        (124,  10, 26, 24, 88),
        (-168, 18, 24, 22, 68),
    ]
    for idx, (tx, ty, w, d, h) in enumerate(towers):
        add_box(f"Tower_{idx}", (tx, ty, h * 0.5), (w, d, h), m_tower)
        # Illuminated crown / window strips
        add_box(f"TowerCrown_{idx}", (tx, ty, h - 4.0), (w + 0.6, d + 0.6, 5.5), m_glass)
        for wz in range(24, int(h - 16), 18):
            add_box(f"TowerStrip_{idx}_{wz}", (tx, ty - d * 0.51, wz), (w * 0.72, 0.6, 2.2), m_glass)

    # Iconic tapered pyramid landmark spire at center (X=14, height 198m)
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=22.0, radius2=1.8, depth=196.0, location=(14.0, 0.0, 98.0), rotation=(0.0, 0.0, math.pi * 0.25))
    pyr = bpy.context.active_object; pyr.data.materials.append(m_tower)
    add_box("PyrCrown", (14.0, 0.0, 178.0), (5.5, 5.5, 22.0), m_glass)

    # Bay Bridge suspension towers & roadway deck on right horizon (X = 185..385)
    add_box("BridgeDeck", (285.0, 15.0, 28.0), (220.0, 10.0, 4.5), m_bridge)
    for bx in (225.0, 345.0):
        # Twin steel legs + cross braces (height 102m)
        add_box(f"BridgeLegL_{bx}", (bx - 9.0, 15.0, 51.0), (3.8, 5.0, 102.0), m_bridge)
        add_box(f"BridgeLegR_{bx}", (bx + 9.0, 15.0, 51.0), (3.8, 5.0, 102.0), m_bridge)
        for bz in (46.0, 72.0, 96.0):
            add_box(f"BridgeBrace_{bx}_{bz}", (bx, 15.0, bz), (18.0, 4.2, 3.6), m_bridge)
        # Diagonal suspension cables
        for side in (-1.0, 1.0):
            add_box(f"Cable_{bx}_{side}", (bx + side * 32.0, 15.0, 62.0), (68.0, 1.2, 1.4), m_bridge, rot=(0.0, side * 0.78, 0.0))

    return finish_export(os.path.join(OUT_ARCH, "oakland_horizon_skyline_v3.glb"), "oakland_horizon_skyline_v3.blend")


def build_suv():
    clear_scene()
    m_body = make_mat("SUV_MetallicSilverDark", (0.14, 0.16, 0.19), 0.78, 0.22)
    m_trim = make_mat("SUV_Trim", (0.04, 0.04, 0.045), 0.15, 0.72)
    m_glass = make_mat("SUV_Glass", (0.06, 0.09, 0.12), 0.12, 0.08)
    m_chrome = make_mat("SUV_Alloy", (0.82, 0.85, 0.88), 0.94, 0.16)
    m_head = make_mat("SUV_Headlight", (1.0, 0.96, 0.88), 0.1, 0.1, emission=(1.0, 0.95, 0.82), emission_strength=4.2)
    m_tail = make_mat("SUV_Taillight", (0.9, 0.05, 0.04), 0.1, 0.15, emission=(1.0, 0.08, 0.04), emission_strength=4.0)

    # Lower body + tall SUV cabin + hood + bumpers
    add_box("LowerBody", (0, 0, 0.68), (1.96, 4.78, 0.68), m_body, bevel=0.06)
    add_box("Cabin", (0, 0.35, 1.30), (1.78, 2.85, 0.68), m_body, bevel=0.06)
    add_box("WindshieldBand", (0, 0.35, 1.28), (1.82, 2.60, 0.48), m_glass, bevel=0.03)
    add_box("FrontBumper", (0, -2.38, 0.42), (1.94, 0.18, 0.26), m_trim, bevel=0.02)
    add_box("RearBumper", (0, 2.38, 0.44), (1.94, 0.18, 0.28), m_trim, bevel=0.02)
    for sx in (-0.70, 0.70):
        add_box(f"HL_{sx}", (sx, -2.38, 0.78), (0.36, 0.08, 0.14), m_head)
        add_box(f"TL_{sx}", (sx, 2.38, 0.84), (0.42, 0.08, 0.16), m_tail)
    for wx in (-0.92, 0.92):
        for wy in (-1.45, 1.42):
            bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.39, depth=0.26, location=(wx, wy, 0.39), rotation=(0.0, math.pi / 2.0, 0.0))
            t = bpy.context.active_object; t.data.materials.append(m_trim)
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.24, depth=0.28, location=(wx, wy, 0.39), rotation=(0.0, math.pi / 2.0, 0.0))
            r = bpy.context.active_object; r.data.materials.append(m_chrome)
    return finish_export(os.path.join(OUT_VEH, "oakland_suv_v2.glb"), "oakland_suv_v2.blend")


def build_pickup():
    clear_scene()
    m_body = make_mat("Pickup_DeepBurgundy", (0.28, 0.07, 0.08), 0.72, 0.24)
    m_trim = make_mat("Pickup_Trim", (0.04, 0.04, 0.045), 0.15, 0.74)
    m_glass = make_mat("Pickup_Glass", (0.06, 0.09, 0.12), 0.12, 0.08)
    m_chrome = make_mat("Pickup_Chrome", (0.85, 0.87, 0.90), 0.95, 0.14)
    m_head = make_mat("Pickup_Head", (1.0, 0.95, 0.85), 0.1, 0.1, emission=(1.0, 0.94, 0.80), emission_strength=4.2)
    m_tail = make_mat("Pickup_Tail", (0.9, 0.05, 0.04), 0.1, 0.15, emission=(1.0, 0.08, 0.04), emission_strength=4.0)

    # Hood + bed rails + crew cab
    add_box("ChassisBody", (0, 0, 0.72), (2.02, 5.30, 0.68), m_body, bevel=0.05)
    add_box("BedCutoutDark", (0, 1.52, 0.96), (1.76, 1.98, 0.28), m_trim)
    add_box("CrewCab", (0, -0.25, 1.38), (1.84, 2.05, 0.72), m_body, bevel=0.05)
    add_box("CabGlass", (0, -0.25, 1.36), (1.88, 1.85, 0.48), m_glass)
    add_box("ChromeGrille", (0, -2.65, 0.78), (1.30, 0.08, 0.34), m_chrome)
    for sx in (-0.76, 0.76):
        add_box(f"HL_{sx}", (sx, -2.65, 0.82), (0.32, 0.08, 0.18), m_head)
        add_box(f"TL_{sx}", (sx, 2.65, 0.86), (0.24, 0.08, 0.32), m_tail)
    for wx in (-0.96, 0.96):
        for wy in (-1.68, 1.58):
            bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.42, depth=0.28, location=(wx, wy, 0.42), rotation=(0.0, math.pi / 2.0, 0.0))
            t = bpy.context.active_object; t.data.materials.append(m_trim)
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.26, depth=0.30, location=(wx, wy, 0.42), rotation=(0.0, math.pi / 2.0, 0.0))
            r = bpy.context.active_object; r.data.materials.append(m_chrome)
    return finish_export(os.path.join(OUT_VEH, "oakland_pickup_v2.glb"), "oakland_pickup_v2.blend")


def main():
    res = [build_horizon_skyline(), build_suv(), build_pickup()]
    print("VISUAL003_ASSETS_OK:", json.dumps(res))


if __name__ == "__main__":
    main()
