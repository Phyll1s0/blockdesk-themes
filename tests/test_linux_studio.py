"""Linux Studio, palette and native exporter tests; never touch desktop settings."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT/"linux"), str(ROOT/"pack")]
import archive
import palette
import capabilities

try:
    from PIL import Image
except ImportError:
    Image = None


@unittest.skipUnless(sys.platform.startswith("linux") and Image is not None, "Linux and Pillow required")
class Studio(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.dir = Path(cls.temp.name)
        cls.pack = cls.dir/"tidal.scenepack"
        cls.draft = cls.dir/"palette.json"
        cls.cli("demo", cls.pack)
        cls.cli("palette", cls.pack, cls.draft)
        cls.doc = palette.read(cls.draft, True)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    @classmethod
    def cli(cls, *parts, ok=True):
        env = dict(os.environ, XDG_STATE_HOME=str(cls.dir/"state"))
        result = subprocess.run([str(ROOT/"linux/scenepack"), *map(str, parts)],
                                capture_output=True, text=True, env=env, timeout=40)
        if (result.returncode == 0) != ok:
            raise AssertionError(result.stdout+result.stderr)
        return json.loads(result.stdout)

    def test_palette_extraction_deterministic_contrast_and_standalone_png(self):
        second = self.dir/"second.json"
        self.cli("palette", self.pack, second)
        self.assertEqual(self.draft.read_bytes(), second.read_bytes())
        for mode in palette.MODES:
            for role in palette.TEXT_ROLES:
                for bg in ("base", "surface"):
                    self.assertGreaterEqual(palette.contrast(palette.rgb(self.doc[mode][role]),
                                                             palette.rgb(self.doc[mode][bg])), 4.5)
        png = self.dir/"neutral.png"
        Image.new("RGB", (640, 360), (118, 118, 118)).save(png)
        local = self.dir/"neutral.json"
        self.cli("palette", png, local)
        neutral = palette.read(local, True)
        self.assertNotEqual(neutral["light"]["base"], neutral["dark"]["base"])
        self.assertNotEqual(neutral["dark"]["accent"], neutral["dark"]["signal"])
        transparent = self.dir/"empty.png"
        Image.new("RGBA", (640, 360), (100, 200, 100, 0)).save(transparent)
        self.cli("palette", transparent, self.dir/"empty.json", ok=False)

    def test_recolor_preserves_assets_and_source(self):
        original_hash = archive.digest(self.pack)
        dest = self.dir/"recolor.scenepack"
        self.cli("recolor", self.pack, dest, "--palette", self.draft, "--look", "dark", "--id", "derived-radio")
        self.cli("check", dest)
        self.assertEqual(archive.digest(self.pack), original_hash)
        a, b = self.dir/"before", self.dir/"after"
        a.mkdir(); b.mkdir()
        original = archive.read(self.pack, a)
        edited = archive.read(dest, b)
        self.assertEqual(edited["components"]["chrome"]["palette"], self.doc["dark"])
        self.assertEqual(edited["components"]["terminal"]["fg"], self.doc["dark"]["ink"])
        self.assertEqual(edited["id"], "derived-radio")
        before = archive.skin(a/archive.FILES["desktop"])
        after = archive.skin(b/archive.FILES["desktop"])
        self.assertEqual(after.pop("palette"), self.doc["dark"])
        before.pop("palette")
        self.assertEqual(before, after)
        for key in original["files"]:
            if key != archive.FILES["desktop"]:
                self.assertEqual(original["files"][key], edited["files"][key])
        self.cli("recolor", self.pack, dest, "--palette", self.draft, "--look", "light", ok=False)

    def test_invalid_palette_and_low_contrast_refused(self):
        for name, mutation in [("invalid", {"accent": "#000000; import('evil')"}), ("low", {"ink": self.doc["dark"]["base"]})]:
            modified = json.loads(self.draft.read_text())
            modified["dark"].update(mutation)
            bad = self.dir/(name+".json")
            bad.write_bytes(archive.dump(modified))
            out = self.dir/(name+"-apps")
            self.cli("export-apps", bad, out, ok=False)
            self.assertFalse(out.exists())

    def test_export_apps_no_config_mutations(self):
        out = self.dir/"apps"
        self.cli("export-apps", self.draft, out)
        cfg = json.loads((out/"vscode/package.json").read_text())
        self.assertNotIn("main", cfg)
        self.assertNotIn("activationEvents", cfg)
        self.assertEqual(len(cfg["contributes"]["themes"]), 2)
        for entry in cfg["contributes"]["themes"]:
            theme = json.loads((out/"vscode"/entry["path"]).read_text())
            c = self.doc[theme["type"]]
            self.assertEqual(theme["colors"]["editor.background"], c["base"])
            lines = (out/"kitty"/(theme["type"]+".conf")).read_text().splitlines()
            mapping = dict(line.split() for line in lines if not line.startswith("#"))
            self.assertEqual(mapping["background"], c["base"])
            ansi = [mapping["color"+str(i)] for i in range(16)]
            self.assertEqual(len(ansi), 16)
            for color in ansi:
                self.assertGreaterEqual(palette.contrast(palette.rgb(color), palette.rgb(c["base"])), 4.5)
        self.cli("export-apps", self.draft, out, ok=False)
        self.assertFalse((self.dir/"state").exists())

    def test_native_pack_and_greeter_background_are_fixed_and_reproducible(self):
        out = self.dir/"native"
        result = self.cli("export-plasma", self.pack, out)
        self.assertIn("io.scenepack.wallpaper.", result["plugin"])
        p = out/"plasma"
        metadata = json.loads((p/"metadata.json").read_text())
        self.assertEqual(metadata["KPackageStructure"], "Plasma/Wallpaper")
        self.assertEqual(metadata["KPlugin"]["Id"], result["plugin"])
        config = ET.parse(p/"contents/config/main.xml")
        defaults = {entry.attrib["name"]: entry[0].text for entry in list(config.getroot().find("{*}group"))}
        self.assertEqual(defaults["Motion"], "false")
        self.assertEqual(defaults["Hotspots"], "false")
        data = json.loads((p/"contents/scene-data.json").read_text())
        self.assertLessEqual(data["particleCount"], 8)
        self.assertEqual(len(data["hotspots"]), 4)
        qml = (p/"contents/ui/SceneData.qml").read_text()
        self.assertEqual(json.loads(re.search(r"hotspots: \((.*)\)", qml, re.S).group(1)), data["hotspots"])
        self.assertEqual((p/"contents/ui/main.qml").read_bytes(), (ROOT/"linux/native/main.qml").read_bytes())
        self.assertEqual((p/"contents/ui/SceneSurface.qml").read_bytes(), (ROOT/"linux/native/SceneSurface.qml").read_bytes())
        greeter = out/"greeter-background"
        self.assertFalse((greeter/"metadata.desktop").exists())
        self.assertFalse((greeter/"Main.qml").exists())
        self.assertIn("hotspotsEnabled: false", (greeter/"ui/GreeterBackground.qml").read_text())
        self.assertIn("No authentication. No password entry.", (greeter/"ui/Preview.qml").read_text())
        for relative, sha in json.loads((out/"SHA256.json").read_text()).items():
            self.assertEqual(archive.digest(out/relative), sha)
        for image in (p/"contents/assets/day.png", p/"contents/assets/night.png"):
            with Image.open(image) as obj:
                self.assertLessEqual(obj.width, 2560)
                self.assertLessEqual(obj.height, 1440)
        self.cli("export-plasma", self.pack, out, ok=False)
        self.assertFalse((self.dir/"state").exists())

    def test_studio_payload_and_capability_probe(self):
        out = self.dir/"demo.html"
        self.cli("studio", self.pack, out, "--compact")
        self.assertLess(out.stat().st_size, 800000)
        content = out.read_text()
        raw = re.search(r'<script type="application/json" id="scene-data">(.*?)</script>', content, re.S).group(1)
        data = json.loads(raw)
        self.assertEqual(data["draft"], self.doc)
        self.assertEqual(len(data["hotspots"]), 4)
        self.assertIn("connect-src 'none'", content)
        self.assertIn("此处不接收密码或登录凭据", content)
        # A printable but HTML-like name is valid pack metadata and not markup.
        named = self.dir/"named.scenepack"
        self.cli("recolor", self.pack, named, "--palette", self.draft, "--look", "light",
                 "--name", "</script><b>text</b>")
        named_html = self.dir/"named.html"
        self.cli("studio", named, named_html, "--compact")
        encoded = re.search(r'<script type="application/json" id="scene-data">(.*?)</script>', named_html.read_text(), re.S).group(1)
        self.assertNotIn("<", encoded)
        self.assertEqual(json.loads(encoded)["name"], "</script><b>text</b>")
        result = capabilities.discover({"XDG_CURRENT_DESKTOP":"KDE","XDG_SESSION_TYPE":"wayland"},
                                       which=lambda _:None, display_manager="sddm")
        self.assertEqual(result["desktop"], "kde")
        self.assertEqual(result["configured_display_manager_hint"], "sddm")
        self.assertEqual(next(r for r in result["capabilities"] if r["id"] == "greeter")["status"], "blocked")


if __name__ == "__main__":
    unittest.main()
