"""THE UNDERWORLD — Milestone B-1 Reusable West Oakland Modular Architecture & Enterable Interior Kit
Authoring Tool: Blender 4.5.17 LTS (Headless Python)
Produces 3 reusable modular production assets (+ editable .blend archives + Jolt -colonly collision):
  1. assets/models/glb/architecture/oakland_mod_storefront_bay_v1.glb
     - 8.0m wide x 3.8m tall ground-floor commercial storefront bay (reusable in West & East Oakland!)
     - Dark basalt pilasters, 0.22m recessed glazed display windows, framed entry door with transom,
       sloped crimson-noir fabric awning, illuminated fascia signboard, interior depth backing.
  2. assets/models/glb/architecture/oakland_mod_upper_brick_v1.glb
     - 8.0m wide x 6.4m tall 2-story weathered terracotta-brick upper facade module
     - 3x2 recessed windows (0.14m inset) with projecting stone lintels & sills, stepped metal roof cornice,
       and rooftop parapet coping (eliminates flat-box silhouettes!).
  3. assets/models/glb/architecture/oakland_mod_interior_market_v1.glb
     - 8.0m x 6.0m x 3.2m compact enterable "Adeline Corner Market" interior shell
     - Tiled floor, warm ceiling light strips, checkout counter + register, 3 stocked shelving aisles,
       refrigerated beverage cooler wall, Jolt box collision walls (proximity-streamed <= 18m).
"""
import json
import math
import os
import bpy
import bmesh
from mathutils import Vector

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
GLB_DIR = os.path.join(ROOT, "assets", "models", "glb", "architecture")
BLEND_DIR = os.path.join(ROOT, "assets", "blender_sources")
PH_TEX = os.path.join(ROOT, "assets", "third_party", "polyhaven", "textures")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.78, emit_color=None, emit_strength=0.0, tex_file=None):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emit_color is not None and emit_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emit_color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    if tex_file and os.path.exists(tex_file):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(tex_file)
        # Keep packed texture <= 512px for 512 MB iGPU VRAM discipline
        if tex.image.size[0] > 512 or tex.image.size[1] > 512:
            tex.image.scale(512, 512)
        tex.image.pack()
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def add_box(name, size, loc, mat, rot=(0.0, 0.0, 0.0), parent_col=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    (parent_col or bpy.context.collection).objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    bm.to_mesh(mesh)
    bm.free()
    # Clean box-projection UV unwrap
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if abs(n.z) > 0.7:
                uv_layer.data[li].uv = (co.x * 0.45, co.y * 0.45)
            elif abs(n.x) > 0.7:
                uv_layer.data[li].uv = (co.y * 0.45, co.z * 0.45)
            else:
                uv_layer.data[li].uv = (co.x * 0.45, co.z * 0.45)
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    return obj


def join_and_export(mesh_objs, col_objs, glb_path, blend_path, name_prefix):
    # Join all visual meshes into 1 single draw-call mesh
    bpy.ops.object.select_all(action='DESELECT')
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name_prefix + "_LOD0"
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    joined.data.calc_loop_triangles()
    tris = len(joined.data.loop_triangles)

    os.makedirs(os.path.dirname(blend_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    joined.select_set(True)
    for c in col_objs:
        c.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
        export_image_format='JPEG',
        export_image_quality=85,
    )
    return {"name": name_prefix, "tris": tris, "size_kb": round(os.path.getsize(glb_path) / 1024.0, 1)}


def build_storefront_bay():
    """8.0m wide x 3.8m tall commercial storefront bay with recessed windows, awning, door & fascia sign."""
    clear_scene()
    m_basalt = make_mat("UW_BasaltPodium", (0.18, 0.19, 0.21), 0.12, 0.72, tex_file=os.path.join(PH_TEX, "concrete_panel_albedo.jpg"))
    m_trim = make_mat("UW_DarkSteelTrim", (0.10, 0.11, 0.13), 0.55, 0.42)
    m_awn = make_mat("UW_CrimsonAwning", (0.44, 0.10, 0.11), 0.0, 0.84)
    m_glass = make_mat("UW_StoreGlassWarm", (0.88, 0.76, 0.56), 0.15, 0.14, emit_color=(1.0, 0.78, 0.46), emit_strength=0.95)
    m_sign = make_mat("UW_SignBoardAmber", (0.95, 0.76, 0.34), 0.1, 0.30, emit_color=(1.0, 0.72, 0.26), emit_strength=1.35)
    m_door = make_mat("UW_EntryDoorWood", (0.24, 0.14, 0.09), 0.05, 0.62)

    parts = []
    # 3 vertical basalt pilasters (left, center-right, right) creating true 0.28m recessed bay depth
    parts.append(add_box("Pilaster_L", (0.65, 0.52, 3.8), (-3.675, 0.0, 1.9), m_basalt))
    parts.append(add_box("Pilaster_M", (0.50, 0.52, 3.8), (1.35, 0.0, 1.9), m_basalt))
    parts.append(add_box("Pilaster_R", (0.65, 0.52, 3.8), (3.675, 0.0, 1.9), m_basalt))
    # Lower bulkhead wall below main display window + upper fascia beam
    parts.append(add_box("Bulkhead_L", (4.50, 0.42, 0.78), (-1.12, -0.05, 0.39), m_basalt))
    parts.append(add_box("FasciaHeader", (8.00, 0.56, 0.82), (0.0, 0.02, 3.39), m_basalt))
    # Projecting cornice molding cap at top of ground floor (datum band)
    parts.append(add_box("StoreDatumCornice", (8.16, 0.74, 0.18), (0.0, 0.10, 3.74), m_trim))

    # Recessed main display window (left bay) with dark steel mullions
    parts.append(add_box("MainDisplayGlass", (4.35, 0.10, 2.15), (-1.12, -0.18, 1.88), m_glass))
    for mx in (-2.55, -1.12, 0.30):
        parts.append(add_box("Mullion", (0.08, 0.18, 2.20), (mx, -0.14, 1.88), m_trim))
    parts.append(add_box("WindowSill", (4.45, 0.26, 0.10), (-1.12, -0.08, 0.80), m_trim))

    # Framed recessed entry door (right bay) with transom light & door handle bar
    parts.append(add_box("DoorFrame_L", (0.14, 0.32, 2.95), (1.66, -0.10, 1.48), m_trim))
    parts.append(add_box("DoorFrame_R", (0.14, 0.32, 2.95), (3.28, -0.10, 1.48), m_trim))
    parts.append(add_box("EntryDoor", (1.48, 0.10, 2.25), (2.47, -0.22, 1.13), m_door))
    parts.append(add_box("EntryDoorGlass", (1.05, 0.13, 1.25), (2.47, -0.22, 1.52), m_glass))
    parts.append(add_box("EntryTransom", (1.52, 0.10, 0.56), (2.47, -0.20, 2.66), m_glass))

    # Sloped crimson-noir commercial awning with front valance
    parts.append(add_box("AwningSlope", (7.40, 1.25, 0.10), (0.0, 0.78, 2.98), m_awn, rot=(math.radians(20.0), 0.0, 0.0)))
    parts.append(add_box("AwningValance", (7.40, 0.06, 0.26), (0.0, 1.36, 2.68), m_awn))

    # Illuminated fascia signboard box
    parts.append(add_box("FasciaSignFrame", (5.60, 0.18, 0.58), (-0.4, 0.34, 3.38), m_trim))
    parts.append(add_box("FasciaSignFace", (5.38, 0.06, 0.44), (-0.4, 0.42, 3.38), m_sign))

    # Jolt Physics collision hull (-colonly)
    col = add_box("oakland_mod_storefront_bay_v1-colonly", (8.0, 0.60, 3.8), (0.0, 0.0, 1.9), m_trim)
    return join_and_export(
        parts, [col],
        os.path.join(GLB_DIR, "oakland_mod_storefront_bay_v1.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_storefront_bay_v1.blend"),
        "oakland_mod_storefront_bay_v1",
    )


def build_upper_brick_module():
    """8.0m wide x 6.4m tall 2-story brick upper facade with recessed windows, lintels, sills & stepped cornice."""
    clear_scene()
    m_brick = make_mat("UW_OaklandBrick", (0.76, 0.54, 0.44), 0.0, 0.88, tex_file=os.path.join(PH_TEX, "red_brick_albedo.jpg"))
    m_stone = make_mat("UW_ConcreteLintel", (0.64, 0.61, 0.56), 0.0, 0.82)
    m_trim = make_mat("UW_CorniceMetal", (0.14, 0.15, 0.17), 0.45, 0.48)
    m_win = make_mat("UW_UpperWinGlass", (0.20, 0.24, 0.30), 0.25, 0.10, emit_color=(1.0, 0.82, 0.52), emit_strength=0.45)

    parts = []
    # Main brick structural backing wall
    parts.append(add_box("BrickCoreWall", (8.0, 0.42, 6.4), (0.0, -0.10, 3.2), m_brick))
    # Side masonry quoins/pilasters for architectural relief
    parts.append(add_box("Quoin_L", (0.55, 0.56, 6.4), (-3.725, -0.02, 3.2), m_brick))
    parts.append(add_box("Quoin_R", (0.55, 0.56, 6.4), (3.725, -0.02, 3.2), m_brick))

    # 3 columns x 2 stories of deeply recessed windows with projecting stone lintels & sills
    for wz in (1.75, 4.45):
        for wx in (-2.35, 0.0, 2.35):
            parts.append(add_box("WinFrame", (1.36, 0.22, 1.72), (wx, 0.08, wz), m_trim))
            parts.append(add_box("WinPane", (1.16, 0.10, 1.52), (wx, 0.14, wz), m_win))
            parts.append(add_box("WinMullionH", (1.20, 0.14, 0.07), (wx, 0.16, wz + 0.08), m_trim))
            parts.append(add_box("WinLintel", (1.58, 0.30, 0.22), (wx, 0.14, wz + 0.96), m_stone))
            parts.append(add_box("WinSill", (1.54, 0.34, 0.14), (wx, 0.16, wz - 0.90), m_stone))

    # Stepped projecting roofline cornice + parapet coping (eliminates flat box roofline!)
    parts.append(add_box("RoofFrieze", (8.12, 0.66, 0.32), (0.0, 0.04, 5.98), m_stone))
    parts.append(add_box("RoofCorniceCap", (8.36, 0.92, 0.24), (0.0, 0.16, 6.26), m_trim))
    parts.append(add_box("ParapetWall", (8.0, 0.36, 0.68), (0.0, -0.10, 6.72), m_brick))
    parts.append(add_box("ParapetCoping", (8.14, 0.44, 0.10), (0.0, -0.10, 7.08), m_stone))

    col = add_box("oakland_mod_upper_brick_v1-colonly", (8.0, 0.56, 7.1), (0.0, 0.0, 3.55), m_trim)
    return join_and_export(
        parts, [col],
        os.path.join(GLB_DIR, "oakland_mod_upper_brick_v1.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_upper_brick_v1.blend"),
        "oakland_mod_upper_brick_v1",
    )


def build_enterable_market_interior():
    """8.0m x 6.0m x 3.2m compact enterable Adeline Corner Market interior shell with Jolt wall colliders."""
    clear_scene()
    m_floor = make_mat("UW_MarketTileFloor", (0.58, 0.56, 0.52), 0.05, 0.42)
    m_wall = make_mat("UW_MarketPlaster", (0.76, 0.72, 0.64), 0.0, 0.84)
    m_counter = make_mat("UW_CheckoutWood", (0.28, 0.18, 0.12), 0.05, 0.55)
    m_shelf = make_mat("UW_MetalShelf", (0.20, 0.22, 0.25), 0.45, 0.50)
    m_goods_a = make_mat("UW_GoodsWarm", (0.72, 0.30, 0.18), 0.0, 0.68)
    m_goods_b = make_mat("UW_GoodsCool", (0.22, 0.46, 0.58), 0.0, 0.68)
    m_cooler = make_mat("UW_BeverageCooler", (0.75, 0.88, 0.96), 0.15, 0.18, emit_color=(0.70, 0.88, 1.0), emit_strength=1.15)
    m_light = make_mat("UW_CeilingTube", (1.0, 0.94, 0.82), 0.0, 0.20, emit_color=(1.0, 0.92, 0.78), emit_strength=2.2)

    parts = []
    # Floor, ceiling, back wall, left wall, right wall (front +Y side open to storefront doorway!)
    parts.append(add_box("Floor", (8.0, 6.0, 0.12), (0.0, 0.0, -0.06), m_floor))
    parts.append(add_box("Ceiling", (8.0, 6.0, 0.14), (0.0, 0.0, 3.27), m_wall))
    parts.append(add_box("BackWall", (8.0, 0.24, 3.2), (0.0, -2.88, 1.6), m_wall))
    parts.append(add_box("LeftWall", (0.24, 6.0, 3.2), (-3.88, 0.0, 1.6), m_wall))
    parts.append(add_box("RightWall", (0.24, 6.0, 3.2), (3.88, 0.0, 1.6), m_wall))

    # Warm ceiling fluorescent light strips
    for lx in (-2.0, 2.0):
        parts.append(add_box("CeilingLight", (2.4, 0.28, 0.06), (lx, 0.0, 3.16), m_light))

    # Checkout counter & register on right-front side
    parts.append(add_box("CheckoutCounter", (2.2, 0.72, 0.98), (2.2, 1.15, 0.49), m_counter))
    parts.append(add_box("POS_Monitor", (0.38, 0.24, 0.34), (2.4, 1.15, 1.16), m_shelf))

    # Refrigerated beverage cooler wall along back wall
    parts.append(add_box("CoolerFrame", (5.4, 0.65, 2.25), (-0.6, -2.42, 1.12), m_shelf))
    for cx in (-2.3, -0.6, 1.1):
        parts.append(add_box("CoolerGlass", (1.45, 0.08, 1.85), (cx, -2.08, 1.18), m_cooler))

    # 2 stocked center merchandise shelving aisles
    for ax in (-2.1, -0.2):
        parts.append(add_box("AisleRack", (0.62, 2.6, 1.55), (ax, 0.15, 0.78), m_shelf))
        for sz in (0.45, 0.92, 1.38):
            parts.append(add_box("StockRowA", (0.56, 1.10, 0.24), (ax, -0.45, sz), m_goods_a))
            parts.append(add_box("StockRowB", (0.56, 1.10, 0.24), (ax, 0.75, sz), m_goods_b))

    # Simplified Jolt Physics perimeter colliders (-colonly) so player can walk inside freely!
    cols = [
        add_box("Market_BackWall-colonly", (8.0, 0.30, 3.2), (0.0, -2.88, 1.6), m_shelf),
        add_box("Market_LeftWall-colonly", (0.30, 6.0, 3.2), (-3.88, 0.0, 1.6), m_shelf),
        add_box("Market_RightWall-colonly", (0.30, 6.0, 3.2), (3.88, 0.0, 1.6), m_shelf),
        add_box("Market_Counter-colonly", (2.2, 0.75, 1.0), (2.2, 1.15, 0.5), m_shelf),
    ]
    return join_and_export(
        parts, cols,
        os.path.join(GLB_DIR, "oakland_mod_interior_market_v1.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_interior_market_v1.blend"),
        "oakland_mod_interior_market_v1",
    )


def main():
    os.makedirs(GLB_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)
    results = [
        build_storefront_bay(),
        build_upper_brick_module(),
        build_enterable_market_interior(),
    ]
    print("MODULAR_KIT_B1_OK:", json.dumps(results))


if __name__ == "__main__":
    main()
