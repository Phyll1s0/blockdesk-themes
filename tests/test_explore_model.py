import json
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"),str(ROOT/"pack")]
import explore_model as model
import ecosystem
import world_session

class Explorer(unittest.TestCase):
    def test_local_slots_and_swap_never_accept_paths_or_unknown_apps(self):
        apps={"foot.desktop","mousepad.desktop"}
        self.assertEqual(model.local_slots(["foot.desktop","foot.desktop","/tmp/x.desktop","unknown.desktop",None,None,None,None],apps),["foot.desktop"]+[None]*7)
        self.assertEqual(model.assign_slot(["foot.desktop","mousepad.desktop"]+[None]*6,1,"foot.desktop"),["mousepad.desktop","foot.desktop"]+[None]*6)
        with self.assertRaises(ValueError):model.assign_slot([None]*8,3,"../../bad.desktop")
        with self.assertRaises(ValueError):model.assign_slot([None]*8,8,None)
    def test_hotspot_cover_geometry_has_no_stretch_or_offscreen_hit(self):
        self.assertEqual(model.cover_rect(1280,720,1920,1080),(0,0,1280,720))
        self.assertIsNone(model.visible_rect([0,0,.09,.09],1280,720,1024,1024))
        rows=[dict(action="menu",rect=[.4,.4,.2,.2])]
        result=model.staged_hotspots(rows,(1000,1000),(1280,720))
        self.assertAlmostEqual(result[0]["rect"][0],.4)
        self.assertGreater(result[0]["rect"][3],.2)
        self.assertEqual(model.staged_hotspots(rows,(1000,1000),(1280,720),True),rows)
    def test_config_only_super_shortcuts_not_global_plain_keys(self):
        path=Path("/tmp/world");colors=dict(base="#000000",surface="#222222",ink="#FFFFFF",accent="#EEEEEE",signal="#FFFFFF")
        config=world_session.config(path,"day",colors,"1280x720",explore=True)
        for key in ("b","Tab","m","e"):
            self.assertIn(f"bindsym $mod+{key} exec",config)
            self.assertNotIn(f"bindsym {key} ",config)
        self.assertNotIn("explore",world_session.config(path,"day",colors,"1280x720"))
    def test_real_v4_launcher_art_and_hotspots_staged(self):
        pack=ROOT/"examples/original-worlds/garden/garden-v4.scenepack"
        with tempfile.TemporaryDirectory() as temp:
            output=Path(temp)/"world"
            ecosystem.prepare(pack,output,full_export=False)
            spec=json.loads((output/"assets/explore.json").read_text())
            self.assertEqual(set(spec["phases"]),{"dawn","day","dusk","night"})
            with zipfile.ZipFile(pack) as source:
                m=json.loads(source.read("manifest.json"))
                for phase,data in spec["phases"].items():
                    self.assertTrue(data["hotspots"])
                    self.assertIn("style",data["launcher"])
                    for relative in data["launcher"]["assets"].values():
                        self.assertEqual((output/"assets/explore-art"/Path(relative).name).read_bytes(),source.read(relative))
                    self.assertEqual((output/"assets"/(phase+".png")).read_bytes(),source.read(m["components"]["desktop"]["variants"][phase]["assets"]["background"]))
            self.assertNotIn("desktop_id",json.dumps(spec))
    def test_local_preferences_keep_eighth_slot_and_distinguish_worlds(self):
        apps={"foot.desktop","mousepad.desktop"}
        with tempfile.TemporaryDirectory() as tmp:
            directory=Path(tmp);a=model.prefs_file(directory,"paper-garden");b=model.prefs_file(directory,"orbit")
            self.assertEqual(model.read_slots(a,apps),[None]*8)
            self.assertFalse(a.exists())
            one=model.assign_slot([None]*8,7,"foot.desktop");model.save_slots(a,one)
            two=model.assign_slot([None]*8,0,"mousepad.desktop");model.save_slots(b,two)
            self.assertEqual(model.read_slots(a,apps)[6:],[None,"foot.desktop"])
            self.assertEqual(model.read_slots(b,apps),two)
            self.assertEqual(model.read_slots(a,apps),one)
            with self.assertRaises(ValueError):model.prefs_file(directory,"../other")
    def test_new_setup_and_chart_package_are_consumed_without_host_edits(self):
        import importlib.util
        source=ROOT/"examples/explorer/build_example.py"
        spec=importlib.util.spec_from_file_location("build_explorer",source);module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as tmp:
            tmp=Path(tmp);file=tmp/"world.scenepack";manifest=module.build(file)
            with ecosystem.source(file) as inputs:report,_=ecosystem.plan(*inputs,"day")
            self.assertEqual(report["setup"],{"mode":"workspace","start":"scene"})
            self.assertFalse(report.get("required_unsupported"))
            out=tmp/"world";ecosystem.prepare(file,out,full_export=False)
            prepared=json.loads((out/"assets/explore.json").read_text())
            with zipfile.ZipFile(file) as source:
                for phase,row in prepared["phases"].items():
                    part=row["launcher"]["assets"]
                    for slot in ("background","map"):
                        self.assertEqual((out/"assets/explore-art"/Path(part[slot]).name).read_bytes(),source.read(part[slot]))
            self.assertEqual(prepared["theme_id"],manifest["id"])
    def test_shared_lantern_valley_pixel_hotbar_and_phases(self):
        pack=ROOT/"examples/lantern-valley/Lantern-Valley.scenepack"
        with tempfile.TemporaryDirectory() as tmp:
            out=Path(tmp)/"world";report=ecosystem.prepare(pack,out,full_export=False)
            self.assertFalse(report["required_unsupported"])
            self.assertEqual(report["setup"]["start"],"scene")
            self.assertEqual(report["schedule"]["day"],"08:00")
            with zipfile.ZipFile(pack) as source:
                spec=json.loads((out/"assets/explore.json").read_text())
                for phase,data in spec["phases"].items():
                    self.assertTrue(model.pixel_hotbar(data["launcher"]["style"],spec["interface"]))
                    self.assertFalse(model.pixel_hotbar(data["launcher"]["style"],{"inventory":"storage"}))
                    self.assertTrue(data["hotspots"])
                    for relative in data["launcher"]["assets"].values():
                        self.assertEqual((out/"assets/explore-art"/Path(relative).name).read_bytes(),source.read(relative))
    def test_shared_interface_data_preserved_with_v6(self):
        import copy, importlib.util, skinpack_v4 as v4
        path=ROOT/"examples/living-garden/build.py";spec=importlib.util.spec_from_file_location("living_build",path);build=importlib.util.module_from_spec(spec);spec.loader.exec_module(build)
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp);source=folder/"source.scenepack";build.build(source);raw=folder/"raw";raw.mkdir()
            manifest=v4.read(source,raw);manifest["components"].setdefault("launcher",{})
            manifest["components"].setdefault("desktop",{})
            manifest["interface"]={"scene":"transit","channel":"07","entry":{"effect":"tuner","events":["switch"],"durationMs":600}}
            manifest.pop("files")
            files={str(p.relative_to(raw)):p for p in raw.rglob("*") if p.is_file() and p.name!="manifest.json"}
            result=folder/"interface.scenepack";v4.build(manifest,files,result)
            with ecosystem.source(result) as inputs:report,_=ecosystem.plan(*inputs,"day")
            self.assertEqual(report["interface"]["channel"],"07")
            self.assertTrue(report["play"])
            self.assertTrue(any(r["component"]=="v4:interface" and r["status"]=="partial-native-session" for r in report["components"]))
    def test_app_roles_and_unsupported_hotspots_are_safe(self):
        self.assertEqual(model.category("Settings;Utility;"),"Utility")
        self.assertEqual(model.category(None),"Other")
        self.assertEqual(model.ACTIONS["compass"][0],"browser")
        self.assertEqual(model.ACTIONS["chest"][0],"files")
        self.assertEqual(model.ACTIONS["book"][0],"reader")
        self.assertNotIn("assistant",model.ACTIONS)
        self.assertNotIn("phone",model.ACTIONS)

if __name__=="__main__":unittest.main()
