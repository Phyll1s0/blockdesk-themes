"""Native system icon themes: explicit unknown-app aliases, fallback, no writes."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"), str(ROOT/"pack")]
import icon_theme
import palette


@unittest.skipUnless(sys.platform.startswith("linux"),"Linux only")
class Icons(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:import PIL
        except ImportError:raise unittest.SkipTest("Pillow needed")
        cls.shared=tempfile.TemporaryDirectory()
        base=Path(cls.shared.name)
        cls.pal=base/"palette.json"
        subprocess.run([str(ROOT/"linux/scenepack"),"palette",str(ROOT/"demo/art/day.png"),str(cls.pal)],check=True,capture_output=True)
        cls.colors=palette.read(cls.pal,True)
    @classmethod
    def tearDownClass(cls):cls.shared.cleanup()

    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        self.apps=self.root/"data/applications";self.apps.mkdir(parents=True)
        self.env=patch.dict(os.environ,{"XDG_DATA_HOME":str(self.root/"data"),"XDG_DATA_DIRS":str(self.root/"none"),
                         "XDG_CONFIG_HOME":str(self.root/"conf"),"XDG_STATE_HOME":str(self.root/"state")})
        self.env.start();self.addCleanup(self.env.stop);self.addCleanup(self.tmp.cleanup)

    def entry(self,identifier,icon,categories="Development;",extra=""):
        f=self.apps/identifier
        f.write_text(f"[Desktop Entry]\nType=Application\nName=Example\nIcon={icon}\nCategories={categories}\nExec=touch {self.root/'BAD'}\n"+extra)
        return f

    def cli(self,*args,success=True):
        proc=subprocess.run([str(ROOT/"linux/scenepack"),"apps",*map(str,args)],capture_output=True,text=True,timeout=30)
        self.assertEqual(proc.returncode==0,success,proc.stdout+proc.stderr)
        return json.loads(proc.stdout)

    def test_unknown_native_icon_alias_and_exact_export_plan(self):
        desk=self.entry("com.example.Unseen.desktop","com.example.Unseen")
        original=desk.read_bytes()
        opts=["--look","dark","--desktop-id","com.example.Unseen.desktop","--inherit","Adwaita"]
        report=self.cli("icons-plan",self.pal,*opts)
        self.assertTrue(report["ready"])
        self.assertEqual(report["aliases"][0]["role"],"code")
        self.assertFalse((self.root/"state").exists())
        out=self.root/"export"
        self.cli("icons-export",self.pal,out,*opts,success=False)
        self.assertFalse(out.exists())
        result=self.cli("icons-export",self.pal,out,*opts,"--expect",report["digest"])
        self.assertEqual(result["icons"],25)
        theme=out/result["theme"]
        self.assertIn("Inherits=Adwaita,hicolor",(theme/"index.theme").read_text())
        icon=theme/"scalable/apps/com.example.Unseen.svg"
        data=icon.read_text()
        self.assertIn(self.colors["dark"]["base"],data)
        self.assertIn(self.colors["dark"]["ink"],data)
        self.assertNotIn("href",data)
        ET.fromstring(data)
        self.assertEqual(desk.read_bytes(),original)
        self.assertNotIn("Exec=",(out/"plan.json").read_text())
        self.assertFalse((self.root/"BAD").exists())
        self.assertFalse((self.root/"conf").exists())
        for rel,digest in json.loads((out/"SHA256.json").read_text()).items():
            self.assertEqual(hashlib.sha256((out/rel).read_bytes()).hexdigest(),digest)
        desk.write_text(desk.read_text().replace("Development;","Game;"))
        self.cli("icons-export",self.pal,self.root/"new",*opts,"--expect",report["digest"],success=False)

    def test_rejects_paths_hidden_shared_security_alias_and_symlink(self):
        for identifier,name,extra in [
            ("com.example.App.desktop","/etc/passwd",""),
            ("com.example.Other.desktop","dialog-warning",""),
            ("dialog-warning.desktop","dialog-warning",""),
            ("com.example.Hidden.desktop","com.example.Hidden","Hidden=true\n"),
            ("com.example.Service.desktop","com.example.Service","NoDisplay=true\n"),
            ("com.example.Symbolic.desktop","com.example.Symbolic-symbolic",""),
            ("com.example.Shared.desktop","utilities-terminal","")]:
            self.entry(identifier,name,extra=extra)
            self.assertFalse(icon_theme.plan(self.colors,"dark",[identifier])["ready"],identifier)
        real=self.entry("com.example.Real.desktop","com.example.Real")
        (self.apps/"com.example.Lnk.desktop").symlink_to(real)
        self.assertFalse(icon_theme.plan(self.colors,"dark",["com.example.Lnk.desktop"])["ready"])
        self.assertFalse(icon_theme.plan(self.colors,"dark",["../escape.desktop"])["ready"])

    def test_actual_gtk_lookup_rasterization_and_inherited_fallback(self):
        # Actual GdkPixbuf needs the distribution's public MIME database.
        # Icon lookup search directories below still point only at fixtures.
        os.environ["XDG_DATA_DIRS"]="/usr/share"
        try:
            import gi
            gi.require_version("Gtk","3.0")
            from gi.repository import Gtk
        except (ImportError,ValueError):
            self.skipTest("GTK3 GI unavailable")
        self.entry("com.example.Synthetic.desktop","com.example.Synthetic","Graphics;")
        ids=["com.example.Synthetic.desktop"]
        # Synthetic parent theme demonstrates that unselected icon aliases
        # retain their existing artwork instead of defaulting to a new generic.
        parent_dir=self.root/"parent";theme=parent_dir/"FixtureParent";folder=theme/"scalable/apps"
        folder.mkdir(parents=True)
        (theme/"index.theme").write_text("[Icon Theme]\nName=FixtureParent\nComment=Only a test fixture\nDirectories=scalable/apps\n[scalable/apps]\nSize=48\nType=Scalable\nContext=Applications\nMinSize=16\nMaxSize=256\n")
        fallback=folder/"com.example.Unselected.svg"
        fallback.write_bytes(icon_theme.vector("editor",self.colors["dark"]))
        for look in ("light","dark"):
            target=self.root/look
            report=icon_theme.plan(self.colors,look,ids,"FixtureParent")
            result=icon_theme.export(self.colors,look,target,ids,"FixtureParent",expect=report["digest"])
            actual=Gtk.IconTheme.new()
            actual.set_search_path([str(target),str(parent_dir)])
            actual.set_custom_theme(result["theme"])
            for icon in ("folder","utilities-terminal","com.example.Synthetic"):
                info=actual.lookup_icon(icon,48,Gtk.IconLookupFlags.FORCE_SVG)
                self.assertIsNotNone(info,icon)
                self.assertTrue(info.get_filename().startswith(str(target)))
                pix=info.load_icon()
                self.assertEqual((pix.get_width(),pix.get_height()),(48,48))
            info=actual.lookup_icon("com.example.Unselected",48,Gtk.IconLookupFlags.FORCE_SVG)
            self.assertIsNotNone(info)
            self.assertEqual(Path(info.get_filename()),fallback)
            self.assertEqual(info.load_icon().get_width(),48)
        print("PASS GTK3 actual Freedesktop theme lookup, explicit unknown alias, light/dark SVG rasterization and inherited fallback")

if __name__=="__main__":unittest.main()
