"""Automated glTF 2.0 / GLB Pipeline Validator (uses pygltflib).
Validates every custom Blender GLB and CC0 Poly Haven glTF asset:
- glTF 2.0 version & parseability
- Mesh/primitive count, triangle count, vertex attributes (POSITION, NORMAL, TEXCOORD_0)
- Material count, skin/skeleton count, animation count
- Bounding box dimensions in meters
"""
import json
import os
import glob
from pygltflib import GLTF2

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
OUT_JSON = os.path.join(ROOT, "docs", "art_pipeline", "glb_validation_report.json")


def inspect_gltf(path: str):
    gltf = GLTF2().load(path)
    total_tris = 0
    total_verts = 0
    missing_uv = 0
    missing_norm = 0
    min_b = [1e9, 1e9, 1e9]
    max_b = [-1e9, -1e9, -1e9]

    for mesh in (gltf.meshes or []):
        for prim in (mesh.primitives or []):
            attrs = prim.attributes
            if getattr(attrs, "NORMAL", None) is None:
                missing_norm += 1
            if getattr(attrs, "TEXCOORD_0", None) is None:
                missing_uv += 1
            pos_idx = getattr(attrs, "POSITION", None)
            if pos_idx is not None:
                acc = gltf.accessors[pos_idx]
                total_verts += acc.count
                if acc.min and acc.max and len(acc.min) == 3:
                    for i in range(3):
                        min_b[i] = min(min_b[i], acc.min[i])
                        max_b[i] = max(max_b[i], acc.max[i])
            if prim.indices is not None:
                idx_acc = gltf.accessors[prim.indices]
                total_tris += idx_acc.count // 3
            elif pos_idx is not None:
                total_tris += gltf.accessors[pos_idx].count // 3

    dims = [round(max_b[i] - min_b[i], 3) for i in range(3)] if min_b[0] < 1e8 else [0, 0, 0]
    rel = os.path.relpath(path, ROOT).replace("\\", "/")
    ok = (gltf.asset.version == "2.0") and (total_tris > 0) and (missing_norm == 0)
    return {
        "file": rel,
        "gltf_version": gltf.asset.version,
        "size_kb": round(os.path.getsize(path) / 1024.0, 1),
        "meshes": len(gltf.meshes or []),
        "triangles": total_tris,
        "vertices": total_verts,
        "materials": len(gltf.materials or []),
        "skins": len(gltf.skins or []),
        "animations": [a.name or f"anim_{i}" for i, a in enumerate(gltf.animations or [])],
        "missing_normals": missing_norm,
        "missing_uvs": missing_uv,
        "bounds_m": dims,
        "pass": ok,
    }


def main():
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    targets = sorted(glob.glob(os.path.join(ROOT, "assets", "models", "glb", "**", "*.glb"), recursive=True))
    targets += sorted(glob.glob(os.path.join(ROOT, "assets", "third_party", "polyhaven", "models", "**", "*.gltf"), recursive=True))
    report = []
    for p in targets:
        try:
            r = inspect_gltf(p)
        except Exception as e:
            r = {"file": os.path.relpath(p, ROOT).replace("\\", "/"), "pass": False, "error": str(e)}
        report.append(r)
        print(f"GLB_VAL {'PASS' if r.get('pass') else 'FAIL'} {r['file']} tris={r.get('triangles')} mats={r.get('materials')} skins={r.get('skins')} anims={r.get('animations')}")

    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"VALIDATION_REPORT_OK: {OUT_JSON} ({len(report)} assets)")


if __name__ == "__main__":
    main()
