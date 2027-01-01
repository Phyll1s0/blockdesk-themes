"""V5 archive, data-only layout validation, and real private import pipeline."""
import copy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"pack"))
sys.path.insert(0,str(ROOT/"linux"))
import layout_schema
import skinpack_v4 as pack
import ecosystem
from test_skinpack_v4 import png

BASE=ROOT/"tests/fixtures/Blockwild-Wayfarer.scenepack"
CLI=ROOT/"linux/scenepack"
ICON="assets/example.png"
WALL="assets/day.png"


def layout(edge="bottom"):
    horizontal=edge in ("top","bottom")
    return {
        "format":"scene.layout/1","entry":"inventory","required":True,
        "surfaces":{
            "rail":{"presentation":"edge","edge":edge,"width":920 if horizontal else 180,
                    "height":96 if horizontal else 600,"title":"World rail",
                    "style":{"shape":"pixel","border":2,"colors":{"background":"base","foreground":"ink"}},
                    "root":{"type":"row" if horizontal else "column","gap":8,"padding":6,"children":[
                        {"type":"image","asset":ICON,"width":24,"height":24},
                        {"type":"label","bind":"world.phase","role":"eyebrow"},
                        {"type":"button","id":"apps","label":"Inventory","icon":ICON,"icon_size":32,
                         "action":{"id":"open","surface":"inventory"}},
                        {"type":"button","label":"Terminal","action":{"id":"terminal"}},
                    ]}},
            "inventory":{"presentation":"window","width":620,"height":430,"title":"Inventory",
                         "root":{"type":"column","gap":12,"padding":8,"children":[
                             {"type":"label","text":"Your tools","role":"title"},
                             {"type":"search","label":"Find apps"},
                             {"type":"collection","source":"apps.installed","arrangement":"grid","columns":4,
                              "label":"Installed apps","expand":True},
                             {"type":"button","label":"Night","action":{"id":"preview_phase","phase":"night"}},
                             {"type":"button","label":"Close","action":{"id":"close"}},
                         ]}}
        }
    }


def manifest():
    return dict(format=pack.FMT5,id="layout-test",name="Layout Test",version="1.0.0",base=pack.BASE,
                components={"desktop":{"required":True,"assets":{"background":WALL}}},
                ui=layout())


