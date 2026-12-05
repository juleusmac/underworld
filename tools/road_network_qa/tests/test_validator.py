import json, os, sys, tempfile, subprocess, unittest
BASE=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VAL=os.path.join(BASE,"validator.py")
PY="C:\\ProgramData\\shatt\\KiloDesktop\\app-1.0.0\\resources\\bridge\\python\\python.exe"
def run(args): return subprocess.run([PY,VAL]+args,capture_output=True,text=True)
class T(unittest.TestCase):
    def tmp(self,o):
        fd,p=tempfile.mkstemp(suffix=".json"); 
        with os.fdopen(fd,"w") as f: json.dump(o,f); return p
    def test_valid(self):
        r=run([os.path.join(BASE,"fixtures","valid.json")]); self.assertEqual(r.returncode,0)
    def test_dup_road(self):
        o={"roads":[{"id":"r1","class":"a","centerline":[[0,0],[1,0]],"intersection_ids":[],"lane_ids":[]},{"id":"r1","class":"a","centerline":[[0,0],[1,0]],"intersection_ids":[],"lane_ids":[]}],"lanes":[],"intersections":[],"blocks":[],"sidewalks":[]}
        r=run([self.tmp(o)]); self.assertNotEqual(r.returncode,0)
    def test_invalid_ref(self):
        o={"roads":[{"id":"r1","class":"a","centerline":[[0,0],[1,0]],"intersection_ids":["i9"],"lane_ids":[]}],"lanes":[],"intersections":[],"blocks":[],"sidewalks":[]}
        r=run([self.tmp(o)]); self.assertNotEqual(r.returncode,0)
    def test_freeway_ped(self):
        o={"roads":[],"lanes":[],"intersections":[],"blocks":[],"sidewalks":[{"id":"s1","road_class":"freeway","pedestrian_access":True,"crosswalk_ids":[]}]}
        r=run([self.tmp(o)]); self.assertNotEqual(r.returncode,0)
    def test_missing_field(self):
        o={"roads":[{"class":"a","centerline":[[0,0],[1,0]]}],"lanes":[],"intersections":[],"blocks":[],"sidewalks":[]}
        r=run([self.tmp(o)]); self.assertNotEqual(r.returncode,0)
    def test_oneway_multi(self):
        o={"roads":[{"id":"r1","class":"a","centerline":[[0,0],[1,0]],"intersection_ids":[],"lane_ids":["l1","l2"],"one_way":True}],"lanes":[{"id":"l1","road_id":"r1","direction":"east"},{"id":"l2","road_id":"r1","direction":"west"}],"intersections":[],"blocks":[],"sidewalks":[]}
        r=run([self.tmp(o)]); self.assertNotEqual(r.returncode,0)
if __name__=="__main__": unittest.main()