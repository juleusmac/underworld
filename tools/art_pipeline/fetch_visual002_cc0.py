"""VISUAL-002 Free Commercial-Safe CC0 Asset Fetcher:
1. Poly Haven (CC0 1.0):
   - Artist-modeled urban architecture & details: modular_urban_apartments_facade,
     modular_factory_facade, rollershutter_door, security_camera_01,
     modular_metal_gutter, modular_electricity_poles
   - Clean urban plaster/painted metal PBR: plaster_grey_04, painted_metal_shutter
   - Urban HDRIs (1K .hdr): golden hour & night urban lighting
2. ambientCG (CC0 1.0):
   - Weathered concrete, urban brick, road grime / decal stains via ambientCG public API
3. Writes complete CC0 provenance & creator metadata to assets/third_party/visual002_manifest.json
   and saves LICENSE_CC0.txt alongside every third-party folder.
"""
import json
import os
import urllib.request
import zipfile
from datetime import datetime, timezone

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
PH_RAW = os.path.join(ROOT, "assets", "third_party", "polyhaven", "raw_v2_tmp")
PH_TEX = os.path.join(ROOT, "assets", "third_party", "polyhaven", "textures")
PH_HDRI = os.path.join(ROOT, "assets", "third_party", "polyhaven", "hdri")
ACG_TEX = os.path.join(ROOT, "assets", "third_party", "ambientcg", "textures")
MANIFEST_OUT = os.path.join(ROOT, "assets", "third_party", "visual002_manifest.json")
HEADERS = {"User-Agent": "TheUnderworld-VISUAL002/1.0 (CC0 asset pipeline)"}

CC0_TEXT = (
    "CC0 1.0 Universal (Public Domain Dedication)\n"
    "https://creativecommons.org/publicdomain/zero/1.0/\n"
    "Commercial use: Permitted without restriction.\n"
    "Attribution: Not legally required (tracked in FREE_ASSET_LIBRARY_MASTER.md).\n"
)

PH_MODELS = [
    "modular_urban_apartments_facade",
    "modular_factory_facade",
    "rollershutter_door",
    "security_camera_01",
    "modular_metal_gutter",
    "modular_electricity_poles",
]

PH_TEXTURES = {
    "plaster_grey_04": "clean_plaster",
    "painted_metal_shutter": "painted_metal_shutter",
    "brick_wall_02": "weathered_brick_alt",
}

ACG_IDS = [
    ("Concrete034", "acg_weathered_concrete"),
    ("Bricks075A", "acg_urban_brick"),
    ("Asphalt026C", "acg_cracked_asphalt"),
    ("Leaking001", "acg_wall_stain_decal"),
]


def fetch_json(url: str):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def download(url: str, dst: str) -> int:
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if os.path.exists(dst) and os.path.getsize(dst) > 0:
        return os.path.getsize(dst)
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=90) as r:
        data = r.read()
    with open(dst, "wb") as f:
        f.write(data)
    return len(data)


