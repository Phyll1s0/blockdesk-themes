#!/usr/bin/env python3
"""Run python3 -B tests/scene_pack.py. No native apps, installed themes or real profiles."""
import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import stat
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile
import zlib

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "pack"))
import archive
import engine
import pack
from adapters import chrome


def png(rgb):
    """A complete RGB PNG with a valid IDAT stream, using only the standard library."""
    def chunk(tag, payload):
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload)))
    header = struct.pack(">IIBBBBB", 640, 360, 8, 2, 0, 0, 0)
    data = (b"\x00" + bytes(rgb) * 640) * 360
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(data)) + chunk(b"IEND", b""))


class FixtureAdapter:
    """Keep a fake setting plus a private journal, including for partial applies."""
    def __init__(self, key, events):
        self.key = key
        self.events = events
        self.value = "initial"
        self.blocked = False
        self.fail = False
        self.refuse_undo = False

    def plan(self, path, *options):
        self.events.append(("plan", self.key))
        state = "same" if archive.digest(path) == self.value else "ready"
        return dict(status="blocked" if self.blocked else state, detail=self.key)

    def apply(self, path, *args):
        self.events.append(("apply", self.key))
        receipt = dict(before=self.value, changed=True)
        (args[-1] / "old.json").write_bytes(archive.dump(receipt))
        self.value = archive.digest(path)
        if self.fail:
            raise ValueError("simulated error")
        return receipt

    def undo(self, receipt, directory):
        self.events.append(("undo", self.key))
        if self.refuse_undo:
            raise ValueError("busy")
        if not receipt:
            receipt = json.loads((directory / "old.json").read_bytes())
        self.value = receipt["before"]
        return self.key


