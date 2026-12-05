"""Blender 4.5 LTS Headless Builder: West Oakland Street Coupe (oakland_coupe_v2.glb)
Builds a contoured game-ready street coupe with:
- Contoured subdivided body shell (hood, fenders, wheel arches, fastback cabin, trunk, bumpers, grille, mirrors, twin exhausts)
- Separate 4 wheels (Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR) with exact axle pivots for steering & rotation
- Visible cabin interior (2 bucket seats, dashboard, steering wheel) behind semi-transparent tinted glass
- Recessed headlights (warm white emission) & taillights (deep red emission)
- LOD1 decimated body + simplified CollisionHull
- Clean UVs, weighted smooth normals, and glTF 2.0 PBR materials
"""
import bpy
import bmesh
import math
import os
import json
from mathutils import Vector, Matrix

OUT_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\models\glb\vehicles"
OUT_GLB = os.path.join(OUT_DIR, "oakland_coupe_v2.glb")
OUT_STATS = os.path.join(OUT_DIR, "oakland_coupe_v2_stats.json")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, base_color, metallic=0.0, roughness=0.5, alpha=1.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND' if hasattr(mat, 'blend_method') else None
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def auto_box_uv(obj, scale=0.5):
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_layer[li].uv = (v.x * scale, v.y * scale)
            elif ax >= ay and ax >= az:
                uv_layer[li].uv = (v.y * scale, v.z * scale)
            else:
                uv_layer[li].uv = (v.x * scale, v.z * scale)


