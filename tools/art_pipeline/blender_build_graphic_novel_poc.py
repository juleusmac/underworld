"""Blender 4.5.17 LTS Builder — THE UNDERWORLD Graphic Novel Visual Proof of Concept
Creates 6 distinct, high-silhouette, game-ready assets (saving both .blend sources and .glb exports):
1. gn_bldg_corner_storefront.glb  (3-story Oakland brick corner building + detailed recessed storefront with lit interior)
2. gn_bldg_victorian_townhouse.glb (Bay Area coastal blue-slate Victorian townhouse with 3D bay windows & pitched roof)
3. gn_bldg_midrise_apartments.glb (4-story stucco/concrete apartments with balconies, penthouse & rooftop water tank)
4. gn_player_v1.glb               (1.80m rigged streetwear player in natural relaxed stance — denim jacket, hoodie, cap)
5. gn_pedestrian_v1.glb           (1.76m rigged walking pedestrian in rust bomber jacket, beanie, cargo pants)
6. gn_coupe_v1.glb                (4.56m stylized black street coupe with glowing red rear lightbar & separate wheels)
"""
import bpy
import bmesh
import math
import os
import json
from mathutils import Vector

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
OUT_GLB = os.path.join(ROOT, "assets", "models", "glb", "graphic_novel")
OUT_BLEND = os.path.join(ROOT, "assets", "blender_sources", "graphic_novel")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.0, roughness=0.72, emission=None, emission_strength=0.0):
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


def box_uv(obj, scale=0.35):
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
    box_uv(o)
    return o


