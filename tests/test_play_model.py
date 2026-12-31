from pathlib import Path
import sys
import tempfile
import unittest
import copy
ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"pack"),str(ROOT/"linux"),str(ROOT/"examples/living-garden")]
import play_schema,play_model,skinpack_v4,worldpack
import build

class PlayTest(unittest.TestCase):
    def test_actions(self):
        s=copy.deepcopy(build.SPEC);v=play_model.fresh(s)
        self.assertTrue(play_model.action(v,s,0,100))
        self.assertFalse(play_model.action(v,s,0,111))
        self.assertTrue(play_model.action(v,s,0,112))
        self.assertEqual(v["harvest"],1)
        self.assertTrue(play_model.action(v,s,"fish",100))
        self.assertFalse(play_model.action(v,s,"fish",104))
        self.assertTrue(play_model.action(v,s,"fish",105))
        self.assertEqual(v["fish"],1)
        self.assertFalse(play_model.action(v,s,"https://x",200))
    def test_schema(self):
        for key,value in [("module","https://x"),("plots",True),("growth_seconds",0),("fishing_seconds",999),("script","alert(1)"),("asset","../../x"),("palette",{"grass":"url(https://x)"})]:
            x=copy.deepcopy(build.SPEC);x[key]=value
            with self.assertRaises(ValueError):play_schema.validate(x)
    def test_v2_anchor_contract(self):
        s=copy.deepcopy(build.SPEC);s["format"]=play_schema.ANCHORED_FORMAT
        row={"plots":[[.05+i*.13,.5,.10,.07] for i in range(6)],"fish":[.83,.52,.12,.2]}
        s["anchors"]={phase:copy.deepcopy(row) for phase in play_schema.PHASES}
        s["sprites"]=[["assets/crop-a.png","assets/crop-b.png","assets/crop-c.png"]]
        self.assertEqual(len(play_schema.assets(s)),3)
        for bad in (
            lambda x:x["anchors"]["day"]["plots"].__setitem__(1,x["anchors"]["day"]["plots"][0]),
            lambda x:x["anchors"]["day"]["fish"].__setitem__(2,1.1),
            lambda x:x["anchors"].pop("night"),
            lambda x:x["anchors"]["day"]["plots"][0].__setitem__(1,True),
            lambda x:x["sprites"][0].__setitem__(1,"https://example.com/a.png"),
            lambda x:x["sprites"][0].__setitem__(1,"../a.png"),
        ):
            broken=copy.deepcopy(s);bad(broken)
            with self.assertRaises(ValueError):play_schema.validate(broken)
    def test_persistence(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);a=play_model.save_path(root,"garden");b=play_model.save_path(root,"other")
            s=build.SPEC;v=play_model.fresh(s);play_model.action(v,s,0,123)
            play_model.save(a,s,v);self.assertEqual(play_model.load(a,s),v)
            self.assertEqual(play_model.load(b,s),play_model.fresh(s))
            a.unlink();a.symlink_to(b)
            with self.assertRaises(OSError):play_model.load(a,s)
    def test_pack_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);p=root/"demo.scenepack";build.build(p)
            m=skinpack_v4.validate(p);self.assertEqual(m["format"],skinpack_v4.FMT6)
            self.assertEqual(m["play"],build.SPEC)
            r=skinpack_v4.project_v4(p,root/"old.scenepack");self.assertTrue(r["lost_play"])
            out=root/"mac";out.mkdir();mac=worldpack.read(p,out)
            play=[x for x in worldpack.support(mac) if x["key"]=="play"][0]
            self.assertEqual(play["state"],"preserved")
            mac[worldpack.WORLD]["play"]["required"]=True
            with self.assertRaises(ValueError):worldpack.can_apply(mac,["desktop"])
if __name__=="__main__":unittest.main()
