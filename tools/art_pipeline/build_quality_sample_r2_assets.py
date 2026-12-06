"""Blender 4.5.17 LTS Quality Sample Revision 2 Asset Builder (Isolated in quality_sample/).
Builds:
  1. qs_hero_character_r2.glb  — Dressed modern streetwear protagonist (denim jacket over
     heather hoodie, dark jeans, sneakers, fitted cap, warm PBR skin, relaxed arms-down stance).
  2. qs_hero_sedan_r2.glb      — Sculpted modern American street sport-sedan (4.65m x 1.92m x 1.38m)
     with sloped fastback greenhouse, flared wheel arches, 4x 5-spoke alloy wheels, dark glass,
     LED headlights & crimson taillight bar, dual exhaust, metallic midnight paint, 1929 OAK plate.
  3. qs_bench_r2.glb           — Upright weathered oak & cast-iron sidewalk bench.
  4. qs_street_sign_r2.glb     — Oakland green street-name sign pole ('ADELINE ST').
  5. qs_chalkboard_r2.glb      — Sidewalk A-frame chalkboard ('1929 CUTS') for barbershop.
  6. qs_newsbox_r2.glb         — Weathered corner newspaper/magazine dispenser box.
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
QS_TEX = os.path.join(ROOT, "assets", "textures", "quality_sample")
OUT_GLB = os.path.join(ROOT, "assets", "models", "glb", "quality_sample")
OUT_BLEND = os.path.join(ROOT, "assets", "blender", "quality_sample")
os.makedirs(OUT_GLB, exist_ok=True)
os.makedirs(OUT_BLEND, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_img(path):
    if path and os.path.exists(path):
        img = bpy.data.images.load(path, check_existing=True)
        return img
    return None


def make_mat(name, base_color=(0.5, 0.5, 0.5), tex_path=None, roughness=0.72,
             metallic=0.0, emission_color=None, emission_strength=0.0, coat=0.0):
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
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.08
    if tex_path and os.path.exists(tex_path):
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = load_img(tex_path)
        nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (base_color[0], base_color[1], base_color[2], 1.0)
    if emission_strength > 0.0 and emission_color is not None:
        bsdf.inputs["Emission Color"].default_value = (emission_color[0], emission_color[1], emission_color[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_box(name, center, size, mat, rot=(0, 0, 0), bevel=0.0, uv_mode="box", uv_scale=1.0):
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
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        for l in f.loops:
            co = l.vert.co
            if uv_mode == "front_fit":
                u = 0.5 - (co.x / max(sx, 1e-4))
                v = (co.z / max(sz, 1e-4)) + 0.5
                l[uv].uv = (u, v)
            elif uv_mode == "back_fit":
                u = (co.x / max(sx, 1e-4)) + 0.5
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


def add_limb(name, p0, p1, r0, r1, mat, segs=12, smooth=True, uv_scale=2.2):
    """Create a tapered smooth cylindrical limb/torso segment from p0 to p1."""
    v0 = Vector(p0)
    v1 = Vector(p1)
    dv = v1 - v0
    length = dv.length
    mid = (v0 + v1) * 0.5
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                          radius1=r0, radius2=r1, depth=length)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            ang = math.atan2(co.y, co.x) / (2.0 * math.pi) + 0.5
            l[uv].uv = (ang * uv_scale, (co.z / max(length, 1e-4) + 0.5) * uv_scale)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = mid
    quat = dv.normalized().to_track_quat("Z", "Y")
    obj.rotation_euler = quat.to_euler()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_sphere(name, center, radii, mat, segs=16, rings=12, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    rx, ry, rz = radii
    for v in bm.verts:
        v.co.x *= rx
        v.co.y *= ry
        v.co.z *= rz
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = (co.x * 2.5 + 0.5, co.z * 2.5 + 0.5)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = center
    obj.rotation_euler = rot
    for p in mesh.polygons:
        p.use_smooth = True
    if mat:
        obj.data.materials.append(mat)
    return obj


def export_scene(name):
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
        filepath=glb_path,
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
        export_yup=True,
    )
    print(f"EXPORTED {name}.glb | tris={tris} | size={os.path.getsize(glb_path)//1024} KB")


def build_dressed_hero_character():
    """1.80m dressed modern West Oakland streetwear protagonist in relaxed arms-down stance.
    Front faces +Y (maps to Godot -Z). Feet grounded at z = 0.0.
    """
    clear_scene()
    mat_denim = make_mat("QS_R2_DenimJacket", tex_path=os.path.join(QS_TEX, "qs_r2_denim.png"), roughness=0.78)
    mat_hoodie = make_mat("QS_R2_Hoodie", tex_path=os.path.join(QS_TEX, "qs_r2_hoodie.png"), roughness=0.88)
    mat_jeans = make_mat("QS_R2_Jeans", tex_path=os.path.join(QS_TEX, "qs_r2_jeans.png"), roughness=0.84)
    mat_skin = make_mat("QS_R2_Skin", base_color=(0.42, 0.27, 0.19), roughness=0.62)
    mat_hair = make_mat("QS_R2_Hair", base_color=(0.08, 0.07, 0.06), roughness=0.86)
    mat_cap = make_mat("QS_R2_Cap", base_color=(0.11, 0.12, 0.15), roughness=0.82)
    mat_leather = make_mat("QS_R2_Belt", base_color=(0.14, 0.10, 0.08), roughness=0.45)
    mat_metal = make_mat("QS_R2_Snaps", base_color=(0.68, 0.66, 0.62), roughness=0.28, metallic=0.85)
    mat_sneaker_up = make_mat("QS_R2_SneakerUpper", base_color=(0.14, 0.15, 0.17), roughness=0.58)
    mat_sneaker_red = make_mat("QS_R2_SneakerAccent", base_color=(0.56, 0.14, 0.13), roughness=0.55)
    mat_sole = make_mat("QS_R2_SoleWhite", base_color=(0.86, 0.85, 0.82), roughness=0.68)

    # 1. STREET SNEAKERS (grounded cleanly at z = 0.0, natural relaxed stance)
    for side, fx, fy, fyaw in [("L", -0.115, 0.03, 0.10), ("R", 0.115, -0.02, -0.14)]:
        # White rubber midsole
        add_box(f"ShoeSole_{side}", (fx, fy + 0.045, 0.022), (0.105, 0.275, 0.042), mat_sole, rot=(0, 0, fyaw), bevel=0.014)
        # Sculpted upper & toe box
        add_box(f"ShoeUpper_{side}", (fx, fy + 0.035, 0.064), (0.098, 0.245, 0.068), mat_sneaker_up, rot=(0, 0, fyaw), bevel=0.022)
        add_sphere(f"ShoeToe_{side}", (fx, fy + 0.125, 0.056), (0.048, 0.062, 0.034), mat_sneaker_up, segs=12, rings=8)
        # Accent heel collar & laces
        add_box(f"ShoeAccent_{side}", (fx, fy - 0.045, 0.092), (0.092, 0.088, 0.045), mat_sneaker_red, rot=(0, 0, fyaw), bevel=0.015)
        add_box(f"ShoeLaces_{side}", (fx, fy + 0.070, 0.095), (0.055, 0.085, 0.015), mat_sole, rot=(0.25, 0, fyaw), bevel=0.005)

    # 2. TAILORED DARK STREETWEAR JEANS (relaxed natural contrapposto stance)
    # Left leg (slightly forward)
    add_limb("Calf_L", (-0.115, 0.015, 0.09), (-0.108, 0.010, 0.49), 0.064, 0.078, mat_jeans)
    add_limb("Thigh_L", (-0.108, 0.010, 0.48), (-0.095, 0.00, 0.90), 0.082, 0.104, mat_jeans)
    # Right leg (weight-bearing, slightly back)
    add_limb("Calf_R", (0.115, -0.030, 0.09), (0.108, -0.020, 0.49), 0.064, 0.078, mat_jeans)
    add_limb("Thigh_R", (0.108, -0.020, 0.48), (0.095, -0.005, 0.90), 0.082, 0.104, mat_jeans)
    # Pelvis / hips & leather belt with metallic buckle
    add_sphere("Pelvis", (0.0, -0.005, 0.92), (0.175, 0.118, 0.115), mat_jeans)
    add_limb("Belt", (0.0, -0.005, 0.96), (0.0, -0.005, 1.005), 0.174, 0.174, mat_leather, segs=18)
    add_box("BeltBuckle", (0.0, 0.168, 0.982), (0.055, 0.022, 0.044), mat_metal, bevel=0.004)

    # 3. LAYERED TORSO: HEATHER-GREY HOODIE UNDER OPEN DARK DENIM JACKET
    # Inner hoodie torso & lower ribbed hem peeking below jacket
    add_limb("Hoodie_Torso", (0.0, 0.005, 0.97), (0.0, 0.010, 1.44), 0.165, 0.185, mat_hoodie, segs=18)
    add_sphere("Hoodie_Chest", (0.0, 0.022, 1.32), (0.182, 0.125, 0.155), mat_hoodie)
    # Sculpted hoodie hood resting naturally behind collar/shoulders + drawstrings
    add_sphere("Hood_Back", (0.0, -0.095, 1.47), (0.135, 0.095, 0.085), mat_hoodie)
    add_limb("Drawstring_L", (-0.042, 0.132, 1.42), (-0.050, 0.145, 1.24), 0.006, 0.006, mat_sole, segs=6)
    add_limb("Drawstring_R", (0.042, 0.132, 1.42), (0.050, 0.145, 1.24), 0.006, 0.006, mat_sole, segs=6)

    # Outer open denim jacket (left & right front panels cleanly layered OVER hoodie with zero clipping)
    add_box("Jacket_Back", (0.0, -0.095, 1.24), (0.375, 0.105, 0.44), mat_denim, bevel=0.032, uv_scale=2.0)
    add_box("Jacket_FrontL", (-0.130, 0.078, 1.24), (0.148, 0.135, 0.43), mat_denim, bevel=0.028, uv_scale=2.0)
    add_box("Jacket_FrontR", (0.130, 0.078, 1.24), (0.148, 0.135, 0.43), mat_denim, bevel=0.028, uv_scale=2.0)
    # Smooth shoulder caps / denim yoke
    add_sphere("Jacket_ShoulderL", (-0.195, 0.0, 1.395), (0.084, 0.088, 0.076), mat_denim)
    add_sphere("Jacket_ShoulderR", (0.195, 0.0, 1.395), (0.084, 0.088, 0.076), mat_denim)
    # Folded denim collar lapels
    add_box("Collar_L", (-0.088, 0.092, 1.465), (0.075, 0.11, 0.068), mat_denim, rot=(0.25, -0.35, 0.2), bevel=0.014)
    add_box("Collar_R", (0.088, 0.092, 1.465), (0.075, 0.11, 0.068), mat_denim, rot=(0.25, 0.35, -0.2), bevel=0.014)
    # Chest flap pockets & metallic snap buttons
    for sx in (-0.122, 0.122):
        add_box(f"Pocket_{sx:.2f}", (sx, 0.150, 1.31), (0.082, 0.022, 0.090), mat_denim, bevel=0.008)
        add_sphere(f"PocketSnap_{sx:.2f}", (sx, 0.162, 1.335), (0.008, 0.005, 0.008), mat_metal, segs=8, rings=6)
    for bz in (1.10, 1.20, 1.30, 1.40):
        add_sphere(f"BtnL_{bz:.2f}", (-0.064, 0.148, bz), (0.007, 0.005, 0.007), mat_metal, segs=8, rings=6)

    # 4. RELAXED ARMS-DOWN IDLE STANCE (ZERO A-POSE! Natural downward hang, slight elbow bend, hands near thighs)
    # Left arm: shoulder (-0.215, 0.0, 1.40) -> elbow (-0.255, -0.025, 1.11) -> wrist (-0.232, 0.055, 0.85)
    add_limb("UpperArm_L", (-0.215, 0.0, 1.40), (-0.255, -0.025, 1.11), 0.068, 0.058, mat_denim)
    add_limb("ForeArm_L", (-0.255, -0.025, 1.11), (-0.232, 0.055, 0.85), 0.056, 0.044, mat_denim)
    add_limb("Cuff_L", (-0.236, 0.042, 0.89), (-0.228, 0.064, 0.835), 0.046, 0.042, mat_hoodie)
    add_sphere("Hand_L", (-0.222, 0.075, 0.79), (0.036, 0.044, 0.062), mat_skin, rot=(0.15, 0, -0.1))

    # Right arm: shoulder (0.215, 0.0, 1.40) -> elbow (0.258, -0.020, 1.11) -> wrist (0.238, 0.048, 0.85)
    add_limb("UpperArm_R", (0.215, 0.0, 1.40), (0.258, -0.020, 1.11), 0.068, 0.058, mat_denim)
    add_limb("ForeArm_R", (0.258, -0.020, 1.11), (0.238, 0.048, 0.85), 0.056, 0.044, mat_denim)
    add_limb("Cuff_R", (0.242, 0.036, 0.89), (0.234, 0.058, 0.835), 0.046, 0.042, mat_hoodie)
    add_sphere("Hand_R", (0.228, 0.068, 0.79), (0.036, 0.044, 0.062), mat_skin, rot=(0.15, 0, 0.1))

    # 5. NECK, HEAD, FACIAL STRUCTURE & FITTED STREET CAP (subtle confident turn)
    add_limb("Neck", (0.0, 0.0, 1.44), (0.0, 0.01, 1.56), 0.062, 0.056, mat_skin)
    add_sphere("Head_Cranium", (0.0, 0.015, 1.655), (0.088, 0.104, 0.118), mat_skin, segs=20, rings=14)
    add_sphere("Jaw", (0.0, 0.048, 1.595), (0.068, 0.072, 0.068), mat_skin, segs=14, rings=10)
    add_box("Nose", (0.0, 0.118, 1.645), (0.022, 0.026, 0.040), mat_skin, rot=(-0.22, 0, 0), bevel=0.008)
    # Grounded facial features: dark brows, eyes, and trimmed beard/goatee so close-up never reads as a blank oval
    for ex in (-0.032, 0.032):
        add_sphere(f"Eye_{ex:.2f}", (ex, 0.106, 1.662), (0.011, 0.008, 0.008), mat_hair, segs=8, rings=6)
        add_box(f"Brow_{ex:.2f}", (ex, 0.108, 1.678), (0.028, 0.008, 0.007), mat_hair, bevel=0.002)
    add_sphere("Goatee", (0.0, 0.092, 1.588), (0.038, 0.032, 0.026), mat_hair, segs=12, rings=8)
    add_box("Mustache", (0.0, 0.110, 1.612), (0.044, 0.012, 0.010), mat_hair, bevel=0.003)
    # Ears & hair/fade sides
    add_sphere("Ear_L", (-0.086, 0.010, 1.648), (0.016, 0.024, 0.032), mat_skin, segs=8, rings=6)
    add_sphere("Ear_R", (0.086, 0.010, 1.648), (0.016, 0.024, 0.032), mat_skin, segs=8, rings=6)
    add_sphere("Hair_Fade", (0.0, -0.008, 1.675), (0.090, 0.104, 0.085), mat_hair, segs=16, rings=10)
    # Fitted Oakland baseball cap + curved brim
    add_sphere("Cap_Crown", (0.0, 0.008, 1.705), (0.094, 0.108, 0.076), mat_cap, segs=18, rings=10)
    add_box("Cap_Brim", (0.0, 0.125, 1.696), (0.145, 0.115, 0.012), mat_cap, rot=(0.14, 0, 0), bevel=0.005)

    export_scene("qs_hero_character_r2")


def build_sculpted_hero_sedan():
    """Modern American street sport-sedan (4.65m long x 1.92m wide x 1.38m tall).
    Front faces +Y (maps to Godot -Z). Wheels grounded cleanly on z = 0.0.
    """
    clear_scene()
    # Deep metallic midnight-gunmetal automotive paint with clearcoat!
    mat_paint = make_mat("QS_R2_CarPaint", base_color=(0.11, 0.14, 0.19), roughness=0.14, metallic=0.82, coat=0.9)
    mat_trim = make_mat("QS_R2_CarTrim", base_color=(0.08, 0.08, 0.09), roughness=0.48, metallic=0.25)
    mat_chrome = make_mat("QS_R2_Chrome", base_color=(0.78, 0.80, 0.84), roughness=0.12, metallic=0.95)
    mat_glass = make_mat("QS_R2_CarGlass", base_color=(0.04, 0.06, 0.09), roughness=0.05, metallic=0.38, coat=0.8)
    mat_tire = make_mat("QS_R2_TireRubber", base_color=(0.028, 0.028, 0.032), roughness=0.90)
    mat_rim = make_mat("QS_R2_AlloyRim", base_color=(0.68, 0.70, 0.74), roughness=0.20, metallic=0.90)
    mat_brake = make_mat("QS_R2_BrakeRed", base_color=(0.55, 0.10, 0.10), roughness=0.35, metallic=0.55)
    mat_headlight = make_mat("QS_R2_Headlight", base_color=(0.98, 0.96, 0.90), roughness=0.10,
                             emission_color=(1.0, 0.94, 0.82), emission_strength=4.5)
    mat_taillight = make_mat("QS_R2_Taillight", base_color=(0.82, 0.08, 0.06), roughness=0.14,
                             emission_color=(1.0, 0.12, 0.08), emission_strength=3.6)
    mat_plate = make_mat("QS_R2_Plate", tex_path=os.path.join(QS_TEX, "qs_r2_plate.png"), roughness=0.35)

    # 1. SCULPTED MULTI-SECTION BODY PROFILE (extruded along X and tapered cleanly — real fastback sedan silhouette!)
    # Profile points in (Y, Z) from rear bumper (-2.30) to front bumper (+2.32):
    profile = [
        (-2.28, 0.28), (-2.32, 0.56), (-2.26, 0.88),  # Rear bumper & trunk vertical
        (-1.72, 0.94),                                 # Trunk deck
        (-0.98, 1.36),                                 # Rear fastback glass top
        (0.28, 1.38),                                  # Roofline
        (1.06, 0.94),                                  # Base of windshield
        (2.16, 0.82),                                  # Tapered front hood
        (2.32, 0.62), (2.30, 0.28),                    # Front nose & bumper
        (1.92, 0.22), (-1.92, 0.22),                   # Underbody sill
    ]
    mesh = bpy.data.meshes.new("Sedan_Body")
    obj = bpy.data.objects.new("Sedan_Body", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    half_w = 0.94
    # Build 4 X-slices (-half_w, -0.78, +0.78, +half_w) for real tumblehome (narrower cabin roof than lower fenders!)
    slices_x = [-0.94, -0.78, 0.78, 0.94]
    rings = []
    for sx in slices_x:
        ring = []
        is_outer = abs(sx) > 0.85
        for (py, pz) in profile:
            x_val = sx
            z_val = pz
            y_val = py
            # Taper cabin inward at roof & taper front/rear corners smoothly
            if pz > 0.96:
                x_val *= 0.82 if is_outer else 0.94
            if abs(py) > 2.05 and is_outer:
                x_val *= 0.91
                y_val *= 0.975
            if is_outer and pz > 0.80 and pz < 0.96:
                z_val -= 0.03
            ring.append(bm.verts.new((x_val, y_val, z_val)))
        rings.append(ring)

    n_pts = len(profile)
    for si in range(len(rings) - 1):
        r0, r1 = rings[si], rings[si + 1]
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    # Cap left & right side faces
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])

    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.045, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj.data.materials.append(mat_paint)

    # 2. SCULPTED HOOD POWER DOME, FLARED WHEEL ARCHES & LOWER ROCKERS
    add_box("Hood_Dome", (0.0, 1.54, 0.875), (0.88, 0.88, 0.045), mat_paint, rot=(-0.09, 0, 0), bevel=0.022)
    add_box("Rocker_L", (-0.93, 0.0, 0.25), (0.08, 2.25, 0.14), mat_trim, bevel=0.02)
    add_box("Rocker_R", (0.93, 0.0, 0.25), (0.08, 2.25, 0.14), mat_trim, bevel=0.02)
    # Subtle trunk lip spoiler
    add_box("Rear_Spoiler", (0.0, -2.18, 0.94), (1.68, 0.16, 0.05), mat_trim, rot=(0.18, 0, 0), bevel=0.015)

    # 3. DARK TINTED REFLECTIVE GLASS CABIN (Windshield, Rear Glass, Flush Side Windows + Black B-Pillars)
    add_box("Windshield", (0.0, 0.67, 1.15), (1.42, 0.88, 0.04), mat_glass, rot=(math.radians(-29.0), 0, 0), bevel=0.01)
    add_box("RearGlass", (0.0, -1.33, 1.15), (1.38, 0.84, 0.04), mat_glass, rot=(math.radians(29.5), 0, 0), bevel=0.01)
    for sx in (-0.75, 0.75):
        # Side cabin greenhouse glass tucked cleanly flush inside tapered tumblehome roofline
        add_box(f"SideGlass_{sx:.1f}", (sx, -0.34, 1.12), (0.04, 1.52, 0.29), mat_glass,
                rot=(0.0, math.radians(-18.0 if sx < 0 else 18.0), 0.0), bevel=0.01)
        # Black B-pillar divider
        add_box(f"BPillar_{sx:.1f}", (sx * 1.02, -0.28, 1.12), (0.05, 0.09, 0.30), mat_trim,
                rot=(0.0, math.radians(-18.0 if sx < 0 else 18.0), 0.0))
        # Side mirrors on stalks
        add_box(f"MirrorStalk_{sx:.1f}", (sx * 1.24, 0.68, 0.96), (0.14, 0.06, 0.04), mat_trim)
        add_box(f"MirrorCap_{sx:.1f}", (sx * 1.34, 0.66, 0.98), (0.18, 0.11, 0.09), mat_paint, bevel=0.025)
        # Metallic door handles (front & rear doors)
        add_box(f"HandleF_{sx:.1f}", (sx * 1.25, 0.05, 0.81), (0.04, 0.16, 0.035), mat_chrome, bevel=0.008)
        add_box(f"HandleR_{sx:.1f}", (sx * 1.25, -0.82, 0.81), (0.04, 0.16, 0.035), mat_chrome, bevel=0.008)

    # 4. FRONT GRILLE, LED HEADLIGHTS, REAR DIFFUSER, FULL-WIDTH TAILLIGHT BAR, EXHAUSTS & PLATES
    add_box("Front_Grille", (0.0, 2.28, 0.56), (1.12, 0.08, 0.24), mat_trim, bevel=0.02)
    add_box("Front_AirDam", (0.0, 2.28, 0.32), (1.36, 0.08, 0.14), mat_trim, bevel=0.02)
    add_box("Front_ChromeTrim", (0.0, 2.31, 0.67), (1.14, 0.03, 0.03), mat_chrome)
    for sx in (-0.68, 0.68):
        add_box(f"Headlight_Housing_{sx:.1f}", (sx, 2.23, 0.66), (0.38, 0.14, 0.14), mat_trim, bevel=0.02)
        add_box(f"Headlight_LED_{sx:.1f}", (sx, 2.29, 0.66), (0.32, 0.04, 0.09), mat_headlight, bevel=0.01)
    # Full-width crimson LED taillight bar
    add_box("Taillight_Housing", (0.0, -2.28, 0.72), (1.68, 0.08, 0.16), mat_trim, bevel=0.02)
    add_box("Taillight_LED", (0.0, -2.315, 0.72), (1.58, 0.03, 0.09), mat_taillight, bevel=0.01)
    # Rear diffuser & dual chrome exhaust tips
    add_box("Rear_Diffuser", (0.0, -2.26, 0.29), (1.46, 0.12, 0.16), mat_trim, bevel=0.02)
    for ex in (-0.54, 0.54):
        add_limb(f"Exhaust_{ex:.1f}", (ex, -2.22, 0.26), (ex, -2.36, 0.26), 0.052, 0.052, mat_chrome, segs=12)
    # License plates ('1929 OAK') front & rear
    add_box("Plate_Front", (0.0, 2.325, 0.42), (0.34, 0.015, 0.17), mat_plate, uv_mode="front_fit")
    add_box("Plate_Rear", (0.0, -2.325, 0.48), (0.34, 0.015, 0.17), mat_plate, uv_mode="back_fit")

    # 5. 4 PROPER WHEELS, FLARED WHEEL WELLS, 5-SPOKE ALLOY RIMS & BRAKE CALIPERS (grounded at z = 0.0!)
    wheel_r = 0.34
    wheel_w = 0.24
    for wname, wx, wy in [("FL", -0.86, 1.38), ("FR", 0.86, 1.38), ("RL", -0.86, -1.36), ("RR", 0.86, -1.36)]:
        sign_x = -1.0 if wx < 0 else 1.0
        # Dark recessed wheel arch backing
        add_limb(f"Arch_{wname}", (wx - sign_x * 0.12, wy, wheel_r + 0.03),
                 (wx + sign_x * 0.09, wy, wheel_r + 0.03), wheel_r + 0.075, wheel_r + 0.075, mat_trim, segs=16)
        # Tire rubber cylinder
        add_limb(f"Tire_{wname}", (wx - wheel_w * 0.5, wy, wheel_r),
                 (wx + wheel_w * 0.5, wy, wheel_r), wheel_r, wheel_r, mat_tire, segs=20)
        # Outer alloy rim barrel + hub
        outer_x = wx + sign_x * (wheel_w * 0.46)
        add_limb(f"RimBarrel_{wname}", (wx - sign_x * 0.04, wy, wheel_r),
                 (outer_x, wy, wheel_r), wheel_r * 0.66, wheel_r * 0.66, mat_rim, segs=16)
        # Dark inner recess + red brake caliper hint
        add_limb(f"RimInner_{wname}", (outer_x - sign_x * 0.01, wy, wheel_r),
                 (outer_x + sign_x * 0.015, wy, wheel_r), wheel_r * 0.54, wheel_r * 0.54, mat_trim, segs=16)
        add_box(f"Caliper_{wname}", (outer_x, wy - 0.08, wheel_r + 0.05), (0.04, 0.09, 0.12), mat_brake)
        # 5 alloy spokes
        for s in range(5):
            ang = s * (2.0 * math.pi / 5.0)
            sy = wy + math.cos(ang) * (wheel_r * 0.30)
            sz = wheel_r + math.sin(ang) * (wheel_r * 0.30)
            add_box(f"Spoke_{wname}_{s}", (outer_x + sign_x * 0.012, sy, sz),
                    (0.024, wheel_r * 0.52, 0.042), mat_rim, rot=(ang, 0, 0), bevel=0.005)
        add_limb(f"HubCap_{wname}", (outer_x, wy, wheel_r),
                 (outer_x + sign_x * 0.03, wy, wheel_r), 0.055, 0.048, mat_chrome, segs=10)

    export_scene("qs_hero_sedan_r2")


def build_street_props_r2():
    """Build 4 crisp, upright West Oakland street-storytelling props grounded at z = 0.0."""
    mat_iron = make_mat("QS_R2_PropIron", base_color=(0.14, 0.15, 0.17), roughness=0.45, metallic=0.68)
    mat_wood = make_mat("QS_R2_PropWood", base_color=(0.36, 0.23, 0.14), roughness=0.68)
    mat_green = make_mat("QS_R2_SignPole", base_color=(0.16, 0.22, 0.18), roughness=0.52, metallic=0.55)
    mat_news_blue = make_mat("QS_R2_NewsBlue", base_color=(0.16, 0.26, 0.42), roughness=0.46, metallic=0.35)
    mat_glass = make_mat("QS_R2_PropGlass", base_color=(0.12, 0.16, 0.20), roughness=0.08, metallic=0.25)

    # 1. Upright weathered oak & cast-iron sidewalk bench
    clear_scene()
    mat_iron = make_mat("QS_R2_PropIron", base_color=(0.14, 0.15, 0.17), roughness=0.45, metallic=0.68)
    mat_wood = make_mat("QS_R2_PropWood", base_color=(0.36, 0.23, 0.14), roughness=0.68)
    for lx in (-0.72, 0.72):
        add_box(f"LegF_{lx:.1f}", (lx, 0.22, 0.22), (0.06, 0.06, 0.44), mat_iron)
        add_box(f"LegB_{lx:.1f}", (lx, -0.22, 0.42), (0.06, 0.06, 0.84), mat_iron)
        add_box(f"Arm_{lx:.1f}", (lx, 0.0, 0.62), (0.06, 0.52, 0.05), mat_iron)
        add_box(f"Brace_{lx:.1f}", (lx, 0.0, 0.42), (0.06, 0.48, 0.05), mat_iron)
    for i, sy in enumerate((-0.16, 0.0, 0.16)):
        add_box(f"SeatSlat_{i}", (0.0, sy, 0.45), (1.76, 0.12, 0.035), mat_wood, bevel=0.006)
    for i, sz in enumerate((0.60, 0.74, 0.86)):
        add_box(f"BackSlat_{i}", (0.0, -0.24, sz), (1.76, 0.035, 0.10), mat_wood, rot=(-0.14, 0, 0), bevel=0.006)
    export_scene("qs_bench_r2")

    # 2. Oakland green street-name sign pole ('ADELINE ST')
    clear_scene()
    mat_pole = make_mat("QS_R2_SignPole", base_color=(0.24, 0.26, 0.28), roughness=0.42, metallic=0.72)
    mat_sign = make_mat("QS_R2_StreetSign", tex_path=os.path.join(QS_TEX, "qs_r2_street_sign.png"), roughness=0.38)
    add_limb("Pole", (0, 0, 0.0), (0, 0, 3.15), 0.042, 0.038, mat_pole, segs=10)
    add_box("BaseFlange", (0, 0, 0.03), (0.18, 0.18, 0.06), mat_pole)
    add_box("SignBlade_A", (0, 0, 2.98), (0.92, 0.03, 0.22), mat_sign, uv_mode="front_fit")
    add_box("SignBlade_B", (0, 0, 2.74), (0.03, 0.78, 0.20), mat_pole)
    export_scene("qs_street_sign_r2")

    # 3. Sidewalk A-frame barbershop chalkboard ('1929 CUTS')
    clear_scene()
    mat_frame = make_mat("QS_R2_ChalkFrame", base_color=(0.28, 0.19, 0.12), roughness=0.65)
    mat_board = make_mat("QS_R2_ChalkFace", tex_path=os.path.join(QS_TEX, "qs_r2_chalkboard.png"), roughness=0.72)
    add_box("BoardF", (0.0, 0.16, 0.48), (0.56, 0.04, 0.94), mat_frame, rot=(math.radians(14.0), 0, 0))
    add_box("BoardFaceF", (0.0, 0.185, 0.48), (0.50, 0.015, 0.84), mat_board, rot=(math.radians(14.0), 0, 0), uv_mode="front_fit")
    add_box("BoardB", (0.0, -0.16, 0.48), (0.56, 0.04, 0.94), mat_frame, rot=(math.radians(-14.0), 0, 0))
    export_scene("qs_chalkboard_r2")

    # 4. Corner newspaper/magazine dispenser box
    clear_scene()
    mat_news_blue = make_mat("QS_R2_NewsBlue", base_color=(0.16, 0.26, 0.42), roughness=0.46, metallic=0.35)
    mat_dark = make_mat("QS_R2_NewsDark", base_color=(0.12, 0.13, 0.15), roughness=0.55, metallic=0.45)
    mat_glass = make_mat("QS_R2_NewsGlass", base_color=(0.68, 0.70, 0.72), roughness=0.14, metallic=0.20)
    add_box("Base", (0, 0, 0.22), (0.48, 0.42, 0.44), mat_dark)
    add_box("Cabinet", (0, 0, 0.76), (0.52, 0.46, 0.66), mat_news_blue, bevel=0.02)
    add_box("Window", (0, 0.235, 0.78), (0.38, 0.02, 0.34), mat_glass)
    add_box("CoinBox", (0, 0.14, 1.15), (0.24, 0.18, 0.14), mat_dark, bevel=0.01)
    export_scene("qs_newsbox_r2")


if __name__ == "__main__":
    build_dressed_hero_character()
    build_sculpted_hero_sedan()
    build_street_props_r2()
    print("ALL REVISION 2 HERO ASSETS EXPORTED SUCCESSFULLY.")