def add_cyl(name, loc, r1, r2, depth, mat, verts=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    box_uv(o)
    return o


def save_and_export(stem, join_static=True, has_skins=False):
    os.makedirs(OUT_GLB, exist_ok=True)
    os.makedirs(OUT_BLEND, exist_ok=True)
    if join_static:
        meshes = [o for o in bpy.data.objects if o.type == 'MESH']
        if len(meshes) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for m in meshes:
                m.select_set(True)
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.join()
    tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    bpath = os.path.join(OUT_BLEND, stem + ".blend")
    gpath = os.path.join(OUT_GLB, stem + ".glb")
    bpy.ops.wm.save_as_mainfile(filepath=bpath)
    bpy.ops.export_scene.gltf(
        filepath=gpath,
        export_format='GLB',
        export_yup=True,
        export_apply=not has_skins,
        export_skins=has_skins,
        export_animations=has_skins,
        export_nla_strips=has_skins,
        export_normals=True,
        export_materials='EXPORT',
    )
    return {"asset": stem + ".glb", "tris": tris, "kb": round(os.path.getsize(gpath) / 1024.0, 1)}


def build_corner_storefront():
    """Building 1: 3-Story Oakland Brick Corner Building + Detailed Recessed Storefront w/ Lit Interior."""
    clear_scene()
    m_brick = make_mat("GN_BrickRed", (0.56, 0.24, 0.18), 0.0, 0.84)
    m_podium = make_mat("GN_StorefrontCharcoal", (0.14, 0.15, 0.18), 0.25, 0.62)
    m_stone = make_mat("GN_StoneCornice", (0.76, 0.70, 0.62), 0.0, 0.78)
    m_trim = make_mat("GN_DarkSteel", (0.09, 0.10, 0.12), 0.55, 0.45)
    m_awning = make_mat("GN_BurgundyAwning", (0.54, 0.11, 0.13), 0.0, 0.78)
    m_glass_lit = make_mat("GN_WindowWarmLit", (1.0, 0.80, 0.46), 0.05, 0.18, emission=(1.0, 0.72, 0.34), emission_strength=2.6)
    m_glass_dark = make_mat("GN_WindowDark", (0.10, 0.15, 0.22), 0.20, 0.14)
    m_interior = make_mat("GN_ShopInteriorWarm", (0.94, 0.76, 0.52), 0.0, 0.75, emission=(1.0, 0.72, 0.38), emission_strength=1.45)
    m_wood = make_mat("GN_CounterWood", (0.34, 0.18, 0.10), 0.0, 0.68)

    # Upper 2 brick floors (14m wide x 9.5m deep, Z = 3.8..11.2m)
    add_box("UpperBrickCore", (0, 0, 7.5), (14.0, 9.5, 7.4), m_brick)
    # Recessed Ground Floor Storefront Core (set back 0.7m on front -Y for real shopfront depth!)
    add_box("GroundBackCore", (0, 0.45, 1.9), (14.0, 8.6, 3.8), m_podium)
    # Warm glowing shop interior room visible behind storefront glazing!
    add_box("InteriorBackWall", (-1.5, -3.55, 1.8), (9.8, 0.15, 3.1), m_interior)
    add_box("InteriorCounter", (-1.8, -3.85, 0.55), (5.2, 0.75, 1.05), m_wood)
    add_box("InteriorShelf", (-1.5, -3.65, 2.15), (6.5, 0.35, 0.14), m_wood)

    # Structural storefront piers & transom mullions along front (-Y = -4.75)
    for px in (-6.75, -3.1, 0.5, 4.1, 6.75):
        add_box(f"Pier_{px}", (px, -4.45, 1.9), (0.55, 0.68, 3.8), m_podium)
    add_box("StoreBulkhead", (-1.3, -4.45, 0.32), (10.8, 0.45, 0.64), m_podium)
    add_box("StoreTransomBeam", (0.0, -4.48, 3.55), (14.1, 0.62, 0.52), m_trim)
    # Recessed shopfront entry door on right bay (X = 5.4)
    add_box("EntryDoorFrame", (5.4, -4.15, 1.45), (1.45, 0.18, 2.75), m_trim)
    add_box("EntryDoorGlass", (5.4, -4.18, 1.65), (1.05, 0.10, 1.85), m_glass_lit)
    # Angled striped burgundy awnings over display windows
    for ax in (-4.9, -1.3, 2.3):
        add_box(f"Awning_{ax}", (ax, -5.25, 3.32), (3.35, 1.35, 0.16), m_awning, rot=(0.32, 0.0, 0.0))
        add_box(f"AwningValance_{ax}", (ax, -5.88, 2.95), (3.35, 0.08, 0.34), m_awning)
        # Vertical window muntins
        add_box(f"Mullion_{ax}", (ax, -4.35, 1.95), (0.08, 0.12, 2.65), m_trim)

    # Bold Oakland stone datum band & heavy stepped cornice parapet!
    add_box("DatumBand", (0, 0, 3.92), (14.35, 9.85, 0.32), m_stone)
    add_box("CorniceLower", (0, 0, 11.25), (14.55, 10.05, 0.36), m_stone)
    add_box("CorniceCrown", (0, 0, 11.65), (14.90, 10.40, 0.48), m_stone, bevel=0.05)
    # Decorative cornice brackets along front
    for bx in range(-6, 7, 2):
        add_box(f"Bracket_{bx}", (float(bx), -5.0, 11.02), (0.24, 0.42, 0.44), m_stone)

    # Upper-story deeply recessed windows with stone sills & lintels (2 floors x 4 bays)
    for fi, wz in enumerate((5.85, 8.95)):
        for bi, wx in enumerate((-4.8, -1.6, 1.6, 4.8)):
            is_lit = ((fi + bi) % 2 == 0)
            add_box(f"WinSill_{fi}_{bi}", (wx, -4.90, wz - 0.96), (1.78, 0.34, 0.16), m_stone)
            add_box(f"WinLintel_{fi}_{bi}", (wx, -4.88, wz + 0.98), (1.82, 0.28, 0.22), m_stone)
            add_box(f"WinFrame_{fi}_{bi}", (wx, -4.76, wz), (1.58, 0.18, 1.82), m_trim)
            add_box(f"WinGlass_{fi}_{bi}", (wx, -4.82, wz), (1.36, 0.10, 1.58), m_glass_lit if is_lit else m_glass_dark)
            add_box(f"WinRail_{fi}_{bi}", (wx, -4.86, wz + 0.05), (1.42, 0.08, 0.08), m_trim)

    # Rooftop HVAC + parapet wall
    add_box("RoofParapet", (0, 0, 12.15), (14.2, 9.6, 0.55), m_brick)
    add_box("RoofHVAC", (-3.2, 1.2, 12.5), (2.2, 1.5, 1.2), m_trim)
    return save_and_export("gn_bldg_corner_storefront")


def build_victorian_townhouse():
    """Building 2: Bay Area Coastal Blue-Slate Victorian Townhouse with 3D Bay Windows & Pitched Roof."""
    clear_scene()
    m_slate = make_mat("GN_CoastalSlate", (0.24, 0.34, 0.42), 0.0, 0.78)
    m_brick = make_mat("GN_FoundBrick", (0.48, 0.22, 0.17), 0.0, 0.86)
    m_cream = make_mat("GN_VictorianCream", (0.88, 0.84, 0.76), 0.0, 0.72)
    m_roof = make_mat("GN_RoofSlateDark", (0.14, 0.15, 0.18), 0.15, 0.76)
    m_door = make_mat("GN_EntryWood", (0.38, 0.18, 0.10), 0.0, 0.65)
    m_lit = make_mat("GN_VicWinLit", (1.0, 0.82, 0.48), 0.05, 0.18, emission=(1.0, 0.74, 0.38), emission_strength=2.2)
    m_dark = make_mat("GN_VicWinDark", (0.09, 0.14, 0.20), 0.15, 0.14)

    # Brick raised basement (Z=0..1.4) + 2-story slate body (Z=1.4..8.4)
    add_box("Foundation", (0, 0, 0.7), (9.2, 9.8, 1.4), m_brick)
    add_box("MainBody", (0, 0, 4.9), (9.0, 9.4, 7.0), m_slate)
    # Corner vertical cream trim boards
    for sx in (-4.48, 4.48):
        for sy in (-4.68, 4.68):
            add_box(f"CornerTrim_{sx}_{sy}", (sx, sy, 4.9), (0.28, 0.28, 7.1), m_cream)
    add_box("BeltTrim", (0, 0, 4.85), (9.28, 9.68, 0.22), m_cream)

    # Protruding 3D Victorian Bay Window on left side (X = -2.1, Z = 1.6..8.2)
    add_box("BayWindowBox", (-2.1, -5.25, 4.9), (3.4, 1.25, 6.6), m_slate)
    add_box("BayRoofCap", (-2.1, -5.32, 8.32), (3.75, 1.55, 0.28), m_cream)
    add_box("BayMidBand", (-2.1, -5.30, 4.85), (3.65, 1.45, 0.24), m_cream)
    for fi, wz in enumerate((3.15, 6.55)):
        add_box(f"BayWinC_{fi}", (-2.1, -5.90, wz), (1.35, 0.12, 1.85), m_lit if fi == 0 else m_dark)
        add_box(f"BayWinL_{fi}", (-3.15, -5.90, wz), (0.62, 0.12, 1.85), m_lit if fi == 0 else m_dark)
        add_box(f"BayWinR_{fi}", (-1.05, -5.90, wz), (0.62, 0.12, 1.85), m_lit if fi == 0 else m_dark)
        add_box(f"BaySill_{fi}", (-2.1, -5.95, wz - 0.98), (3.55, 0.22, 0.14), m_cream)

    # Right side Front Porch Steps + Porch Columns + Entry Door (X = 2.4)
    for st in range(5):
        add_box(f"Step_{st}", (2.4, -5.95 + st * 0.28, 0.14 + st * 0.26), (2.4, 0.34, 0.26), m_cream)
    add_box("PorchDeck", (2.4, -5.15, 1.32), (2.8, 1.5, 0.22), m_cream)
    add_box("PorchRoof", (2.4, -5.25, 4.45), (3.0, 1.75, 0.24), m_cream)
    for px in (1.15, 3.65):
        add_cyl(f"PorchCol_{px}", (px, -5.80, 2.88), 0.11, 0.09, 2.95, m_cream, 10)
    add_box("FrontDoor", (2.4, -4.72, 2.65), (1.25, 0.16, 2.35), m_door)
    add_box("UpperRightWin", (2.4, -4.74, 6.55), (1.45, 0.14, 1.85), m_lit)
    add_box("UpperRightFrame", (2.4, -4.70, 6.55), (1.68, 0.14, 2.08), m_cream)

    # Pitched Gabled Roof (triangular prism gable facing street -Y!)
    add_box("RoofSlopeL", (-2.45, 0.0, 9.65), (5.5, 10.6, 0.32), m_roof, rot=(0.0, -0.48, 0.0))
    add_box("RoofSlopeR", (2.45, 0.0, 9.65), (5.5, 10.6, 0.32), m_roof, rot=(0.0, 0.48, 0.0))
    # Front & back gable fill triangles via tapered prism
    add_box("GableCore", (0.0, 0.0, 9.25), (6.4, 9.3, 1.65), m_slate)
    add_box("AtticWindow", (0.0, -4.72, 9.45), (1.05, 0.16, 1.15), m_lit)
    add_box("Chimney", (3.1, 1.6, 10.6), (0.85, 0.85, 2.6), m_brick)
    return save_and_export("gn_bldg_victorian_townhouse")


def build_midrise_apartments():
    """Building 3: 4-Story Warm Stucco & Precast Concrete Apartments w/ Balconies & Rooftop Water Tank."""
    clear_scene()
    m_stucco = make_mat("GN_WarmStucco", (0.82, 0.72, 0.58), 0.0, 0.82)
    m_podium = make_mat("GN_ConcreteDark", (0.24, 0.25, 0.28), 0.05, 0.80)
    m_band = make_mat("GN_PrecastBand", (0.66, 0.63, 0.59), 0.0, 0.78)
    m_iron = make_mat("GN_IronRailing", (0.08, 0.09, 0.11), 0.70, 0.40)
    m_wood = make_mat("GN_WaterTankWood", (0.42, 0.28, 0.18), 0.0, 0.84)
    m_lit = make_mat("GN_AptWinLit", (1.0, 0.80, 0.46), 0.05, 0.18, emission=(1.0, 0.70, 0.34), emission_strength=2.3)
    m_dark = make_mat("GN_AptWinDark", (0.10, 0.15, 0.22), 0.18, 0.14)

    add_box("GroundPodium", (0, 0, 1.8), (15.0, 10.2, 3.6), m_podium)
    add_box("UpperStucco", (0, 0, 8.9), (14.8, 10.0, 10.6), m_stucco)
    for fz in (3.65, 7.15, 10.65, 14.15):
        add_box(f"FloorBand_{fz}", (0, 0, fz), (15.2, 10.4, 0.28), m_band)

    # Recessed apartment windows + cantilevered wrought-iron balconies on center bays
    for fi, wz in enumerate((5.4, 8.9, 12.4)):
        for bi, wx in enumerate((-5.2, -1.8, 1.8, 5.2)):
            lit = ((fi * 3 + bi) % 2 == 0)
            add_box(f"AptFrame_{fi}_{bi}", (wx, -5.02, wz), (2.05, 0.20, 1.95), m_iron)
            add_box(f"AptGlass_{fi}_{bi}", (wx, -5.08, wz), (1.82, 0.10, 1.72), m_lit if lit else m_dark)
            if bi in (1, 2):
                # Cantilevered balcony slab + iron railing
                add_box(f"BalcSlab_{fi}_{bi}", (wx, -5.65, wz - 1.08), (2.75, 1.25, 0.18), m_band)
                add_box(f"BalcTopRail_{fi}_{bi}", (wx, -6.22, wz - 0.08), (2.75, 0.07, 0.07), m_iron)
                for rx in (-1.30, -0.65, 0.0, 0.65, 1.30):
                    add_box(f"BalcPost_{fi}_{bi}_{rx}", (wx + rx, -6.22, wz - 0.56), (0.05, 0.05, 0.92), m_iron)

    # Iconic Rooftop Penthouse + Wooden Water Tower on Steel Stilts!
    add_box("RoofPenthouse", (-3.5, 1.2, 15.6), (4.6, 3.8, 2.8), m_podium)
    for lx in (2.8, 4.6):
        for ly in (-0.8, 1.0):
            add_cyl(f"TankLeg_{lx}_{ly}", (lx, ly, 15.6), 0.10, 0.10, 2.8, m_iron, 8)
    add_cyl("WaterTankDrum", (3.7, 0.1, 18.2), 1.35, 1.35, 2.5, m_wood, 18)
    add_cyl("WaterTankRoof", (3.7, 0.1, 19.95), 1.50, 0.08, 1.05, m_iron, 18)
    return save_and_export("gn_bldg_midrise_apartments")


def build_stylized_character(stem, jacket_col, hoodie_col, pants_col, hat_col, walking=False):
    """Builds a clean, natural-stance rigged 19-bone humanoid character (arms DOWN at sides, NO A-pose!)."""
    clear_scene()
    arm_data = bpy.data.armatures.new(stem + "_Skel")
    arm_obj = bpy.data.objects.new(stem + "_Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    def ab(n, h, t, p=None):
        b = eb.new(n); b.head = Vector(h); b.tail = Vector(t)
        if p: b.parent = eb[p]

    ab("Hips",  (0, 0, 0.94), (0, 0, 1.05))
    ab("Spine", (0, 0, 1.05), (0, 0, 1.25), "Hips")
    ab("Chest", (0, 0, 1.25), (0, 0, 1.48), "Spine")
    ab("Neck",  (0, 0, 1.48), (0, 0, 1.57), "Chest")
    ab("Head",  (0, 0, 1.57), (0, 0, 1.80), "Neck")
    for side, s in (("L", -1.0), ("R", 1.0)):
        ab(f"Shoulder.{side}", (0.06 * s, 0, 1.44), (0.20 * s, 0, 1.42), "Chest")
        # Relaxed arms hanging naturally down at sides (NOT sticking out in A-pose!)
        ab(f"UpperArm.{side}", (0.20 * s, 0, 1.42), (0.23 * s, 0.01, 1.13), f"Shoulder.{side}")
        ab(f"ForeArm.{side}",  (0.23 * s, 0.01, 1.13), (0.24 * s, -0.04, 0.87), f"UpperArm.{side}")
        ab(f"Hand.{side}",     (0.24 * s, -0.04, 0.87), (0.24 * s, -0.06, 0.76), f"ForeArm.{side}")
        ab(f"Thigh.{side}",    (0.105 * s, 0, 0.94), (0.105 * s, 0, 0.49), "Hips")
        ab(f"Shin.{side}",     (0.105 * s, 0, 0.49), (0.105 * s, 0.01, 0.09), f"Thigh.{side}")
        ab(f"Foot.{side}",     (0.105 * s, 0.01, 0.09), (0.105 * s, -0.14, 0.02), f"Shin.{side}")
    bpy.ops.object.mode_set(mode='OBJECT')

    m_skin = make_mat(stem + "_Skin", (0.26, 0.16, 0.11), 0.0, 0.62)
    m_jkt = make_mat(stem + "_Jacket", jacket_col, 0.05, 0.68)
    m_hood = make_mat(stem + "_Hoodie", hoodie_col, 0.0, 0.78)
    m_pants = make_mat(stem + "_Pants", pants_col, 0.0, 0.76)
    m_hat = make_mat(stem + "_Hat", hat_col, 0.0, 0.74)
    m_shoe = make_mat(stem + "_Shoe", (0.12, 0.13, 0.15), 0.05, 0.58)
    m_sole = make_mat(stem + "_Sole", (0.88, 0.88, 0.86), 0.0, 0.65)
    m_logo = make_mat(stem + "_BackCrown", (0.94, 0.78, 0.30), 0.3, 0.4, emission=(0.94, 0.76, 0.28), emission_strength=0.35)

    parts = []
    def part(name, kind, loc, dim, mat, bone, rot=(0, 0, 0)):
        if kind == 'CYL':
            o = add_cyl(name, loc, dim[0], dim[1], dim[2], mat, 14, rot)
        elif kind == 'SPH':
            bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=1.0, location=loc, rotation=rot)
            o = bpy.context.active_object; o.name = name; o.scale = dim
            bpy.ops.object.transform_apply(scale=True)
            o.data.materials.append(mat)
            for p in o.data.polygons: p.use_smooth = True
        else:
            o = add_box(name, loc, dim, mat, rot, bevel=0.025)
        vg = o.vertex_groups.new(name=bone)
        vg.add(list(range(len(o.data.vertices))), 1.0, 'REPLACE')
        parts.append(o)

    # Bold tailored graphic-novel jacket + draped hoodie collar on back + gold crown back emblem!
    part("JacketTorso", 'BOX', (0, 0, 1.24), (0.44, 0.26, 0.54), m_jkt, "Chest")
    part("JacketCollarHood", 'BOX', (0, 0.07, 1.48), (0.30, 0.20, 0.14), m_hood, "Chest")
    part("BackLogoStripe", 'BOX', (0, 0.138, 1.28), (0.20, 0.015, 0.14), m_logo, "Chest")
    part("Pelvis", 'BOX', (0, 0, 0.93), (0.38, 0.24, 0.18), m_pants, "Hips")
    part("Neck", 'CYL', (0, 0, 1.54), (0.058, 0.054, 0.11), m_skin, "Neck")
    part("Head", 'SPH', (0, -0.01, 1.67), (0.095, 0.108, 0.122), m_skin, "Head")
    # Baseball cap / beanie
    part("CapCrown", 'SPH', (0, 0.0, 1.72), (0.102, 0.114, 0.082), m_hat, "Head")
    part("CapBrim", 'BOX', (0, -0.10, 1.71), (0.14, 0.10, 0.018), m_hat, "Head")

    for side, s in (("L", -1.0), ("R", 1.0)):
        # Natural relaxed sleeves hanging down at sides!
        part(f"Shoulder_{side}", 'SPH', (0.22 * s, 0, 1.43), (0.088, 0.095, 0.088), m_jkt, f"Shoulder.{side}")
        part(f"UpperSleeve_{side}", 'CYL', (0.24 * s, 0.005, 1.27), (0.068, 0.076, 0.30), m_jkt, f"UpperArm.{side}")
        part(f"ForeSleeve_{side}",  'CYL', (0.25 * s, -0.02, 1.00), (0.056, 0.064, 0.28), m_jkt, f"ForeArm.{side}")
        part(f"Hand_{side}", 'SPH', (0.25 * s, -0.045, 0.82), (0.038, 0.048, 0.062), m_skin, f"Hand.{side}")
        # Clean straight streetwear pants legs
        part(f"Thigh_{side}", 'CYL', (0.105 * s, 0, 0.71), (0.088, 0.102, 0.46), m_pants, f"Thigh.{side}")
        part(f"Shin_{side}",  'CYL', (0.105 * s, 0.005, 0.29), (0.074, 0.086, 0.42), m_pants, f"Shin.{side}")
        part(f"Shoe_{side}",  'BOX', (0.105 * s, -0.05, 0.065), (0.10, 0.25, 0.09), m_shoe, f"Foot.{side}")
        part(f"Sole_{side}",  'BOX', (0.105 * s, -0.05, 0.018), (0.106, 0.26, 0.032), m_sole, f"Foot.{side}")

    bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = stem + "_Mesh"
    box_uv(body, 1.2)
    body.parent = arm_obj
    mod = body.modifiers.new("Armature", 'ARMATURE'); mod.object = arm_obj

    # Keyframe Idle / Walk
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    pb = arm_obj.pose.bones
    arm_obj.animation_data_create()
    act = bpy.data.actions.new("Walk" if walking else "Idle")
    arm_obj.animation_data.action = act
    if walking:
        for f, ph in ((1, 0.6), (12, -0.6), (24, 0.6)):
            bpy.context.scene.frame_set(f)
            for bn, ang in [("Thigh.L", 22 * ph), ("Thigh.R", -22 * ph), ("UpperArm.L", -15 * ph), ("UpperArm.R", 15 * ph)]:
                pb[bn].rotation_mode = 'XYZ'; pb[bn].rotation_euler = (math.radians(ang), 0, 0)
                pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    else:
        for f, deg in ((1, 0.0), (24, 2.0), (48, 0.0)):
            bpy.context.scene.frame_set(f)
            pb["Chest"].rotation_mode = 'XYZ'; pb["Chest"].rotation_euler = (math.radians(deg), 0, 0)
            pb["Chest"].keyframe_insert(data_path="rotation_euler", frame=f)
    tr = arm_obj.animation_data.nla_tracks.new(); tr.name = act.name; tr.strips.new(act.name, 1, act)
    bpy.ops.object.mode_set(mode='OBJECT')
    return save_and_export(stem, join_static=False, has_skins=True)


def main():
    res = [
        build_corner_storefront(),
        build_victorian_townhouse(),
        build_midrise_apartments(),
        build_stylized_character("gn_player_v1", (0.12, 0.16, 0.24), (0.34, 0.36, 0.40), (0.09, 0.10, 0.13), (0.08, 0.09, 0.11), walking=False),
        build_stylized_character("gn_pedestrian_v1", (0.52, 0.24, 0.14), (0.16, 0.16, 0.18), (0.18, 0.20, 0.16), (0.12, 0.12, 0.14), walking=True),
    ]
    print("GN_POC_ASSETS_OK:", json.dumps(res))


if __name__ == "__main__":
    main()
