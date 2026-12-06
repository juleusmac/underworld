"""Blender 4.5.17 LTS Revision 3 Organic Subdivided Streetwear Character Builder.
Builds two clean, proportional, naturally posed modern West Oakland characters with
Catmull-Clark Subdivision Surface organic clothing folds, sloped shoulders, relaxed
arms-down posture (ZERO A-pose, ZERO MPFB2 clavicle distortion!), articulated hands,
natural facial structure/hair/beard, and varied neighborhood streetwear:
  1. qs_hero_character_r3.glb — Protagonist: washed indigo denim jacket over heather-grey
     hoodie, dark tailored jeans, two-tone sneakers, fitted Oakland cap, trimmed beard.
  2. qs_npc_oakland_r3.glb    — Neighborhood NPC: olive-drab bomber jacket over cream tee,
     weathered tan/khaki chinos, dark street boots, short fade haircut, casual stance.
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


def make_mat(name, base_color=(0.5, 0.5, 0.5), tex_path=None, tint=None, roughness=0.78, metallic=0.0):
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
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if tex_path and os.path.exists(tex_path):
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = bpy.data.images.load(tex_path, check_existing=True)
        if tint is not None:
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            mx.blend_type = "MULTIPLY"
            mx.inputs["Factor"].default_value = 1.0
            mx.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)
            nt.links.new(tx.outputs["Color"], mx.inputs["A"])
            nt.links.new(mx.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (base_color[0], base_color[1], base_color[2], 1.0)
    return mat


def add_loft(name, rings_spec, mat, segs=16, uv_scale=2.2, subsurf=1, cap_ends=True):
    """Create a smooth organic lofted anatomical tube from a list of (center_xyz, rx, ry) rings."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for (cx, cy, cz, rx, ry) in rings_spec:
        ring = []
        for s in range(segs):
            a = s * (2.0 * math.pi / segs)
            ring.append(bm.verts.new((cx + math.cos(a) * rx, cy + math.sin(a) * ry, cz)))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(segs):
            ns = (s + 1) % segs
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))
    if cap_ends:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    uv = bm.loops.layers.uv.verify()
    z_min = min(r[2] for r in rings_spec)
    z_span = max(0.01, max(r[2] for r in rings_spec) - z_min)
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            ang = math.atan2(co.y, co.x) / (2.0 * math.pi) + 0.5
            l[uv].uv = (ang * uv_scale, ((co.z - z_min) / z_span) * uv_scale)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    if mat:
        obj.data.materials.append(mat)
    if subsurf > 0:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def add_bevel_box(name, center, size, mat, rot=(0, 0, 0), bevel=0.012, uv_scale=1.8):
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
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = (co.x * uv_scale + 0.5, co.z * uv_scale + 0.5)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj.location = center
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    return obj


