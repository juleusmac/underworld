"""THE UNDERWORLD — Milestone B-2 West Oakland Modular Kits & Upgraded Market Interior
Authoring Tool: Blender 4.5.17 LTS (Headless Python)
Preserves all B-1 assets untouched and produces 3 new production assets (+ .blend + Jolt -colonly):
  1. assets/models/glb/architecture/oakland_mod_craftsman_duplex_v1.glb
     - Authentic 2-story Bay Area Craftsman/Victorian duplex (slate-blue siding, 2-story bay window,
       covered front porch with stone plinths & tapered wood columns, gabled pitched roof, brick chimney)
  2. assets/models/glb/architecture/oakland_mod_storefront_barber_v1.glb
     - Distinctive Barbershop / Laundromat storefront (weathered brick pilasters, barber pole,
       recessed display windows, striped awning, swappable UV signboard `1929 CUTS & FADES` / `ADELINE COIN WASH`)
  3. assets/models/glb/architecture/oakland_mod_interior_market_v2.glb
     - Upgraded Adeline Corner Market interior with UV-mapped stocked grocery shelves, backlit beverage
       cooler doors, wood checkout counter + plexiglass + POS, customer/employee zones, Jolt colliders.
"""
import json
import math
import os
import bpy
import bmesh

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
GLB_DIR = os.path.join(ROOT, "assets", "models", "glb", "architecture")
BLEND_DIR = os.path.join(ROOT, "assets", "blender_sources")
PH_TEX = os.path.join(ROOT, "assets", "third_party", "polyhaven", "textures")
WO_TEX = os.path.join(ROOT, "assets", "textures", "west_oakland")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.78, emit_color=None, emit_strength=0.0, tex_file=None, emit_tex=False):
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
        if tex.image.size[0] > 512 or tex.image.size[1] > 512:
            tex.image.scale(512, 512)
        tex.image.pack()
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if emit_tex and emit_strength > 0.0:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    return m


def add_box(name, size, loc, mat, rot=(0.0, 0.0, 0.0), uv_fit_front=False, uv_scale=0.45):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    bm.to_mesh(mesh)
    bm.free()

    uv_layer = mesh.uv_layers.new(name="UVMap")
    sx, sy, sz = max(size[0], 1e-4), max(size[1], 1e-4), max(size[2], 1e-4)
    for poly in mesh.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if uv_fit_front:
                if abs(n.y) > 0.6:
                    # Flip U on +Y front-facing signs so text reads cleanly left-to-right!
                    u = (0.5 - (co.x / sx)) if n.y > 0.0 else ((co.x / sx) + 0.5)
                    v = (co.z / sz) + 0.5
                    uv_layer.data[li].uv = (u, v)
                elif abs(n.x) > 0.6:
                    u = (co.y / sy) + 0.5
                    v = (co.z / sz) + 0.5
                    uv_layer.data[li].uv = (u, v)
                else:
                    uv_layer.data[li].uv = ((co.x / sx) + 0.5, (co.y / sy) + 0.5)
            else:
                if abs(n.z) > 0.7:
                    uv_layer.data[li].uv = (co.x * uv_scale, co.y * uv_scale)
                elif abs(n.x) > 0.7:
                    uv_layer.data[li].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    uv_layer.data[li].uv = (co.x * uv_scale, co.z * uv_scale)

    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    return obj


