#!/usr/bin/env python3
"""Run with python3 tests/chrome.py. No Chrome profile or macOS host required."""
import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "skills/blockdesk-theme/scripts/theme.py"
ART = ROOT / "macos/Resources"
SKIN = ART / "Sixth.blockskin"


def digest(path):
    data = path.read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n") or not data.endswith(b"IEND\xaeB`\x82"):
        raise AssertionError(f"Incomplete PNG: {path.name}")
    return hashlib.sha256(data).digest()


class ChromeExport(unittest.TestCase):
    def artwork(self, folder):
        # Toolbar and tab icons are local UI assets, separate from the backgrounds.
        icons = {str(n): f"mark-{n}.png" for n in (16, 32, 48, 128)}
        manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["icons"], icons)
        assets = set(icons.values())
        if folder.name == "newtab":
            assets.add("quiet.png")
            self.assertIn('rel="icon" type="image/png" sizes="32x32" href="quiet.png"',
                          (folder / "index.html").read_text(encoding="utf-8"))
        for name in assets:
            self.assertEqual(digest(folder / name), digest(TOOL.parents[1] / "chrome/icons" / name))
        return {p.name for p in folder.glob("*.png")} - assets

    def export(self, *options):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        out = Path(scratch.name) / "pack"
        subprocess.run([sys.executable, "-B", TOOL, "chrome", SKIN, out, *options],
                       cwd=scratch.name, check=True)
        return out

    def test_components(self):
        out = self.export()
        colors = json.loads(SKIN.read_text(encoding="utf-8"))["palette"]
        manifests = {}
        for name in ("theme", "newtab", "google-site"):
            folder = out / name
            data = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
            manifests[name] = data
            self.assertEqual(data["manifest_version"], 3)
            for key in ("permissions", "host_permissions", "optional_permissions",
                        "optional_host_permissions", "background", "chrome_settings_overrides"):
                self.assertNotIn(key, data)
            if name != "google-site":
                self.assertNotIn("content_scripts", data)
            if name != "theme":
                css = (folder / "palette.css").read_text(encoding="utf-8")
                for token, color in colors.items():
                    self.assertIn(f"--{token}: {color};", css)

        theme = manifests["theme"]["theme"]
        self.assertEqual(theme["colors"]["frame"], list(bytes.fromhex(colors["base"][1:])))
        backdrop = digest(out / "theme" / theme["images"]["theme_ntp_background"])

        tab = manifests["newtab"]
        self.assertEqual(tab["chrome_url_overrides"], {"newtab": "index.html"})
        policy = tab["content_security_policy"]["extension_pages"]
        self.assertIn("connect-src 'none'", policy)
        self.assertIn("script-src 'self'", policy)
        page = out / "newtab"
        html = (page / "index.html").read_text(encoding="utf-8")
        self.assertIn('data-gallery="on"', html)
        self.assertNotIn("@@", html)
        self.assertIn('action="https://www.google.com/search"', html)
        self.assertEqual(set(re.findall(r'<(?:link|script)\b[^>]*(?:src|href)="([^"]+)"', html)),
                         {"palette.css", "style.css", "tab.js", "quiet.png"})
        self.assertTrue((page / "tab.js").is_file())
        css = (page / "style.css").read_text(encoding="utf-8")
        images = set(re.findall(r'url\([\'"]?([^\'")]+)[\'"]?\)', css))
        self.assertEqual(images, self.artwork(page))
        self.assertEqual(images, {"scene.png","eclipse.png"})
        art = TOOL.parents[1] / "chrome" / "art"
        self.assertEqual({p.name for p in art.glob("*.png")}, {"teahouse.png", "eclipse.png"})
        self.assertEqual(digest(page / "scene.png"), digest(art / "teahouse.png"))
        self.assertEqual(digest(page / "eclipse.png"), digest(art / "eclipse.png"))
        self.assertEqual(digest(out / "google-site" / "scene.png"), digest(page / "eclipse.png"))
        self.assertNotIn(".shade:after", css)
        self.assertIn("['tea','eclipse']", (page / "tab.js").read_text(encoding="utf-8"))
        self.assertEqual(len({digest(page / file) for file in images}), len(images))

        site = manifests["google-site"]
        folder = out / "google-site"
        self.assertFalse(list(folder.rglob("*.js")))
        self.assertEqual(site["web_accessible_resources"], [
            {"resources": ["scene.png"], "matches": ["https://www.google.com/*"]}])
        self.assertNotEqual(digest(folder / "scene.png"), backdrop)
        rules = site["content_scripts"]
        self.assertEqual(len(rules), 2)
        for path, style in [("/", "home.css"), ("/search", "results.css")]:
            url = "https://www.google.com" + path
            rule, = [r for r in rules if url in r["matches"]]
            self.assertEqual(set(rule["matches"]), {url, url + "?*"})
            self.assertFalse(rule.get("all_frames"))
            self.assertNotIn("js", rule)
            self.assertEqual(rule["css"], ["palette.css", "site.css", style])
            for file in rule["css"]:
                css = (folder / file).read_text(encoding="utf-8")
                self.assertNotRegex(css, r"@import|https?://")
                if file == "home.css":
                    self.assertIn("chrome-extension://__MSG_@@extension_id__/scene.png", css)
                    self.assertRegex(css, r"position:\s*fixed;\s*inset:\s*0;")
                    for key in ["[role=listbox]", "[aria-selected=true]", ":focus-within", "forced-colors: none"]:
                        self.assertIn(key, css)
                else:
                    self.assertNotIn("url(", css)

    def test_browser_art_overrides_bundled_collection(self):
        separate = ART / "Orbit.png"
        out = self.export("--browser-png", separate)
        for component in ("theme", "newtab", "google-site"):
            folder = out / component
            self.assertEqual(self.artwork(folder), {"scene.png"})
            self.assertEqual(digest(folder / "scene.png"), digest(separate))
        self.assertIn('data-gallery="off"', (out / "newtab/index.html").read_text())

    def test_reject_bad_or_ambiguous_art(self):
        with tempfile.TemporaryDirectory() as scratch:
            out = Path(scratch) / "export"
            for args in [ [SKIN], [ART / "Orbit.png", "--gallery", "studio"],
                          [ART / "Orbit.png", "--orbit-png", ART / "Orbit.png"] ]:
                result = subprocess.run([sys.executable, "-B", TOOL, "chrome", SKIN, out,
                                         "--browser-png", *args], capture_output=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(out.exists())

    def test_single_image(self):
        out = self.export("--gallery", "single")
        png = base64.b64decode(json.loads(SKIN.read_text(encoding="utf-8"))["png"])
        for name in ("theme", "newtab", "google-site"):
            folder = out / name
            self.assertEqual(self.artwork(folder), {"scene.png"})
            self.assertEqual(digest(folder / "scene.png"), hashlib.sha256(png).digest())
        page = out / "newtab"
        self.assertIn('data-gallery="off"', (page / "index.html").read_text(encoding="utf-8"))
        self.assertIn("dataset.gallery === 'on'", (page / "tab.js").read_text(encoding="utf-8"))
        css = (page / "style.css").read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"url\(([^)]+)\)",css), ["scene.png"])
        self.assertRegex(css, r"\[data-gallery=off\]\s+#next\s*\{\s*display:\s*none")
        self.assertRegex(css, r"\.street\s*\{[^}]*url\(scene\.png\)")


if __name__ == "__main__":
    unittest.main()
