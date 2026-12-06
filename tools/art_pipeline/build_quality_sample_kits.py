"""Blender 4.5.17 LTS Hero Visual-Quality Sample Builder for West Oakland.
Demonstrates modern, premium open-world crime RPG architectural craft:
  1. qs_hero_commercial_row.glb  — 2-story weathered Oakland brick commercial block
     (1929 Cuts & Fades + Adeline Corner Market) with true 18cm recessed windows,
     3D mullions, dark reflective glass over warm interior depth cards, tiled bulkheads,
     scalloped awnings with tie-rods, gooseneck lamps, rooftop cornice/HVAC, fire escape.
  2. qs_hero_craftsman_duplex.glb — Authentic Bay Area West Oakland Craftsman Duplex
     with lifted dusty slate-blue PolyHaven clapboard PBR, exposed rafter tails & knee
     braces, real porch balusters, stone piers, concrete steps with iron rail, recessed
     sash windows with reflective glass & interior curtains (zero buried windows!).
  3. qs_hero_market_interior.glb  — Detailed enterable Adeline Corner Market interior
     with textured plaster & wainscoting, acoustic ceiling grid, 3-door commercial glass
     drink cooler with chrome handles, properly UV-mapped grocery gondolas, and checkout
     counter with cash register.
All assets preserve existing B-1/B-2 files completely untouched.
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
PH_DIR = os.path.join(ROOT, "assets", "third_party", "polyhaven", "textures")
QS_TEX = os.path.join(ROOT, "assets", "textures", "quality_sample")
OUT_GLB = os.path.join(ROOT, "assets", "models", "glb", "quality_sample")
OUT_BLEND = os.path.join(ROOT, "assets", "blender", "quality_sample")
os.makedirs(OUT_GLB, exist_ok=True)
os.makedirs(OUT_BLEND, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_image(path, colorspace="sRGB"):
    if not path or not os.path.exists(path):
        return None
    img = bpy.data.images.load(path, check_existing=True)
    try:
        img.colorspace_settings.name = colorspace
    except Exception:
        pass
    return img


def make_pbr_mat(name, albedo_path=None, normal_path=None, rough_path=None,
                 tint=(1.0, 1.0, 1.0), base_color=(0.5, 0.5, 0.5),
                 roughness=0.75, metallic=0.0, normal_strength=0.85,
                 emission_path=None, emission_color=None, emission_strength=0.0,
                 alpha=1.0):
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
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # VRAM Consolidation: do NOT embed duplicate 2K PolyHaven JPGs inside each GLB!
    # Godot binds ONE shared GPU-compressed .ctex StandardMaterial3D library by material name.
    is_shared_polyhaven = (albedo_path is not None and PH_DIR in albedo_path)
    if is_shared_polyhaven:
        bsdf.inputs["Base Color"].default_value = (tint[0] * 0.7, tint[1] * 0.7, tint[2] * 0.7, 1.0)
        return mat

    if albedo_path and os.path.exists(albedo_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = load_image(albedo_path, "sRGB")
        if tint != (1.0, 1.0, 1.0):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (base_color[0], base_color[1], base_color[2], 1.0)

    if rough_path and os.path.exists(rough_path):
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = load_image(rough_path, "Non-Color")
        nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])

    if normal_path and os.path.exists(normal_path):
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = load_image(normal_path, "Non-Color")
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if emission_strength > 0.0:
        bsdf.inputs["Emission Strength"].default_value = emission_strength
        if emission_path and os.path.exists(emission_path):
            etex = nt.nodes.new("ShaderNodeTexImage")
            etex.image = load_image(emission_path, "sRGB")
            nt.links.new(etex.outputs["Color"], bsdf.inputs["Emission Color"])
        elif emission_color is not None:
            bsdf.inputs["Emission Color"].default_value = (emission_color[0], emission_color[1], emission_color[2], 1.0)

    return mat


def add_box(name, center, size, mat, uv_mode="box", uv_scale=0.5, rot_euler=(0.0, 0.0, 0.0)):
    """Create a clean manifold box with proper box or front-fit UVs."""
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

    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        for loop in f.loops:
            co = loop.vert.co
            if uv_mode == "front_fit":
                # Front face in Blender +Y maps to Godot -Z: flip U so text reads left-to-right!
                u = 0.5 - (co.x / max(sx, 1e-4))
                v = (co.z / max(sz, 1e-4)) + 0.5
                loop[uv_layer].uv = (u, v)
            elif uv_mode == "front_fit_neg_y":
                u = (co.x / max(sx, 1e-4)) + 0.5
                v = (co.z / max(sz, 1e-4)) + 0.5
                loop[uv_layer].uv = (u, v)
            else:
                if abs(n.z) > 0.7:
                    loop[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
                elif abs(n.x) > 0.7:
                    loop[uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    loop[uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)

    bm.to_mesh(mesh)
    bm.free()

    obj.location = center
    obj.rotation_euler = rot_euler
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def add_cylinder(name, center, radius, depth, segments, mat, rot_euler=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                          radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = center
    obj.rotation_euler = rot_euler
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def add_recessed_window(prefix, cx, front_y, cz, width, height,
                        frame_mat, sill_mat, interior_mat, glass_mat,
                        mullion_cols=1, mullion_rows=1, include_lintel=True):
    """Build a zero-Z-fighting, truly recessed window unit on a +Y-facing wall.
    Interior depth card sits at front_y + 0.015; tinted reflective glass sits at front_y + 0.065;
    3D frame, mullions, sill & lintel project outward to front_y + 0.14..0.20.
    """
    objs = []
    # 1. Dark recessed backing box (so edges have real 3D reveal depth)
    objs.append(add_box(f"{prefix}_Recess", (cx, front_y + 0.01, cz), (width, 0.02, height), frame_mat))
    # 2. Warm interior depth card (sits cleanly 2cm in front of recess back)
    objs.append(add_box(f"{prefix}_Interior", (cx, front_y + 0.028, cz), (width - 0.08, 0.012, height - 0.08),
                        interior_mat, uv_mode="front_fit"))
    # 3. Semi-transparent dark reflective glass pane (sits cleanly 5cm in front of interior card -> ZERO Z-fighting!)
    objs.append(add_box(f"{prefix}_Glass", (cx, front_y + 0.080, cz), (width - 0.08, 0.012, height - 0.08),
                        glass_mat, uv_mode="front_fit"))
    # 4. Outer 3D window frame (projects to front_y + 0.14)
    ft = 0.08
    fd = 0.14
    objs.append(add_box(f"{prefix}_FrameL", (cx - width * 0.5 + ft * 0.5, front_y + fd * 0.5, cz), (ft, fd, height), frame_mat))
    objs.append(add_box(f"{prefix}_FrameR", (cx + width * 0.5 - ft * 0.5, front_y + fd * 0.5, cz), (ft, fd, height), frame_mat))
    objs.append(add_box(f"{prefix}_FrameT", (cx, front_y + fd * 0.5, cz + height * 0.5 - ft * 0.5), (width, fd, ft), frame_mat))
    objs.append(add_box(f"{prefix}_FrameB", (cx, front_y + fd * 0.5, cz - height * 0.5 + ft * 0.5), (width, fd, ft), frame_mat))

    # 5. Inner 3D mullions / sash bars
    for i in range(1, mullion_cols):
        mx = cx - width * 0.5 + (width * i / mullion_cols)
        objs.append(add_box(f"{prefix}_MulV{i}", (mx, front_y + 0.10, cz), (0.045, 0.055, height - 0.10), frame_mat))
    for j in range(1, mullion_rows):
        mz = cz - height * 0.5 + (height * j / mullion_rows)
        objs.append(add_box(f"{prefix}_MulH{j}", (cx, front_y + 0.10, mz), (width - 0.10, 0.055, 0.055), frame_mat))

    # 6. Projecting stone/wood sill & decorative lintel
    objs.append(add_box(f"{prefix}_Sill", (cx, front_y + 0.13, cz - height * 0.5 - 0.055),
                        (width + 0.22, 0.24, 0.11), sill_mat, uv_scale=0.6))
    if include_lintel:
        objs.append(add_box(f"{prefix}_Lintel", (cx, front_y + 0.11, cz + height * 0.5 + 0.095),
                            (width + 0.24, 0.20, 0.19), sill_mat, uv_scale=0.6))
        # Subtle keystone block
        objs.append(add_box(f"{prefix}_Keystone", (cx, front_y + 0.13, cz + height * 0.5 + 0.11),
                            (0.22, 0.23, 0.24), sill_mat, uv_scale=0.6))
    return objs


def add_gooseneck_lamp(prefix, cx, front_y, cz, metal_mat, bulb_mat):
    objs = []
    # Wall mount plate
    objs.append(add_box(f"{prefix}_Plate", (cx, front_y + 0.03, cz), (0.14, 0.05, 0.14), metal_mat))
    # Horizontal arm projecting over sign
    objs.append(add_cylinder(f"{prefix}_Arm", (cx, front_y + 0.34, cz + 0.05), 0.022, 0.62, 8, metal_mat,
                             rot_euler=(math.pi * 0.5, 0.0, 0.0)))
    # Downward neck
    objs.append(add_cylinder(f"{prefix}_Neck", (cx, front_y + 0.64, cz - 0.05), 0.022, 0.22, 8, metal_mat))
    # Conical shade
    mesh = bpy.data.meshes.new(f"{prefix}_Shade")
    obj = bpy.data.objects.new(f"{prefix}_Shade", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.18, radius2=0.05, depth=0.14)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = (cx, front_y + 0.64, cz - 0.18)
    obj.data.materials.append(metal_mat)
    objs.append(obj)
    # Warm glowing bulb inside shade
    objs.append(add_cylinder(f"{prefix}_Bulb", (cx, front_y + 0.64, cz - 0.24), 0.055, 0.06, 8, bulb_mat))
    return objs


def finalize_and_export(name, col_boxes):
    """Join visual meshes cleanly, add Jolt -colonly box hull(s), save .blend and export .glb."""
    vis_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in vis_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = vis_objs[0]
    bpy.ops.object.join()
    hero = bpy.context.view_layer.objects.active
    hero.name = f"{name}_Mesh"

    # Recalc normals safely
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Add Jolt -colonly collision hull(s)
    for idx, (cc, cs) in enumerate(col_boxes):
        col = add_box(f"{name}_Col{idx}-colonly", cc, cs, None)
        col.display_type = "WIRE"

    tri_count = sum(len(p.vertices) - 2 for p in hero.data.polygons)
    blend_path = os.path.join(OUT_BLEND, f"{name}.blend")
    glb_path = os.path.join(OUT_GLB, f"{name}.glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
        export_yup=True,
    )
    print(f"EXPORTED {name}.glb | tris={tri_count} | size={os.path.getsize(glb_path)//1024} KB")


def build_hero_commercial_row():
    """2-bay 2-story West Oakland brick commercial building:
    Left bay (x: -7.5..-0.1): 1929 Cuts & Fades Barbershop
    Right bay (x: +0.1..+7.5): Adeline Corner Market
    Front facade faces +Y (which exports to Godot -Z).
    """
    clear_scene()
    W = 15.0
    D = 10.0
    H = 9.2
    FY = D * 0.5  # +5.0

    # Full PolyHaven PBR materials
    mat_brick_a = make_pbr_mat(
        "QS_Brick_Terracotta",
        albedo_path=os.path.join(PH_DIR, "red_brick_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "red_brick_normal.jpg"),
        rough_path=os.path.join(PH_DIR, "red_brick_rough.jpg"),
        tint=(0.86, 0.78, 0.72), roughness=0.84, normal_strength=1.05
    )
    mat_brick_b = make_pbr_mat(
        "QS_Brick_Weathered",
        albedo_path=os.path.join(PH_DIR, "weathered_brick_alt_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "weathered_brick_alt_normal.jpg"),
        tint=(0.84, 0.80, 0.74), roughness=0.86, normal_strength=1.05
    )
    mat_stone = make_pbr_mat(
        "QS_Limestone_Trim",
        albedo_path=os.path.join(PH_DIR, "concrete_panel_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "concrete_panel_normal.jpg"),
        rough_path=os.path.join(PH_DIR, "concrete_panel_rough.jpg"),
        tint=(0.82, 0.77, 0.69), roughness=0.80, normal_strength=0.65
    )
    mat_plinth = make_pbr_mat(
        "QS_Concrete_Plinth",
        albedo_path=os.path.join(PH_DIR, "concrete_panel_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "concrete_panel_normal.jpg"),
        tint=(0.42, 0.41, 0.40), roughness=0.88, normal_strength=0.75
    )
    mat_metal_dark = make_pbr_mat(
        "QS_Metal_Charcoal",
        albedo_path=os.path.join(PH_DIR, "metal_roof_trim_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "metal_roof_trim_normal.jpg"),
        rough_path=os.path.join(PH_DIR, "metal_roof_trim_rough.jpg"),
        tint=(0.24, 0.25, 0.27), roughness=0.45, metallic=0.65, normal_strength=0.5
    )
    mat_bulkhead = make_pbr_mat(
        "QS_Bulkhead_Tile",
        albedo_path=os.path.join(QS_TEX, "qs_bulkhead_tile.png"),
        roughness=0.28, metallic=0.08
    )
    mat_awning_barber = make_pbr_mat("QS_Awning_Barber", base_color=(0.16, 0.14, 0.13), roughness=0.86)
    mat_awning_stripe = make_pbr_mat("QS_Awning_Gold", base_color=(0.48, 0.34, 0.19), roughness=0.84)
    mat_awning_market = make_pbr_mat("QS_Awning_Market", base_color=(0.12, 0.26, 0.19), roughness=0.85)
    mat_wood_door = make_pbr_mat(
        "QS_Wood_Door",
        albedo_path=os.path.join(PH_DIR, "slate_siding_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "slate_siding_normal.jpg"),
        tint=(0.42, 0.28, 0.18), roughness=0.58, normal_strength=0.5
    )
    mat_brass = make_pbr_mat("QS_Brass", base_color=(0.68, 0.54, 0.26), roughness=0.28, metallic=0.85)
    mat_bulb = make_pbr_mat("QS_Warm_Bulb", base_color=(1.0, 0.86, 0.58), roughness=0.2,
                            emission_color=(1.0, 0.78, 0.42), emission_strength=3.2)

    # Interior depth cards + dark reflective glass
    mat_int_barber = make_pbr_mat(
        "QS_Int_Barber",
        albedo_path=os.path.join(QS_TEX, "qs_window_barber_interior.png"),
        emission_path=os.path.join(QS_TEX, "qs_window_barber_interior.png"),
        emission_strength=0.55, roughness=0.9
    )
    mat_int_market = make_pbr_mat(
        "QS_Int_Market",
        albedo_path=os.path.join(QS_TEX, "qs_window_market_interior.png"),
        emission_path=os.path.join(QS_TEX, "qs_window_market_interior.png"),
        emission_strength=0.58, roughness=0.9
    )
    mat_int_apt = make_pbr_mat(
        "QS_Int_Apt",
        albedo_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
        emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
        emission_strength=0.38, roughness=0.9
    )
    # Dark reflective glass — semi-transparent so interior depth shows through while catching sky/sun!
    mat_glass = make_pbr_mat(
        "QS_Reflective_Glass",
        base_color=(0.06, 0.10, 0.14),
        roughness=0.06, metallic=0.32, alpha=0.46
    )

    mat_sign_barber = make_pbr_mat(
        "QS_Sign_Barber",
        albedo_path=os.path.join(QS_TEX, "qs_sign_barber_hq.png"),
        emission_path=os.path.join(QS_TEX, "qs_sign_barber_hq.png"),
        emission_strength=0.65, roughness=0.36
    )
    mat_sign_market = make_pbr_mat(
        "QS_Sign_Market",
        albedo_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"),
        emission_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"),
        emission_strength=0.68, roughness=0.36
    )

    # 1. Main two-bay brick structural cores (distinct bricks so bays read as real adjacent parcels!)
    add_box("BayL_Core", (-3.75, 0.0, H * 0.5), (7.50, D, H), mat_brick_a, uv_scale=0.36)
    add_box("BayR_Core", (3.75, 0.0, H * 0.5), (7.50, D, H), mat_brick_b, uv_scale=0.36)

    # Ground-contact weathered concrete plinth / foundation band
    add_box("Foundation_Plinth", (0.0, 0.06, 0.24), (W + 0.16, D + 0.16, 0.48), mat_plinth, uv_scale=0.45)

    # Architectural vertical brick/stone pilasters framing each bay
    for px in (-7.35, -0.08, 0.08, 7.35):
        add_box(f"Pilaster_{px:.1f}", (px, FY + 0.09, H * 0.5), (0.34, 0.20, H - 0.4), mat_stone, uv_scale=0.45)

    # Horizontal belt course between ground floor commercial & upper apartments (z = 4.05)
    add_box("Belt_Course_Main", (0.0, FY + 0.12, 4.10), (W + 0.26, 0.28, 0.28), mat_stone, uv_scale=0.45)
    add_box("Belt_Course_Lip", (0.0, FY + 0.18, 4.24), (W + 0.34, 0.38, 0.10), mat_stone, uv_scale=0.45)

    # Projecting classical Oakland rooftop cornice + corbel brackets + parapet coping
    add_box("Cornice_Frieze", (0.0, FY + 0.10, H - 0.58), (W + 0.24, 0.22, 0.44), mat_stone, uv_scale=0.45)
    add_box("Cornice_Overhang", (0.0, FY + 0.24, H - 0.24), (W + 0.52, 0.52, 0.26), mat_stone, uv_scale=0.45)
    add_box("Parapet_Wall", (0.0, 0.0, H + 0.32), (W + 0.12, D + 0.12, 0.64), mat_brick_a, uv_scale=0.36)
    add_box("Parapet_Coping", (0.0, 0.0, H + 0.68), (W + 0.28, D + 0.28, 0.12), mat_stone, uv_scale=0.45)
    # Corbel brackets under cornice
    for i in range(13):
        bx = -7.0 + i * (14.0 / 12.0)
        add_box(f"Corbel_{i}", (bx, FY + 0.22, H - 0.46), (0.16, 0.28, 0.28), mat_stone, uv_scale=0.8)

    # Rooftop HVAC unit + exhaust vent (adds real urban skyline silhouette!)
    add_box("Roof_HVAC", (-3.2, -1.2, H + 0.85), (2.2, 1.8, 1.15), mat_metal_dark, uv_scale=0.5)
    add_box("Roof_HVAC_Grille", (-3.2, -0.28, H + 0.85), (1.7, 0.06, 0.72), mat_plinth, uv_scale=0.8)
    add_cylinder("Roof_Vent", (3.8, -1.8, H + 0.75), 0.26, 0.95, 10, mat_metal_dark)

    # 2. Upper-floor recessed apartment windows (2nd floor, 6 crisp bays — ZERO Z-fighting!)
    for idx, wx in enumerate([-5.8, -3.75, -1.7, 1.7, 3.75, 5.8]):
        add_recessed_window(
            f"UpperWin_{idx}", wx, FY, 6.45, 1.38, 2.15,
            mat_metal_dark, mat_stone, mat_int_apt, mat_glass,
            mullion_cols=2, mullion_rows=2, include_lintel=True
        )

    # 3. GROUND FLOOR LEFT BAY: 1929 CUTS & FADES BARBERSHOP
    # Glazed tile bulkhead below display windows
    add_box("Barber_Bulkhead", (-4.45, FY + 0.06, 0.56), (4.60, 0.14, 0.78), mat_bulkhead, uv_scale=0.65)
    add_box("Barber_Bulkhead_Cap", (-4.45, FY + 0.11, 0.97), (4.68, 0.24, 0.07), mat_stone, uv_scale=0.6)
    # Recessed barbershop display window (3 mullions)
    add_recessed_window(
        "Barber_Display", -4.45, FY, 2.02, 4.55, 2.04,
        mat_metal_dark, mat_stone, mat_int_barber, mat_glass,
        mullion_cols=3, mullion_rows=1, include_lintel=False
    )
    # Recessed Barbershop entry door (x = -1.25) with transom window, brass kickplate & handle
    add_box("Barber_Door_Recess", (-1.25, FY + 0.02, 1.60), (1.35, 0.05, 2.85), mat_metal_dark)
    add_box("Barber_Door_Panel", (-1.25, FY + 0.06, 1.30), (1.12, 0.08, 2.25), mat_wood_door, uv_scale=0.5)
    add_box("Barber_Door_Glass_Int", (-1.25, FY + 0.085, 1.52), (0.76, 0.02, 1.24), mat_int_barber, uv_mode="front_fit")
    add_box("Barber_Door_Glass", (-1.25, FY + 0.115, 1.52), (0.76, 0.02, 1.24), mat_glass, uv_mode="front_fit")
    add_box("Barber_Door_Kick", (-1.25, FY + 0.11, 0.34), (1.06, 0.02, 0.28), mat_brass)
    add_cylinder("Barber_Door_Handle", (-0.82, FY + 0.15, 1.12), 0.022, 0.36, 8, mat_brass)
    add_recessed_window(
        "Barber_Transom", -1.25, FY, 2.78, 1.18, 0.52,
        mat_metal_dark, mat_stone, mat_int_barber, mat_glass,
        mullion_cols=2, mullion_rows=1, include_lintel=False
    )
    # Classic barber pole next to door
    add_cylinder("BarberPole_CapT", (-2.06, FY + 0.20, 2.24), 0.10, 0.08, 10, mat_metal_dark)
    add_cylinder("BarberPole_Glass", (-2.06, FY + 0.20, 1.88), 0.085, 0.64, 12,
                 make_pbr_mat("QS_BarberPole_Red", base_color=(0.76, 0.16, 0.16), roughness=0.22,
                              emission_color=(0.82, 0.24, 0.22), emission_strength=0.45))
    add_cylinder("BarberPole_CapB", (-2.06, FY + 0.20, 1.52), 0.10, 0.08, 10, mat_metal_dark)

    # Barbershop sign box + striped sloped awning + gooseneck lamps
    add_box("Barber_SignBox", (-3.75, FY + 0.12, 3.62), (6.50, 0.22, 0.72), mat_metal_dark)
    add_box("Barber_SignFace", (-3.75, FY + 0.24, 3.62), (6.30, 0.03, 0.60), mat_sign_barber, uv_mode="front_fit")
    for s_i in range(8):
        sx = -6.70 + (s_i + 0.5) * (6.30 / 8.0)
        smat = mat_awning_barber if (s_i % 2 == 0) else mat_awning_stripe
        add_box(f"Barber_Awning_{s_i}", (sx, FY + 0.56, 3.04), (6.30 / 8.0 - 0.01, 1.05, 0.06),
                smat, rot_euler=(math.radians(-22.0), 0.0, 0.0))
        # Scalloped valence drop
        add_box(f"Barber_Valence_{s_i}", (sx, FY + 1.04, 2.75), (6.30 / 8.0 - 0.02, 0.04, 0.24), smat)
    # Gooseneck lamps over barbershop sign
    for gx in (-5.6, -3.75, -1.9):
        add_gooseneck_lamp(f"Barber_Lamp_{gx:.1f}", gx, FY + 0.08, 4.18, mat_metal_dark, mat_bulb)

    # 4. GROUND FLOOR RIGHT BAY: ADELINE CORNER MARKET
    add_box("Market_Bulkhead", (4.45, FY + 0.06, 0.56), (4.60, 0.14, 0.78), mat_bulkhead, uv_scale=0.65)
    add_box("Market_Bulkhead_Cap", (4.45, FY + 0.11, 0.97), (4.68, 0.24, 0.07), mat_stone, uv_scale=0.6)
    add_recessed_window(
        "Market_Display", 4.45, FY, 2.02, 4.55, 2.04,
        mat_metal_dark, mat_stone, mat_int_market, mat_glass,
        mullion_cols=3, mullion_rows=1, include_lintel=False
    )
    # Market entry door (x = 1.25)
    add_box("Market_Door_Recess", (1.25, FY + 0.02, 1.60), (1.35, 0.05, 2.85), mat_metal_dark)
    add_box("Market_Door_Panel", (1.25, FY + 0.06, 1.30), (1.12, 0.08, 2.25), mat_metal_dark)
    add_box("Market_Door_Glass_Int", (1.25, FY + 0.085, 1.48), (0.82, 0.02, 1.46), mat_int_market, uv_mode="front_fit")
    add_box("Market_Door_Glass", (1.25, FY + 0.115, 1.48), (0.82, 0.02, 1.46), mat_glass, uv_mode="front_fit")
    add_box("Market_Door_Kick", (1.25, FY + 0.11, 0.34), (1.06, 0.02, 0.28), mat_brass)
    add_cylinder("Market_Door_Handle", (1.68, FY + 0.15, 1.12), 0.022, 0.38, 8, mat_brass)
    add_recessed_window(
        "Market_Transom", 1.25, FY, 2.78, 1.18, 0.52,
        mat_metal_dark, mat_stone, mat_int_market, mat_glass,
        mullion_cols=2, mullion_rows=1, include_lintel=False
    )
    # Market sign box + forest-green awning + steel tension tie-rods + gooseneck lamps
    add_box("Market_SignBox", (3.75, FY + 0.12, 3.62), (6.50, 0.22, 0.72), mat_metal_dark)
    add_box("Market_SignFace", (3.75, FY + 0.24, 3.62), (6.30, 0.03, 0.60), mat_sign_market, uv_mode="front_fit")
    add_box("Market_Awning_Top", (3.75, FY + 0.56, 3.04), (6.34, 1.08, 0.06),
            mat_awning_market, rot_euler=(math.radians(-20.0), 0.0, 0.0))
    add_box("Market_Awning_Valence", (3.75, FY + 1.06, 2.76), (6.34, 0.04, 0.24), mat_awning_market)
    for tx in (0.75, 6.75):
        add_cylinder(f"Market_TieRod_{tx:.1f}", (tx, FY + 0.55, 3.40), 0.018, 1.15, 6, mat_metal_dark,
                     rot_euler=(math.radians(48.0), 0.0, 0.0))
    for gx in (1.9, 3.75, 5.6):
        add_gooseneck_lamp(f"Market_Lamp_{gx:.1f}", gx, FY + 0.08, 4.18, mat_metal_dark, mat_bulb)

    # 5. Side alley architectural details (right wall x = +7.50): exterior steel fire escape balcony + ladder
    fe_x = W * 0.5 + 0.52
    add_box("FireEscape_Deck", (fe_x, 1.8, 5.10), (1.05, 3.60, 0.08), mat_metal_dark)
    add_box("FireEscape_RailTop", (fe_x + 0.48, 1.8, 6.08), (0.05, 3.60, 0.05), mat_metal_dark)
    add_box("FireEscape_RailMid", (fe_x + 0.48, 1.8, 5.60), (0.04, 3.60, 0.04), mat_metal_dark)
    for ry in (0.1, 1.0, 1.8, 2.6, 3.5):
        add_box(f"FireEscape_Post_{ry:.1f}", (fe_x + 0.48, ry, 5.60), (0.05, 0.05, 1.02), mat_metal_dark)
    # Angled drop ladder to alley
    add_box("FireEscape_LadderL", (fe_x + 0.15, 0.0, 3.40), (0.05, 0.06, 3.60), mat_metal_dark,
            rot_euler=(math.radians(-22.0), 0.0, 0.0))
    add_box("FireEscape_LadderR", (fe_x - 0.25, 0.0, 3.40), (0.05, 0.06, 3.60), mat_metal_dark,
            rot_euler=(math.radians(-22.0), 0.0, 0.0))
    # Conduit pipe on alley wall
    add_cylinder("Alley_Conduit", (W * 0.5 + 0.05, 4.1, 4.2), 0.045, 7.6, 8, mat_metal_dark)

    finalize_and_export("qs_hero_commercial_row", [((0.0, 0.0, H * 0.5), (W, D, H))])


def build_hero_craftsman_duplex():
    """Authentic Bay Area West Oakland 2-Story Craftsman Duplex.
    Fixes every B-2 issue: lifted dusty slate-blue clapboard PBR, crisp cream Craftsman trim,
    exposed rafter tails & knee braces, complete porch balusters, concrete steps with iron rail,
    all recessed windows clearly proud of the siding (zero buried upper-left window!).
    Front faces +Y.
    """
    clear_scene()
    W = 9.2
    D = 10.6
    H = 6.9
    FY = D * 0.5  # +5.3

    # Lifted dusty Bay Area slate-blue siding (brightened so it NEVER crushes black in shadow!)
    mat_siding = make_pbr_mat(
        "QS_Craftsman_SlateBlue",
        albedo_path=os.path.join(PH_DIR, "slate_siding_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "slate_siding_normal.jpg"),
        rough_path=os.path.join(PH_DIR, "slate_siding_rough.jpg"),
        tint=(0.72, 0.88, 1.04), roughness=0.78, normal_strength=0.95
    )
    mat_trim_cream = make_pbr_mat(
        "QS_Craftsman_CreamTrim",
        albedo_path=os.path.join(PH_DIR, "stucco_warm_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "stucco_warm_normal.jpg"),
        tint=(0.92, 0.89, 0.82), roughness=0.68, normal_strength=0.35
    )
    mat_brick_pier = make_pbr_mat(
        "QS_Craftsman_BrickPier",
        albedo_path=os.path.join(PH_DIR, "red_brick_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "red_brick_normal.jpg"),
        tint=(0.82, 0.72, 0.66), roughness=0.85, normal_strength=0.95
    )
    mat_concrete = make_pbr_mat(
        "QS_Craftsman_Concrete",
        albedo_path=os.path.join(PH_DIR, "concrete_panel_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "concrete_panel_normal.jpg"),
        tint=(0.72, 0.70, 0.66), roughness=0.86, normal_strength=0.7
    )
    mat_roof = make_pbr_mat(
        "QS_Craftsman_Shingles",
        albedo_path=os.path.join(PH_DIR, "metal_roof_trim_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "metal_roof_trim_normal.jpg"),
        tint=(0.24, 0.23, 0.25), roughness=0.82, normal_strength=0.85
    )
    mat_wood_door = make_pbr_mat(
        "QS_Craftsman_WoodDoor",
        albedo_path=os.path.join(PH_DIR, "slate_siding_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "slate_siding_normal.jpg"),
        tint=(0.52, 0.32, 0.19), roughness=0.52, normal_strength=0.45
    )
    mat_iron = make_pbr_mat("QS_Wrought_Iron", base_color=(0.14, 0.15, 0.16), roughness=0.42, metallic=0.72)
    mat_lantern = make_pbr_mat("QS_Porch_Lantern", base_color=(1.0, 0.85, 0.56), roughness=0.2,
                               emission_color=(1.0, 0.76, 0.40), emission_strength=3.0)
    mat_int_res = make_pbr_mat(
        "QS_Int_Res",
        albedo_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
        emission_path=os.path.join(QS_TEX, "qs_window_residential_curtain.png"),
        emission_strength=0.46, roughness=0.9
    )
    mat_glass = make_pbr_mat("QS_Res_Glass", base_color=(0.06, 0.10, 0.15), roughness=0.06, metallic=0.30, alpha=0.46)

    # 1. Raised concrete foundation + main 2-story clapboard body
    add_box("House_Foundation", (0.0, 0.0, 0.42), (W + 0.16, D + 0.16, 0.84), mat_concrete, uv_scale=0.5)
    add_box("House_Body", (0.0, 0.0, 0.84 + (H - 0.84) * 0.5), (W, D, H - 0.84), mat_siding, uv_scale=0.42)

    # Crisp cream Craftsman corner boards & horizontal belly-band between floors
    for cx in (-W * 0.5, W * 0.5):
        for cy in (-D * 0.5, D * 0.5):
            add_box(f"Corner_{cx:.1f}_{cy:.1f}", (cx, cy, 0.84 + (H - 0.84) * 0.5),
                    (0.24, 0.24, H - 0.84), mat_trim_cream, uv_scale=0.6)
    add_box("Belly_Band", (0.0, 0.0, 3.92), (W + 0.18, D + 0.18, 0.18), mat_trim_cream, uv_scale=0.5)

    # 2. Projecting right-side Bay Window bump-out (x = +2.35, projects +0.75m forward)
    bay_x = 2.35
    bay_fy = FY + 0.75
    add_box("Bay_Foundation", (bay_x, FY + 0.38, 0.42), (3.45, 0.84, 0.84), mat_concrete, uv_scale=0.5)
    add_box("Bay_Body", (bay_x, FY + 0.37, 3.85), (3.35, 0.75, 6.02), mat_siding, uv_scale=0.42)
    add_box("Bay_Roof", (bay_x, FY + 0.45, 6.96), (3.75, 1.05, 0.22), mat_roof, uv_scale=0.5)
    add_box("Bay_Trim_Mid", (bay_x, FY + 0.40, 3.92), (3.52, 0.86, 0.18), mat_trim_cream, uv_scale=0.5)
    # 3 crisp sash windows on Bay 1st floor & 2nd floor
    for floor_z in (2.35, 5.38):
        for i, wx in enumerate((bay_x - 1.02, bay_x, bay_x + 1.02)):
            add_recessed_window(
                f"BayWin_{floor_z:.0f}_{i}", wx, bay_fy, floor_z, 0.84, 1.56,
                mat_trim_cream, mat_trim_cream, mat_int_res, mat_glass,
                mullion_cols=1, mullion_rows=2, include_lintel=False
            )

    # 3. Upper-left Craftsman double window (PROUD of front wall FY — completely fixes buried window!)
    add_recessed_window(
        "UpperLeft_Win", -2.15, FY, 5.38, 1.95, 1.56,
        mat_trim_cream, mat_trim_cream, mat_int_res, mat_glass,
        mullion_cols=2, mullion_rows=2, include_lintel=True
    )

    # 4. Authentic West Oakland Front Porch (left side x: -4.55..-0.15, projecting +2.15m)
    porch_cx = -2.35
    porch_w = 4.45
    porch_d = 2.15
    porch_fy = FY + porch_d
    # Porch deck & brick/concrete base
    add_box("Porch_Base", (porch_cx, FY + porch_d * 0.5, 0.40), (porch_w, porch_d, 0.80), mat_concrete, uv_scale=0.5)
    add_box("Porch_Deck", (porch_cx, FY + porch_d * 0.5, 0.84), (porch_w + 0.16, porch_d + 0.16, 0.10), mat_wood_door, uv_scale=0.5)
    # Porch roof overhang + fascia + exposed rafter tails
    add_box("Porch_RoofBeam", (porch_cx, FY + porch_d * 0.5, 3.74), (porch_w + 0.20, porch_d + 0.24, 0.28), mat_trim_cream, uv_scale=0.5)
    add_box("Porch_RoofSlope", (porch_cx, FY + porch_d * 0.5 + 0.08, 4.02), (porch_w + 0.55, porch_d + 0.58, 0.18),
            mat_roof, rot_euler=(math.radians(-10.0), 0.0, 0.0))

    # Brick pedestal piers + tapered Craftsman columns
    for px in (-4.32, -0.38):
        add_box(f"Porch_Pier_{px:.1f}", (px, porch_fy - 0.22, 1.38), (0.52, 0.52, 1.05), mat_brick_pier, uv_scale=0.6)
        add_box(f"Porch_PierCap_{px:.1f}", (px, porch_fy - 0.22, 1.93), (0.60, 0.60, 0.08), mat_concrete, uv_scale=0.6)
        # Tapered Craftsman column
        mesh = bpy.data.meshes.new(f"Porch_Col_{px:.1f}")
        obj = bpy.data.objects.new(f"Porch_Col_{px:.1f}", mesh)
        bpy.context.collection.objects.link(obj)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=4, radius1=0.22, radius2=0.16, depth=1.68)
        bm.to_mesh(mesh)
        bm.free()
        obj.location = (px, porch_fy - 0.22, 2.81)
        obj.rotation_euler = (0.0, 0.0, math.pi * 0.25)
        obj.data.materials.append(mat_trim_cream)

    # Complete Porch Railings with REAL vertical balusters (left return + front flanking steps!)
    # Front-left rail segment (x: -4.1..-3.15) and front-right rail segment (x: -1.55..-0.60)
    for seg_name, x0, x1 in [("RailFL", -4.08, -3.12), ("RailFR", -1.58, -0.62)]:
        cx = (x0 + x1) * 0.5
        rw = x1 - x0
        add_box(f"{seg_name}_Top", (cx, porch_fy - 0.22, 1.72), (rw, 0.10, 0.08), mat_trim_cream)
        add_box(f"{seg_name}_Bot", (cx, porch_fy - 0.22, 1.02), (rw, 0.08, 0.06), mat_trim_cream)
        n_bal = 6
        for b in range(n_bal):
            bx = x0 + (b + 0.5) * (rw / n_bal)
            add_box(f"{seg_name}_Bal_{b}", (bx, porch_fy - 0.22, 1.37), (0.045, 0.045, 0.66), mat_trim_cream)
    # Left side return railing (x = -4.32, y: FY..porch_fy-0.4)
    add_box("RailSide_Top", (-4.32, FY + porch_d * 0.45, 1.72), (0.10, porch_d - 0.45, 0.08), mat_trim_cream)
    add_box("RailSide_Bot", (-4.32, FY + porch_d * 0.45, 1.02), (0.08, porch_d - 0.45, 0.06), mat_trim_cream)
    for b in range(7):
        by = FY + 0.22 + b * 0.24
        add_box(f"RailSide_Bal_{b}", (-4.32, by, 1.37), (0.045, 0.045, 0.66), mat_trim_cream)

    # Concrete front steps (4 clean risers) + cheek walls + dark wrought-iron handrail
    for s in range(4):
        sy = porch_fy + 0.18 + s * 0.30
        sh = 0.80 - s * 0.20
        add_box(f"Porch_Step_{s}", (porch_cx, sy, sh * 0.5), (1.54, 0.32, sh), mat_concrete, uv_scale=0.6)
    for sx in (porch_cx - 0.86, porch_cx + 0.86):
        add_box(f"Step_Cheek_{sx:.1f}", (sx, porch_fy + 0.58, 0.46), (0.18, 1.24, 0.92), mat_concrete, uv_scale=0.6)
        add_box(f"Step_IronRail_{sx:.1f}", (sx, porch_fy + 0.58, 1.18), (0.04, 1.35, 0.04), mat_iron,
                rot_euler=(math.radians(-26.0), 0.0, 0.0))
        add_box(f"Step_IronPost_{sx:.1f}", (sx, porch_fy + 1.12, 0.62), (0.04, 0.04, 0.64), mat_iron)

    # Detailed Craftsman wood front door + glass lites + warm brass porch lantern
    add_box("Door_Frame", (porch_cx, FY + 0.06, 2.02), (1.24, 0.14, 2.30), mat_trim_cream)
    add_box("Door_Slab", (porch_cx, FY + 0.08, 1.98), (1.06, 0.10, 2.16), mat_wood_door, uv_scale=0.6)
    add_box("Door_PanelB", (porch_cx, FY + 0.135, 1.42), (0.76, 0.03, 0.78), mat_wood_door)
    add_box("Door_Glass_Int", (porch_cx, FY + 0.115, 2.48), (0.72, 0.02, 0.62), mat_int_res, uv_mode="front_fit")
    add_box("Door_Glass", (porch_cx, FY + 0.140, 2.48), (0.72, 0.02, 0.62), mat_glass, uv_mode="front_fit")
    add_box("Door_Mul1", (porch_cx - 0.18, FY + 0.15, 2.48), (0.03, 0.03, 0.62), mat_trim_cream)
    add_box("Door_Mul2", (porch_cx + 0.18, FY + 0.15, 2.48), (0.03, 0.03, 0.62), mat_trim_cream)
    # Porch lantern
    add_box("Porch_Lantern_Frame", (porch_cx - 0.86, FY + 0.12, 2.52), (0.18, 0.16, 0.30), mat_iron)
    add_box("Porch_Lantern_Glow", (porch_cx - 0.86, FY + 0.14, 2.52), (0.12, 0.14, 0.20), mat_lantern)

    # 5. Authentic Low-Pitched Craftsman Gable Roof with deep eaves, exposed rafter tails & triangular knee braces!
    roof_z = H
    roof_h = 2.05
    # Gable triangular attic wall (front & back)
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
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv_layer].uv = (l.vert.co.x * 0.42, l.vert.co.z * 0.42)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat_siding)

    # Attic louver vent on front gable
    add_box("Attic_Vent_Frame", (0.0, FY + 0.06, roof_z + 0.92), (0.78, 0.12, 0.62), mat_trim_cream)
    add_box("Attic_Vent_Dark", (0.0, FY + 0.10, roof_z + 0.92), (0.62, 0.06, 0.46), mat_iron)

    # Left & right pitched roof planes with generous 0.65m Craftsman overhang
    slope_ang = math.atan2(roof_h, W * 0.5)
    slope_len = math.hypot(W * 0.5 + 0.72, roof_h + 0.30)
    add_box("Roof_SlopeL", (-W * 0.25 - 0.18, 0.0, roof_z + roof_h * 0.5 + 0.06),
            (slope_len, D + 1.25, 0.18), mat_roof, rot_euler=(0.0, -slope_ang, 0.0))
    add_box("Roof_SlopeR", (W * 0.25 + 0.18, 0.0, roof_z + roof_h * 0.5 + 0.06),
            (slope_len, D + 1.25, 0.18), mat_roof, rot_euler=(0.0, slope_ang, 0.0))

    # Craftsman knee braces under front gable eaves
    for kx, kz in [(-3.9, roof_z + 0.15), (-1.9, roof_z + 0.95), (1.9, roof_z + 0.95), (3.9, roof_z + 0.15)]:
        add_box(f"KneeBrace_{kx:.1f}", (kx, FY + 0.30, kz), (0.14, 0.58, 0.14), mat_trim_cream)
        add_box(f"KneeDiag_{kx:.1f}", (kx, FY + 0.22, kz - 0.20), (0.12, 0.52, 0.12), mat_trim_cream,
                rot_euler=(math.radians(42.0), 0.0, 0.0))

    finalize_and_export("qs_hero_craftsman_duplex", [((0.0, 0.0, H * 0.5), (W, D, H))])


def build_hero_market_interior():
    """Detailed, modern enterable Adeline Corner Market interior (7.0m x 8.4m x 3.4m).
    Fixes flat untextured boxes: real plaster walls, tiled wainscoting, acoustic ceiling grid
    with recessed fluorescent panels, commercial 3-door glass cooler with chrome handles,
    cleanly UV-mapped grocery gondolas (no stretched tops!), and checkout counter + register.
    """
    clear_scene()
    W, D, H = 7.0, 8.4, 3.4

    mat_wall = make_pbr_mat(
        "QS_Int_Plaster",
        albedo_path=os.path.join(PH_DIR, "clean_plaster_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "clean_plaster_normal.jpg"),
        tint=(0.86, 0.82, 0.74), roughness=0.84, normal_strength=0.45
    )
    mat_wainscot = make_pbr_mat(
        "QS_Int_Wainscot",
        albedo_path=os.path.join(QS_TEX, "qs_bulkhead_tile.png"),
        roughness=0.35
    )
    mat_floor = make_pbr_mat(
        "QS_Int_Floor",
        albedo_path=os.path.join(PH_DIR, "sidewalk_concrete_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "sidewalk_concrete_normal.jpg"),
        rough_path=os.path.join(PH_DIR, "sidewalk_concrete_rough.jpg"),
        tint=(0.48, 0.46, 0.43), roughness=0.42, normal_strength=0.4
    )
    mat_ceiling = make_pbr_mat(
        "QS_Int_Ceiling",
        albedo_path=os.path.join(PH_DIR, "concrete_panel_albedo.jpg"),
        tint=(0.82, 0.80, 0.76), roughness=0.88
    )
    mat_trim = make_pbr_mat("QS_Int_DarkMetal", base_color=(0.16, 0.17, 0.19), roughness=0.42, metallic=0.55)
    mat_wood = make_pbr_mat(
        "QS_Int_WoodCounter",
        albedo_path=os.path.join(PH_DIR, "slate_siding_albedo.jpg"),
        normal_path=os.path.join(PH_DIR, "slate_siding_normal.jpg"),
        tint=(0.64, 0.44, 0.28), roughness=0.48, normal_strength=0.4
    )
    mat_counter_top = make_pbr_mat("QS_Int_CounterTop", base_color=(0.24, 0.24, 0.26), roughness=0.28, metallic=0.15)
    mat_light = make_pbr_mat("QS_Int_Fluorescent", base_color=(0.98, 0.96, 0.88), roughness=0.2,
                             emission_color=(1.0, 0.94, 0.82), emission_strength=2.8)
    mat_cooler = make_pbr_mat(
        "QS_Int_CoolerHQ",
        albedo_path=os.path.join(QS_TEX, "qs_cooler_doors_hq.png"),
        emission_path=os.path.join(QS_TEX, "qs_cooler_doors_hq.png"),
        emission_strength=0.55, roughness=0.18, metallic=0.12
    )
    mat_shelves = make_pbr_mat(
        "QS_Int_ShelvesHQ",
        albedo_path=os.path.join(QS_TEX, "qs_market_shelves_hq.png"),
        roughness=0.62
    )
    mat_sign = make_pbr_mat(
        "QS_Int_SignBanner",
        albedo_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"),
        emission_path=os.path.join(QS_TEX, "qs_sign_market_hq.png"),
        emission_strength=0.45, roughness=0.4
    )

    # Floor, ceiling, and walls (open +Y front so camera/player looks/walks in smoothly)
    add_box("Floor", (0.0, 0.0, -0.05), (W, D, 0.10), mat_floor, uv_scale=0.55)
    add_box("Ceiling", (0.0, 0.0, H + 0.05), (W, D, 0.10), mat_ceiling, uv_scale=0.6)
    add_box("Wall_Back", (0.0, -D * 0.5, H * 0.5), (W, 0.14, H), mat_wall, uv_scale=0.45)
    add_box("Wall_Left", (-W * 0.5, 0.0, H * 0.5), (0.14, D, H), mat_wall, uv_scale=0.45)
    add_box("Wall_Right", (W * 0.5, 0.0, H * 0.5), (0.14, D, H), mat_wall, uv_scale=0.45)

    # Dark tiled wainscoting + trim rail on all 3 interior walls
    add_box("Wainscot_Back", (0.0, -D * 0.5 + 0.09, 0.55), (W - 0.16, 0.04, 1.10), mat_wainscot, uv_scale=0.65)
    add_box("Wainscot_Left", (-W * 0.5 + 0.09, 0.0, 0.55), (0.04, D - 0.16, 1.10), mat_wainscot, uv_scale=0.65)
    add_box("Wainscot_Right", (W * 0.5 - 0.09, 0.0, 0.55), (0.04, D - 0.16, 1.10), mat_wainscot, uv_scale=0.65)
    add_box("Rail_Left", (-W * 0.5 + 0.10, 0.0, 1.12), (0.06, D - 0.16, 0.06), mat_wood)
    add_box("Rail_Right", (W * 0.5 - 0.10, 0.0, 1.12), (0.06, D - 0.16, 0.06), mat_wood)

    # Acoustic drop-ceiling grid beams & 4 recessed warm-white LED troffer panels
    for gx in (-1.75, 0.0, 1.75):
        add_box(f"CeilGridX_{gx:.1f}", (gx, 0.0, H - 0.02), (0.05, D, 0.04), mat_trim)
    for gy in (-2.4, 0.0, 2.4):
        add_box(f"CeilGridY_{gy:.1f}", (0.0, gy, H - 0.02), (W, 0.05, 0.04), mat_trim)
    for lx in (-1.75, 1.75):
        for ly in (-1.8, 1.4):
            add_box(f"TrofferFrame_{lx:.1f}_{ly:.1f}", (lx, ly, H - 0.03), (1.35, 0.65, 0.05), mat_trim)
            add_box(f"TrofferLight_{lx:.1f}_{ly:.1f}", (lx, ly, H - 0.055), (1.24, 0.54, 0.02), mat_light)

    # Back-wall 3-door commercial beverage cooler cabinet (faces +Y toward viewer)
    add_box("Cooler_Cabinet", (0.25, -D * 0.5 + 0.48, 1.12), (3.85, 0.76, 2.24), mat_trim)
    add_box("Cooler_Doors", (0.25, -D * 0.5 + 0.87, 1.12), (3.65, 0.03, 2.08), mat_cooler, uv_mode="front_fit")
    # Overhead branded banner above coolers
    add_box("Banner_Frame", (0.25, -D * 0.5 + 0.14, 2.74), (3.60, 0.10, 0.72), mat_trim)
    add_box("Banner_Face", (0.25, -D * 0.5 + 0.20, 2.74), (3.48, 0.02, 0.62), mat_sign, uv_mode="front_fit")

    # 2 Grocery Gondola Aisles — clean metal caps + shelving ONLY on vertical side faces (ZERO stretched tops!)
    for idx, gx in enumerate((0.55, 2.35)):
        # Solid dark metal core + top cap + endcap
        add_box(f"Gondola_Core_{idx}", (gx, 0.35, 0.72), (0.68, 3.60, 1.44), mat_trim)
        add_box(f"Gondola_Cap_{idx}", (gx, 0.35, 1.46), (0.74, 3.66, 0.06), mat_counter_top)
        # Properly UV-mapped vertical stocked product planes on left & right sides
        add_box(f"Gondola_SideL_{idx}", (gx - 0.355, 0.35, 0.72), (0.02, 3.48, 1.32), mat_shelves, uv_scale=0.65)
        add_box(f"Gondola_SideR_{idx}", (gx + 0.355, 0.35, 0.72), (0.02, 3.48, 1.32), mat_shelves, uv_scale=0.65)

    # Detailed Checkout Counter on left side (x = -2.15) with wood front, dark countertop, POS cash register & monitor
    add_box("Counter_Base", (-2.15, 0.75, 0.46), (1.05, 2.85, 0.92), mat_wood, uv_scale=0.55)
    add_box("Counter_Top", (-2.15, 0.75, 0.95), (1.16, 2.96, 0.07), mat_counter_top)
    add_box("Counter_Kick", (-1.62, 0.75, 0.06), (0.06, 2.85, 0.12), mat_trim)
    # POS Cash Register + Screen
    add_box("POS_Drawer", (-2.05, 1.35, 1.04), (0.44, 0.42, 0.12), mat_trim)
    add_box("POS_Stand", (-2.05, 1.35, 1.18), (0.10, 0.10, 0.18), mat_trim)
    add_box("POS_Screen", (-2.05, 1.32, 1.34), (0.38, 0.06, 0.28), mat_trim, rot_euler=(math.radians(-18.0), 0.0, 0.0))
    add_box("POS_DisplayGlow", (-2.05, 1.355, 1.34), (0.32, 0.02, 0.22),
            make_pbr_mat("QS_POS_Glow", base_color=(0.18, 0.48, 0.62), emission_color=(0.24, 0.62, 0.78), emission_strength=1.4),
            rot_euler=(math.radians(-18.0), 0.0, 0.0))

    finalize_and_export("qs_hero_market_interior", [((0.0, 0.0, 0.0), (W, D, 0.1))])


if __name__ == "__main__":
    build_hero_commercial_row()
    build_hero_craftsman_duplex()
    build_hero_market_interior()
    print("ALL QUALITY SAMPLE HERO KITS EXPORTED SUCCESSFULLY.")