class SceneLayoutV5(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.path=Path(self.temp.name).resolve()
        self.icon=self.path/"art.png"; self.icon.write_bytes(png())
        self.wall=self.path/"wall.png"; self.wall.write_bytes(png(320,180))
        self.sources={pack.BASE:BASE,ICON:self.icon,WALL:self.wall}
        self.built=self.path/"valid.scenepack"
        self.expected=pack.build(manifest(),self.sources,self.built)
        self.env=dict(os.environ)
        self.env.pop("RIO_CONFIG_HOME",None)
        for key in ("XDG_CONFIG_HOME","XDG_STATE_HOME","XDG_CACHE_HOME","XDG_DATA_HOME"):
            target=self.path/key; target.mkdir(mode=0o700)
            self.env[key]=str(target)
    def tearDown(self):
        self.temp.cleanup()
    def cli(self,*args,error=False):
        res=subprocess.run([str(CLI),*map(str,args)],env=self.env,text=True,capture_output=True,timeout=90)
        result=json.loads(res.stdout)
        self.assertEqual(bool(res.returncode),error,(res.stdout,res.stderr))
        return result
    def test_roundtrip_and_loss_explicit_projection(self):
        self.assertEqual(pack.identify(self.built),pack.FMT5)
        self.assertEqual(pack.validate(self.built),self.expected)
        same=self.path/"same.scenepack"
        pack.build(manifest(),self.sources,same)
        self.assertEqual(same.read_bytes(),self.built.read_bytes())
        v4=self.path/"v4.scenepack"
        loss=pack.project_v4(self.built,v4)
        self.assertTrue(loss["lost_layout"]); self.assertTrue(loss["required_layout_lost"])
        self.assertEqual(loss["lost_assets"],[ICON])
        self.assertEqual(pack.identify(v4),pack.FMT)
        with zipfile.ZipFile(v4) as z:
            self.assertEqual(z.read(pack.BASE),BASE.read_bytes())
            self.assertNotIn(ICON,z.namelist())
        legacy=self.path/"legacy.scenepack"
        self.assertTrue(pack.project(self.built,legacy)["lost_layout"])
        self.assertEqual(legacy.read_bytes(),BASE.read_bytes())
        projected_cli=self.path/"v4-cli.scenepack"
        r=subprocess.run([sys.executable,"-I","-B",str(ROOT/"pack/skinpack_v4.py"),
                          "project-v4",str(self.built),str(projected_cli)],capture_output=True,text=True,check=True)
        self.assertEqual(json.loads(r.stdout)["projected_format"],pack.FMT)
        self.assertEqual(v4.read_bytes(),projected_cli.read_bytes())
    def test_unknown_or_malformed_layout_never_builds(self):
        tree=lambda m:m["ui"]["surfaces"]["rail"]["root"]
        shell=lambda m:m["ui"]["surfaces"]["rail"]
        win=lambda m:m["ui"]["surfaces"]["inventory"]["root"]
        edits=(
            lambda m:m.update(format=pack.FMT),
            lambda m:m.pop("ui"),
            lambda m:m["ui"].update(required=1),
            lambda m:m["ui"].update(entry="rail"),
            lambda m:m["ui"].update(entry="missing"),
            lambda m:shell(m).update(width=True),
            lambda m:shell(m).update(height=9999),
            lambda m:shell(m).update(edge="center"),
            lambda m:shell(m)["style"]["colors"].update(background="url(http://bad.invalid)"),
            lambda m:tree(m).update(gap=-1),
            lambda m:tree(m)["children"][0].update(asset="../../evil.png"),
            lambda m:tree(m)["children"][1].update(bind="apps.secrets"),
            lambda m:tree(m)["children"][2].update(action={"id":"exec","command":"sh evil"}),
            lambda m:tree(m)["children"][2].update(action={"id":"open","surface":"missing"}),
            lambda m:tree(m)["children"][2].update(icon="/etc/passwd"),
            lambda m:tree(m)["children"][2].update(icon_size=128),
            lambda m:tree(m)["children"][3]["action"].update(argv=["evil"]),
            lambda m:tree(m)["children"][3].update(id="apps"),
            lambda m:tree(m)["children"].append({"type":"search","label":"Unwanted search"}),
            lambda m:win(m)["children"].append({"type":"collection","source":"apps.installed","arrangement":"list","label":"Extra"}),
            lambda m:win(m)["children"][2].update(columns=10),
            lambda m:win(m)["children"][2].update(source="file.contents"),
            lambda m:win(m)["children"][3].update(action={"id":"open","surface":"rail"}),
        )
        for i,edit in enumerate(edits):
            with self.subTest(i=i):
                m=manifest();edit(m);dest=self.path/f"bad-{i}.scenepack"
                with self.assertRaises(ValueError):pack.build(m,self.sources,dest)
                self.assertFalse(dest.exists())
    def test_size_and_depth_bounds(self):
        ui=layout()
        root=ui["surfaces"]["inventory"]["root"]
        root["children"]=[{"type":"label","text":"Item"}]*128
        with self.assertRaises(ValueError):layout_schema.validate(ui)
        ui=layout()
        node={"type":"label","text":"Deep"}
        for _ in range(13):node={"type":"column","children":[node]}
        ui["surfaces"]["inventory"]["root"]=node
        with self.assertRaises(ValueError):layout_schema.validate(ui)
    def test_missing_or_unreferenced_asset_denied(self):
        missing=dict(self.sources);missing.pop(ICON)
        with self.assertRaises(ValueError):pack.build(manifest(),missing,self.path/"missing.scenepack")
        extra=dict(self.sources,**{"assets/extraneous.png":self.icon})
        with self.assertRaises(ValueError):pack.build(manifest(),extra,self.path/"extra.scenepack")
    def test_hostile_archive_read_is_atomic(self):
        bad=self.path/"corrupt.scenepack"
        with zipfile.ZipFile(self.built) as source,zipfile.ZipFile(bad,"w") as out:
            for item in source.infolist():
                data=source.read(item)
                if item.filename==pack.META:
                    m=json.loads(data)
                    m["ui"]["surfaces"]["rail"]["root"]["children"][3]["action"]["command"]="some-shell-script"
                    data=json.dumps(m).encode()
                out.writestr(item,data)
        raw=self.path/"raw";raw.mkdir()
        with self.assertRaises(ValueError):pack.read(bad,raw)
        self.assertFalse(list(raw.iterdir()))
        output=self.path/"rejected"
        self.cli("ecosystem","prepare",bad,output,error=True)
        self.assertFalse(output.exists())
    def test_real_plan_prepared_assets_and_source_binding(self):
        if not sys.platform.startswith("linux"):
            self.skipTest("native planning test requires Linux")
        report=self.cli("import",self.built,"--plan")
        self.assertEqual(report["package"]["format"],pack.FMT5)
        self.assertEqual(report["session"]["native_layout"],layout())
        self.assertEqual(report["session"]["required_unsupported"],[])
        self.assertTrue(any(row["component"]=="v5:layout" and row["status"]=="native-session"
                            for row in report["session"]["components"]))
        target=self.path/"prepared"
        prepared=self.cli("ecosystem","prepare",self.built,target)
        self.assertEqual(prepared["native_layout"],layout())
        self.assertEqual(json.loads((target/"assets/layout.json").read_text()),layout())
        self.assertEqual((target/"assets/layout-art/example.png").read_bytes(),self.icon.read_bytes())
        self.assertEqual(prepared["generated_files"]["assets/layout-art/example.png"],
                         hashlib.sha256(self.icon.read_bytes()).hexdigest())
        self.assertEqual((target/"portable.scenepack").read_bytes(),self.built.read_bytes())
        self.assertEqual((target/"source.scenepack").read_bytes(),BASE.read_bytes())
        for key in ("XDG_CONFIG_HOME","XDG_STATE_HOME","XDG_CACHE_HOME","XDG_DATA_HOME"):
            self.assertFalse(list(Path(self.env[key]).iterdir()),"host XDG changed during preparation")
    def test_required_old_dock_conflict_explicit_fallback(self):
        m=manifest()
        m["components"]["dock"]={"required":True,"style":{"size":32,"layout":"bottom"}}
        conflict=self.path/"conflict.scenepack"
        pack.build(m,self.sources,conflict)
        r=self.cli("import",conflict,"--plan")
        self.assertIn("dock",r["session"]["required_unsupported"])
        target=self.path/"refused"
        self.cli("ecosystem","prepare",conflict,target,error=True)
        self.assertFalse(target.exists())
        m["ui"]["required"]=False
        optional=self.path/"optional.scenepack";pack.build(m,self.sources,optional)
        p=self.cli("import",optional,"--plan")
        self.assertNotIn("native_layout",p["session"])
        self.assertEqual(p["session"]["required_unsupported"],[])
        self.assertTrue(any(row["component"]=="v5:layout" and row["status"]=="unsupported"
                            for row in p["session"]["components"]))
    def test_layout_change_invalidates_review_digest(self):
        if not sys.platform.startswith("linux"):
            self.skipTest("native planning test requires Linux")
        config=Path(self.env["XDG_CONFIG_HOME"])/"kitty"/"kitty.conf"
        config.parent.mkdir(); original=b"# keep user setting\nfont_size 13\nforeground #123456\n"
        config.write_bytes(original)
        r=self.cli("import",self.built,"--plan","--apps","kitty")
        self.assertEqual(r["host"]["selected"],["kitty"])
        altered=manifest(); altered["ui"]["surfaces"]["rail"]["title"]="Different world"
        other=self.path/"changed.scenepack"; pack.build(altered,self.sources,other)
        self.cli("import",other,"--apply-host","--apps","kitty","--expect",r["digest"],error=True)
        self.assertEqual(config.read_bytes(),original)
        receipt=self.cli("import",self.built,"--apply-host","--apps","kitty","--expect",r["digest"])["transaction"]
        self.assertNotEqual(config.read_bytes(),original)
        self.cli("import","--undo",receipt["id"])
        self.assertEqual(config.read_bytes(),original)

if __name__=="__main__":
    unittest.main()
