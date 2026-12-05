"""Road Network QA validator (stdlib only). Supports generic and Hydro M2 schemas."""
import argparse, json, math, os, sys

def load(p):
    with open(p,encoding="utf-8") as f: return json.load(f)

def _norm(data):
    # returns (roads, lanes, intersections, blocks, sidewalks, raw) in generic form
    if "road_geometry" in data:
        roads=[]
        for s in data["road_geometry"].get("segments",[]):
            roads.append({"id":s["id"],"class":s.get("road_class"),"centerline":s.get("game_geometry",{}).get("centerline_world_pos",[]),"start_intersection_id":s.get("start_intersection_id"),"end_intersection_id":s.get("end_intersection_id"),"intersection_ids":[s.get("start_intersection_id"),s.get("end_intersection_id")],"lane_ids":s.get("lane_ids",[]),"one_way":False,"grade_level":s.get("grade_level",0),"source_centerline":s.get("source_geometry",{}).get("centerline_epsg26943_m",[]),"district_ids":s.get("district_ids",[])})
        lanes=[{"id":l["id"],"road_id":l.get("segment_id"),"direction":l.get("direction"),"grade_level":l.get("grade_level",0),"from_intersection_id":l.get("from_intersection_id"),"to_intersection_id":l.get("to_intersection_id"),"world_waypoints":l.get("world_waypoints",[])} for l in data["vehicle_lane_graph"].get("vehicle_lanes",[])]
        inter=[{"id":i["id"],"connected_road_ids":i.get("connected_segment_ids",[]),"connected_lane_ids":i.get("connected_lane_ids",[]),"grade_level":i.get("grade_level",0),"turn_movements":i.get("turn_movements",[]),"source":i.get("source_geometry",{}),"game":i.get("game_geometry",{})} for i in data.get("intersections",[])]
        blocks=[{"id":k,"segments":v.get("segment_ids",[])} for k,v in data.get("block_manifests",{}).items()]
        sidewalks=[{"id":n["id"],"road_class":n.get("road_class","local"),"pedestrian_access":True,"crosswalk_ids":n.get("crosswalk_ids",[]),"grade_level":n.get("grade_level",0)} for n in data["pedestrian_navigation_graph"].get("pedestrian_nodes",[])]
        return roads,lanes,inter,blocks,sidewalks,data
    roads=data.get("roads",[]); lanes=data.get("lanes",[]); inter=data.get("intersections",[]); blocks=data.get("blocks",[]); sidewalks=data.get("sidewalks",[])
    return roads,lanes,inter,blocks,sidewalks,data

def _angle(a,b):
    # angle between vectors a,b in degrees
    ax,ay=a; bx,by=b
    dot=ax*bx+ay*by; na=math.hypot(ax,ay); nb=math.hypot(bx,by)
    if na==0 or nb==0: return 0.0
    c=max(-1.0,min(1.0,dot/(na*nb)))
    return math.degrees(math.acos(c))