def add_cylinder(name, radius, depth, loc, mat, segs=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segs, radius=radius, depth=depth, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.materials.append(mat)
    return obj


def add_gable_prism(name, width, depth, height, loc, mat):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    hw, hd = width * 0.5, depth * 0.5
    v0 = bm.verts.new((-hw, -hd, 0.0))
    v1 = bm.verts.new((hw, -hd, 0.0))
    v2 = bm.verts.new((0.0, -hd, height))
    v3 = bm.verts.new((-hw, hd, 0.0))
    v4 = bm.verts.new((hw, hd, 0.0))
    v5 = bm.verts.new((0.0, hd, height))
    bm.faces.new((v0, v1, v2))
    bm.faces.new((v4, v3, v5))
    bm.faces.new((v0, v3, v5, v2))
    bm.faces.new((v1, v2, v5, v4))
    bm.faces.new((v0, v1, v4, v3))
    bm.to_mesh(mesh)
    bm.free()
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            uv_layer.data[li].uv = (co.x * 0.4, co.z * 0.4)
    obj.location = loc
    obj.data.materials.append(mat)
    return obj


def join_and_export(mesh_objs, col_objs, glb_path, blend_path, name_prefix, extra_separate=None):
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
    if extra_separate:
        for ex in extra_separate:
            ex.data.calc_loop_triangles()
            tris += len(ex.data.loop_triangles)

    os.makedirs(os.path.dirname(blend_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    joined.select_set(True)
    if extra_separate:
        for ex in extra_separate:
            ex.select_set(True)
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


def build_craftsman_duplex():
    """Authentic 2-story West Oakland Craftsman/Victorian Duplex (+Y = front in Blender -> -Z in Godot)."""
    clear_scene()
    m_siding = make_mat("UW_CraftsmanSlate", (0.58, 0.65, 0.72), 0.0, 0.84, tex_file=os.path.join(PH_TEX, "slate_siding_albedo.jpg"))
    m_trim = make_mat("UW_CraftsmanCreamTrim", (0.82, 0.79, 0.73), 0.0, 0.78)
    m_plinth = make_mat("UW_ConcreteFoundation", (0.48, 0.47, 0.45), 0.0, 0.88, tex_file=os.path.join(PH_TEX, "concrete_panel_albedo.jpg"))
    m_roof = make_mat("UW_ShingleRoof", (0.20, 0.21, 0.23), 0.05, 0.86)
    m_brick = make_mat("UW_ChimneyBrick", (0.64, 0.34, 0.26), 0.0, 0.88, tex_file=os.path.join(PH_TEX, "red_brick_albedo.jpg"))
    m_door = make_mat("UW_OakFrontDoor", (0.28, 0.16, 0.10), 0.05, 0.58)
    m_win = make_mat("UW_WarmResGlass", (0.75, 0.68, 0.56), 0.15, 0.12, emit_color=(1.0, 0.84, 0.56), emit_strength=0.65)
    m_sconce = make_mat("UW_PorchLantern", (1.0, 0.88, 0.64), 0.0, 0.20, emit_color=(1.0, 0.82, 0.48), emit_strength=1.8)

    parts = []
    # Concrete raised foundation plinth (0.85m) + 2-story main residential box (8.8m wide x 7.2m deep)
    parts.append(add_box("FoundationPlinth", (8.9, 7.3, 0.85), (0.0, 0.0, 0.425), m_plinth))
    parts.append(add_box("MainHouseBody", (8.8, 7.2, 6.2), (0.0, 0.0, 3.95), m_siding))
    # Corner trim boards & horizontal belt course between 1st and 2nd floor
    for cx in (-4.42, 4.42):
        for cy in (-3.62, 3.62):
            parts.append(add_box("CornerTrim", (0.18, 0.18, 6.25), (cx, cy, 3.95), m_trim))
    parts.append(add_box("BeltCourse", (8.96, 7.36, 0.22), (0.0, 0.0, 3.92), m_trim))

    # Projecting 2-story Bay Window on Left Front (+Y face)
    parts.append(add_box("BayWindowCore", (3.2, 0.95, 5.9), (-2.1, 4.02, 3.88), m_siding))
    parts.append(add_box("BayRoofCap", (3.5, 1.25, 0.22), (-2.1, 4.10, 6.92), m_roof))
    parts.append(add_box("BayBelt", (3.34, 1.08, 0.18), (-2.1, 4.05, 3.92), m_trim))
    for wz in (2.35, 5.35):
        for bx in (-2.95, -2.10, -1.25):
            parts.append(add_box("BayWinFrame", (0.74, 0.16, 1.48), (bx, 4.52, wz), m_trim))
            parts.append(add_box("BayWinGlass", (0.58, 0.10, 1.32), (bx, 4.56, wz), m_win))

    # Covered Craftsman Front Porch on Right Front (+Y face)
    parts.append(add_box("PorchDeck", (4.1, 2.3, 0.85), (2.25, 4.75, 0.425), m_plinth))
    # Concrete front steps descending to sidewalk
    for si in range(3):
        parts.append(add_box("PorchStep", (1.8, 0.34, 0.22), (2.25, 6.06 + si * 0.32, 0.64 - si * 0.22), m_plinth))
    # Porch roof + tapered Craftsman wood columns resting on concrete plinths
    parts.append(add_box("PorchRoof", (4.4, 2.6, 0.24), (2.25, 4.82, 3.85), m_roof))
    parts.append(add_box("PorchFascia", (4.35, 2.55, 0.26), (2.25, 4.82, 3.68), m_trim))
    for px in (0.45, 4.05):
        parts.append(add_box("ColPlinth", (0.42, 0.42, 1.05), (px, 5.68, 1.35), m_plinth))
        parts.append(add_box("ColShaft", (0.22, 0.22, 1.85), (px, 5.68, 2.75), m_trim))
    # Porch wood railings
    parts.append(add_box("PorchRail_L", (0.85, 0.10, 0.10), (0.92, 5.68, 1.72), m_trim))
    parts.append(add_box("PorchRail_R", (0.85, 0.10, 0.10), (3.58, 5.68, 1.72), m_trim))
    parts.append(add_box("PorchRail_Side", (0.10, 2.0, 0.10), (4.05, 4.65, 1.72), m_trim))

    # Duplex Entry Doors (Ground & Upper Stair Door) + Porch Sconce Lantern
    parts.append(add_box("EntryDoorFrame", (1.28, 0.18, 2.28), (2.10, 3.62, 1.98), m_trim))
    parts.append(add_box("EntryDoor", (1.06, 0.12, 2.14), (2.10, 3.64, 1.94), m_door))
    parts.append(add_box("EntryDoorWin", (0.66, 0.14, 0.72), (2.10, 3.66, 2.42), m_win))
    parts.append(add_box("PorchLantern", (0.18, 0.18, 0.28), (3.05, 3.74, 2.65), m_sconce))
    # Second-floor window above porch
    parts.append(add_box("UpperWinFrame", (1.56, 0.18, 1.56), (2.25, 3.64, 5.35), m_trim))
    parts.append(add_box("UpperWinGlass", (1.36, 0.10, 1.38), (2.25, 3.68, 5.35), m_win))

    # Overhanging Gabled Pitched Roof + Exposed Front Fascia + Brick Chimney
    parts.append(add_gable_prism("MainGable", 9.6, 8.0, 2.15, (0.0, 0.0, 7.05), m_roof))
    parts.append(add_box("GableVent", (0.95, 0.16, 0.65), (0.0, 4.02, 7.95), m_trim))
    parts.append(add_box("BrickChimney", (0.78, 0.78, 2.4), (-3.2, -1.6, 8.2), m_brick))

    col = add_box("oakland_mod_craftsman_duplex_v1-colonly", (9.0, 8.2, 8.5), (0.0, 0.4, 4.25), m_plinth)
    return join_and_export(
        parts, [col],
        os.path.join(GLB_DIR, "oakland_mod_craftsman_duplex_v1.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_craftsman_duplex_v1.blend"),
        "oakland_mod_craftsman_duplex_v1",
    )


def build_barber_laundromat_storefront():
    """8.0m x 3.8m Barbershop / Laundromat Storefront with Barber Pole & Swappable Signboard Slot."""
    clear_scene()
    m_brick = make_mat("UW_BarberBrick", (0.68, 0.40, 0.32), 0.0, 0.88, tex_file=os.path.join(PH_TEX, "red_brick_albedo.jpg"))
    m_tile = make_mat("UW_BulkheadTile", (0.14, 0.18, 0.22), 0.15, 0.40)
    m_trim = make_mat("UW_StoreTrimBronze", (0.16, 0.14, 0.12), 0.50, 0.44)
    m_awn_a = make_mat("UW_AwningNavy", (0.12, 0.18, 0.28), 0.0, 0.84)
    m_awn_b = make_mat("UW_AwningCream", (0.78, 0.75, 0.68), 0.0, 0.84)
    m_glass = make_mat("UW_BarberGlassWarm", (0.92, 0.82, 0.64), 0.15, 0.12, emit_color=(1.0, 0.82, 0.52), emit_strength=0.90)
    m_sign = make_mat("UW_BarberSignFace", (1.0, 1.0, 1.0), 0.05, 0.30, emit_color=(1.0, 1.0, 1.0), emit_strength=1.15, tex_file=os.path.join(WO_TEX, "sign_1929_cuts_barber_b2.png"), emit_tex=True)
    m_pole_red = make_mat("UW_BarberPoleRed", (0.78, 0.12, 0.14), 0.1, 0.28, emit_color=(0.85, 0.15, 0.15), emit_strength=0.45)
    m_pole_blue = make_mat("UW_BarberPoleBlue", (0.14, 0.28, 0.68), 0.1, 0.28, emit_color=(0.15, 0.35, 0.85), emit_strength=0.45)
    m_chrome = make_mat("UW_PoleChrome", (0.78, 0.80, 0.84), 0.85, 0.18)

    parts = []
    # Brick pilasters & upper fascia header
    parts.append(add_box("Pilaster_L", (0.68, 0.56, 3.8), (-3.66, 0.0, 1.9), m_brick))
    parts.append(add_box("Pilaster_R", (0.68, 0.56, 3.8), (3.66, 0.0, 1.9), m_brick))
    parts.append(add_box("Pilaster_Mid", (0.42, 0.52, 3.8), (-1.45, 0.0, 1.9), m_brick))
    parts.append(add_box("FasciaBeam", (8.0, 0.58, 0.86), (0.0, 0.02, 3.37), m_brick))
    parts.append(add_box("DatumCap", (8.18, 0.74, 0.16), (0.0, 0.10, 3.74), m_trim))

    # Tiled lower bulkhead under wide display window (right bay)
    parts.append(add_box("BulkheadTile", (4.65, 0.44, 0.82), (1.05, -0.04, 0.41), m_tile))
    parts.append(add_box("DisplayWindowGlass", (4.50, 0.10, 2.12), (1.05, -0.18, 1.88), m_glass))
    for mx in (-0.45, 1.05, 2.55):
        parts.append(add_box("WinMullion", (0.08, 0.18, 2.16), (mx, -0.14, 1.88), m_trim))
    parts.append(add_box("WindowDisplayLedge", (4.55, 0.38, 0.10), (1.05, -0.26, 0.86), m_trim))

    # Recessed Entry Doorway (left bay — interior-ready open frame!)
    parts.append(add_box("DoorFrame_L", (0.14, 0.34, 2.95), (-3.22, -0.10, 1.48), m_trim))
    parts.append(add_box("DoorFrame_R", (0.14, 0.34, 2.95), (-1.72, -0.10, 1.48), m_trim))
    parts.append(add_box("EntryDoorGlass", (1.32, 0.08, 2.22), (-2.47, -0.24, 1.12), m_glass))
    parts.append(add_box("EntryTransom", (1.38, 0.10, 0.54), (-2.47, -0.20, 2.64), m_glass))

    # Striped Navy & Cream Canvas Awning
    for si in range(7):
        ax = -3.0 + si * 1.0
        amat = m_awn_a if (si % 2 == 0) else m_awn_b
        parts.append(add_box("AwningStripe", (0.99, 1.20, 0.10), (ax, 0.74, 2.94), amat, rot=(math.radians(18.0), 0.0, 0.0)))
        parts.append(add_box("AwningVal", (0.99, 0.06, 0.24), (ax, 1.30, 2.66), amat))

    # Classic Mounted Barber Pole beside entry door
    parts.append(add_cylinder("BarberPoleCapTop", 0.11, 0.10, (-1.45, 0.38, 2.18), m_chrome))
    parts.append(add_cylinder("BarberPoleCapBot", 0.11, 0.10, (-1.45, 0.38, 1.32), m_chrome))
    parts.append(add_cylinder("BarberPoleRed", 0.085, 0.42, (-1.45, 0.38, 1.94), m_pole_red))
    parts.append(add_cylinder("BarberPoleBlue", 0.085, 0.42, (-1.45, 0.38, 1.56), m_pole_blue))

    # Swappable Signboard Mesh kept as SEPARATE child node (`SwappableSignFace`) so Godot can swap Barber <-> Laundromat!
    parts.append(add_box("SignFrame", (5.55, 0.18, 0.64), (0.2, 0.34, 3.36), m_trim))
    sign_face = add_box("SwappableSignFace", (5.32, 0.06, 0.50), (0.2, 0.44, 3.36), m_sign, uv_fit_front=True)

    col = add_box("oakland_mod_storefront_barber_v1-colonly", (8.0, 0.60, 3.8), (0.0, 0.0, 1.9), m_trim)
    return join_and_export(
        parts, [col],
        os.path.join(GLB_DIR, "oakland_mod_storefront_barber_v1.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_storefront_barber_v1.blend"),
        "oakland_mod_storefront_barber_v1",
        extra_separate=[sign_face],
    )


def build_upgraded_market_interior_v2():
    """Upgraded Adeline Corner Market v2 with stocked product textures, drink coolers, checkout & customer/employee space."""
    clear_scene()
    m_floor = make_mat("UW_MarketTerrazzo", (0.52, 0.50, 0.47), 0.05, 0.38, tex_file=os.path.join(PH_TEX, "concrete_panel_albedo.jpg"))
    m_wall = make_mat("UW_MarketWallWarm", (0.74, 0.70, 0.62), 0.0, 0.84)
    m_wainscot = make_mat("UW_MarketWainscot", (0.20, 0.30, 0.25), 0.05, 0.72)
    m_wood = make_mat("UW_CheckoutWood", (0.30, 0.19, 0.12), 0.05, 0.52)
    m_metal = make_mat("UW_ShelfSteel", (0.22, 0.24, 0.27), 0.45, 0.48)
    m_shelves = make_mat("UW_StockedShelves", (1.0, 1.0, 1.0), 0.0, 0.68, tex_file=os.path.join(WO_TEX, "market_shelves_stocked_b2.png"))
    m_cooler = make_mat("UW_DrinkCoolerGlass", (1.0, 1.0, 1.0), 0.10, 0.18, emit_color=(0.90, 0.96, 1.0), emit_strength=0.95, tex_file=os.path.join(WO_TEX, "market_cooler_drinks_b2.png"), emit_tex=True)
    m_sign_in = make_mat("UW_MarketInSign", (1.0, 1.0, 1.0), 0.05, 0.35, emit_color=(1.0, 1.0, 1.0), emit_strength=0.85, tex_file=os.path.join(WO_TEX, "sign_adeline_corner_market_b2.png"), emit_tex=True)
    m_light = make_mat("UW_CeilingLED", (1.0, 0.94, 0.82), 0.0, 0.20, emit_color=(1.0, 0.92, 0.78), emit_strength=2.2)

    parts = []
    # Floor, ceiling, back/left/right walls + dark-green lower wainscoting band for authentic neighborhood store look
    parts.append(add_box("Floor", (8.0, 6.0, 0.12), (0.0, 0.0, -0.06), m_floor))
    parts.append(add_box("Ceiling", (8.0, 6.0, 0.14), (0.0, 0.0, 3.27), m_wall))
    parts.append(add_box("BackWall", (8.0, 0.24, 3.2), (0.0, -2.88, 1.6), m_wall))
    parts.append(add_box("LeftWall", (0.24, 6.0, 3.2), (-3.88, 0.0, 1.6), m_wall))
    parts.append(add_box("RightWall", (0.24, 6.0, 3.2), (3.88, 0.0, 1.6), m_wall))
    parts.append(add_box("Wainscot_L", (0.28, 5.8, 1.05), (-3.84, 0.0, 0.525), m_wainscot))
    parts.append(add_box("Wainscot_R", (0.28, 5.8, 1.05), (3.84, 0.0, 0.525), m_wainscot))

    # Ceiling lights + interior branding banner above coolers
    for lx in (-2.0, 2.0):
        parts.append(add_box("CeilingTube", (2.4, 0.28, 0.06), (lx, 0.0, 3.16), m_light))
    parts.append(add_box("InteriorBrandSign", (3.6, 0.08, 0.62), (-0.6, -2.68, 2.66), m_sign_in, uv_fit_front=True))

    # Checkout Counter + Employee Back-Counter Space (right side) + Customer Queue Lane (center)
    parts.append(add_box("CheckoutCounterMain", (2.4, 0.78, 0.98), (2.25, 1.10, 0.49), m_wood))
    parts.append(add_box("CheckoutTopLip", (2.48, 0.86, 0.06), (2.25, 1.10, 1.00), m_metal))
    parts.append(add_box("CheckoutReturn", (0.72, 1.85, 0.98), (1.35, 0.15, 0.49), m_wood))
    parts.append(add_box("POS_Register", (0.42, 0.30, 0.36), (2.35, 1.08, 1.20), m_metal))
    # Impulse snack rack on front of counter
    parts.append(add_box("ImpulseRack", (1.20, 0.22, 0.72), (2.35, 1.56, 0.38), m_shelves, uv_fit_front=True))

    # 3-Door Backlit Refrigerated Beverage Cooler Wall along back wall
    parts.append(add_box("CoolerChassis", (5.4, 0.68, 2.25), (-0.6, -2.42, 1.12), m_metal))
    for cx in (-2.30, -0.60, 1.10):
        parts.append(add_box("CoolerDoor", (1.48, 0.08, 1.88), (cx, -2.06, 1.16), m_cooler, uv_fit_front=True))

    # 2 Double-Sided Stocked Grocery Shelving Gondolas (with clear customer walkways!)
    for ax in (-2.25, -0.35):
        parts.append(add_box("GondolaCore", (0.58, 2.75, 1.56), (ax, 0.15, 0.78), m_shelves, uv_fit_front=True))
        parts.append(add_box("GondolaCapTop", (0.64, 2.82, 0.06), (ax, 0.15, 1.58), m_metal))
        # End-cap display facing front entry
        parts.append(add_box("EndCapDisplay", (0.56, 0.32, 1.38), (ax, 1.66, 0.69), m_shelves, uv_fit_front=True))

    cols = [
        add_box("MarketV2_BackWall-colonly", (8.0, 0.30, 3.2), (0.0, -2.88, 1.6), m_metal),
        add_box("MarketV2_LeftWall-colonly", (0.30, 6.0, 3.2), (-3.88, 0.0, 1.6), m_metal),
        add_box("MarketV2_RightWall-colonly", (0.30, 6.0, 3.2), (3.88, 0.0, 1.6), m_metal),
        add_box("MarketV2_Counter-colonly", (2.4, 0.82, 1.0), (2.25, 1.10, 0.5), m_metal),
    ]
    return join_and_export(
        parts, cols,
        os.path.join(GLB_DIR, "oakland_mod_interior_market_v2.glb"),
        os.path.join(BLEND_DIR, "oakland_mod_interior_market_v2.blend"),
        "oakland_mod_interior_market_v2",
    )


def main():
    os.makedirs(GLB_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)
    res = [
        build_craftsman_duplex(),
        build_barber_laundromat_storefront(),
        build_upgraded_market_interior_v2(),
    ]
    print("MODULAR_KIT_B2_OK:", json.dumps(res))


if __name__ == "__main__":
    main()
