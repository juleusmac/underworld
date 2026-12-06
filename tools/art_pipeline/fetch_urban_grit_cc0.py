"""Fetch free CC0 Poly Haven urban grit models (trash bags, cardboard boxes, manhole cover,
concrete road barrier, chainlink fence, fire escape) and update manifest.json.
"""
import json
import os
import urllib.request

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
RAW_DIR = os.path.join(ROOT, "assets", "third_party", "polyhaven", "raw_grit_tmp")
MANIFEST_PATH = os.path.join(ROOT, "assets", "third_party", "polyhaven", "manifest.json")
HEADERS = {"User-Agent": "TheUnderworld-ArtPipeline/1.0 (CC0 urban grit fetcher)"}

GRIT_MODELS = [
    "trashbag",
    "cardboard_box_01",
    "water_manhole_cover",
    "concrete_road_barrier",
    "modular_chainlink_fence",
    "modular_fire_escape",
]


def fetch_json(url: str):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def download(url: str, dst: str) -> int:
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
    os.makedirs(RAW_DIR, exist_ok=True)
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    for ph_id in GRIT_MODELS:
        info = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
        gltf_block = info.get("gltf", {})
        res_key = "1k" if "1k" in gltf_block else ("2k" if "2k" in gltf_block else None)
        if not res_key or "gltf" not in gltf_block[res_key]:
            print(f"SKIP {ph_id}", flush=True)
            continue
        gltf_obj = gltf_block[res_key]["gltf"]
        mdir = os.path.join(RAW_DIR, ph_id)
        os.makedirs(mdir, exist_ok=True)
        main_dst = os.path.join(mdir, os.path.basename(gltf_obj["url"]))
        total_b = download(gltf_obj["url"], main_dst)
        cnt = 1
        for inc_rel, inc_meta in gltf_obj.get("include", {}).items():
            total_b += download(inc_meta["url"], os.path.join(mdir, inc_rel.replace("/", os.sep)))
            cnt += 1
        manifest["models"][ph_id] = {
            "polyhaven_id": ph_id,
            "url": f"https://polyhaven.com/a/{ph_id}",
            "license": "CC0 1.0",
            "resolution": res_key,
            "optimized_glb": f"assets/models/glb/props/ph_{ph_id}_opt.glb",
            "raw_files": cnt,
            "raw_bytes": total_b,
        }
        print(f"GRIT_FETCH_OK {ph_id} ({cnt} files, {total_b // 1024} KB)", flush=True)

    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("GRIT_MANIFEST_UPDATED")


if __name__ == "__main__":
    main()