def main():
    for d in (PH_RAW, PH_TEX, PH_HDRI, ACG_TEX):
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(os.path.dirname(d), "LICENSE_CC0.txt"), "w", encoding="utf-8") as lf:
            lf.write(CC0_TEXT)

    manifest = {
        "fetched_utc": datetime.now(timezone.utc).isoformat(),
        "polyhaven_models": {},
        "polyhaven_textures": {},
        "polyhaven_hdris": {},
        "ambientcg_textures": {},
    }

    # 1. Poly Haven Models
    for ph_id in PH_MODELS:
        try:
            meta = fetch_json(f"https://api.polyhaven.com/info/{ph_id}")
            files = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
            gltf_b = files.get("gltf", {})
            rk = "1k" if "1k" in gltf_b else ("2k" if "2k" in gltf_b else None)
            if not rk or "gltf" not in gltf_b[rk]:
                print(f"PH_MOD_SKIP {ph_id}", flush=True)
                continue
            gobj = gltf_b[rk]["gltf"]
            mdir = os.path.join(PH_RAW, ph_id)
            os.makedirs(mdir, exist_ok=True)
            main_dst = os.path.join(mdir, os.path.basename(gobj["url"]))
            tot = download(gobj["url"], main_dst)
            for inc_rel, inc_m in gobj.get("include", {}).items():
                tot += download(inc_m["url"], os.path.join(mdir, inc_rel.replace("/", os.sep)))
            authors = list((meta.get("authors") or {}).keys())
            manifest["polyhaven_models"][ph_id] = {
                "name": meta.get("name", ph_id),
                "url": f"https://polyhaven.com/a/{ph_id}",
                "creators": authors,
                "license": "CC0 1.0 Universal",
                "resolution": rk,
                "raw_bytes": tot,
                "final_glb": f"assets/models/glb/props/ph_{ph_id}_opt.glb",
                "blend_source": f"assets/blender_sources/ph_{ph_id}_opt.blend",
            }
            print(f"PH_MOD_OK {ph_id} creators={authors} ({tot//1024} KB)", flush=True)
        except Exception as e:
            print(f"PH_MOD_ERR {ph_id}: {e}", flush=True)

    # 2. Poly Haven Clean Textures
    for ph_id, local in PH_TEXTURES.items():
        try:
            meta = fetch_json(f"https://api.polyhaven.com/info/{ph_id}")
            files = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
            got = {}
            for mk, suf in [("Diffuse", "albedo"), ("nor_gl", "normal"), ("arm", "arm")]:
                if mk in files and "1k" in files[mk]:
                    rd = files[mk]["1k"]
                    fmt = "jpg" if "jpg" in rd else ("png" if "png" in rd else None)
                    if fmt:
                        dst = os.path.join(PH_TEX, f"{local}_{suf}.{fmt}")
                        download(rd[fmt]["url"], dst)
                        got[suf] = os.path.relpath(dst, ROOT).replace("\\", "/")
            manifest["polyhaven_textures"][local] = {
                "polyhaven_id": ph_id,
                "url": f"https://polyhaven.com/a/{ph_id}",
                "creators": list((meta.get("authors") or {}).keys()),
                "license": "CC0 1.0 Universal",
                "files": got,
            }
            print(f"PH_TEX_OK {local} ({ph_id}) -> {list(got.keys())}", flush=True)
        except Exception as e:
            print(f"PH_TEX_ERR {ph_id}: {e}", flush=True)

    # 3. Poly Haven Urban HDRIs (1K .hdr)
    try:
        hdris = fetch_json("https://api.polyhaven.com/assets?t=hdris")
        picks = []
        for hid, hmeta in hdris.items():
            cats = set(hmeta.get("categories", []))
            if "urban" in cats and ("sunset" in cats or "sunrise" in cats) and len([p for p in picks if p[0] == "day"]) == 0:
                picks.append(("day", hid))
            if "urban" in cats and "night" in cats and len([p for p in picks if p[0] == "night"]) == 0:
                picks.append(("night", hid))
            if len(picks) >= 2:
                break
        for tag, hid in picks:
            meta = fetch_json(f"https://api.polyhaven.com/info/{hid}")
            files = fetch_json(f"https://api.polyhaven.com/files/{hid}")
            hdri_1k = files.get("hdri", {}).get("1k", {}).get("hdr", {})
            if "url" in hdri_1k:
                dst = os.path.join(PH_HDRI, f"urban_{tag}_{hid}_1k.hdr")
                sz = download(hdri_1k["url"], dst)
                manifest["polyhaven_hdris"][tag] = {
                    "polyhaven_id": hid,
                    "url": f"https://polyhaven.com/a/{hid}",
                    "creators": list((meta.get("authors") or {}).keys()),
                    "license": "CC0 1.0 Universal",
                    "path": os.path.relpath(dst, ROOT).replace("\\", "/"),
                    "bytes": sz,
                }
                print(f"PH_HDRI_OK {tag}={hid} ({sz//1024} KB)", flush=True)
    except Exception as e:
        print(f"PH_HDRI_ERR: {e}", flush=True)

    # 4. ambientCG CC0 Materials & Decals (1K-JPG zip via public API)
    for acg_id, local in ACG_IDS:
        try:
            api_url = f"https://ambientcg.com/api/v2/full_json?id={acg_id}&include=downloadData"
            data = fetch_json(api_url)
            assets = data.get("foundAssets", [])
            if not assets:
                print(f"ACG_NOT_FOUND {acg_id}", flush=True)
                continue
            a = assets[0]
            dl_list = a.get("downloadFolders", {}).get("default", {}).get("downloadFiletypeCategories", {}).get("zip", {}).get("downloads", [])
            chosen = None
            for item in dl_list:
                attr = item.get("attribute", "")
                if attr == "1K-JPG":
                    chosen = item
                    break
            if not chosen and dl_list:
                chosen = dl_list[0]
            if not chosen:
                print(f"ACG_NO_ZIP {acg_id}", flush=True)
                continue
            zip_dst = os.path.join(ACG_TEX, f"{local}.zip")
            download(chosen["downloadLink"], zip_dst)
            extracted = {}
            with zipfile.ZipFile(zip_dst, "r") as zf:
                for member in zf.namelist():
                    low = member.lower()
                    if any(k in low for k in ("_color.", "_normalgl.", "_roughness.", "_ambientocclusion.", "_opacity.")):
                        out_f = os.path.join(ACG_TEX, f"{local}_{os.path.basename(member)}")
                        with zf.open(member) as src_f, open(out_f, "wb") as dst_f:
                            dst_f.write(src_f.read())
                        extracted[os.path.basename(member)] = os.path.relpath(out_f, ROOT).replace("\\", "/")
            os.remove(zip_dst)
            manifest["ambientcg_textures"][local] = {
                "ambientcg_id": acg_id,
                "url": f"https://ambientcg.com/view?id={acg_id}",
                "creator": "Lennart Demes (ambientCG)",
                "license": "CC0 1.0 Universal",
                "attribute": chosen.get("attribute", "1K-JPG"),
                "files": extracted,
            }
            print(f"ACG_OK {local} ({acg_id}) -> {len(extracted)} maps", flush=True)
        except Exception as e:
            print(f"ACG_ERR {acg_id}: {e}", flush=True)

    with open(MANIFEST_OUT, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("VISUAL002_MANIFEST_OK:", MANIFEST_OUT)


if __name__ == "__main__":
    main()