class ScenePack(unittest.TestCase):
    def replace(self, obj, key, value):
        mock = patch.object(obj, key, value)
        mock.start()
        self.addCleanup(mock.stop)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.state = self.root / "private"
        self.replace(engine, "STATE", self.state)
        self.replace(engine, "HISTORY", self.state / "transactions")
        self.replace(chrome, "OUT", self.state / "export")
        self.replace(chrome, "LIVE", self.root / "local-images")
        self.replace(tempfile, "tempdir", str(self.root))
        self.replace(os, "geteuid", lambda: 501)
        guard = patch("subprocess.Popen", side_effect=AssertionError("no native operations in tests"))
        guard.start()
        self.addCleanup(guard.stop)
        self.events = []
        self.fake = {key: FixtureAdapter(key, self.events) for key in archive.NAMES}
        self.replace(engine, "MODULES", dict(self.fake))
        self.images = []
        for i in range(3):
            p = self.root / ("art-%d.png" % i)
            p.write_bytes(png((i + 1, 70, 130)))
            self.images.append(p)
        self.bundle = self.root / "one.scenepack"
        self.cli("create", self.bundle, "--name", "湖畔", "--id", "lake", "--finder", self.images[0])

    def cli(self, *parts):
        with patch.object(sys, "argv", ["pack.py", *map(str, parts)]):
            return pack.run(pack.args())

    def multi(self, name="both", offset=0):
        out = self.root / (name + ".scenepack")
        self.cli("create", out, "--name", name, "--id", name,
                 "--finder", self.images[offset], "--terminal", self.images[offset + 1],
                 "--cursor", "#B6DCFA")
        return out

    def members(self):
        with zipfile.ZipFile(self.bundle) as z:
            return {p: z.read(p) for p in z.namelist()}

    def reject(self, members, compression=zipfile.ZIP_STORED):
        target = self.root / "invalid.scenepack"
        with warnings.catch_warnings(), zipfile.ZipFile(target, "w", compression) as z:
            warnings.filterwarnings("ignore", category=UserWarning, message="Duplicate name.*")
            for key, data in members:
                z.writestr(key, data)
        with self.assertRaises(ValueError):
            self.cli("check", target)
        self.assertFalse(self.events)

    def test_minimal_roundtrip_and_determinism(self):
        manifest = self.cli("check", self.bundle)["manifest"]
        self.assertEqual(manifest["components"], {"finder": {}})
        image = self.images[0].read_bytes()
        self.assertEqual(manifest["files"], {"finder/window.png": {
            "bytes": len(image), "sha256": hashlib.sha256(image).hexdigest()}})
        self.assertEqual(set(self.members()), {"manifest.json", "finder/window.png"})
        folder, copy = self.root / "source", self.root / "copy.scenepack"
        self.cli("unpack", self.bundle, folder)
        self.cli("build", folder, copy)
        self.assertEqual(self.bundle.read_bytes(), copy.read_bytes())
        with self.assertRaises((ValueError, FileExistsError)):
            self.cli("build", folder, copy)
        with self.assertRaises(ValueError):
            self.cli("unpack", self.bundle, folder)
        self.assertFalse(self.state.exists())

    def test_tamper_valid_png_bytes_and_hash(self):
        files = self.members()
        # Repack with a valid ZIP CRC and valid PNG, but the wrong declared hash.
        files["finder/window.png"] = self.images[1].read_bytes()
        self.reject(files.items())
        for key, value in (("sha256", "0" * 64), ("bytes", True), ("extra", "unlisted")):
            with self.subTest(key=key):
                files = self.members()
                manifest = archive.parse(files["manifest.json"])
                manifest["files"]["finder/window.png"][key] = value
                files["manifest.json"] = archive.dump(manifest)
                self.reject(files.items())

    def test_paths_duplicate_link_and_inventory(self):
        items = list(self.members().items())
        for name in ("../outside", "/outside", "finder/../../outside", "finder\\window.png",
                     "terminal/background.png", "run.command", "manifest.json", "finder/window.png"):
            with self.subTest(name=name):
                self.reject(items + [(name, self.images[0].read_bytes())])
        self.assertFalse((self.root / "outside").exists())
        self.reject(items, zipfile.ZIP_DEFLATED)
        self.reject([("manifest.json", self.members()["manifest.json"])])
        link = zipfile.ZipInfo("finder/window.png")
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.reject([("manifest.json", self.members()["manifest.json"]),
                     (link, self.images[0].read_bytes())])

    def test_build_refuses_symlink_source_and_component_directory(self):
        folder = self.root / "draft"
        self.cli("unpack", self.bundle, folder)
        image = folder / "finder/window.png"
        image.unlink()
        image.symlink_to(self.images[0])
        with self.assertRaises(ValueError):
            self.cli("build", folder, self.root / "linked.scenepack")
        image.unlink()
        image.write_bytes(self.images[0].read_bytes())
        image.parent.rename(self.root / "redirected")
        image.parent.symlink_to(self.root / "redirected", target_is_directory=True)
        with self.assertRaises(ValueError):
            self.cli("build", folder, self.root / "redirected.scenepack")

    def test_manifest_rejects_unknowns_invalid_options_and_duplicate_json(self):
        for key, value in (("format", "scene.pack/99"), ("id", "../folder"), ("name", " "),
                           ("version", "1.2"), ("postinstall", "noop"), ("files", {}),
                           ("components", {}), ("components", {"custom": {}}),
                           ("components", {"finder": {"path": "file"}}),
                           ("components", {"chrome": {"images": True}}),
                           ("components", {"chrome": {"images": 4}}),
                           ("components", {"terminal": {"fg": "red"}})):
            with self.subTest(field=key, value=value):
                files = self.members()
                m = archive.parse(files["manifest.json"])
                m[key] = value
                files["manifest.json"] = archive.dump(m)
                self.reject(files.items())
        for bad in ({"chrome": {"images": False}}, {"chrome": {"images": 4}},
                    {"terminal": {"fg": "#xxcc00"}}, {"finder": {"url": "art"}}):
            # Probe validation directly so unrelated file names cannot mask an option bug.
            with self.assertRaises(ValueError):
                m = archive.parse(self.members()["manifest.json"])
                archive.inventory(dict(m, components=bad))
        files = self.members()
        files["manifest.json"] = b'{"id":"lake",' + files["manifest.json"][1:]
        self.reject(files.items())

    def test_partial_selection_noop_and_undo(self):
        both = self.multi()
        thumbs = self.root / "thumbs"
        review = self.cli("plan", both, "--thumbs", thumbs, "--only", "terminal")
        self.assertEqual([r["key"] for r in review["rows"]], ["terminal"])
        self.assertEqual((thumbs / "terminal.png").read_bytes(), self.images[1].read_bytes())
        self.assertFalse(self.state.exists())
        result = self.cli("apply", both, "--only", "terminal", "--expect", review["digest"])
        self.assertEqual(result["changed"], ["terminal"])
        self.assertEqual(self.cli("apply", both, "--only", "terminal")["changed"], [])
        self.assertEqual(self.events.count(("apply", "terminal")), 1)
        self.assertNotIn("finder", [k for _, k in self.events])
        self.assertEqual(self.cli("history")["items"][0]["keys"], ["terminal"])
        self.cli("undo", result["transaction"])
        self.assertEqual(self.fake["terminal"].value, "initial")
        self.assertFalse(self.cli("history")["items"])

    def test_lock_is_optional_and_only_changed_lock_requires_interactive_input(self):
        # A stub isolates the native media verifier. No real .mov or authorization.
        self.replace(engine.lock, "inspect_asset", lambda *_: "fixture")
        self.replace(sys, "stdin", io.StringIO())
        movie = self.root / "preview.mov"
        movie.write_bytes(struct.pack(">I", 32) + b"ftypqt  " + bytes(20))
        package = self.root / "with-lock.scenepack"
        self.cli("create", package, "--name", "Example", "--id", "optional",
                 "--finder", self.images[0], "--lock", movie)
        with self.assertRaises(ValueError):
            self.cli("apply", package, "--only", "finder", "lock")
        self.assertFalse(engine.history())
        self.assertFalse(any(op == "apply" for op, _ in self.events))
        self.events.clear()
        result = self.cli("apply", package, "--only", "finder")
        self.assertEqual(result["changed"], ["finder"])
        self.assertNotIn("lock", [key for _, key in self.events])
        self.fake["lock"].value = archive.digest(movie)
        self.assertEqual(self.cli("apply", package, "--only", "lock")["changed"], [])
        self.assertNotIn(("apply", "lock"), self.events)
        self.cli("undo", result["transaction"])

    def test_example_appearance_presets_and_invalid_cli_settings(self):
        root = Path(__file__).resolve().parents[1]
        tool = root / 'skills/blockdesk-theme/scripts/theme.py'
        main = runpy.run_path(str(tool))['main']

        def create(dst, name, preset):
            with patch.object(sys, 'argv', [str(tool), 'new', str(dst), '--name', name,
                                            '--appearance', str(preset)]), patch.object(sys, 'stdout', io.StringIO()):
                main()

        for folder, style in [('examples/fontaine', 'bubbles'), ('demo/harbor', 'stars')]:
            dst = self.root / (style + '.blockskin')
            preset = root / folder / 'appearance.json'
            create(dst, style, preset)
            data = archive.skin(dst)['appearance']
            self.assertEqual(data, json.loads(preset.read_bytes()))
            self.assertEqual(data['tuning']['style'], style)
        bad = self.root / 'bad.json'
        bad.write_bytes(archive.dump(dict(data, login=True)))
        dst = self.root / 'bad.blockskin'
        with self.assertRaises(ValueError):
            create(dst, 'Bad', bad)
        self.assertFalse(dst.exists())

    def test_editable_verified_source_and_portable_defaults(self):
        appearance=dict(enabled=True, dockSize=52, tuning=dict(look="auto",style="bubbles",speed=0.85,
                        density=1.35,glow=True,ripple=True))
        scene = dict(format="blockdesk.skin/1", name="Orbit", scene="orbit",
                     palette=dict(zip(archive.COLORS, ("#020509","#152230","#45FEFB","#B5C1FF","#F9FBFE"))),
                     appearance=appearance)
        source=self.root / "design.blockskin"
        source.write_bytes(archive.dump(scene))
        packfile=self.root / 'editor.scenepack'
        self.cli("create",packfile,"--name","Design","--id","edit","--desktop",source)
        row=self.cli("plan",packfile,"--thumbs",self.root/'preview')["rows"][0]
        self.assertEqual(Path(row["designFile"]).read_bytes(),source.read_bytes())
        self.assertNotIn("designFile",self.cli("plan",packfile)["rows"][0])
        self.assertFalse(self.state.exists())
        for key,value in (("enabled","yes"),("dockSize",True),("dockSize",53),("dockSize",0.0),
                          ("localLight",True),("login",True),("tuning",{}),
                          ("tuning",dict(appearance["tuning"],style="other")),
                          ("tuning",dict(appearance["tuning"],speed=False)),
                          ("tuning",dict(appearance["tuning"],glow=1)),
                          ("tuning",dict(appearance["tuning"],density=0.24)),
                          ("tuning",dict(appearance["tuning"],ripple="on"))):
            with self.subTest(key=key,value=value):
                source.write_bytes(archive.dump(dict(scene,appearance=dict(appearance,**{key:value}))))
                with self.assertRaises(ValueError): archive.skin(source)

    def test_desktop_skin_and_chrome_share_palette_only(self):
        palette = dict(zip(archive.COLORS, ("#020509", "#152230", "#45FEFB", "#B5C1FF", "#F9FBFE")))
        scene = dict(format="blockdesk.skin/1", name="Orbit", scene="orbit", palette=palette)
        source = self.root / "theme.blockskin"
        source.write_bytes(archive.dump(scene))
        packfile = self.root / "theme.scenepack"
        self.cli("create", packfile, "--name", "Combined", "--id", "combined",
                 "--desktop", source, "--chrome", *self.images)
        m = self.cli("check", packfile)["manifest"]
        self.assertEqual(m["components"]["chrome"]["palette"], palette)
        thumb = self.root / "preview"
        row = self.cli("plan", packfile, "--only", "chrome", "--thumbs", thumb)["rows"][0]
        self.assertEqual(row["size"], sum(p.stat().st_size for p in self.images))
        self.assertEqual([Path(p).read_bytes() for p in row["gallery"]],
                         [p.read_bytes() for p in self.images])
        self.assertFalse(self.state.exists())
        scene["hotspots"] = [{"action": "external", "rect": [0, 0, 1, 1]}]
        source.write_bytes(archive.dump(scene))
        with self.assertRaises(ValueError):
            self.cli("create", self.root / "unsupported.scenepack", "--name", "Bad",
                     "--id", "bad-action", "--desktop", source)

    def test_bad_selection_stale_plan_and_blocked_preflight_do_not_install(self):
        both = self.multi()
        for selection in (["chrome"], ["finder", "finder"]):
            with self.assertRaises(ValueError):
                self.cli("apply", both, "--only", *selection)
        old = self.cli("plan", self.bundle)["digest"]
        with self.assertRaises(ValueError):
            self.cli("apply", both, "--only", "finder", "--expect", old)
        self.fake["terminal"].blocked = True
        with self.assertRaises(ValueError):
            self.cli("apply", both, "--only", "finder", "terminal")
        self.assertFalse(any(action == "apply" for action, _ in self.events))
        self.assertFalse(engine.history())

    def test_rollback_includes_failed_step_and_uses_reverse_order(self):
        self.fake["terminal"].fail = True
        with self.assertRaises(ValueError):
            self.cli("apply", self.multi(), "--only", "terminal", "finder")
        self.assertEqual([event for event in self.events if event[0] != "plan"],
                         [("apply", "finder"), ("apply", "terminal"),
                          ("undo", "terminal"), ("undo", "finder")])
        self.assertTrue(all(adapter.value == "initial" for adapter in self.fake.values()))
        self.assertEqual(engine.history(), [])

    def test_undo_retry_only_unfinished_steps(self):
        result = self.cli("apply", self.multi(), "--only", "terminal", "finder")
        self.fake["terminal"].refuse_undo = True
        with self.assertRaises(ValueError):
            self.cli("undo", result["transaction"])
        active = engine.history()
        self.assertEqual(active[0]["keys"], ["terminal"])
        self.assertEqual(active[0]["state"], "partial")
        self.fake["terminal"].refuse_undo = False
        self.cli("undo", result["transaction"])
        self.assertEqual(self.events.count(("undo", "finder")), 1)
        self.assertFalse(engine.history())

    def test_latest_transaction_wins_even_within_one_second(self):
        class Clock(datetime.datetime):
            @classmethod
            def now(cls, tz=None):
                return cls(2026, 1, 2, 3, 4, 5)
        with patch.object(engine.datetime, "datetime", Clock):
            with patch.object(engine.secrets, "token_hex", return_value="fffffffffa"):
                first = self.cli("apply", self.bundle, "--only", "finder")["transaction"]
            with patch.object(engine.secrets, "token_hex", return_value="000000000b"):
                second = self.cli("apply", self.multi("new", 1), "--only", "finder")["transaction"]
        self.assertEqual([r["id"] for r in engine.history()], [second, first])
        with self.assertRaises(ValueError):
            self.cli("undo", first)
        self.cli("undo", second)
        self.assertEqual(self.fake["finder"].value, archive.digest(self.images[0]))
        self.cli("undo", first)
        self.assertEqual(self.fake["finder"].value, "initial")

    def chrome_bundle(self, count):
        self.assertTrue(chrome.OUT.is_relative_to(self.root))
        self.assertTrue(chrome.LIVE.is_relative_to(self.root))
        engine.MODULES["chrome"] = chrome
        out = self.root / ("browser%d.scenepack" % count)
        self.cli("create", out, "--name", "Chrome", "--id", "browser",
                 "--chrome", *self.images[:count])
        return out

    def test_chrome_one_two_three_images_and_restore(self):
        for count in (1, 2, 3):
            with self.subTest(count=count):
                bundle = self.chrome_bundle(count)
                report = self.cli("apply", bundle, "--only", "chrome")
                self.assertEqual(report["changed"], ["chrome"])
                destination = Path(report["folders"][0])
                self.assertEqual(destination.parent, chrome.OUT)
                latest = self.cli("history")["items"][0]
                self.assertEqual(latest["chromeKey"], destination.name)
                self.assertFalse(latest["admin"])
                self.assertEqual(self.cli("chrome-verify", latest["chromeKey"]), {"folder":str(destination)})
                tab = destination / "newtab"
                scenes = ["scene.png", "eclipse.png", "Coffee.png"][:count]
                marks = {f"mark-{size}.png" for size in (16, 32, 48, 128)}
                self.assertEqual({p.name for p in tab.glob("*.png")}, set(scenes) | marks | {"quiet.png"})
                self.assertEqual(set(json.loads((tab / "manifest.json").read_bytes())["icons"].values()), marks)
                self.assertIn('href="quiet.png"', (tab / "index.html").read_text())
                for rel, image in zip(scenes, self.images):
                    self.assertEqual((tab / rel).read_bytes(), image.read_bytes())
                self.assertEqual((destination / "theme/scene.png").read_bytes(), self.images[0].read_bytes())
                self.assertEqual((destination / "google-site/scene.png").read_bytes(),
                                 self.images[0 if count == 1 else 1].read_bytes())
                gallery = "on" if count > 1 else "off"
                self.assertIn('data-gallery="' + gallery + '"', (tab / "index.html").read_text())
                refs = re.findall(r'url\([\'"]?([^\'")]+)[\'"]?\)', (tab / "style.css").read_text())
                self.assertEqual(set(refs), set(scenes))
                self.assertEqual("'coffee'" in (tab / "tab.js").read_text(), count == 3)
                for part in ("theme", "newtab", "google-site"):
                    config = json.loads((destination / part / "manifest.json").read_bytes())
                    self.assertEqual(config["manifest_version"], 3)
                    self.assertNotIn("background", config)
                    self.assertNotIn("permissions", config)
                self.assertFalse(self.cli("apply", bundle, "--only", "chrome")["changed"])
                self.assertFalse(chrome.LIVE.exists())
                self.cli("undo", report["transaction"])
                self.assertFalse(destination.exists())
                self.assertFalse(destination.with_suffix(".json").exists())
                with self.assertRaises(ValueError):
                    self.cli("chrome-verify", destination.name)
                self.assertFalse(engine.history())

    def test_chrome_live_match_and_manual_modification(self):
        bundle = self.chrome_bundle(3)
        result = self.cli("apply", bundle, "--only", "chrome")
        destination = Path(result["folders"][0])
        shutil.copytree(destination, chrome.LIVE)
        js = destination / "newtab/tab.js"
        original = js.read_bytes()
        js.write_bytes(original + b"\n// edited locally")
        with self.assertRaises(ValueError):
            self.cli("undo", result["transaction"])
        self.assertNotEqual(js.read_bytes(), original)
        js.write_bytes(original)
        self.cli("undo", result["transaction"])
        before = chrome.tree(chrome.LIVE)
        self.assertFalse(self.cli("apply", bundle, "--only", "chrome")["changed"])
        self.assertEqual(before, chrome.tree(chrome.LIVE))
        self.assertFalse(destination.exists())


if __name__ == "__main__":
    unittest.main()
