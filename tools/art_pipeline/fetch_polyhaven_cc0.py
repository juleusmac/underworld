"""Fetch curated CC0 Poly Haven PBR texture sets and 3D GLB models for THE UNDERWORLD.
Records exact provenance, Poly Haven URL, CC0 license, and file metadata in manifest.json.
"""
import json
import os
import urllib.request
from datetime import datetime, timezone

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
OUT_TEX = os.path.join(ROOT, "assets", "third_party", "polyhaven", "textures")
OUT_MOD = os.path.join(ROOT, "assets", "third_party", "polyhaven", "models")
MANIFEST_PATH = os.path.join(ROOT, "assets", "third_party", "polyhaven", "manifest.json")

HEADERS = {"User-Agent": "TheUnderworld-ArtPipeline/1.0 (CC0 asset fetcher)"}

# Curated 1K CC0 PBR texture sets (realistic West Oakland architecture, streets, ground)
TEXTURES = {
    "red_brick_03": "red_brick",
    "worn_plaster_wall": "stucco_warm",
    "concrete_panels": "concrete_panel",
    "blue_painted_planks": "slate_siding",
    "asphalt_02": "asphalt_road",
    "concrete_pavement": "sidewalk_concrete",
    "sparse_grass": "courtyard_grass",
    "rusty_corrugated_iron": "metal_roof_trim",
}

# Curated CC0 1K GLB urban props & foliage
MODELS = [
    "street_lamp_01",
    "fire_hydrant",
    "metal_trash_can",
    "modular_street_seating",
    "utility_box_01",
    "exterior_aircon_unit",
    "tree_small_02",
    "shrub_01",
]


def fetch_json(url: str):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def download(url: str, dst: str):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if os.path.exists(dst) and os.path.getsize(dst) > 0:
        return os.path.getsize(dst)
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = resp.read()
    with open(dst, "wb") as f:
        f.write(data)
    return len(data)


def main():
    os.makedirs(OUT_TEX, exist_ok=True)
    os.makedirs(OUT_MOD, exist_ok=True)
    manifest = {
        "fetched_utc": datetime.now(timezone.utc).isoformat(),
        "source": "Poly Haven (https://polyhaven.com/)",
        "license": "CC0 1.0 Universal (Public Domain Dedication)",
        "textures": {},
        "models": {},
    }

    for ph_id, local_name in TEXTURES.items():
        info = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
        entry = {
            "polyhaven_id": ph_id,
            "url": f"https://polyhaven.com/a/{ph_id}",
            "license": "CC0 1.0",
            "resolution": "1k",
            "files": {},
        }
        # Pick Diffuse, nor_gl, arm (AO+Roughness+Metallic) or rough
        for map_key, out_suffix in [
            ("Diffuse", "albedo"),
            ("nor_gl", "normal"),
            ("arm", "arm"),
            ("Rough", "rough"),
        ]:
            if map_key not in info:
                continue
            res_dict = info[map_key].get("1k") or info[map_key].get("2k")
            if not res_dict:
                continue
            fmt = "jpg" if "jpg" in res_dict else ("png" if "png" in res_dict else None)
            if not fmt:
                continue
            url = res_dict[fmt]["url"]
            ext = "jpg" if fmt == "jpg" else "png"
            dst = os.path.join(OUT_TEX, f"{local_name}_{out_suffix}.{ext}")
            sz = download(url, dst)
            entry["files"][out_suffix] = {
                "path": os.path.relpath(dst, ROOT).replace("\\", "/"),
                "url": url,
                "bytes": sz,
            }
        manifest["textures"][local_name] = entry
        print(f"TEX OK: {local_name} ({ph_id}) -> {list(entry['files'].keys())}", flush=True)

    for ph_id in MODELS:
        info = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
        gltf_block = info.get("gltf", {})
        res_key = "1k" if "1k" in gltf_block else ("2k" if "2k" in gltf_block else None)
        if not res_key or "gltf" not in gltf_block[res_key]:
            print(f"MOD SKIP (no gltf): {ph_id}", flush=True)
            continue
        gltf_obj = gltf_block[res_key]["gltf"]
        mod_dir = os.path.join(OUT_MOD, ph_id)
        os.makedirs(mod_dir, exist_ok=True)
        main_url = gltf_obj["url"]
        main_name = os.path.basename(main_url)
        main_dst = os.path.join(mod_dir, main_name)
        total_bytes = download(main_url, main_dst)
        inc_files = [os.path.relpath(main_dst, ROOT).replace("\\", "/")]
        for inc_rel, inc_meta in gltf_obj.get("include", {}).items():
            inc_dst = os.path.join(mod_dir, inc_rel.replace("/", os.sep))
            total_bytes += download(inc_meta["url"], inc_dst)
            inc_files.append(os.path.relpath(inc_dst, ROOT).replace("\\", "/"))
        manifest["models"][ph_id] = {
            "polyhaven_id": ph_id,
            "url": f"https://polyhaven.com/a/{ph_id}",
            "license": "CC0 1.0",
            "resolution": res_key,
            "entry_gltf": os.path.relpath(main_dst, ROOT).replace("\\", "/"),
            "file_count": len(inc_files),
            "total_bytes": total_bytes,
        }
        print(f"MOD OK: {ph_id} ({res_key}, {len(inc_files)} files, {total_bytes//1024} KB)", flush=True)

    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"MANIFEST_OK: {MANIFEST_PATH}")


if __name__ == "__main__":
    main()
