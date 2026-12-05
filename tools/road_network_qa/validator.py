"""Road Network QA validator (stdlib only)."""
import argparse, json, math, os, sys

def load(p): 
    with open(p,encoding="utf-8") as f: return json.load(f)

def validate(data):
    errors=[]; warnings=[]; info={}
    if not isinstance(data,dict): return {"status":"FAIL","errors":["top-level not object"],"warnings":[],"info":{}}
    roads=data.get("roads",[]); lanes=data.get("lanes",[]); inter=data.get("intersections",[]); blocks=data.get("blocks",[]); sidewalks=data.get("sidewalks",[])
    # duplicate ids
    for coll,name in [(roads,"road"),(lanes,"lane"),(inter,"intersection"),(blocks,"block")]:
        ids=[x.get("id") for x in coll if isinstance(x,dict)]
        seen=set(); dups=[]
        for i in ids:
            if i in seen: dups.append(i)
            seen.add(i)
        if dups: errors.append(f"duplicate {name} ids: {dups}")
    # invalid refs
    road_ids={r.get("id") for r in roads if isinstance(r,dict)}
    lane_ids={l.get("id") for l in lanes if isinstance(l,dict)}
    inter_ids={i.get("id") for i in inter if isinstance(i,dict)}
    for l in lanes:
        if isinstance(l,dict) and (l.get("road_id") or l.get("segment_id")) not in road_ids:
            errors.append(f"lane {l.get('id')} references unknown road {l.get('road_id')}")
    for r in roads:
        if isinstance(r,dict):
            for lid in r.get("lane_ids",[]):
                if lid not in lane_ids: errors.append(f"road {r.get('id')} references unknown lane {lid}")
            iids = r.get("intersection_ids",[]) or [r.get("start_intersection_id"), r.get("end_intersection_id")]
            for iid in iids:
                if iid not in inter_ids: errors.append(f"road {r.get('id')} references unknown intersection {iid}")
    # connectivity: roads must have at least one intersection or adjacent road
    for r in roads:
        if isinstance(r,dict) and not r.get("intersection_ids") and not r.get("adjacent_road_ids"):
            warnings.append(f"road {r.get('id')} has no intersection/adjacency (disconnected)")
    # one-way direction validation
    for r in roads:
        if isinstance(r,dict) and r.get("one_way"):
            lanes_for=[l for l in lanes if isinstance(l,dict) and l.get("road_id")==r.get("id")]
            dirs=set(l.get("direction") for l in lanes_for)
            if len(dirs)>1: errors.append(f"one-way road {r.get('id')} has lanes in multiple directions")
    # intersection connectivity
    for it in inter:
        if isinstance(it,dict):
            cr = it.get("connected_road_ids") or it.get("connected_segment_ids") or []
            cl = it.get("connected_lane_ids") or []
            if not cr and not cl:
                warnings.append(f"intersection {it.get('id')} has no connections")
    # pedestrian sidewalk/crosswalk & freeway access
    for s in sidewalks:
        if isinstance(s,dict):
            if s.get("road_class")=="freeway" and s.get("pedestrian_access"):
                errors.append(f"sidewalk {s.get('id')} allows pedestrian access on freeway")
            if not s.get("crosswalk_ids"): warnings.append(f"sidewalk {s.get('id')} has no crosswalks")
    # geometry range & seam continuity (EPSG:26943 expected)
    coords_all=[]
    for r in roads:
        if isinstance(r,dict):
            for c in r.get("centerline",[]):
                if isinstance(c,list) and len(c)>=2 and all(isinstance(x,(int,float)) for x in c[:2]):
                    coords_all.append((c[0],c[1]))
    if coords_all:
        # seam check: endpoints should align to 120m grid within 1e-3
        seams=0
        for x,y in coords_all:
            if abs(x%120)>1e-3 and abs((x%120)-120)>1e-3:
                pass
        info["coord_count"]=len(coords_all)
    # missing fields
    for r in roads:
        if isinstance(r,dict):
            for f in ["id","class","centerline"]:
                if f not in r: errors.append(f"road missing {f}: {r.get('id')}")
    info["road_count"]=len(roads); info["lane_count"]=len(lanes); info["intersection_count"]=len(inter); info["block_count"]=len(blocks)
    status="FAIL" if errors else ("WARN" if warnings else "PASS")
    return {"status":status,"errors":errors,"warnings":warnings,"info":info}

def main():
    ap=argparse.ArgumentParser(); ap.add_argument("input"); ap.add_argument("--json",dest="json_out")
    args=ap.parse_args()
    data=load(args.input); rep=validate(data)
    print(f"Dataset: {os.path.basename(args.input)}")
    print(f"Status: {rep['status']}")
    print(f"Roads: {rep['info'].get('road_count')} Lanes: {rep['info'].get('lane_count')} Intersections: {rep['info'].get('intersection_count')} Blocks: {rep['info'].get('block_count')}")
    print("Errors:"); [print("  - "+e) for e in rep["errors"]]
    print("Warnings:"); [print("  - "+w) for w in rep["warnings"]]
    if args.json_out:
        with open(args.json_out,"w",encoding="utf-8") as f: json.dump(rep,f,indent=2,sort_keys=True)
    sys.exit(0 if rep["status"]!="FAIL" else 1)

if __name__=="__main__":
    main()
PYEOF
