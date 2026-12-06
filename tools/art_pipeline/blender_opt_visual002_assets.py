"""Blender 4.5.17 LTS VISUAL-002 Optimizer & Editable .blend Source Library Builder:
1. Imports raw CC0 Poly Haven architectural models (apartments facade, factory facade,
   roller shutter door, security camera, metal gutter, electricity pole).
2. Decimates to game-ready Compatibility triangle budgets (1,200-3,800 tris), downscales
   embedded textures to 512px, joins into 1 mesh per asset.
3. Saves editable .blend source files in assets/blender_sources/ AND exports .glb to
   assets/models/glb/props/.
4. Also archives editable .blend source files for hero traffic signal, dumpster, coupe,
   and rigged character so every hero asset has a matching .blend source!
"""
import bpy
import os
import json

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
RAW_DIR = os.path.join(ROOT, "assets", "third_party", "polyhaven", "raw_v2_tmp")
OUT_GLB_DIR = os.path.join(ROOT, "assets", "models", "glb", "props")
OUT_BLEND_DIR = os.path.join(ROOT, "assets", "blender_sources")

JOBS = [
    ("modular_urban_apartments_facade", 3800, "ph_apartment_facade_opt.glb"),
    ("modular_factory_facade", 3400, "ph_factory_facade_opt.glb"),
    ("rollershutter_door", 1600, "ph_rollershutter_door_opt.glb"),
    ("security_camera_01", 1200, "ph_security_camera_opt.glb"),
    ("modular_metal_gutter", 1400, "ph_metal_gutter_opt.glb"),
    ("modular_electricity_poles", 2200, "ph_electricity_pole_opt.glb"),
]

HERO_BLENDS = [
    ("assets/models/glb/props/oakland_traffic_signal_v2.glb", "oakland_traffic_signal_v2.blend"),
    ("assets/models/glb/props/oakland_dumpster_v2.glb", "oakland_dumpster_v2.blend"),
    ("assets/models/glb/vehicles/oakland_coupe_v2.glb", "oakland_coupe_v2.blend"),
    ("assets/models/glb/characters/oakland_player_rigged_v2.glb", "oakland_player_rigged_v2.blend"),
]


def main():
    os.makedirs(OUT_GLB_DIR, exist_ok=True)
    os.makedirs(OUT_BLEND_DIR, exist_ok=True)
    results = []

    for ph_id, target_tris, out_name in JOBS:
        in_gltf = os.path.join(RAW_DIR, ph_id, f"{ph_id}_1k.gltf")
        if not os.path.exists(in_gltf):
            print(f"SKIP_MISSING {ph_id}")
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=in_gltf)
        before = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
        ratio = min(1.0, float(target_tris) / max(1.0, float(before)))
        if ratio < 0.95:
            for o in list(bpy.data.objects):
                if o.type == 'MESH' and len(o.data.polygons) > 32:
                    bpy.context.view_layer.objects.active = o
                    dec = o.modifiers.new("V2Dec", 'DECIMATE')
                    dec.ratio = max(0.02, ratio)
                    dec.use_collapse_triangulate = True
                    bpy.ops.object.modifier_apply(modifier="V2Dec")
        for img in bpy.data.images:
            if img.size[0] > 512 or img.size[1] > 512:
                s = 512.0 / float(max(img.size[0], img.size[1]))
                img.scale(max(64, int(round(img.size[0] * s))), max(64, int(round(img.size[1] * s))))
                img.pack()
        meshes = [o for o in bpy.data.objects if o.type == 'MESH']
        if len(meshes) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for m in meshes:
                m.select_set(True)
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.join()
        after = sum(max(1, len(p.vertices) - 2) for p in bpy.context.active_object.data.polygons)

        blend_path = os.path.join(OUT_BLEND_DIR, out_name.replace(".glb", ".blend"))
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)

        glb_path = os.path.join(OUT_GLB_DIR, out_name)
        bpy.ops.export_scene.gltf(
            filepath=glb_path,
            export_format='GLB',
            export_yup=True,
            export_apply=True,
            export_normals=True,
            export_materials='EXPORT',
            export_image_format='JPEG',
            export_image_quality=78,
        )
        rec = {
            "id": ph_id,
            "raw_tris": before,
            "opt_tris": after,
            "glb_kb": round(os.path.getsize(glb_path) / 1024.0, 1),
            "blend": os.path.relpath(blend_path, ROOT).replace("\\", "/"),
        }
        results.append(rec)
        print("V2_OPT_OK:", json.dumps(rec))

    # Archive editable .blend sources for hero GLB assets
    for rel_glb, bname in HERO_BLENDS:
        src = os.path.join(ROOT, rel_glb.replace("/", os.sep))
        if not os.path.exists(src):
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=src)
        bpath = os.path.join(OUT_BLEND_DIR, bname)
        bpy.ops.wm.save_as_mainfile(filepath=bpath)
        print("HERO_BLEND_OK:", bname)

    out_json = os.path.join(ROOT, "docs", "art_pipeline", "visual002_opt_report.json")
    os.makedirs(os.path.dirname(out_json), exist_ok=True)
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print("VISUAL002_BLENDER_ALL_OK:", len(results))


if __name__ == "__main__":
    main()