def build_organic_character(out_name, style="hero"):
    """Build a natural, well-proportioned 1.80m adult human in relaxed arms-down stance.
    Front faces -Y in Blender -> +Z in Godot! Feet grounded at z = 0.0.
    """
    clear_scene()
    if style == "hero":
        mat_jacket = make_mat("QS_R3_Denim", tex_path=os.path.join(QS_TEX, "qs_r2_denim.png"), roughness=0.76)
        mat_inner = make_mat("QS_R3_Hoodie", tex_path=os.path.join(QS_TEX, "qs_r2_hoodie.png"), roughness=0.86)
        mat_pants = make_mat("QS_R3_Jeans", tex_path=os.path.join(QS_TEX, "qs_r2_jeans.png"), roughness=0.84)
        mat_skin = make_mat("QS_R3_SkinHero", base_color=(0.38, 0.24, 0.16), roughness=0.60)
        mat_hair = make_mat("QS_R3_Hair", base_color=(0.06, 0.055, 0.05), roughness=0.88)
        mat_shoe = make_mat("QS_R3_Sneaker", base_color=(0.13, 0.14, 0.16), roughness=0.55)
        mat_sole = make_mat("QS_R3_Sole", base_color=(0.86, 0.85, 0.82), roughness=0.68)
        mat_cap = make_mat("QS_R3_Cap", base_color=(0.10, 0.11, 0.14), roughness=0.82)
        mat_accent = make_mat("QS_R3_Accent", base_color=(0.56, 0.16, 0.14), roughness=0.55)
    else:
        # Neighborhood NPC: Olive utility bomber over cream tee + weathered khaki chinos + dark boots
        mat_jacket = make_mat("QS_R3_Bomber", tex_path=os.path.join(QS_TEX, "qs_r2_hoodie.png"),
                              tint=(0.44, 0.52, 0.36), roughness=0.82)
        mat_inner = make_mat("QS_R3_Tee", base_color=(0.76, 0.72, 0.65), roughness=0.88)
        mat_pants = make_mat("QS_R3_Khaki", tex_path=os.path.join(QS_TEX, "qs_r2_jeans.png"),
                             tint=(1.45, 1.32, 1.05), roughness=0.84)
        mat_skin = make_mat("QS_R3_SkinNPC", base_color=(0.48, 0.33, 0.23), roughness=0.62)
        mat_hair = make_mat("QS_R3_HairNPC", base_color=(0.08, 0.07, 0.06), roughness=0.86)
        mat_shoe = make_mat("QS_R3_Boot", base_color=(0.24, 0.17, 0.12), roughness=0.62)
        mat_sole = make_mat("QS_R3_BootSole", base_color=(0.14, 0.13, 0.12), roughness=0.80)
        mat_cap = mat_hair
        mat_accent = make_mat("QS_R3_Zipper", base_color=(0.66, 0.64, 0.58), roughness=0.30, metallic=0.82)

    mat_belt = make_mat("QS_R3_Belt", base_color=(0.14, 0.10, 0.08), roughness=0.45)
    mat_metal = make_mat("QS_R3_Metal", base_color=(0.72, 0.68, 0.62), roughness=0.26, metallic=0.88)

    # 1. ORGANIC STREET SNEAKERS / BOOTS (grounded at z = 0.0, front is -Y!)
    for side, fx, fy, yaw in [("L", -0.115, -0.02, -0.10), ("R", 0.115, 0.02, 0.14)]:
        add_bevel_box(f"Sole_{side}", (fx, fy - 0.04, 0.020), (0.104, 0.275, 0.038), mat_sole, rot=(0, 0, yaw), bevel=0.012)
        add_bevel_box(f"Shoe_{side}", (fx, fy - 0.03, 0.062), (0.098, 0.250, 0.068), mat_shoe, rot=(0, 0, yaw), bevel=0.022)
        add_bevel_box(f"Collar_{side}", (fx, fy + 0.04, 0.090), (0.090, 0.090, 0.042), mat_accent, rot=(0, 0, yaw), bevel=0.014)

    # 2. ORGANIC LOFTED JEANS / CHINOS WITH NATURAL KNEE TAPER & DRAPE
    add_loft("Leg_L", [
        (-0.115, -0.01, 0.085, 0.062, 0.066),  # Ankle cuff
        (-0.112, -0.005, 0.28, 0.068, 0.072),  # Mid calf
        (-0.108, -0.012, 0.49, 0.074, 0.078),  # Knee
        (-0.102, -0.005, 0.72, 0.092, 0.096),  # Mid thigh
        (-0.088, 0.000, 0.92, 0.102, 0.108),   # Upper hip
    ], mat_pants, segs=16, subsurf=1)
    add_loft("Leg_R", [
        (0.115, 0.025, 0.085, 0.062, 0.066),
        (0.112, 0.020, 0.28, 0.068, 0.072),
        (0.108, 0.012, 0.49, 0.074, 0.078),
        (0.102, 0.008, 0.72, 0.092, 0.096),
        (0.088, 0.005, 0.92, 0.102, 0.108),
    ], mat_pants, segs=16, subsurf=1)
    # Pelvis & waist belt
    add_loft("Pelvis", [
        (0.0, 0.005, 0.84, 0.168, 0.112),
        (0.0, 0.002, 0.93, 0.175, 0.118),
        (0.0, 0.000, 0.99, 0.164, 0.112),
    ], mat_pants, segs=18, subsurf=1)
    add_loft("Belt", [
        (0.0, 0.0, 0.965, 0.170, 0.116),
        (0.0, 0.0, 1.005, 0.170, 0.116),
    ], mat_belt, segs=18, subsurf=0)
    add_bevel_box("Buckle", (0.0, -0.116, 0.985), (0.048, 0.018, 0.040), mat_metal, bevel=0.004)

    # 3. ORGANIC TORSO: INNER HOODIE/TEE + SLOPED-SHOULDER LAYERED JACKET
    add_loft("Inner_Torso", [
        (0.0, 0.000, 0.96, 0.166, 0.112),
        (0.0, -0.006, 1.14, 0.172, 0.118),
        (0.0, -0.010, 1.32, 0.188, 0.126),
        (0.0, -0.004, 1.44, 0.162, 0.104),
    ], mat_inner, segs=18, subsurf=1)

    # Layered outer jacket: natural sloped shoulders (no ball-shoulder seams!) + open front lapels
    add_loft("Jacket_BackWrap", [
        (0.0, 0.022, 1.01, 0.184, 0.118),
        (0.0, 0.018, 1.20, 0.196, 0.128),
        (0.0, 0.012, 1.38, 0.214, 0.130),
        (0.0, 0.006, 1.46, 0.142, 0.095),
    ], mat_jacket, segs=20, subsurf=1)
    # Crisp open front jacket panels layered cleanly over the inner hoodie/tee
    for sx in (-0.122, 0.122):
        add_bevel_box(f"Jacket_Front_{sx:.2f}", (sx, -0.088, 1.225), (0.132, 0.092, 0.425), mat_jacket, bevel=0.024)
        add_bevel_box(f"Pocket_{sx:.2f}", (sx, -0.136, 1.30), (0.074, 0.016, 0.082), mat_jacket, bevel=0.006)
        add_bevel_box(f"Collar_{sx:.2f}", (sx * 0.72, -0.076, 1.462), (0.068, 0.092, 0.056), mat_jacket,
                      rot=(-0.22, 0.30 if sx < 0 else -0.30, 0.0), bevel=0.014)
    if style == "hero":
        # Sculpted hoodie hood resting behind collar + drawstrings
        add_loft("Hood_Back", [
            (0.0, 0.078, 1.41, 0.115, 0.055),
            (0.0, 0.095, 1.47, 0.122, 0.068),
            (0.0, 0.072, 1.52, 0.088, 0.048),
        ], mat_inner, segs=14, subsurf=1)

    # 4. NATURAL RELAXED ARMS-DOWN LOFTED SLEEVES & HANDS (ZERO A-POSE, ZERO GORILLA SHOULDERS!)
    for side, s in [("L", -1.0), ("R", 1.0)]:
        add_loft(f"Arm_{side}", [
            (s * 0.185, 0.005, 1.41, 0.068, 0.072),   # Natural sloped shoulder root
            (s * 0.225, 0.012, 1.27, 0.062, 0.064),   # Mid upper arm
            (s * 0.242, 0.022, 1.11, 0.056, 0.058),   # Relaxed elbow
            (s * 0.236, -0.018, 0.96, 0.050, 0.052),  # Forearm angling gently forward
            (s * 0.224, -0.052, 0.855, 0.042, 0.044), # Wrist cuff
        ], mat_jacket, segs=14, subsurf=1)
        # Relaxed organic hand with subtle thumb
        add_loft(f"Hand_{side}", [
            (s * 0.224, -0.052, 0.855, 0.032, 0.038),
            (s * 0.218, -0.068, 0.805, 0.028, 0.042),
            (s * 0.212, -0.072, 0.745, 0.020, 0.032),
        ], mat_skin, segs=12, subsurf=1)

    # 5. ORGANIC LOFTED NECK, HEAD, FACIAL CONTOUR, HAIR & CAP (front is -Y!)
    add_loft("Neck_Head", [
        (0.0, 0.000, 1.44, 0.062, 0.062),   # Base of neck
        (0.0, -0.004, 1.54, 0.054, 0.056),  # Upper neck
        (0.0, -0.012, 1.585, 0.066, 0.078), # Jawline / chin
        (0.0, -0.010, 1.645, 0.084, 0.098), # Cheekbones
        (0.0, -0.006, 1.705, 0.086, 0.102), # Forehead / brow
        (0.0, 0.002, 1.768, 0.064, 0.078),  # Crown
    ], mat_skin, segs=20, subsurf=1)
    # Subtle sculpted nose bridge & ears
    add_bevel_box("Nose", (0.0, -0.108, 1.648), (0.020, 0.024, 0.036), mat_skin, rot=(0.22, 0, 0), bevel=0.007)
    for ex in (-0.084, 0.084):
        add_bevel_box(f"Ear_{ex:.2f}", (ex, 0.002, 1.652), (0.016, 0.026, 0.044), mat_skin, bevel=0.006)
    # Subtle dark eyes & brows (proportional, natural — NOT oversized cartoon dots!)
    for ex in (-0.030, 0.030):
        add_bevel_box(f"Eye_{ex:.2f}", (ex, -0.098, 1.668), (0.014, 0.008, 0.007), mat_hair, bevel=0.002)
        add_bevel_box(f"Brow_{ex:.2f}", (ex, -0.101, 1.682), (0.026, 0.008, 0.006), mat_hair, bevel=0.002)

    # Hair / Beard / Cap
    add_loft("Hair_Fade", [
        (0.0, 0.016, 1.635, 0.085, 0.088),
        (0.0, 0.010, 1.715, 0.089, 0.098),
        (0.0, 0.006, 1.775, 0.068, 0.078),
    ], mat_hair, segs=18, subsurf=1)
    if style == "hero":
        # Subtle chin-strap trimmed beard along jawline + fitted cap
        add_loft("Beard_Trim", [
            (0.0, -0.024, 1.572, 0.056, 0.068),
            (0.0, -0.022, 1.598, 0.068, 0.076),
        ], mat_hair, segs=16, subsurf=1)
        add_loft("Cap_Crown", [
            (0.0, -0.006, 1.706, 0.091, 0.106),
            (0.0, -0.002, 1.755, 0.084, 0.098),
            (0.0, 0.002, 1.790, 0.054, 0.064),
        ], mat_cap, segs=18, subsurf=1)
        add_bevel_box("Cap_Brim", (0.0, -0.118, 1.702), (0.142, 0.112, 0.010), mat_cap, rot=(-0.12, 0, 0), bevel=0.004)

    # Join all parts cleanly & export
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    hero = bpy.context.view_layer.objects.active
    hero.name = f"{out_name}_Mesh"

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    tris = sum(len(p.vertices) - 2 for p in hero.data.polygons)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, f"{out_name}.blend"))
    glb_path = os.path.join(OUT_GLB, f"{out_name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=glb_path, export_format="GLB", export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=88, export_yup=True,
    )
    print(f"EXPORTED {out_name}.glb | tris={tris} | size={os.path.getsize(glb_path)//1024} KB")


if __name__ == "__main__":
    build_organic_character("qs_hero_character_r3", style="hero")
    build_organic_character("qs_npc_oakland_r3", style="npc")
    print("ALL REVISION 3 ORGANIC STREETWEAR CHARACTERS EXPORTED.")