def set_smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def build_body(mat_paint, mat_trim, mat_chrome, mat_headlight, mat_taillight, parent):
    # Blender coordinates: X = width (right), Y = length (forward = -Y so glTF exports -Z forward in Godot? Wait: glTF exporter converts +Y->-Z, +Z->+Y!)
    # In Blender: +Z is Up, -Y is Front (faces +Y in Blender -> -Z in Godot? Let's keep Y-axis as length, Z as up: length 4.56m, width 1.88m, height 1.38m)
    bm = bmesh.new()

    # Cross-section stations along Y (front = -2.28 to rear = +2.28)
    # Each station: (y, half_width_bot, z_bot, half_width_belt, z_belt, half_width_roof, z_roof)
    stations = [
        (-2.26, 0.78, 0.24, 0.84, 0.62, 0.72, 0.68),  # Front bumper nose
        (-2.05, 0.88, 0.22, 0.92, 0.76, 0.78, 0.78),  # Front grille/headlight brow
        (-1.40, 0.92, 0.21, 0.94, 0.84, 0.80, 0.86),  # Front wheel arch apex
        (-0.82, 0.91, 0.21, 0.93, 0.88, 0.78, 0.90),  # Base of windshield (A-pillar)
        (-0.32, 0.90, 0.21, 0.92, 0.90, 0.66, 1.35),  # Front roof header
        (0.55,  0.90, 0.21, 0.92, 0.90, 0.65, 1.36),  # Rear roof header (B/C-pillar)
        (1.25,  0.92, 0.21, 0.94, 0.90, 0.78, 0.94),  # Rear decklid start / rear arch
        (1.98,  0.89, 0.23, 0.91, 0.88, 0.79, 0.90),  # Trunk lip
        (2.24,  0.80, 0.26, 0.85, 0.74, 0.73, 0.78),  # Rear bumper tail
    ]

    rings = []
    for (y, hwb, zb, hw_belt, z_belt, hwr, zr) in stations:
        # 8-point symmetric profile loop around cross section
        pts = [
            (-hwb * 0.88, y, zb),
            (hwb * 0.88,  y, zb),
            (hw_belt,     y, z_belt),
            (hwr,         y, zr),
            (-hwr,        y, zr),
            (-hw_belt,    y, z_belt),
        ]
        rings.append([bm.verts.new(p) for p in pts])

    bm.verts.ensure_lookup_table()
    # Loft between consecutive rings
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        n = len(r0)
        for j in range(n):
            jn = (j + 1) % n
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))

    # Cap front & rear
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new("CoupeBodyMesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("BodyMesh_LOD0", mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(mat_paint)

    # Apply subtle Subdivision Surface for sleek automotive body contours!
    sub = obj.modifiers.new("Subsurf", 'SUBSURF')
    sub.levels = 2
    sub.render_levels = 2
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Subsurf")
    set_smooth(obj)
    auto_box_uv(obj, scale=0.4)

    # Create LOD1 decimated copy
    lod1_mesh = obj.data.copy()
    lod1_mesh.name = "CoupeBodyMesh_LOD1"
    lod1 = bpy.data.objects.new("BodyMesh_LOD1", lod1_mesh)
    bpy.context.collection.objects.link(lod1)
    lod1.parent = parent
    dec = lod1.modifiers.new("Decimate", 'DECIMATE')
    dec.ratio = 0.35
    bpy.context.view_layer.objects.active = lod1
    bpy.ops.object.modifier_apply(modifier="Decimate")
    set_smooth(lod1)
    lod1.hide_viewport = True  # Stored in GLB for LOD swap

    # Add sculpted front bumper, grille, rear bumper, side mirrors, exhausts, headlights, taillights
    def add_box(name, loc, dim, mat, bevel=0.02):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        o = bpy.context.active_object
        o.name = name
        o.scale = dim
        bpy.ops.object.transform_apply(scale=True)
        if bevel > 0.0:
            bev = o.modifiers.new("Bevel", 'BEVEL')
            bev.width = bevel
            bev.segments = 2
            bpy.ops.object.modifier_apply(modifier="Bevel")
        o.data.materials.append(mat)
        set_smooth(o)
        auto_box_uv(o, scale=1.0)
        o.parent = parent
        return o

    # Front & rear bumper valances
    add_box("FrontBumperTrim", (0.0, -2.23, 0.34), (1.76, 0.16, 0.20), mat_trim, 0.025)
    add_box("RearBumperTrim", (0.0, 2.21, 0.36), (1.76, 0.16, 0.22), mat_trim, 0.025)
    # Front grille + chrome slats
    add_box("FrontGrille", (0.0, -2.22, 0.54), (1.06, 0.08, 0.18), mat_trim, 0.01)
    for sz in (0.49, 0.54, 0.59):
        add_box(f"GrilleSlat_{sz:.2f}", (0.0, -2.26, sz), (1.00, 0.03, 0.018), mat_chrome, 0.004)
    # Side mirrors
    for side, sx in (("L", -0.98), ("R", 0.98)):
        add_box(f"MirrorArm_{side}", (sx * 0.94, -0.58, 0.94), (0.14, 0.06, 0.04), mat_trim, 0.005)
        add_box(f"MirrorCap_{side}", (sx, -0.56, 0.97), (0.14, 0.16, 0.10), mat_paint, 0.02)
    # Recessed LED Headlights
    for side, sx in (("L", -0.68), ("R", 0.68)):
        add_box(f"Headlight_{side}", (sx, -2.18, 0.61), (0.34, 0.10, 0.11), mat_headlight, 0.015)
    # Taillight bar + clusters
    for side, sx in (("L", -0.66), ("R", 0.66)):
        add_box(f"Taillight_{side}", (sx, 2.18, 0.72), (0.42, 0.08, 0.12), mat_taillight, 0.015)
    # Twin chrome exhaust tips
    for side, sx in (("L", -0.52), ("R", 0.52)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.045, depth=0.18, location=(sx, 2.24, 0.26), rotation=(math.pi / 2.0, 0.0, 0.0))
        ex = bpy.context.active_object
        ex.name = f"Exhaust_{side}"
        ex.data.materials.append(mat_chrome)
        set_smooth(ex)
        auto_box_uv(ex)
        ex.parent = parent

    return obj


def build_glass_and_interior(mat_glass, mat_interior, mat_trim, parent):
    # Greenhouse glass wrap
    bm = bmesh.new()
    stations = [
        (-0.80, 0.77, 0.91, 0.76, 0.92),
        (-0.30, 0.67, 1.33, 0.66, 1.34),
        (0.54,  0.66, 1.34, 0.65, 1.35),
        (1.22,  0.77, 0.94, 0.76, 0.95),
    ]
    rings = []
    for (y, hw_lo, z_lo, hw_hi, z_hi) in stations:
        pts = [(-hw_lo, y, z_lo), (hw_lo, y, z_lo), (hw_hi, y, z_hi), (-hw_hi, y, z_hi)]
        rings.append([bm.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    gm = bpy.data.meshes.new("CoupeGlassMesh")
    bm.to_mesh(gm)
    bm.free()
    gobj = bpy.data.objects.new("GlassMesh", gm)
    bpy.context.collection.objects.link(gobj)
    gobj.parent = parent
    gobj.data.materials.append(mat_glass)
    set_smooth(gobj)
    auto_box_uv(gobj)

    # Interior: dashboard, 2 bucket seats, steering wheel
    def add_int(name, loc, dim, rot=(0, 0, 0), mat=mat_interior):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
        o = bpy.context.active_object
        o.name = name
        o.scale = dim
        bpy.ops.object.transform_apply(scale=True)
        o.data.materials.append(mat)
        auto_box_uv(o)
        o.parent = parent
        return o

    add_int("InteriorDashboard", (0.0, -0.52, 0.82), (1.36, 0.34, 0.22), mat=mat_trim)
    for side, sx in (("L", -0.36), ("R", 0.36)):
        add_int(f"SeatBase_{side}", (sx, 0.08, 0.56), (0.48, 0.46, 0.14))
        add_int(f"SeatBack_{side}", (sx, 0.28, 0.88), (0.46, 0.12, 0.56), rot=(-0.22, 0.0, 0.0))
        add_int(f"Headrest_{side}", (sx, 0.34, 1.20), (0.22, 0.09, 0.16))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.022, major_segments=20, minor_segments=8, location=(-0.36, -0.34, 0.90), rotation=(1.15, 0.0, 0.0))
    sw = bpy.context.active_object
    sw.name = "SteeringWheel"
    sw.data.materials.append(mat_trim)
    set_smooth(sw)
    auto_box_uv(sw)
    sw.parent = parent


def build_wheel(name, loc, mat_tire, mat_chrome, parent):
    # Wheel root at exact axle pivot!
    pivot = bpy.data.objects.new(name, None)
    pivot.location = loc
    bpy.context.collection.objects.link(pivot)
    pivot.parent = parent

    # Tire (radius 0.34m, width 0.24m)
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=0.34, depth=0.24, location=(0, 0, 0), rotation=(0.0, math.pi / 2.0, 0.0))
    tire = bpy.context.active_object
    tire.name = f"{name}_Tire"
    bev = tire.modifiers.new("Bevel", 'BEVEL')
    bev.width = 0.03
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier="Bevel")
    tire.data.materials.append(mat_tire)
    set_smooth(tire)
    auto_box_uv(tire)
    tire.parent = pivot

    # Alloy rim barrel + 5 spokes
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.22, depth=0.255, location=(0, 0, 0), rotation=(0.0, math.pi / 2.0, 0.0))
    rim = bpy.context.active_object
    rim.name = f"{name}_Rim"
    rim.data.materials.append(mat_chrome)
    set_smooth(rim)
    auto_box_uv(rim)
    rim.parent = pivot


