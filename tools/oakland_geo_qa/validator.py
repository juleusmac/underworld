"""Offline Oakland GeoJSON QA validator. Stdlib only. No network."""
import argparse, json, math, os, sys

OAKLAND_BBOX_4326 = (-122.35, 37.68, -122.05, 37.89)
CRS_INFO = {"EPSG:4326":{"units":"degrees"},"EPSG:2227":{"units":"us_survey_feet"},"EPSG:26943":{"units":"meters"}}
EXTENTS = {"EPSG:2227":(6400000,1900000,6600000,2200000),"EPSG:26943":(1950000,580000,2015000,670000)}
REQUIRED_META = ["crs","source","license"]
REQUIRED_PROPS = ["id","name"]

def load(path):
    with open(path,encoding="utf-8") as f: return json.load(f)

def flatten_coords(c, out):
    if isinstance(c,(int,float)) and not isinstance(c,bool):
        out.append(c)
    elif isinstance(c,list):
        for x in c: flatten_coords(x,out)

def collect_polys(geom, polys):
    if not isinstance(geom,dict): return
    t=geom.get("type"); coords=geom.get("coordinates")
    if t=="Polygon":
        polys.append(coords)
    elif t=="MultiPolygon":
        for p in coords: polys.append(p)
    elif t in ("GeometryCollection",):
        for g in geom.get("geometries",[]): collect_polys(g,polys)

def ring_valid(ring):
    errs=[]
    if not isinstance(ring,list) or len(ring)<4: errs.append("ring has fewer than 4 positions"); return errs
    if ring[0]!=ring[-1]: errs.append("ring not closed")
    for p in ring:
        if not (isinstance(p,list) and len(p)>=2 and all(isinstance(x,(int,float)) and not isinstance(x,bool) for x in p[:2])): errs.append("non-numeric coord"); break
    return errs

def self_intersect(ring):
    # segment intersection check (excluding adjacent sharing endpoints)
    segs=[(ring[i],ring[i+1]) for i in range(len(ring)-1)]
    for i in range(len(segs)):
        for j in range(i+2,len(segs)):
            if i==0 and j==len(segs)-1: continue
            a,b=segs[i]; c,d=segs[j]
            if segments_intersect(a,b,c,d): return True
    return False

def segments_intersect(a,b,c,d):
    def cross(o,a,b): return (a[0]-o[0])*(b[1]-o[1])-(a[1]-o[1])*(b[0]-o[0])
    d1=cross(c,d,a); d2=cross(c,d,b); d3=cross(a,b,c); d4=cross(a,b,d)
    if ((d1>0) != (d2>0)) and ((d3>0)!=(d4>0)): return True
    return False

def point_in_ring(px,py,ring):
    inside=False
    j=len(ring)-1
    for i in range(len(ring)):
        xi,yi=ring[i][0],ring[i][1]
        xj,yj=ring[j][0],ring[j][1]
        if ((yi>py)!=(yj>py)) and (px < (xj-xi)*(py-yi)/(yj-yi)+xi):
            inside=not inside
        j=i
    return inside

def point_in_poly(px,py,poly):
    if not point_in_ring(px,py,poly[0]): return False
    for hole in poly[1:]:
        if point_in_ring(px,py,hole): return False
    return True

def polys_overlap(p1,p2):
    # sample + edge crossing heuristic: check if any vertex of p1 inside p2 or vice versa, or edges cross
    for ring in [p1[0]]:
        for pt in ring:
            if point_in_poly(pt[0],pt[1],p2): return True
    for ring in [p2[0]]:
        for pt in ring:
            if point_in_poly(pt[0],pt[1],p1): return True
    # edge crossing
    for i in range(len(p1[0])-1):
        for j in range(len(p2[0])-1):
            if segments_intersect(p1[0][i],p1[0][i+1],p2[0][j],p2[0][j+1]):
                return True
    return False

