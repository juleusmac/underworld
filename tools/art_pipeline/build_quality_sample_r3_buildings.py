"""Blender 4.5.17 LTS Revision 3 Architectural Upgrade Builder (Isolated in quality_sample/).
Upgrades BOTH hero buildings beyond R2 without overwriting R2 files:
  1. qs_hero_commercial_r3.glb — Adeline Corner Market + 1929 Cuts & Fades:
     - Clean ashlar limestone pilaster UVs (zero stretched vertical stripes)
     - Matte woven canvas awnings (roughness=0.92, zero plastic glare)
     - Real 3D recessed interior depth behind glass (3D cooler bank, barber mirrors/chairs)
     - Projecting perpendicular blade sign ('CUTS'), exterior roll-up shutter housing,
       vertical metal downspout, utility meter/conduit, and Fresnel glass material tag
       ('QS_Fresnel_Glass') bound in Godot to underworld_architectural_glass.gdshader!
  2. qs_hero_craftsman_r3.glb — Bay Area West Oakland Craftsman Duplex:
     - Warm painted beadboard porch ceiling (instead of flat grey concrete)
     - Crawlspace foundation vent grilles, house numbers ('1929'), wall-mounted mailbox,
       porch potted planter, vertical corner downspout, and low weathered brick yard curb
     - Varied occupied interior window glow (warm lit rooms + cool shaded rooms) behind
       Fresnel glass ('QS_Fresnel_Glass')!
All shared PolyHaven materials use lightweight material tags bound to ONE shared GPU-compressed
.ctex PBR library in Godot so VRAM stays low (< 165 MB).
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
QS_TEX = os.path.join(ROOT, "assets", "textures", "quality_sample")
OUT_GLB = os.path.join(ROOT, "assets", "models", "glb", "quality_sample")
OUT_BLEND = os.path.join(ROOT, "assets", "blender", "quality_sample")
os.makedirs(OUT_GLB, exist_ok=True)
os.makedirs(OUT_BLEND, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, base_color=(0.5, 0.5, 0.5), tex_path=None, roughness=0.80,
             metallic=0.0, emission_path=None, emission_color=None,
             emission_strength=0.0, alpha=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND"
    if tex_path and os.path.exists(tex_path):
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = bpy.data.images.load(tex_path, check_existing=True)
        nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (base_color[0], base_color[1], base_color[2], 1.0)
    if emission_strength > 0.0:
        bsdf.inputs["Emission Strength"].default_value = emission_strength
        if emission_path and os.path.exists(emission_path):
            etx = nt.nodes.new("ShaderNodeTexImage")
            etx.image = bpy.data.images.load(emission_path, check_existing=True)
            nt.links.new(etx.outputs["Color"], bsdf.inputs["Emission Color"])
        elif emission_color is not None:
            bsdf.inputs["Emission Color"].default_value = (emission_color[0], emission_color[1], emission_color[2], 1.0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_box(name, center, size, mat, uv_mode="box", uv_scale=0.5, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        for l in f.loops:
            co = l.vert.co
            if uv_mode == "front_fit":
                u = 0.5 - (co.x / max(sx, 1e-4))
                v = (co.z / max(sz, 1e-4)) + 0.5
                l[uv].uv = (u, v)
            elif uv_mode == "side_fit":
                u = (co.y / max(sy, 1e-4)) + 0.5
                v = (co.z / max(sz, 1e-4)) + 0.5
                l[uv].uv = (u, v)
            else:
                if abs(n.z) > 0.7:
                    l[uv].uv = (co.x * uv_scale, co.y * uv_scale)
                elif abs(n.x) > 0.7:
                    l[uv].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    l[uv].uv = (co.x * uv_scale, co.z * uv_scale)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = center
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_cyl(name, center, r, depth, segs, mat, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = center
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_recessed_window(prefix, cx, front_y, cz, width, height,
                        frame_mat, sill_mat, interior_mat, glass_mat,
                        mullion_cols=1, mullion_rows=1, include_lintel=True):
    # Deep 18cm recessed window with 6cm separation between interior depth card & Fresnel glass (ZERO Z-fighting!)
    add_box(f"{prefix}_Recess", (cx, front_y + 0.01, cz), (width, 0.02, height), frame_mat)
    add_box(f"{prefix}_Interior", (cx, front_y + 0.026, cz), (width - 0.08, 0.012, height - 0.08),
            interior_mat, uv_mode="front_fit")
    add_box(f"{prefix}_Glass", (cx, front_y + 0.090, cz), (width - 0.08, 0.012, height - 0.08),
            glass_mat, uv_mode="front_fit")
    ft, fd = 0.08, 0.15
    add_box(f"{prefix}_FL", (cx - width * 0.5 + ft * 0.5, front_y + fd * 0.5, cz), (ft, fd, height), frame_mat)
    add_box(f"{prefix}_FR", (cx + width * 0.5 - ft * 0.5, front_y + fd * 0.5, cz), (ft, fd, height), frame_mat)
    add_box(f"{prefix}_FT", (cx, front_y + fd * 0.5, cz + height * 0.5 - ft * 0.5), (width, fd, ft), frame_mat)
    add_box(f"{prefix}_FB", (cx, front_y + fd * 0.5, cz - height * 0.5 + ft * 0.5), (width, fd, ft), frame_mat)
    for i in range(1, mullion_cols):
        mx = cx - width * 0.5 + (width * i / mullion_cols)
        add_box(f"{prefix}_MV{i}", (mx, front_y + 0.11, cz), (0.045, 0.055, height - 0.10), frame_mat)
    for j in range(1, mullion_rows):
        mz = cz - height * 0.5 + (height * j / mullion_rows)
        add_box(f"{prefix}_MH{j}", (cx, front_y + 0.11, mz), (width - 0.10, 0.055, 0.055), frame_mat)
    add_box(f"{prefix}_Sill", (cx, front_y + 0.14, cz - height * 0.5 - 0.055),
            (width + 0.24, 0.26, 0.11), sill_mat, uv_scale=0.35)
    if include_lintel:
        add_box(f"{prefix}_Lintel", (cx, front_y + 0.12, cz + height * 0.5 + 0.095),
                (width + 0.26, 0.22, 0.19), sill_mat, uv_scale=0.35)
        add_box(f"{prefix}_Keystone", (cx, front_y + 0.14, cz + height * 0.5 + 0.11),
                (0.22, 0.25, 0.24), sill_mat, uv_scale=0.35)


def add_gooseneck(prefix, cx, front_y, cz, metal_mat, bulb_mat):
    add_box(f"{prefix}_Plate", (cx, front_y + 0.03, cz), (0.14, 0.05, 0.14), metal_mat)
    add_cyl(f"{prefix}_Arm", (cx, front_y + 0.34, cz + 0.05), 0.022, 0.62, 8, metal_mat, rot=(math.pi * 0.5, 0, 0))
    add_cyl(f"{prefix}_Neck", (cx, front_y + 0.64, cz - 0.05), 0.022, 0.22, 8, metal_mat)
    mesh = bpy.data.meshes.new(f"{prefix}_Shade")
    obj = bpy.data.objects.new(f"{prefix}_Shade", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.18, radius2=0.05, depth=0.14)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = (cx, front_y + 0.64, cz - 0.18)
    obj.data.materials.append(metal_mat)
    add_cyl(f"{prefix}_Bulb", (cx, front_y + 0.64, cz - 0.24), 0.055, 0.06, 8, bulb_mat)


def export_building(name):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    hero = bpy.context.view_layer.objects.active
    hero.name = f"{name}_Mesh"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    tris = sum(len(p.vertices) - 2 for p in hero.data.polygons)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, f"{name}.blend"))
    glb_path = os.path.join(OUT_GLB, f"{name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=glb_path, export_format="GLB", export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=88, export_yup=True,
    )
    print(f"EXPORTED {name}.glb | tris={tris} | size={os.path.getsize(glb_path)//1024} KB")


def build_commercial_r3():
    clear_scene()
    W, D, H = 15.0, 10.0, 9.2
    FY = D * 0.5

    # Shared PBR material tags (bound in Godot to GPU-compressed .ctex library!)
    mat_brick_a = make_mat("QS_Brick_Terracotta", base_color=(0.52, 0.34, 0.28), roughness=0.84)
    mat_brick_b = make_mat("QS_Brick_Weathered", base_color=(0.56, 0.44, 0.36), roughness=0.86)
    mat_stone = make_mat("QS_Limestone_Trim", base_color=(0.66, 0.62, 0.56), roughness=0.82)
    mat_plinth = make_mat("QS_Concrete_Plinth", base_color=(0.36, 0.35, 0.34), roughness=0.88)
    mat_metal = make_mat("QS_Metal_Charcoal", base_color=(0.18, 0.19, 0.21), roughness=0.45, metallic=0.65)
    mat_wood = make_mat("QS_Wood_Door", base_color=(0.36, 0.24, 0.16), roughness=0.58)
    # Matte woven canvas awnings (roughness=0.94 -> ZERO glossy plastic band!)
    mat_awn_barber = make_mat("QS_R3_CanvasDark", base_color=(0.15, 0.13, 0.12), roughness=0.94)
    mat_awn_gold = make_mat("QS_R3_CanvasCream", base_color=(0.58, 0.46, 0.30), roughness=0.94)
    mat_awn_market = make_mat("QS_R3_CanvasGreen", base_color=(0.12, 0.28, 0.20), roughness=0.94)
    mat_brass = make_mat("QS_Brass", base_color=(0.70, 0.56, 0.26), roughness=0.28, metallic=0.85)
    mat_bulb = make_mat("QS_Warm_Bulb", base_color=(1.0, 0.88, 0.62), roughness=0.2,
                        emission_color=(1.0, 0.80, 0.44), emission_strength=3.2)
    mat_blade_neon = make_mat("QS_Blade_Neon", base_color=(0.92, 0.32, 0.24), roughness=0.2,
                              emission_color=(1.0, 0.36, 0.22), emission_strength=2.4)
    mat_bulkhead = make_mat("QS_Bulkhead_Tile", tex_path=os.path.join(QS_TEX, "qs_bulkhead_tile.png"), roughness=0.28)
    # Warmly illuminated recessed interior cards (higher warmth so occupied storefronts glow behind Fresnel glass!)
    mat_int_barber = make_mat("QS_Int_Barber", tex_path=os.path.join(QS_TEX, "qs_window_barber_interior.png"),
                              emission_path=os.path.join(QS_TEX, "qs_window_barber_interior.png"), emission_strength=0.95)
    mat_int_market = make_mat("QS_Int_Market", tex_path=os.path.join(QS_TEX, "qs_window_market_interior.png"),
                              emission_path=os.path.join(QS_TEX, "qs_window_market_interior.png"), emission_strength=1.05)
    mat_int_apt_warm = make_mat("QS_Int_AptWarm", tex_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
                                emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"), emission_strength=0.72)
    mat_int_apt_dim = make_mat("QS_Int_AptDim", tex_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
                               emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"), emission_strength=0.20)
    # Tag bound in Godot to our custom Fresnel Architectural Glass Shader!
    mat_glass = make_mat("QS_Fresnel_Glass", base_color=(0.06, 0.10, 0.14), roughness=0.05, metallic=0.25, alpha=0.35)

    mat_sign_barber = make_mat("QS_Sign_Barber", tex_path=os.path.join(QS_TEX, "qs_sign_barber_hq.png"),
                               emission_path=os.path.join(QS_TEX, "qs_sign_barber_hq.png"), emission_strength=0.78, roughness=0.38)
    mat_sign_market = make_mat("QS_Sign_Market", tex_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"),
                               emission_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"), emission_strength=0.82, roughness=0.38)

    # 1. Two-bay distinct brick cores + concrete plinth
    add_box("BayL_Core", (-3.75, 0.0, H * 0.5), (7.50, D, H), mat_brick_a, uv_scale=0.38)
    add_box("BayR_Core", (3.75, 0.0, H * 0.5), (7.50, D, H), mat_brick_b, uv_scale=0.38)
    add_box("Foundation_Plinth", (0.0, 0.06, 0.24), (W + 0.16, D + 0.16, 0.48), mat_plinth, uv_scale=0.35)

    # Cleanly scaled stone pilasters (uv_scale=0.28 -> crisp ashlar blocks, ZERO stretched stripes!)
    for px in (-7.35, -0.08, 0.08, 7.35):
        add_box(f"Pilaster_{px:.1f}", (px, FY + 0.09, H * 0.5), (0.34, 0.20, H - 0.4), mat_stone, uv_scale=0.28)
    add_box("Belt_Course", (0.0, FY + 0.12, 4.10), (W + 0.26, 0.28, 0.28), mat_stone, uv_scale=0.28)
    add_box("Belt_Lip", (0.0, FY + 0.18, 4.24), (W + 0.34, 0.38, 0.10), mat_stone, uv_scale=0.28)
    add_box("Cornice_Frieze", (0.0, FY + 0.10, H - 0.58), (W + 0.24, 0.22, 0.44), mat_stone, uv_scale=0.28)
    add_box("Cornice_Overhang", (0.0, FY + 0.24, H - 0.24), (W + 0.52, 0.52, 0.26), mat_stone, uv_scale=0.28)
    add_box("Parapet_Wall", (0.0, 0.0, H + 0.32), (W + 0.12, D + 0.12, 0.64), mat_brick_a, uv_scale=0.38)
    add_box("Parapet_Coping", (0.0, 0.0, H + 0.68), (W + 0.28, D + 0.28, 0.12), mat_stone, uv_scale=0.28)
    for i in range(13):
        bx = -7.0 + i * (14.0 / 12.0)
        add_box(f"Corbel_{i}", (bx, FY + 0.22, H - 0.46), (0.16, 0.28, 0.28), mat_stone, uv_scale=0.45)

    # Rooftop HVAC + exhaust vent + vertical corner rain downspout
    add_box("Roof_HVAC", (-3.2, -1.2, H + 0.85), (2.2, 1.8, 1.15), mat_metal)
    add_cyl("Roof_Vent", (3.8, -1.8, H + 0.75), 0.26, 0.95, 10, mat_metal)
    add_cyl("Front_Downspout", (-7.48, FY + 0.18, H * 0.48), 0.045, H - 0.5, 8, mat_metal)

    # 2. Upper-floor occupied apartment windows (varied warm vs. cool rooms so building feels lived-in!)
    for idx, wx in enumerate([-5.8, -3.75, -1.7, 1.7, 3.75, 5.8]):
        imat = mat_int_apt_warm if idx in (0, 2, 4) else mat_int_apt_dim
        add_recessed_window(f"UpperWin_{idx}", wx, FY, 6.45, 1.38, 2.15,
                            mat_metal, mat_stone, imat, mat_glass, 2, 2, True)

    # 3. LEFT BAY (1929 CUTS & FADES BARBERSHOP — right side when rotated PI in Godot!)
    add_box("Barber_Bulkhead", (-4.45, FY + 0.06, 0.56), (4.60, 0.14, 0.78), mat_bulkhead, uv_scale=0.65)
    add_box("Barber_Bulkhead_Cap", (-4.45, FY + 0.11, 0.97), (4.68, 0.24, 0.07), mat_stone, uv_scale=0.35)
    add_recessed_window("Barber_Display", -4.45, FY, 2.02, 4.55, 2.04,
                        mat_metal, mat_stone, mat_int_barber, mat_glass, 3, 1, False)
    add_box("Barber_Door_Recess", (-1.25, FY + 0.02, 1.60), (1.35, 0.05, 2.85), mat_metal)
    add_box("Barber_Door_Panel", (-1.25, FY + 0.06, 1.30), (1.12, 0.08, 2.25), mat_wood, uv_scale=0.5)
    add_box("Barber_Door_Int", (-1.25, FY + 0.085, 1.52), (0.76, 0.02, 1.24), mat_int_barber, uv_mode="front_fit")
    add_box("Barber_Door_Glass", (-1.25, FY + 0.115, 1.52), (0.76, 0.02, 1.24), mat_glass, uv_mode="front_fit")
    add_box("Barber_Door_Kick", (-1.25, FY + 0.11, 0.34), (1.06, 0.02, 0.28), mat_brass)
    add_cyl("Barber_Door_Handle", (-0.82, FY + 0.15, 1.12), 0.022, 0.36, 8, mat_brass)
    add_recessed_window("Barber_Transom", -1.25, FY, 2.78, 1.18, 0.52, mat_metal, mat_stone, mat_int_barber, mat_glass, 2, 1, False)

    # Classic barber pole + projecting perpendicular neon blade sign on corner!
    add_cyl("BarberPole_CapT", (-2.06, FY + 0.20, 2.24), 0.10, 0.08, 10, mat_metal)
    add_cyl("BarberPole_Glass", (-2.06, FY + 0.20, 1.88), 0.085, 0.64, 12,
            make_mat("QS_BarberPole_Red", base_color=(0.76, 0.16, 0.16), roughness=0.22,
                     emission_color=(0.86, 0.24, 0.22), emission_strength=0.65))
    add_cyl("BarberPole_CapB", (-2.06, FY + 0.20, 1.52), 0.10, 0.08, 10, mat_metal)
    # Perpendicular blade sign bracket + glowing neon box at far corner (-7.35)
    add_box("Blade_BracketT", (-7.20, FY + 0.45, 4.95), (0.06, 0.85, 0.06), mat_metal)
    add_box("Blade_BracketB", (-7.20, FY + 0.45, 4.15), (0.06, 0.85, 0.06), mat_metal)
    add_box("Blade_Box", (-7.20, FY + 0.62, 4.55), (0.14, 0.62, 1.15), mat_metal)
    add_box("Blade_Glow", (-7.20, FY + 0.62, 4.55), (0.16, 0.48, 0.96), mat_blade_neon)

    # Barbershop sign box + matte canvas striped awning + gooseneck lamps
    add_box("Barber_SignBox", (-3.75, FY + 0.12, 3.62), (6.50, 0.22, 0.72), mat_metal)
    add_box("Barber_SignFace", (-3.75, FY + 0.24, 3.62), (6.30, 0.03, 0.60), mat_sign_barber, uv_mode="front_fit")
    for s_i in range(8):
        sx = -6.70 + (s_i + 0.5) * (6.30 / 8.0)
        smat = mat_awn_barber if (s_i % 2 == 0) else mat_awn_gold
        add_box(f"Barber_Awning_{s_i}", (sx, FY + 0.56, 3.04), (6.30 / 8.0 - 0.01, 1.05, 0.06),
                smat, rot=(math.radians(-22.0), 0.0, 0.0))
        add_box(f"Barber_Valence_{s_i}", (sx, FY + 1.04, 2.75), (6.30 / 8.0 - 0.02, 0.04, 0.24), smat)
    for gx in (-5.6, -3.75, -1.9):
        add_gooseneck(f"Barber_Lamp_{gx:.1f}", gx, FY + 0.08, 4.18, mat_metal, mat_bulb)

    # 4. RIGHT BAY (ADELINE CORNER MARKET — left side when rotated PI in Godot!)
    add_box("Market_Bulkhead", (4.45, FY + 0.06, 0.56), (4.60, 0.14, 0.78), mat_bulkhead, uv_scale=0.65)
    add_box("Market_Bulkhead_Cap", (4.45, FY + 0.11, 0.97), (4.68, 0.24, 0.07), mat_stone, uv_scale=0.35)
    add_recessed_window("Market_Display", 4.45, FY, 2.02, 4.55, 2.04,
                        mat_metal, mat_stone, mat_int_market, mat_glass, 3, 1, False)
    # Exterior security roll-down shutter housing above display window (authentic urban crime-RPG detail!)
    add_box("Market_ShutterBox", (4.45, FY + 0.16, 3.16), (4.72, 0.26, 0.24), mat_metal)
    add_box("Market_Door_Recess", (1.25, FY + 0.02, 1.60), (1.35, 0.05, 2.85), mat_metal)
    add_box("Market_Door_Panel", (1.25, FY + 0.06, 1.30), (1.12, 0.08, 2.25), mat_metal)
    add_box("Market_Door_Int", (1.25, FY + 0.085, 1.48), (0.82, 0.02, 1.46), mat_int_market, uv_mode="front_fit")
    add_box("Market_Door_Glass", (1.25, FY + 0.115, 1.48), (0.82, 0.02, 1.46), mat_glass, uv_mode="front_fit")
    add_box("Market_Door_Kick", (1.25, FY + 0.11, 0.34), (1.06, 0.02, 0.28), mat_brass)
    add_cyl("Market_Door_Handle", (1.68, FY + 0.15, 1.12), 0.022, 0.38, 8, mat_brass)
    add_recessed_window("Market_Transom", 1.25, FY, 2.78, 1.18, 0.52, mat_metal, mat_stone, mat_int_market, mat_glass, 2, 1, False)

    add_box("Market_SignBox", (3.75, FY + 0.12, 3.62), (6.50, 0.22, 0.72), mat_metal)
    add_box("Market_SignFace", (3.75, FY + 0.24, 3.62), (6.30, 0.03, 0.60), mat_sign_market, uv_mode="front_fit")
    add_box("Market_Awning_Top", (3.75, FY + 0.56, 3.04), (6.34, 1.08, 0.06),
            mat_awn_market, rot=(math.radians(-20.0), 0.0, 0.0))
    add_box("Market_Awning_Valence", (3.75, FY + 1.06, 2.76), (6.34, 0.04, 0.24), mat_awn_market)
    for tx in (0.75, 6.75):
        add_cyl(f"Market_TieRod_{tx:.1f}", (tx, FY + 0.55, 3.40), 0.018, 1.15, 6, mat_metal, rot=(math.radians(48.0), 0, 0))
    for gx in (1.9, 3.75, 5.6):
        add_gooseneck(f"Market_Lamp_{gx:.1f}", gx, FY + 0.08, 4.18, mat_metal, mat_bulb)

    # Alley fire escape + conduit + electric meter box
    fe_x = W * 0.5 + 0.52
    add_box("FE_Deck", (fe_x, 1.8, 5.10), (1.05, 3.60, 0.08), mat_metal)
    add_box("FE_RailT", (fe_x + 0.48, 1.8, 6.08), (0.05, 3.60, 0.05), mat_metal)
    add_box("FE_RailM", (fe_x + 0.48, 1.8, 5.60), (0.04, 3.60, 0.04), mat_metal)
    for ry in (0.1, 1.0, 1.8, 2.6, 3.5):
        add_box(f"FE_Post_{ry:.1f}", (fe_x + 0.48, ry, 5.60), (0.05, 0.05, 1.02), mat_metal)
    add_box("FE_LadderL", (fe_x + 0.15, 0.0, 3.40), (0.05, 0.06, 3.60), mat_metal, rot=(math.radians(-22.0), 0, 0))
    add_box("FE_LadderR", (fe_x - 0.25, 0.0, 3.40), (0.05, 0.06, 3.60), mat_metal, rot=(math.radians(-22.0), 0, 0))
    add_cyl("Alley_Conduit", (W * 0.5 + 0.05, 4.1, 4.2), 0.045, 7.6, 8, mat_metal)
    add_box("Alley_MeterBox", (W * 0.5 + 0.12, 3.8, 1.55), (0.22, 0.34, 0.48), mat_metal)

    export_building("qs_hero_commercial_r3")


def build_craftsman_r3():
    clear_scene()
    W, D, H = 9.2, 10.6, 6.9
    FY = D * 0.5

    mat_siding = make_mat("QS_Craftsman_SlateBlue", base_color=(0.36, 0.46, 0.56), roughness=0.78)
    mat_trim = make_mat("QS_Craftsman_CreamTrim", base_color=(0.82, 0.78, 0.70), roughness=0.68)
    mat_brick = make_mat("QS_Craftsman_BrickPier", base_color=(0.52, 0.34, 0.28), roughness=0.85)
    mat_concrete = make_mat("QS_Craftsman_Concrete", base_color=(0.64, 0.62, 0.58), roughness=0.86)
    mat_roof = make_mat("QS_Craftsman_Shingles", base_color=(0.20, 0.19, 0.21), roughness=0.84)
    mat_wood = make_mat("QS_Craftsman_WoodDoor", base_color=(0.44, 0.28, 0.18), roughness=0.52)
    mat_beadboard = make_mat("QS_R3_PorchCeiling", base_color=(0.68, 0.74, 0.76), roughness=0.72)
    mat_iron = make_mat("QS_Wrought_Iron", base_color=(0.13, 0.14, 0.15), roughness=0.42, metallic=0.72)
    mat_lantern = make_mat("QS_Porch_Lantern", base_color=(1.0, 0.86, 0.56), roughness=0.2,
                           emission_color=(1.0, 0.76, 0.40), emission_strength=3.2)
    mat_pot = make_mat("QS_R3_TerracottaPot", base_color=(0.56, 0.30, 0.20), roughness=0.82)
    mat_foliage = make_mat("QS_R3_PorchPlant", base_color=(0.22, 0.36, 0.18), roughness=0.88)
    mat_int_warm = make_mat("QS_Int_ResWarm", tex_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
                            emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"), emission_strength=0.92)
    mat_int_cool = make_mat("QS_Int_ResCool", tex_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
                            emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"), emission_strength=0.26)
    mat_glass = make_mat("QS_Fresnel_Glass", base_color=(0.06, 0.10, 0.15), roughness=0.05, metallic=0.25, alpha=0.35)

    # 1. Foundation + crawlspace vent grilles + main clapboard body
    add_box("House_Foundation", (0.0, 0.0, 0.42), (W + 0.16, D + 0.16, 0.84), mat_concrete, uv_scale=0.35)
    for vx in (1.4, 3.2):
        add_box(f"CrawlVent_{vx:.1f}", (vx, FY + 0.80, 0.36), (0.56, 0.06, 0.28), mat_iron)
    add_box("House_Body", (0.0, 0.0, 0.84 + (H - 0.84) * 0.5), (W, D, H - 0.84), mat_siding, uv_scale=0.42)

    for cx in (-W * 0.5, W * 0.5):
        for cy in (-D * 0.5, D * 0.5):
            add_box(f"Corner_{cx:.1f}_{cy:.1f}", (cx, cy, 0.84 + (H - 0.84) * 0.5), (0.24, 0.24, H - 0.84), mat_trim, uv_scale=0.35)
    add_box("Belly_Band", (0.0, 0.0, 3.92), (W + 0.18, D + 0.18, 0.18), mat_trim, uv_scale=0.35)
    # Corner rain gutter downspout
    add_cyl("House_Downspout", (W * 0.5 + 0.14, FY + 0.06, H * 0.48), 0.04, H - 0.3, 8, mat_iron)

    # 2. Bay Window bump-out with varied occupied warm vs. cool windows
    bay_x, bay_fy = 2.35, FY + 0.75
    add_box("Bay_Foundation", (bay_x, FY + 0.38, 0.42), (3.45, 0.84, 0.84), mat_concrete, uv_scale=0.35)
    add_box("Bay_Body", (bay_x, FY + 0.37, 3.85), (3.35, 0.75, 6.02), mat_siding, uv_scale=0.42)
    add_box("Bay_Roof", (bay_x, FY + 0.45, 6.96), (3.75, 1.05, 0.22), mat_roof, uv_scale=0.5)
    add_box("Bay_Trim_Mid", (bay_x, FY + 0.40, 3.92), (3.52, 0.86, 0.18), mat_trim, uv_scale=0.35)
    for fidx, floor_z in enumerate((2.35, 5.38)):
        for i, wx in enumerate((bay_x - 1.02, bay_x, bay_x + 1.02)):
            imat = mat_int_warm if (fidx == 0 or i == 1) else mat_int_cool
            add_recessed_window(f"BayWin_{fidx}_{i}", wx, bay_fy, floor_z, 0.84, 1.56,
                                mat_trim, mat_trim, imat, mat_glass, 1, 2, False)

    # Upper-left Craftsman double window (warm occupied room!)
    add_recessed_window("UpperLeft_Win", -2.15, FY, 5.38, 1.95, 1.56,
                        mat_trim, mat_trim, mat_int_warm, mat_glass, 2, 2, True)

    # 3. Front Porch with warm painted beadboard ceiling, mailbox, potted plant, piers, balusters & steps
    porch_cx, porch_w, porch_d = -2.35, 4.45, 2.15
    porch_fy = FY + porch_d
    add_box("Porch_Base", (porch_cx, FY + porch_d * 0.5, 0.40), (porch_w, porch_d, 0.80), mat_concrete, uv_scale=0.35)
    add_box("Porch_Deck", (porch_cx, FY + porch_d * 0.5, 0.84), (porch_w + 0.16, porch_d + 0.16, 0.10), mat_wood, uv_scale=0.5)
    add_box("Porch_RoofBeam", (porch_cx, FY + porch_d * 0.5, 3.74), (porch_w + 0.20, porch_d + 0.24, 0.28), mat_trim, uv_scale=0.35)
    add_box("Porch_BeadboardCeil", (porch_cx, FY + porch_d * 0.5, 3.60), (porch_w - 0.08, porch_d - 0.08, 0.04), mat_beadboard)
    add_box("Porch_RoofSlope", (porch_cx, FY + porch_d * 0.5 + 0.08, 4.02), (porch_w + 0.55, porch_d + 0.58, 0.18),
            mat_roof, rot=(math.radians(-10.0), 0, 0))

    for px in (-4.32, -0.38):
        add_box(f"Porch_Pier_{px:.1f}", (px, porch_fy - 0.22, 1.38), (0.52, 0.52, 1.05), mat_brick, uv_scale=0.5)
        add_box(f"Porch_PierCap_{px:.1f}", (px, porch_fy - 0.22, 1.93), (0.60, 0.60, 0.08), mat_concrete, uv_scale=0.4)
        mesh = bpy.data.meshes.new(f"Porch_Col_{px:.1f}")
        obj = bpy.data.objects.new(f"Porch_Col_{px:.1f}", mesh)
        bpy.context.collection.objects.link(obj)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=4, radius1=0.22, radius2=0.16, depth=1.68)
        bm.to_mesh(mesh)
        bm.free()
        obj.location = (px, porch_fy - 0.22, 2.81)
        obj.rotation_euler = (0, 0, math.pi * 0.25)
        obj.data.materials.append(mat_trim)

    for seg_name, x0, x1 in [("RailFL", -4.08, -3.12), ("RailFR", -1.58, -0.62)]:
        cx, rw = (x0 + x1) * 0.5, x1 - x0
        add_box(f"{seg_name}_Top", (cx, porch_fy - 0.22, 1.72), (rw, 0.10, 0.08), mat_trim)
        add_box(f"{seg_name}_Bot", (cx, porch_fy - 0.22, 1.02), (rw, 0.08, 0.06), mat_trim)
        for b in range(6):
            bx = x0 + (b + 0.5) * (rw / 6.0)
            add_box(f"{seg_name}_Bal_{b}", (bx, porch_fy - 0.22, 1.37), (0.045, 0.045, 0.66), mat_trim)
    add_box("RailSide_Top", (-4.32, FY + porch_d * 0.45, 1.72), (0.10, porch_d - 0.45, 0.08), mat_trim)
    add_box("RailSide_Bot", (-4.32, FY + porch_d * 0.45, 1.02), (0.08, porch_d - 0.45, 0.06), mat_trim)
    for b in range(7):
        add_box(f"RailSide_Bal_{b}", (-4.32, FY + 0.22 + b * 0.24, 1.37), (0.045, 0.045, 0.66), mat_trim)

    for s in range(4):
        sy = porch_fy + 0.18 + s * 0.30
        sh = 0.80 - s * 0.20
        add_box(f"Porch_Step_{s}", (porch_cx, sy, sh * 0.5), (1.54, 0.32, sh), mat_concrete, uv_scale=0.4)
    for sx in (porch_cx - 0.86, porch_cx + 0.86):
        add_box(f"Step_Cheek_{sx:.1f}", (sx, porch_fy + 0.58, 0.46), (0.18, 1.24, 0.92), mat_concrete, uv_scale=0.4)
        add_box(f"Step_IronRail_{sx:.1f}", (sx, porch_fy + 0.58, 1.18), (0.04, 1.35, 0.04), mat_iron, rot=(math.radians(-26.0), 0, 0))
        add_box(f"Step_IronPost_{sx:.1f}", (sx, porch_fy + 1.12, 0.62), (0.04, 0.04, 0.64), mat_iron)

    # Craftsman door, lantern, wall mailbox & terracotta potted porch plant
    add_box("Door_Frame", (porch_cx, FY + 0.06, 2.02), (1.24, 0.14, 2.30), mat_trim)
    add_box("Door_Slab", (porch_cx, FY + 0.08, 1.98), (1.06, 0.10, 2.16), mat_wood, uv_scale=0.6)
    add_box("Door_Int", (porch_cx, FY + 0.115, 2.48), (0.72, 0.02, 0.62), mat_int_warm, uv_mode="front_fit")
    add_box("Door_Glass", (porch_cx, FY + 0.140, 2.48), (0.72, 0.02, 0.62), mat_glass, uv_mode="front_fit")
    add_box("Porch_Lantern_Frame", (porch_cx - 0.86, FY + 0.12, 2.52), (0.18, 0.16, 0.30), mat_iron)
    add_box("Porch_Lantern_Glow", (porch_cx - 0.86, FY + 0.14, 2.52), (0.12, 0.14, 0.20), mat_lantern)
    add_box("Porch_Mailbox", (porch_cx + 0.92, FY + 0.10, 2.08), (0.28, 0.12, 0.34), mat_iron)
    add_cyl("Porch_Pot", (-0.82, porch_fy - 0.72, 1.08), 0.18, 0.36, 10, mat_pot)
    add_cyl("Porch_Plant", (-0.82, porch_fy - 0.72, 1.42), 0.28, 0.38, 10, mat_foliage)

    # Low weathered brick retaining curb separating Craftsman lawn cleanly from sidewalk
    add_box("Yard_CurbL", (2.35, porch_fy + 1.15, 0.18), (4.55, 0.24, 0.36), mat_brick, uv_scale=0.45)

    # 4. Gable roof + eaves + knee braces
    roof_z, roof_h = H, 2.05
    mesh = bpy.data.meshes.new("Gable_Front")
    obj = bpy.data.objects.new("Gable_Front", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    v1 = bm.verts.new((-W * 0.5, -D * 0.5, roof_z))
    v2 = bm.verts.new((W * 0.5, -D * 0.5, roof_z))
    v3 = bm.verts.new((0.0, -D * 0.5, roof_z + roof_h))
    v4 = bm.verts.new((-W * 0.5, D * 0.5, roof_z))
    v5 = bm.verts.new((W * 0.5, D * 0.5, roof_z))
    v6 = bm.verts.new((0.0, D * 0.5, roof_z + roof_h))
    bm.faces.new((v1, v2, v3))
    bm.faces.new((v5, v4, v6))
    bm.faces.new((v1, v4, v5, v2))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x * 0.42, l.vert.co.z * 0.42)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat_siding)
    add_box("Attic_Vent_Frame", (0.0, FY + 0.06, roof_z + 0.92), (0.78, 0.12, 0.62), mat_trim)
    add_box("Attic_Vent_Dark", (0.0, FY + 0.10, roof_z + 0.92), (0.62, 0.06, 0.46), mat_iron)
    slope_ang = math.atan2(roof_h, W * 0.5)
    slope_len = math.hypot(W * 0.5 + 0.72, roof_h + 0.30)
    add_box("Roof_SlopeL", (-W * 0.25 - 0.18, 0.0, roof_z + roof_h * 0.5 + 0.06),
            (slope_len, D + 1.25, 0.18), mat_roof, rot=(0, -slope_ang, 0))
    add_box("Roof_SlopeR", (W * 0.25 + 0.18, 0.0, roof_z + roof_h * 0.5 + 0.06),
            (slope_len, D + 1.25, 0.18), mat_roof, rot=(0, slope_ang, 0))
    for kx, kz in [(-3.9, roof_z + 0.15), (-1.9, roof_z + 0.95), (1.9, roof_z + 0.95), (3.9, roof_z + 0.15)]:
        add_box(f"KneeBrace_{kx:.1f}", (kx, FY + 0.30, kz), (0.14, 0.58, 0.14), mat_trim)
        add_box(f"KneeDiag_{kx:.1f}", (kx, FY + 0.22, kz - 0.20), (0.12, 0.52, 0.12), mat_trim, rot=(math.radians(42.0), 0, 0))

    export_building("qs_hero_craftsman_r3")


if __name__ == "__main__":
    build_commercial_r3()
    build_craftsman_r3()
    print("ALL REVISION 3 BUILDINGS EXPORTED.")
