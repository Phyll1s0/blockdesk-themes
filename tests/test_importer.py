"""End-to-end one-click CLI with disposable fixtures, no user's configs."""
from pathlib import Path
import json,os,subprocess,tempfile,unittest
ROOT=Path(__file__).resolve().parents[1]
CLI=ROOT/"linux/scenepack"

class Importer(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
        self.env=os.environ.copy()
        self.env.pop("RIO_CONFIG_HOME",None)
        for key in ("XDG_CONFIG_HOME","XDG_STATE_HOME","XDG_CACHE_HOME","XDG_DATA_HOME"):
            path=self.root/key;path.mkdir(mode=0o700);self.env[key]=str(path)
        self.pack=self.root/"test.scenepack";self.cli("ecosystem","demo",self.pack)
        self.config=Path(self.env["XDG_CONFIG_HOME"])
        self.files={}
        for rel,content in {
            "kitty/kitty.conf":b"# user comment\nfont_size 14\nforeground #123456\n",
            "rio/config.toml":b"[fonts]\nsize = 14\n\n[colors]\nforeground = '#123456'\nbackground = '#222222'\ncursor = '#ffffff'\n",
            "foot/foot.ini":b"[colors]\nforeground=123456\nbackground=222222\n",
            "Code/User/settings.json":b'{ "editor.fontSize": 14 }\n',
            "ghostty/config":b"font-size=14\n",
            "ghostty/config.ghostty":b"font-size=15\n",
        }.items():
            f=self.config/rel;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(content);self.files[rel]=content
    def tearDown(self):self.tmp.cleanup()
    def cli(self,*args,fail=False):
        p=subprocess.run([str(CLI),*map(str,args)],env=self.env,capture_output=True,text=True,timeout=60)
        r=json.loads(p.stdout)
        self.assertEqual(p.returncode!=0,fail,(p.stdout,p.stderr));return r
    def unchanged(self):
        for rel,value in self.files.items():self.assertEqual((self.config/rel).read_bytes(),value)
    def test_review_and_single_consent(self):
        r=self.cli("import",self.pack,"--plan","--phase","night")
        self.assertEqual(set(r["host"]["selected"]),{"vscode","kitty","rio","foot"})
        self.assertTrue(any(x["id"]=="ghostty" and x["status"]=="blocked" for x in r["host"]["skipped"]))
        self.assertTrue(any(x["id"]=="foot-dual" and x["status"]=="blocked" for x in r["host"]["skipped"]))
        self.unchanged()
        self.assertEqual(r["digest"],self.cli("import",self.pack,"--plan","--phase","night")["digest"])
        self.cli("import",self.pack,"--apply-host","--phase","night",fail=True)
        self.cli("import",self.pack,"--apply-host","--phase","night","--expect","0"*64,fail=True)
        self.unchanged()
        receipt=self.cli("import",self.pack,"--apply-host","--phase","night","--expect",r["digest"])["transaction"]
        self.assertEqual(len(receipt["changed"]),4)
        self.assertIn(b"size = 14",(self.config/"rio/config.toml").read_bytes())
        self.assertEqual((self.config/"ghostty/config").read_bytes(),self.files["ghostty/config"])
        self.assertEqual(self.cli("import","--status")["transactions"][0]["id"],receipt["id"])
        self.cli("import","--undo",receipt["id"]);self.unchanged()
    def test_stale_and_named_rio_safe(self):
        before=self.cli("import",self.pack,"--plan","--phase","night")
        f=self.config/"rio/config.toml"
        f.write_bytes(b'theme="existing"\n'+self.files["rio/config.toml"])
        self.cli("import",self.pack,"--apply-host","--phase","night","--expect",before["digest"],fail=True)
        after=self.cli("import",self.pack,"--plan","--phase","night")
        self.assertNotIn("rio",after["host"]["selected"])
        self.assertIn(b'theme="existing"',f.read_bytes())
    def test_desktop_export_no_install(self):
        out=self.root/"import.desktop"
        self.cli("import","--desktop-entry",out)
        self.assertIn("import --gui %f",out.read_text())
        self.assertFalse(list(Path(self.env["XDG_DATA_HOME"]).iterdir()))
        self.cli("import","--desktop-entry",out,fail=True)
        self.unchanged()
    def test_v4_dock_and_required_unsupported(self):
        import sys
        sys.path.insert(0,str(ROOT/"pack"))
        try:import skinpack_v4 as s
        except ImportError:self.skipTest("v4 format agent integration not present yet")
        out=self.root/"new.scenepack"
        manifest=dict(format="scene.pack/4",id="test-four",name="Test four",version="1.0.0",base="base.scenepack",
                      components={"dock":{"required":True,"style":{"shape":"rounded","size":32,"spacing":5,"radius":8,"colors":{"background":"surface"}},
                                          "variants":{"night":{"style":{"size":48,"colors":{"background":"base"}}}}}},
                      phases={"dawn":"06:00","day":"09:00","dusk":"18:00","night":"22:00"})
        from PIL import Image
        asset=self.root/"wall.png";Image.new("RGB",(640,360),"#4C943A").save(asset)
        manifest["components"]["desktop"]={"required":True,"variants":{"day":{"assets":{"background":"assets/day.png"}}}}
        sources={"base.scenepack":self.pack,"assets/day.png":asset}
        s.build(manifest,sources,out)
        report=self.cli("import",out,"--plan")
        self.assertFalse(report["session"]["required_unsupported"])
        target=self.root/"prepared"
        self.cli("ecosystem","prepare",out,target)
        doc=json.loads((target/"assets/world.json").read_text())
        self.assertEqual(doc["schedule"]["night"],1320)
        self.assertEqual((target/"assets/day.png").read_bytes(),asset.read_bytes())
        self.assertEqual(json.loads((target/"ecosystem.json").read_text())["native_wallpapers"],{"day":"assets/day.png"})
        self.assertEqual((target/"portable.scenepack").read_bytes(),out.read_bytes())
        self.assertEqual(json.loads((target/"ecosystem.json").read_text())["native_dock"]["night"]["style"]["size"],48)
        manifest["components"]["boot"]={"required":True,"style":{"shape":"pixel"}}
        denied=self.root/"denied.scenepack";s.build(manifest,sources,denied)
        report=self.cli("import",denied,"--plan")
        self.assertEqual(report["session"]["required_unsupported"],["boot"])
        self.cli("ecosystem","prepare",denied,self.root/"bad",fail=True)
        self.assertFalse((self.root/"bad").exists())
if __name__=="__main__":unittest.main()