def validate(data, registry=None):
    errors=[]; warnings=[]; info={}
    if not isinstance(data,dict):
        return {"status":"FAIL","errors":["Top-level JSON not object"],"warnings":[],"info":{}}
    if data.get("type")!="FeatureCollection":
        errors.append("Top-level type not 'FeatureCollection'")
    features=data.get("features")
    if not isinstance(features,list):
        errors.append("'features' missing/not array"); features=[]
    # metadata
    meta = data.get("metadata") if isinstance(data.get("metadata"),dict) else (data.get("properties") if isinstance(data.get("properties"),dict) else {})
    # CRS conflict: top-level crs vs metadata
    top_crs = None
    if isinstance(data.get("crs"),dict):
        top_crs = data["crs"].get("properties",{}).get("name")
    meta_crs = meta.get("crs") or meta.get("coordinate_reference_system") if isinstance(meta,dict) else None
    if isinstance(meta_crs, dict):
        meta_crs = meta_crs.get("crs_code") or meta_crs.get("crs_name") or meta_crs.get("name")
    crs = meta_crs or top_crs
    if meta_crs and top_crs and meta_crs!=top_crs:
        errors.append(f"CRS conflict: metadata '{meta_crs}' vs top-level '{top_crs}'")
    if crs is None:
        errors.append("Missing coordinate reference metadata (CRS)")
    elif crs not in CRS_INFO:
        warnings.append(f"Unknown CRS declaration: {crs}")
    for f in ["source","license"]:
        if not (isinstance(meta,dict) and meta.get(f)):
            warnings.append(f"Missing '{f}' metadata")
    # features
    ids=set(); dup=[]
    geom_types=set()
    coords_all=[]
    missing_props=[]
    invalid_geom=[]
    polys=[]  # list of (id, polygon)
    empty_geom=0
    for i,feat in enumerate(features):
        if not isinstance(feat,dict) or feat.get("type")!="Feature":
            errors.append(f"Feature {i} invalid Feature"); continue
        fid = feat.get("id")
        props = feat.get("properties") or {}
        if not isinstance(props,dict): errors.append(f"Feature {i} properties not object"); props={}
        if "name" not in props: missing_props.append((fid if fid is not None else i,"name"))
        if fid is None: fid=props.get("id")
        if fid is not None:
            if fid in ids: dup.append(fid)
            ids.add(fid)
        if registry and fid is not None and fid not in registry.get("ids",[]):
            warnings.append(f"Feature id '{fid}' not in registry")
        geom = feat.get("geometry")
        if not isinstance(geom,dict):
            errors.append(f"Feature {i} missing geometry"); continue
        gtype = geom.get("type"); geom_types.add(gtype)
        if gtype=="GeometryCollection":
            for g in geom.get("geometries",[]): 
                if isinstance(g,dict) and g.get("type") in ("Polygon","MultiPolygon"): collect_polys(g,polys)
                if isinstance(g,dict) and g.get("coordinates") is None: empty_geom+=1
            continue
        coords = geom.get("coordinates")
        if coords is None:
            errors.append(f"Feature {i} missing coordinates"); empty_geom+=1; continue
        # empty check
        flat=[]
        flatten_coords(coords,flat)
        if len(flat)==0:
            errors.append(f"Feature {i} empty geometry"); empty_geom+=1; continue
        if gtype in ("Polygon","MultiPolygon"):
            collect_polys(geom,polys)
            # validate rings
            p_list = [geom["coordinates"]] if gtype=="Polygon" else geom["coordinates"]
            for poly in p_list:
                for ri,ring in enumerate(poly):
                    for e in ring_valid(ring):
                        errors.append(f"Feature {i} ring {ri}: {e}")
                    if ri==0 and len(ring)>=4 and ring[0]==ring[-1]:
                        if self_intersect(ring):
                            errors.append(f"Feature {i} polygon self-intersects")
        # numeric check
        bad=False
        for v in flat:
            if not isinstance(v,(int,float)) or isinstance(v,bool) or math.isnan(v) or math.isinf(v):
                bad=True; break
        if bad:
            errors.append(f"Feature {i} non-numeric/invalid coordinate"); continue
        for j in range(0,len(flat),2):
            coords_all.append((flat[j],flat[j+1]))
    # range validation
    if coords_all:
        xs=[c[0] for c in coords_all]; ys=[c[1] for c in coords_all]
        info["extent"]={"min_x":min(xs),"max_x":max(xs),"min_y":min(ys),"max_y":max(ys)}
        if crs=="EPSG:4326":
            for x,y in coords_all:
                if not (-180<=x<=180 and -90<=y<=90):
                    errors.append("Coordinate outside valid lon/lat range"); break
            in_oak = any(OAKLAND_BBOX_4326[0]<=x<=OAKLAND_BBOX_4326[2] and OAKLAND_BBOX_4326[1]<=y<=OAKLAND_BBOX_4326[3] for x,y in coords_all)
            if not in_oak: warnings.append("No coordinates in expected Oakland bbox (EPSG:4326)")
            if any(abs(x)>180 or abs(y)>90 for x,y in coords_all):
                errors.append("Coordinates exceed geographic range but CRS says EPSG:4326")
        elif crs in ("EPSG:2227","EPSG:26943"):
            e=EXTENTS[crs]; xmin,ymin,xmax,ymax=e
            out=[(x,y) for x,y in coords_all if not (xmin<=x<=xmax and ymin<=y<=ymax)]
            if crs=="EPSG:2227" and all(1900000<=x<=2020000 and 570000<=y<=680000 for x,y in coords_all):
                errors.append("Coordinates appear meters but CRS declared EPSG:2227 (feet)")
            if crs=="EPSG:26943" and all(6300000<=x<=6650000 and 1800000<=y<=2250000 for x,y in coords_all):
                errors.append("Coordinates appear feet but CRS declared EPSG:26943 (meters)")
            if len(out)==len(coords_all): warnings.append("No coordinates in expected Oakland extent for declared CRS")
            elif out: warnings.append(f"{len(out)} of {len(coords_all)} coordinates outside expected extent")
    if len(features)==0: warnings.append("Dataset contains no features")
    allowed={"Point","LineString","Polygon","MultiPoint","MultiLineString","MultiPolygon","GeometryCollection"}
    for gt in geom_types:
        if gt not in allowed: errors.append(f"Unsupported geometry type: {gt}")
    # polygon overlap detection
    overlap_pairs=[]
    for a in range(len(polys)):
        for b in range(a+1,len(polys)):
            if polys_overlap(polys[a][0] if isinstance(polys[a],tuple) else polys[a], polys[b][0] if isinstance(polys[b],tuple) else polys[b]):
                # polys stored as raw polygon lists; normalize
                pass
    # polys is list of coordinate arrays (polygon). Re-evaluate properly:
    poly_list = polys
    for a in range(len(poly_list)):
        for b in range(a+1,len(poly_list)):
            if polys_overlap(poly_list[a], poly_list[b]):
                overlap_pairs.append((a,b))
    if overlap_pairs:
        warnings.append(f"Polygon overlaps detected: {len(overlap_pairs)} pair(s)")
    # uncovered-area detection: sample grid over bbox of all polys
    if poly_list and crs=="EPSG:4326":
        # sample 20x20 grid over Oakland bbox
        gaps=0; total=0
        for i in range(20):
            for j in range(20):
                lon=OAKLAND_BBOX_4326[0]+(OAKLAND_BBOX_4326[2]-OAKLAND_BBOX_4326[0])*i/19
                lat=OAKLAND_BBOX_4326[1]+(OAKLAND_BBOX_4326[3]-OAKLAND_BBOX_4326[1])*j/19
                total+=1
                if not any(point_in_poly(lon,lat,p) for p in poly_list):
                    gaps+=1
        if gaps>0:
            warnings.append(f"Coverage gaps: {gaps}/{total} sampled points uncovered")
    info["feature_count"]=len(features)
    info["geometry_types"]=sorted(geom_types)
    info["declared_crs"]=crs
    info["duplicate_ids"]=dup
    info["missing_properties"]=missing_props
    info["polygon_count"]=len(poly_list)
    info["empty_geometries"]=empty_geom
    info["overlap_pairs"]=overlap_pairs
    status="FAIL" if errors else ("WARN" if warnings else "PASS")
    return {"status":status,"errors":errors,"warnings":warnings,"info":info}

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("input")
    ap.add_argument("--registry")
    ap.add_argument("--json",dest="json_out")
    args=ap.parse_args()
    data=load(args.input)
    registry=None
    if args.registry:
        registry=json.load(open(args.registry,encoding="utf-8"))
    rep=validate(data,registry)
    print(f"Dataset: {os.path.basename(args.input)}")
    print(f"Status: {rep['status']}")
    print(f"Features: {rep['info'].get('feature_count')}")
    print(f"Geometry types: {rep['info'].get('geometry_types')}")
    print(f"CRS: {rep['info'].get('declared_crs')}")
    if "extent" in rep["info"]: print(f"Extent: {rep['info']['extent']}")
    print(f"Duplicate IDs: {rep['info'].get('duplicate_ids')}")
    print(f"Missing properties: {rep['info'].get('missing_properties')}")
    print(f"Polygons: {rep['info'].get('polygon_count')}  Empty geom: {rep['info'].get('empty_geometries')}")
    print("Errors:"); [print("  - "+e) for e in rep["errors"]]
    print("Warnings:"); [print("  - "+w) for w in rep["warnings"]]
    if args.json_out:
        with open(args.json_out,"w",encoding="utf-8") as f: json.dump(rep,f,indent=2,sort_keys=True)
    sys.exit(0 if rep["status"]!="FAIL" else 1)

if __name__=="__main__":
    main()
