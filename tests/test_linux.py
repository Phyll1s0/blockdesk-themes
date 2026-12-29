"""Linux source CLI integration and real Gio's isolated memory backend.

Run with /usr/bin/python3 -I -B -m unittest discover -s tests -p test_linux.py
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "linux"))
sys.path.insert(0, str(ROOT / "pack"))
import scenepack
import archive
import engine
from adapters import chrome
import desktop as wallpaper
import importlib.util
spec = importlib.util.spec_from_file_location("linux_installer", ROOT / "linux/install.py")
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


@unittest.skipUnless(sys.platform.startswith("linux"), "Linux only")
class CLI(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.env = dict(os.environ, XDG_STATE_HOME=str(self.root / "state"))
        self.env.pop("XDG_CURRENT_DESKTOP", None)
        self.env.pop("DBUS_SESSION_BUS_ADDRESS", None)
        self.package = self.root / "radio.scenepack"
        self.run_cli("demo", self.package)

    def run_cli(self, *argv, ok=True):
        p = subprocess.run([str(ROOT / "linux/scenepack"), *map(str, argv)], env=self.env,
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return json.loads(p.stdout)

    def test_preview_and_check_headless(self):
        result = self.run_cli("check", self.package)
        self.assertEqual(result["manifest"]["version"], "1.3.0")
        page = self.root / "preview.html"
        self.run_cli("preview", self.package, page)
        text = page.read_text()
        self.assertIn('data-night="data:image/png;base64,', text)
        self.assertIn('data-action="terminal"', text)
        self.run_cli("preview", self.package, page, ok=False)
        plan = self.run_cli("plan", self.package)
        self.assertEqual({r["key"]: r["status"] for r in plan["rows"]},
                         dict(desktop="blocked", finder="blocked", terminal="blocked", chrome="ready"))
        self.assertFalse((self.root / "state").exists())
        self.run_cli("apply", self.package, "--only", "desktop", "chrome", ok=False)
        self.assertEqual(self.run_cli("history")["items"], [])

    def test_chrome_export_undo(self):
        result = self.run_cli("apply", self.package, "--only", "chrome")
        self.assertEqual(result["changed"], ["chrome"])
        folder = Path(result["folders"][0])
        self.assertTrue((folder / "newtab/manifest.json").is_file())
        self.assertEqual(Path(self.run_cli("chrome-verify", folder.name)["folder"]), folder)
        self.assertEqual(self.run_cli("apply", self.package, "--only", "chrome")["changed"], [])
        self.assertEqual(len(self.run_cli("history")["items"]), 1)
        self.run_cli("restore", "--dry-run")
        self.assertTrue(folder.exists())
        self.run_cli("restore", "--yes")
        self.assertFalse(folder.exists())
        self.assertEqual(self.run_cli("history")["items"], [])

    def test_install_refuses_unrelated_file(self):
        target = self.root / "bin/scenepack"
        installer.action(target, installer.SOURCE, dry_run=True)
        self.assertFalse(target.parent.exists())
        installer.action(target, installer.SOURCE)
        self.assertEqual(target.readlink(), installer.SOURCE)
        installer.action(target, installer.SOURCE)
        installer.action(target, installer.SOURCE, remove=True)
        self.assertFalse(target.exists())
        target.write_text("personal tool")
        with self.assertRaises(ValueError):
            installer.action(target, installer.SOURCE)
        self.assertEqual(target.read_text(), "personal tool")


@unittest.skipUnless(sys.platform.startswith("linux"), "Linux only")
class Gnome(unittest.TestCase):
    def setUp(self):
        try:
            from gi.repository import Gio
        except ImportError:
            self.skipTest("python3-gi is not installed")
        source = Gio.SettingsSchemaSource.get_default()
        self.schema = source.lookup(wallpaper.SCHEMA, True) if source else None
        if not self.schema or not set(wallpaper.KEYS) <= set(self.schema.list_keys()):
            self.skipTest("GNOME 42+ schema not installed")
        self.Gio = Gio
        self.backend = Gio.memory_settings_backend_new()
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for obj, key in ((engine, "STATE"), (engine, "HISTORY"), (engine, "MODULES"),
                         (engine, "NAMES"), (chrome, "OUT"), (chrome, "LIVE")):
            patcher = patch.object(obj, key, getattr(obj, key))
            patcher.start()
            self.addCleanup(patcher.stop)
        env = patch.dict(os.environ, {"XDG_STATE_HOME": str(self.root / "state")})
        env.start()
        self.addCleanup(env.stop)
        settings = patch.object(wallpaper, "open_settings", self.settings)
        settings.start()
        self.addCleanup(settings.stop)
        scenepack.configure()
        self.bundle = self.root / "demo.scenepack"
        scenepack.demo(self.bundle)
        self.unpack = self.root / "extracted"
        self.unpack.mkdir()
        self.manifest = archive.read(self.bundle, self.unpack)
        self.settings().set_string("picture-uri", "file:///previous%20wallpaper.png")
        self.original = wallpaper.snapshot(self.settings())

    def settings(self):
        return self.Gio.Settings.new_full(self.schema, self.backend, None)

    def apply(self):
        return engine.apply(self.manifest, self.unpack, ["desktop"])

    def test_apply_restore_and_reinstall(self):
        result = self.apply()
        self.assertEqual(result["changed"], ["desktop"])
        now = wallpaper.snapshot(self.settings())
        self.assertTrue(now["picture-uri"]["effective"].endswith("/day.png"))
        self.assertTrue(now["picture-uri-dark"]["effective"].endswith("/night.png"))
        self.assertEqual(now["picture-options"]["effective"], "zoom")
        self.assertEqual(self.apply()["changed"], [])
        engine.undo(result["transaction"])
        self.assertEqual(wallpaper.snapshot(self.settings()), self.original)
        self.assertIsNone(self.settings().get_user_value("picture-uri-dark"))
        self.assertEqual(self.apply()["changed"], ["desktop"])

    def test_manual_edit_preserved(self):
        result = self.apply()
        self.settings().set_string("picture-uri", "file:///manually-selected.png")
        changed = wallpaper.snapshot(self.settings())
        with self.assertRaisesRegex(ValueError, "手动更改"):
            engine.undo(result["transaction"])
        self.assertEqual(wallpaper.snapshot(self.settings()), changed)
        self.assertEqual(engine.history()[0]["state"], "partial")

    def test_partial_batch_rolled_back(self):
        original_set = wallpaper.set_values
        calls = []
        def fail_once(settings, values):
            calls.append(True)
            if len(calls) == 1:
                settings.set_string("picture-uri", values["picture-uri"])
                raise ValueError("simulated failure")
            return original_set(settings, values)
        with patch.object(wallpaper, "set_values", fail_once):
            with self.assertRaisesRegex(ValueError, "simulated failure"):
                self.apply()
        self.assertEqual(wallpaper.snapshot(self.settings()), self.original)
        self.assertEqual(engine.history(), [])

    def test_edited_cache_preserved(self):
        result = self.apply()
        path = self.unpack / archive.FILES["desktop"]
        files, _ = wallpaper.art(path)
        entry = next(iter(files))
        entry.write_bytes(b"changed")
        self.assertEqual(wallpaper.plan(path)["status"], "blocked")
        self.assertEqual(entry.read_bytes(), b"changed")
        engine.undo(result["transaction"])

    def test_fixed_look(self):
        scene = self.unpack / archive.FILES["desktop"]
        data = archive.skin(scene)
        for look, expected in [("night", "night.png"), ("day", "day.png")]:
            data["appearance"]["tuning"]["look"] = look
            scene.write_bytes(archive.dump(data))
            _, values = wallpaper.art(scene)
            self.assertTrue(values["picture-uri"].endswith(expected))
            self.assertEqual(values["picture-uri"], values["picture-uri-dark"])


if __name__ == "__main__":
    unittest.main()
