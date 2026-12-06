"""Blender 4.5.17 LTS Kit Slicer:
Extracts a clean single hero apartment facade bay (~10m wide) from Poly Haven's 51.5m
modular_urban_apartments_facade kit and a clean single utility pole from the 13.1m
modular_electricity_poles kit, centered at X=0, Y=0, ground Z=0, exported as .glb.
"""
import bpy
import os

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
BLENDS = os.path.join(ROOT, "assets", "blender_sources")
OUT_PROPS = os.path.join(ROOT, "assets", "models", "glb", "props")


def slice_x_band(blend_name, x_min, x_max, out_glb):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLENDS, blend_name))
    obj = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')

    for p in obj.data.polygons:
        cx = p.center.x
        p.select = not (x_min <= cx <= x_max)

    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.delete(type='FACE')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode='OBJECT')

    # Re-center X, Y and place bottom at Z=0
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    if not xs:
        print("EMPTY_SLICE", out_glb)
        return
    cx = (min(xs) + max(xs)) * 0.5
    cy = (min(ys) + max(ys)) * 0.5
    mz = min(zs)
    for v in obj.data.vertices:
        v.co.x -= cx
        v.co.y -= cy
        v.co.z -= mz
    obj.data.update()

    tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    out_path = os.path.join(OUT_PROPS, out_glb)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
        export_image_format='JPEG',
        export_image_quality=78,
    )
    print(f"SLICE_OK {out_glb} tris={tris} dims=({max(xs)-min(xs):.2f}, {max(ys)-min(ys):.2f}, {max(zs)-min(zs):.2f})")


def main():
    # Find X range of apartment facade and slice a clean ~11m section
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLENDS, "ph_apartment_facade_opt.blend"))
    obj = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    xs = [v.co.x for v in obj.data.vertices]
    x0 = min(xs)
    slice_x_band("ph_apartment_facade_opt.blend", x0 - 0.1, x0 + 11.0, "ph_apartment_hero_bay.glb")

    # Slice 1 single utility pole from electricity poles kit
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLENDS, "ph_electricity_pole_opt.blend"))
    obj2 = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    xs2 = [v.co.x for v in obj2.data.vertices]
    p0 = min(xs2)
    slice_x_band("ph_electricity_pole_opt.blend", p0 - 0.1, p0 + 2.6, "ph_single_elec_pole.glb")


if __name__ == "__main__":
    main()
