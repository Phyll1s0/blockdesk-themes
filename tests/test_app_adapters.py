"""End-to-end CLI, parser, isolation and failure injection, using no host profiles."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT/"linux"), str(ROOT/"pack")]
import app_formats as fmt
import app_registry as reg
import app_transactions as tx
import app_dashboard
import palette


@unittest.skipUnless(sys.platform.startswith("linux") and os.geteuid() != 0, "Linux non-root required")
class Adapt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import PIL
        except ImportError:
            raise unittest.SkipTest("Pillow required")
        cls.shared=tempfile.TemporaryDirectory()
        cls.scene=Path(cls.shared.name)/"radio.scenepack"
        cls.pal=Path(cls.shared.name)/"palette.json"
        subprocess.run([str(ROOT/"linux/scenepack"),"demo",str(cls.scene)],check=True,capture_output=True)
        subprocess.run([str(ROOT/"linux/scenepack"),"palette",str(cls.scene),str(cls.pal)],check=True,capture_output=True)
        cls.colors=palette.read(cls.pal,True)
    @classmethod
    def tearDownClass(cls):
        cls.shared.cleanup()

    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        self.config=self.root/"config"
        self.config.mkdir(mode=0o700)
        self.env=dict(XDG_CONFIG_HOME=str(self.config),XDG_STATE_HOME=str(self.root/"state"),
                      XDG_DATA_HOME=str(self.root/"data"),XDG_DATA_DIRS=str(self.root/"nowhere"))
        self.patch=patch.dict(os.environ,self.env)
        self.patch.start()
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(self.patch.stop)

    def fixture(self,rel,data):
        p=app_dashboard.write_fixture(self.config,rel,data)
        p.chmod(0o600)
        return p

    def cli(self,*args,success=True):
        r=subprocess.run([str(ROOT/"linux/scenepack"),"apps",*map(str,args)],capture_output=True,text=True,timeout=40)
        self.assertEqual(r.returncode==0,success,r.stdout+r.stderr)
        self.assertNotIn("SUPER_PRIVATE_SECRET",r.stdout+r.stderr)
        return json.loads(r.stdout)

    def test_real_multi_application_transactions_and_exact_restore(self):
        fixtures={
          "kitty/kitty.conf":b"font_size 16\nmap ctrl+shift+t new_tab\nbackground #112233\n",
          "ghostty/config.ghostty":b"font-size = 15\nbackground = #101820\n",
          "alacritty/alacritty.toml":b'# local\n[font]\nsize=14\n[colors.primary]\nbackground="#112233" # comment\n',
          "Code/User/settings.json":b'{ // private\n "editor.fontSize":14,"private":"SUPER_PRIVATE_SECRET", "workbench.colorCustomizations":{"editor.background":"#111111",}, }\n',
          "Cursor/User/settings.json":b'{"editor.fontSize":14}',
          "VSCodium/User/settings.json":b'{"editor.fontSize":14}',
          "foot/foot.ini":b"font=monospace:size=14\n[colors-dark]\nbackground=112233\n[colors-light]\nbackground=eeeeee\n[mouse]\nhide-when-typing=yes\n"
        }
        for path,data in fixtures.items():self.fixture(path,data)
        ids=["kitty","ghostty","alacritty","vscode","cursor","vscodium","foot-dual"]
        opts=[self.pal,"--look","dark","--only",*ids]
        plan=self.cli("plan",*opts)
        self.assertTrue(plan["ready"]);self.assertEqual(plan["changed_files"],7)
        self.assertFalse((self.root/"state").exists())
        self.cli("apply",*opts,"--expect",plan["digest"],"--dry-run")
        self.assertFalse((self.root/"state").exists())
        self.assertEqual((self.config/"kitty/kitty.conf").read_bytes(),fixtures["kitty/kitty.conf"])
        receipt=self.cli("apply",*opts,"--expect",plan["digest"])
        token=receipt["id"]
        self.assertTrue(all(r["status"]=="applied" for r in self.cli("verify",token)["rows"]))
        self.assertIn(b"font_size 16",(self.config/"kitty/kitty.conf").read_bytes())
        self.assertIn(b"SUPER_PRIVATE_SECRET",(self.config/"Code/User/settings.json").read_bytes())
        self.assertIn(b'[colors-light]',(self.config/"foot/foot.ini").read_bytes())
        for path in (self.root/"state/scenepack/apps-v1").rglob("*.bin"):
            self.assertEqual(path.stat().st_mode & 0o777,0o600)
        self.assertTrue(self.cli("undo",token,"--dry-run")["ready"])
        self.cli("undo",token)
        for path,data in fixtures.items():
            self.assertEqual((self.config/path).read_bytes(),data,path)
        self.assertTrue(all(r["status"]=="original" for r in self.cli("verify",token)["rows"]))

    def test_unknown_application_discovery_magic_not_compatibility(self):
        directory=self.root/"data/applications";directory.mkdir(parents=True)
        (directory/"new-tool.desktop").write_text("[Desktop Entry]\nType=Application\nName=New tool\nExec=touch "+str(self.root/"EXECUTED")+"\n")
        output=self.cli("discover")
        self.assertIn("new-tool.desktop",json.dumps(output))
        self.assertFalse((self.root/"EXECUTED").exists())
        target=self.fixture("NewTool/theme.jsonc",b'{// comment\n"colors":{"background":"#123456","foreground":"#f0f0f0"},"apiToken":"SUPER_PRIVATE_SECRET","fontSize":13}')
        inspection=self.cli("inspect","NewTool/theme.jsonc","--format","jsonc")
        self.assertEqual(len(inspection["candidates"]),2)
        descriptor=self.root/"adapter.json"
        self.cli("draft-adapter",descriptor,"--id","local-new-tool","--name","New tool","--target","NewTool/theme.jsonc","--format","jsonc","--docs","https://example.org/docs","--map",'["colors","background"]=base',"--map",'["colors","foreground"]=ink',"--desktop-id","new-tool.desktop")
        self.assertEqual(self.cli("check-adapter",descriptor)["status"],"fixture-validated")
        opts=[self.pal,"--look","light","--only","local-new-tool","--adapter",descriptor]
        plan=self.cli("plan",*opts)
        self.assertTrue(plan["ready"])
        old=target.read_bytes()
        target.write_bytes(old.replace(b'"fontSize":13',b'"fontSize":17'))
        self.cli("apply",*opts,"--expect",plan["digest"],success=False)
        plan=self.cli("plan",*opts)
        token=self.cli("apply",*opts,"--expect",plan["digest"])["id"]
        target.write_bytes(target.read_bytes().replace(b'"fontSize":17',b'"fontSize":18'))
        self.assertFalse(self.cli("undo",token,"--dry-run")["ready"])
        self.assertTrue(self.cli("undo",token,"--dry-run","--preserve-unrelated")["ready"])
        self.cli("undo",token,"--preserve-unrelated")
        self.assertEqual(target.read_bytes(),old.replace(b'"fontSize":13',b'"fontSize":18'))

    def test_local_ini_and_toml_existing_color_only(self):
        for parser,rel,data,keys in [
            ("ini","Atlas/colors.ini",b"[colors]\nbackground=123456\nfont=14\n",["colors","background"]),
            ("toml","Atlas/theme.toml",b'[theme]\nbackground="#123456" # comment\nfont=14\n',["theme","background"])]:
            with self.subTest(parser=parser):
                file=self.fixture(rel,data)
                spec=reg.create_local("local-atlas","Atlas",rel,parser,[(keys,"base")],["https://example.org/theme"])
                new,_=reg.edit(spec,data,reg.color_map(self.colors,"dark"))
                self.assertNotEqual(data,new)
                self.assertIn(b"font=14",new)
                self.assertEqual(fmt.restore_structured(new,data,new,parser,spec["bindings"])[0],data)
                self.assertEqual(file.read_bytes(),data)

    def test_rejects_unknown_or_sensitive_scopes_and_symlink_hardlink(self):
        path=self.fixture("Atlas/preferences.json",b'{"theme":{"background":"#123456"},"apiToken":"#111111"}')
        for rel,keys in [
          ("../Atlas/theme.json",["theme","background"]),("autostart/theme.json",["theme","background"]),
          ("Atlas/auth.json",["theme","background"]),("Atlas/preferences.json",["apiToken"]),
          ("Atlas/preferences.json",["theme","missingColor"])]:
            with self.subTest(rel=rel,keys=keys):
                with self.assertRaises((ValueError,OSError)):
                    reg.create_local("local-atlas","Atlas",rel,"jsonc",[(keys,"base")],["https://example.org/theme"])
        with self.assertRaises(ValueError):reg.create_local("local-atlas","Atlas","Atlas/preferences.json","jsonc",[(["theme","background"],"base")],["file:///etc/passwd"])
        secret=self.root/"outside.json";secret.write_text('{"colors":{"background":"#123456"}}')
        link=self.config/"Atlas/link.json";link.symlink_to(secret)
        hard=self.config/"Atlas/hard.json";os.link(secret,hard)
        for name in ("link.json","hard.json"):
            with self.assertRaises((ValueError,OSError)):reg.inspect_local("Atlas/"+name,"jsonc")
        path.chmod(0o666)
        with self.assertRaises(ValueError):reg.inspect_local("Atlas/preferences.json","jsonc")
        self.assertEqual(secret.read_text(),'{"colors":{"background":"#123456"}}')

    def test_includes_ambiguous_and_parser_blockers(self):
        self.fixture("ghostty/config.ghostty",b"config-file = foreign.conf\nbackground = #112233\n")
        self.fixture("foot/foot.ini",b"[colors]\nbackground=112233\n[colors-dark]\nforeground=eeeeee\n")
        self.fixture("Code/User/settings.json",b'{"editor.fontSize":14,"editor.fontSize":16}')
        for identifier in ("ghostty","foot","foot-dual","vscode"):
            plan=self.cli("plan",self.pal,"--look","dark","--only",identifier)
            self.assertFalse(plan["ready"],plan)
        for identifier in ("unmapped","gtk3"):
            self.assertFalse(self.cli("plan",self.pal,"--look","dark","--only",identifier)["ready"])
        self.assertFalse((self.root/"state").exists())

    def test_conflicting_color_not_overwritten_and_newest_first(self):
        cfg=self.fixture("Code/User/settings.json",b'{"workbench.colorCustomizations":{"editor.background":"#123456"},"editor.fontSize":14}')
        def apply(mode):
            opts=[self.pal,"--look",mode,"--only","vscode"]
            plan=self.cli("plan",*opts)
            return self.cli("apply",*opts,"--expect",plan["digest"])["id"]
        a=apply("dark");b=apply("light")
        self.cli("undo",a,success=False)
        self.cli("undo",b)
        modified=cfg.read_bytes().replace(self.colors["dark"]["base"].encode(),b"#112233")
        cfg.write_bytes(modified)
        self.assertFalse(self.cli("undo",a,"--dry-run","--preserve-unrelated")["ready"])
        self.cli("undo",a,"--preserve-unrelated",success=False)
        self.assertEqual(cfg.read_bytes(),modified)

    def test_failure_rolls_back_preceding_write(self):
        cfg1=self.fixture("kitty/kitty.conf",b"font_size 16\n")
        cfg2=self.fixture("ghostty/config.ghostty",b"font-size = 14\n")
        old=[cfg1.read_bytes(),cfg2.read_bytes()]
        plan,_=tx.plan(reg.BUILTINS,self.colors,"dark",["kitty","ghostty"])
        real=tx.replace_config
        def fault(root,path,*args,**kwargs):
            if path=="ghostty/config.ghostty":
                raise OSError("Synthetic disk write failure")
            return real(root,path,*args,**kwargs)
        with patch.object(tx,"replace_config",side_effect=fault):
            with self.assertRaises((ValueError,OSError)):
                tx.apply(reg.BUILTINS,self.colors,"dark",["kitty","ghostty"],plan["digest"])
        self.assertEqual([cfg1.read_bytes(),cfg2.read_bytes()],old)
        self.assertIn("rolled-back",json.dumps(tx.history()).replace("_","-"))

    def test_exports_and_real_fixture_demo(self):
        output=self.root/"themes"
        self.cli("export",self.pal,output)
        checksum=json.loads((output/"SHA256.json").read_text())
        for rel,digest in checksum.items():
            self.assertEqual(hashlib.sha256((output/rel).read_bytes()).hexdigest(),digest)
        demo=self.root/"demo.html"
        self.cli("demo",self.scene,demo)
        html=demo.read_text()
        self.assertIn("Selective undo",html)
        self.assertIn("Atlas Notes",html)
        self.assertNotIn(str(self.root),html)
        self.assertNotIn("SUPER_PRIVATE_SECRET",html)

if __name__=="__main__": unittest.main()
