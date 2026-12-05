"""Blender 4.5.17 LTS Texture Downscaler for CC0 Prop GLBs (1024px -> 512px).
Cuts GPU texture memory & VRAM bandwidth on integrated GPUs while keeping crisp street-level detail.
"""
import bpy
import glob
import os

PROPS_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\models\glb\props"
MAX_DIM = 512


def main():
    glbs = sorted(glob.glob(os.path.join(PROPS_DIR, "ph_*.glb")))
    for p in glbs:
        before_kb = round(os.path.getsize(p) / 1024.0, 1)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=p)
        resized = 0
        for img in bpy.data.images:
            w, h = img.size[0], img.size[1]
            if w > MAX_DIM or h > MAX_DIM:
                scale = MAX_DIM / float(max(w, h))
                nw = max(64, int(round(w * scale)))
                nh = max(64, int(round(h * scale)))
                img.scale(nw, nh)
                img.pack()
                resized += 1
        # Also join multi-mesh CC0 props into 1 mesh to slash draw calls!
        meshes = [o for o in bpy.data.objects if o.type == 'MESH']
        if len(meshes) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for m in meshes:
                m.select_set(True)
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.join()
        bpy.ops.export_scene.gltf(
            filepath=p,
            export_format='GLB',
            export_yup=True,
            export_apply=True,
            export_normals=True,
            export_materials='EXPORT',
            export_image_format='JPEG',
            export_image_quality=78,
        )
        after_kb = round(os.path.getsize(p) / 1024.0, 1)
        print(f"PROP_512_OK {os.path.basename(p)} resized_imgs={resized} {before_kb}KB -> {after_kb}KB")


if __name__ == "__main__":
    main()