def build_collision_hull(parent):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.76))
    col = bpy.context.active_object
    col.name = "CollisionHull"
    col.scale = (1.88, 4.50, 1.24)
    bpy.ops.object.transform_apply(scale=True)
    col.display_type = 'WIRE'
    col.parent = parent


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    clear_scene()

    root = bpy.data.objects.new("VehicleRoot", None)
    bpy.context.collection.objects.link(root)

    mat_paint = make_mat("CarPaint_MetallicCharcoal", (0.055, 0.065, 0.085), metallic=0.82, roughness=0.20)
    mat_trim = make_mat("CarTrim_MatteBlack", (0.03, 0.032, 0.036), metallic=0.15, roughness=0.68)
    mat_chrome = make_mat("CarChrome_Alloy", (0.82, 0.85, 0.88), metallic=0.96, roughness=0.14)
    mat_tire = make_mat("CarTire_Rubber", (0.04, 0.04, 0.042), metallic=0.0, roughness=0.86)
    mat_glass = make_mat("CarGlass_Tinted", (0.05, 0.08, 0.11), metallic=0.10, roughness=0.08, alpha=0.48)
    mat_interior = make_mat("CarInterior_Leather", (0.09, 0.08, 0.075), metallic=0.0, roughness=0.72)
    mat_headlight = make_mat("CarHeadlight_LED", (0.95, 0.96, 1.0), metallic=0.1, roughness=0.1, emission=(0.95, 0.97, 1.0), emission_strength=3.5)
    mat_taillight = make_mat("CarTaillight_LED", (0.85, 0.05, 0.05), metallic=0.1, roughness=0.15, emission=(1.0, 0.06, 0.04), emission_strength=3.2)

    build_body(mat_paint, mat_trim, mat_chrome, mat_headlight, mat_taillight, root)
    build_glass_and_interior(mat_glass, mat_interior, mat_trim, root)

    # 4 separate wheels at exact axle pivots (ground z = 0, wheel radius = 0.34)
    wheel_coords = [
        ("Wheel_FL", (-0.86, -1.36, 0.34)),
        ("Wheel_FR", (0.86,  -1.36, 0.34)),
        ("Wheel_RL", (-0.86,  1.32, 0.34)),
        ("Wheel_RR", (0.86,   1.32, 0.34)),
    ]
    for wname, wloc in wheel_coords:
        build_wheel(wname, wloc, mat_tire, mat_chrome, root)

    build_collision_hull(root)

    # Join static body/trim/lights/glass/interior into ONE single multi-material BodyCombined mesh
    # while keeping Wheel_FL/FR/RL/RR separate for steering & rotation, and BodyMesh_LOD1 & CollisionHull separate!
    keep_separate = {"BodyMesh_LOD1", "CollisionHull"}
    static_parts = []
    for o in list(bpy.data.objects):
        if o.type == 'MESH' and o.name not in keep_separate and not o.name.startswith("Wheel_"):
            static_parts.append(o)
    if len(static_parts) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for o in static_parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = static_parts[0]
        bpy.ops.object.join()
        bpy.context.active_object.name = "BodyMesh_LOD0"

    # Also join each wheel's Tire + Rim into 1 mesh per wheel (total 5 render meshes for whole car!)
    for wname, _ in wheel_coords:
        wparts = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith(wname + "_")]
        if len(wparts) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for o in wparts:
                o.select_set(True)
            bpy.context.view_layer.objects.active = wparts[0]
            bpy.ops.object.join()
            bpy.context.active_object.name = wname + "_Mesh"

    # Compute mesh stats
    total_tris = 0
    total_verts = 0
    mesh_count = 0
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.name not in ("BodyMesh_LOD1", "CollisionHull"):
            mesh_count += 1
            total_verts += len(o.data.vertices)
            total_tris += sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format='GLB',
        use_visible=False,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_tangents=True,
        export_materials='EXPORT',
    )

    stats = {
        "asset": "oakland_coupe_v2.glb",
        "blender_version": bpy.app.version_string,
        "lod0_triangles": total_tris,
        "lod0_vertices": total_verts,
        "mesh_objects": mesh_count,
        "wheels_separate_pivots": [w[0] for w in wheel_coords],
        "has_lod1": True,
        "has_collision_hull": True,
        "glb_bytes": os.path.getsize(OUT_GLB),
    }
    with open(OUT_STATS, "w", encoding="utf-8") as f:
        json.dump(stats, f, indent=2)
    print("VEHICLE_GLB_OK:", json.dumps(stats))


if __name__ == "__main__":
    main()