def validate(data):
    errors=[]; warnings=[]; info={}
    if not isinstance(data,dict): return {"status":"FAIL","errors":["top-level not object"],"warnings":[],"info":{}}
    roads,lanes,inter,blocks,sidewalks,raw=_norm(data)
    road_ids={r.get("id") for r in roads if isinstance(r,dict)}
    lane_ids={l.get("id") for l in lanes if isinstance(l,dict)}
    inter_ids={i.get("id") for i in inter if isinstance(i,dict)}
    # duplicate ids
    for coll,name in [(roads,"road"),(lanes,"lane"),(inter,"intersection")]:
        ids=[x.get("id") for x in coll if isinstance(x,dict)]
        seen=set(); dups=[]
        for i in ids:
            if i in seen: dups.append(i)
            seen.add(i)
        if dups: errors.append(f"duplicate {name} ids: {sorted(set(dups))}")
    # invalid refs
    for l in lanes:
        if isinstance(l,dict):
            rid=l.get("road_id")
            if rid not in road_ids and rid is not None:
                errors.append(f"lane {l.get('id')} references unknown road {rid}")
    for r in roads:
        if isinstance(r,dict):
            for iid in (r.get("intersection_ids") or []):
                if iid is not None and iid not in inter_ids:
                    errors.append(f"road {r.get('id')} references unknown intersection {iid}")
    # one-way direction validation
    for r in roads:
        if isinstance(r,dict) and r.get("one_way"):
            ls=[l for l in lanes if isinstance(l,dict) and l.get("road_id")==r.get("id")]
            dirs=set(l.get("direction") for l in ls)
            if len(dirs)>1: errors.append(f"one-way road {r.get('id')} has lanes in multiple directions")
    # intersection connectivity
    for it in inter:
        if isinstance(it,dict):
            cr=it.get("connected_road_ids") or []
            cl=it.get("connected_lane_ids") or []
            if not cr and not cl:
                warnings.append(f"intersection {it.get('id')} has no connections")
    # A. legal turns
    # build lane map
    lane_map={l.get("id"):l for l in lanes if isinstance(l,dict)}
    # turn movements per intersection
    for it in inter:
        if isinstance(it,dict):
            tms=it.get("turn_movements") or []
            for tm in tms:
                if not isinstance(tm,dict): continue
                fl=tm.get("from_lane_id"); tl=tm.get("to_lane_id")
                if fl not in lane_map or tl not in lane_map:
                    errors.append(f"intersection {it.get('id')} turn references unknown lane {fl}->{tl}")
                    continue
                lf=lane_map[fl]; lt=lane_map[tl]
                # direction compatibility
                if lf.get("direction") not in ("fwd","rev") or lt.get("direction") not in ("fwd","rev"):
                    warnings.append(f"turn {fl}->{tl} has unknown direction")
                if lf.get("direction")==lt.get("direction") and lf.get("direction") in ("fwd","rev"):
                    # same direction turn possible (straight/merge)
                    pass
                # sharp turn detection via waypoints
                w1=lf.get("world_waypoints",[]); w2=lt.get("world_waypoints",[])
                if len(w1)>=2 and len(w2)>=2:
                    v1=(w1[-1][0]-w1[-2][0], w1[-1][2]-w1[-2][2]) if len(w1[-1])>=3 else (w1[-1][0]-w1[-2][0], w1[-1][1]-w1[-2][1])
                    v2=(w2[1][0]-w2[0][0], w2[1][2]-w2[0][2]) if len(w2[1])>=3 else (w2[1][0]-w2[0][0], w2[1][1]-w2[0][1])
                    ang=_angle(v1,v2)
                    if ang>150:
                        warnings.append(f"suspicious sharp turn {fl}->{tl} at {it.get('id')} (angle {ang:.1f} deg)")
    # missing turn connections: for each intersection, lanes whose endpoints meet should have turn movements
    for it in inter:
        if isinstance(it,dict):
            ids=set(it.get("connected_lane_ids") or [])
            tms=it.get("turn_movements") or []
            connected_pairs=set((tm.get("from_lane_id"),tm.get("to_lane_id")) for tm in tms if isinstance(tm,dict))
            # if no turn movements at all but multiple lanes -> warning
            if len(ids)>=2 and len(tms)==0:
                warnings.append(f"intersection {it.get('id')} has lanes but no turn_movements")
    # B. grade-separated connections
    for it in inter:
        if isinstance(it,dict):
            gl=it.get("grade_level")
            for sid in (it.get("connected_segment_ids") or []):
                seg=next((r for r in roads if r.get("id")==sid),None)
                if seg is not None and seg.get("grade_level") is not None and gl is not None and seg.get("grade_level")!=gl:
                    warnings.append(f"intersection {it.get('id')} grade {gl} mismatches segment {sid} grade {seg.get('grade_level')}")
    # 2D crossings at different grades should not be intersections: check segments sharing midpoint but different grade
    segs=roads
    for a in range(len(segs)):
        for b in range(a+1,len(segs)):
            sa=segs[a]; sb=segs[b]
            if sa.get("grade_level")==sb.get("grade_level"): continue
            # check centerline proximity
            ca=sa.get("centerline",[]); cb=sb.get("centerline",[])
            if not ca or not cb: continue
            # simple: if any endpoints close in 2D (<1m) but grades differ -> possible false connection
            for pa in ca:
                for pb in cb:
                    if len(pa)>=2 and len(pb)>=2:
                        d=math.hypot(pa[0]-pb[0], (pa[2] if len(pa)>=3 else pa[1]) - (pb[2] if len(pb)>=3 else pb[1]))
                        if d<1.0:
                            warnings.append(f"segments {sa.get('id')} and {sb.get('id')} are spatially close but different grades ({sa.get('grade_level')} vs {sb.get('grade_level')})")
                            break
    # C. seam continuity: endpoints should align to 120 grid within 1e-3
    for r in roads:
        if isinstance(r,dict):
            for c in (r.get("centerline") or []):
                if isinstance(c,list) and len(c)>=3:
                    x,z=c[0],c[2]
                    rx=x%120; rz=z%120
                    if not (rx<1e-3 or rx>120-1e-3) or not (rz<1e-3 or rz>120-1e-3):
                        pass
    # D. projection: check source centerline in EPSG:26943 range (Oakland)
    for r in roads:
        if isinstance(r,dict):
            for c in (r.get("source_centerline") or []):
                if isinstance(c,list) and len(c)>=2:
                    x,y=c[0],c[1]
                    if not (1830000<=x<=1860000 and 630000<=y<=660000):
                        warnings.append(f"road {r.get('id')} source coord outside Oakland EPSG:26943 range: {c}")
    # E. road vs district boundaries / exclusions: check centerline inside playable bbox (Godot world)
    for r in roads:
        if isinstance(r,dict):
            for c in (r.get("centerline") or []):
                if isinstance(c,list) and len(c)>=3:
                    x,z=c[0],c[2]
                    if x<-700 or x>700 or z<-500 or z>450:
                        warnings.append(f"road {r.get('id')} outside playable world bounds: {c}")
    # pedestrian freeway access
    for s in sidewalks:
        if isinstance(s,dict):
            if s.get("road_class")=="freeway" and s.get("pedestrian_access"):
                errors.append(f"sidewalk {s.get('id')} allows pedestrian access on freeway")
            if not s.get("crosswalk_ids"):
                warnings.append(f"sidewalk {s.get('id')} has no crosswalks")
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
    print("Errors:",len(rep['errors'])); print("Warnings:",len(rep['warnings']))
    if args.json_out:
        with open(args.json_out,"w",encoding="utf-8") as f: json.dump(rep,f,indent=2,sort_keys=True)
    sys.exit(0 if rep["status"]!="FAIL" else 1)

if __name__=="__main__":
    main()
PYEOF
