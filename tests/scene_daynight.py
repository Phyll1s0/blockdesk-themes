#!/usr/bin/env python3
"""Run python3 -B tests/scene_daynight.py. Temporary files, no native applications."""
import base64
from contextlib import ExitStack, redirect_stdout
import io
import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from scene_pack import png
import archive
import engine
import theme
from adapters import desktop


class DayNight(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        self.root = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.day = self.root / "day.png"
        self.day.write_bytes(png((240, 180, 10)))
        self.night = self.root / "night.png"
        self.night.write_bytes(png((20, 40, 80)))
        self.zones = self.root / "zones.json"
        self.zones.write_text(json.dumps([{"action": "light", "rect": [0.1, 0.1, 0.2, 0.2]}]))
        self.out = self.root / "test.blockskin"
        host = self.root / "MacOS/Workshop"
        host.parent.mkdir()
        host.touch()
        (self.root / "Info.plist").write_bytes(plistlib.dumps({"CFBundleShortVersionString": "0.11.0"}))
        stack.enter_context(patch.multiple(desktop, ENGINE=host, ACTIVE=self.root / "active",
                                           BUNDLED=self.root / "bundled"))
        stack.enter_context(patch("subprocess.Popen", side_effect=AssertionError("native call")))
        self.run_host = stack.enter_context(patch("subprocess.run", return_value=
                                                   subprocess.CompletedProcess([], 0, "", "")))

    def new(self, *images):
        args = ["theme.py", "new", self.out, "--name", "黄昏", "--zones", self.zones, *images]
        with patch.object(sys, "argv", list(map(str, args))), redirect_stdout(io.StringIO()):
            theme.main()
        return theme.load(self.out)

    def dual(self):
        return self.new("--png", self.day, "--night-png", self.night)

    def preview(self):
        m = dict(format=archive.FMT, id="test", name="黄昏", version="1.0.0", components={"desktop": {}})
        out = self.root / "bundle.scenepack"
        archive.build(m, {archive.FILES["desktop"]: self.out}, out)
        extracted = self.root / "unpacked"
        extracted.mkdir()
        manifest = archive.read(out, extracted)
        return engine.plan(manifest, extracted, ["desktop"], self.root / "thumbs")["rows"][0]

    def test_unknown_host_is_blocked_without_losing_previews(self):
        self.dual()
        (self.root/"Info.plist").unlink()
        row=self.preview()
        self.assertEqual(row['status'],'blocked')
        self.assertEqual(len(row['gallery']),2)
        self.run_host.assert_not_called()

    def test_dual_preview_round_trip(self):
        skin = self.dual()
        self.assertEqual(skin["scene"], "embedded")
        row = self.preview()
        self.assertEqual(row["status"], "ready")
        self.assertEqual(row["image"], row["gallery"][0])
        self.assertEqual([Path(p).read_bytes() for p in row["gallery"]],
                         [self.day.read_bytes(), self.night.read_bytes()])

    def test_single_and_orbit_are_unchanged(self):
        orbit = self.new()
        self.assertEqual(orbit["scene"], "orbit")
        with self.assertRaisesRegex(ValueError, "Only embedded"):
            theme.validate(dict(orbit, nightPng=""))
        self.out.unlink()
        self.zones.write_text(self.zones.read_text().replace("light", "clock"))
        self.assertNotIn("nightPng", self.new("--png", self.day))
        row = self.preview()
        self.assertNotIn("gallery", row)
        self.assertEqual(Path(row["image"]).read_bytes(), self.day.read_bytes())

    def test_requires_day_light_and_distinct_equal_sized_images(self):
        with self.assertRaisesRegex(ValueError, "requires --png"):
            self.new("--night-png", self.night)
        skin = self.dual()
        wider = bytearray(self.night.read_bytes())
        wider[16:20] = (641).to_bytes(4, "big")
        for change, reason in [
            ({"nightPng": skin["png"]}, "different"),
            ({"nightPng": base64.b64encode(wider).decode()}, "dimensions"),
            ({"nightPng": None}, "base64"),
            ({"hotspots": [{"action": "clock", "rect": [0, 0, 1, 1]}]}, "light hotspot"),
        ]:
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                theme.validate(dict(skin, **change))

    def test_one_limit_for_both_images_and_metadata(self):
        self.assertEqual(theme.LIMIT, 16 * 1024 * 1024)
        self.new("--png", self.day)
        single_size = self.out.stat().st_size
        self.out.unlink()
        with patch.object(theme, "LIMIT", single_size), self.assertRaisesRegex(ValueError, "16 MiB"):
            self.dual()
        self.assertFalse(self.out.exists())

    def test_only_legacy_dual_format_error_recommends_upgrade(self):
        self.dual()
        info = self.root / "Info.plist"
        generic = "请检查主题版本、字段、名称、底图和五个颜色值"
        info.write_bytes(plistlib.dumps({"CFBundleShortVersionString": "0.10.1"}))
        self.run_host.return_value = subprocess.CompletedProcess([], 2, "", generic)
        row = self.preview()
        self.assertEqual(row["status"], "blocked")
        self.assertIn("0.11.0+", row["detail"])
        self.assertEqual(len(row["gallery"]), 2)
        self.run_host.return_value.stderr = "原生解码错误"
        with self.assertRaisesRegex(ValueError, "原生解码错误"):
            desktop.plan(self.out)
        self.run_host.return_value.stderr = generic
        info.write_bytes(plistlib.dumps({"CFBundleShortVersionString": "0.11.0"}))
        with self.assertRaisesRegex(ValueError, generic):
            desktop.plan(self.out)
        info.write_bytes(plistlib.dumps({"CFBundleShortVersionString": "0.10.1"}))
        self.out.unlink()
        self.new("--png", self.day)
        with self.assertRaisesRegex(ValueError, generic):
            desktop.plan(self.out)


if __name__ == "__main__":
    unittest.main()
