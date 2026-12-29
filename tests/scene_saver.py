"""python3 -B tests/scene_saver.py. SCENEPACK_TEST_MOV adds a real local MOV test.

Even the native test uses a temporary fake Library. Never select or start a system saver.
"""
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "pack"))
import engine
from adapters import saver


class SaverTests(unittest.TestCase):
    def replace(self, obj, name, value):
        change = patch.object(obj, name, value)
        change.start()
        self.addCleanup(change.stop)

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        home = patch.dict(os.environ, HOME=str(self.root))
        home.start()
        self.addCleanup(home.stop)
        self.out = self.root / "Library/Screen Savers"
        self.out.parent.mkdir(mode=0o700)
        self.replace(saver, "OUT", self.out)
        self.backup = self.root / "transaction"
        self.backup.mkdir(mode=0o700)
        if self._testMethodName == "test_native":
            return
        self.replace(saver, "available", lambda: True)
        self.replace(saver.lock, "inspect_asset", self.inspect)
        self.replace(saver, "_run", self.command)
        if sys.platform != "darwin":
            self.replace(saver, "_move", os.rename)
        self.movie = self.root / "movie.mov"
        self.movie.write_bytes(b"test silent footage" * 3)
        self.target = saver._target(saver.digest(self.movie))

    def isolate_engine(self):
        self.replace(engine, "STATE", self.root / "Library/Packs")
        self.replace(engine, "HISTORY", engine.STATE / "transactions")
        self.replace(engine, "MODULES", {"lock": saver})
        self.replace(engine.lock, "HISTORY", engine.HISTORY)
        self.replace(engine.lock, "SLOT", self.root / "not-a-system-cache.mov")
        self.replace(engine.lock, "INDEX", self.root / "not-system-settings.plist")
        self.replace(sys, "stdin", io.StringIO())
        self.assertEqual(Path.home(), self.root)

    def test_engine_preview_apply_and_undo_after_os_change(self):
        self.isolate_engine()
        movie = self.root / engine.FILES["lock"]
        movie.parent.mkdir()
        movie.write_bytes(self.movie.read_bytes())
        manifest = dict(id="demo", name="测试", version="1.0.0", components={"lock": {}},
                        files={engine.FILES["lock"]: {"bytes": movie.stat().st_size}})
        review = engine.plan(manifest, self.root, ["lock"], self.root / "preview")
        row, = review["rows"]
        self.assertTrue(row["userSaver"])
        self.assertEqual(Path(row["image"]).read_bytes(), b"test poster")
        self.assertFalse(engine.STATE.exists())
        self.assertFalse(self.out.exists())
        result = engine.apply(manifest, self.root, ["lock"], review["digest"])
        self.assertEqual(result["changed"], ["lock"])
        self.assertFalse(engine.history()[0]["admin"])
        self.assertEqual(engine.apply(manifest, self.root, ["lock"])["changed"], [])
        engine.MODULES["lock"] = engine.lock
        with patch.object(engine.lock, "undo", side_effect=AssertionError("wrong adapter")):
            engine.undo(result["transaction"])
        self.assertFalse(self.target.exists())
        self.assertFalse(engine.history())

    def test_engine_pre_upgrade_lock_keeps_legacy_undo(self):
        self.isolate_engine()
        token = "20260101-000000-123456789a"
        directory = engine.HISTORY / token
        directory.mkdir(parents=True)
        step = {"key": "lock", "receipt": {"before": "legacy"}}
        engine.save(directory / "receipt.json", dict(name="旧版航拍", state="installed", steps=[step]))
        self.assertTrue(engine.history()[0]["admin"])
        with patch.object(engine.lock, "undo", return_value="fixture") as legacy:
            engine.undo(token)
        legacy.assert_called_once_with(step["receipt"], directory / "lock")
        self.assertFalse(engine.history())

    @staticmethod
    def inspect(path, poster=None):
        if poster:
            poster.write_bytes(b"test poster")
        return "test clip"

    def command(self, cmd, message):
        self.assertIn(cmd[0], {"/usr/bin/xcode-select", "/usr/bin/codesign", "/usr/bin/clang"})
        if cmd[0] == "/usr/bin/clang":
            self.assertIn(saver.SOURCE, cmd)
            self.assertNotIn(self.movie, cmd)
            cmd[-1].write_bytes(b"local executable")
        if cmd[:2] == ["/usr/bin/codesign", "-s"]:
            signature = cmd[-1] / "Contents/_CodeSignature/CodeResources"
            signature.parent.mkdir()
            signature.write_bytes(b"signature")

    def test_plan_apply_repeat_undo(self):
        thumbnail = self.root / "thumb.png"
        self.assertEqual(saver.plan(self.movie, thumbnail)["status"], "ready")
        self.assertTrue(thumbnail.exists())
        self.assertFalse(self.out.exists())
        self.out.mkdir()
        sky = self.out / "天空岛.saver"
        sky.mkdir()
        (sky / "own").write_bytes(b"keep")
        receipt = saver.apply(self.movie, self.backup)
        self.assertEqual(receipt["adapter"], "saver")
        self.assertEqual((self.target / saver.MOVIE).read_bytes(), self.movie.read_bytes())
        self.assertEqual(saver.plan(self.movie)["status"], "same")
        self.assertFalse(saver.apply(self.movie, self.backup)["changed"])
        saver.undo(receipt, self.backup)
        saver.undo(receipt, self.backup)
        self.assertEqual(list(self.out.iterdir()), [sky])
        self.assertEqual((sky / "own").read_bytes(), b"keep")

    def test_recovery_keeps_later_edits(self):
        saver.apply(self.movie, self.backup)
        document = self.target / "Contents/Info.plist"
        original = document.read_bytes()
        document.write_bytes(original + b"edited")
        with self.assertRaises(ValueError):
            saver.undo({}, self.backup)
        self.assertTrue(document.read_bytes().endswith(b"edited"))
        document.write_bytes(original)
        extra = self.target / "user-file"
        extra.write_bytes(b"personal")
        with self.assertRaises(ValueError):
            saver.undo({}, self.backup)
        self.assertEqual(extra.read_bytes(), b"personal")
        extra.unlink()
        saver.undo({}, self.backup)
        self.assertFalse(self.target.exists())

    def test_no_overwrite_or_redirect(self):
        self.out.mkdir()
        self.target.mkdir()
        self.assertEqual(saver.plan(self.movie)["status"], "blocked")
        with self.assertRaises(ValueError):
            saver.apply(self.movie, self.backup)
        self.assertEqual(list(self.target.iterdir()), [])
        self.target.rmdir()
        self.target.symlink_to(self.backup, target_is_directory=True)
        self.assertEqual(saver.plan(self.movie)["status"], "blocked")
        self.target.unlink()
        self.out.rmdir()
        self.out.symlink_to(self.backup, target_is_directory=True)
        self.assertEqual(saver.plan(self.movie)["status"], "blocked")
        self.assertEqual(list(self.backup.iterdir()), [])

    def test_reject_invalid_media_or_elevation(self):
        with patch.object(saver.lock, "inspect_asset", side_effect=ValueError("invalid movie")):
            self.assertEqual(saver.plan(self.movie)["status"], "blocked")
            with self.assertRaises(ValueError):
                saver.apply(self.movie, self.backup)
        with patch.object(os, "geteuid", return_value=0):
            self.assertEqual(saver.plan(self.movie)["status"], "blocked")
        self.assertFalse(self.out.exists())
        self.assertEqual(list(self.backup.iterdir()), [])

    def test_receipt_cannot_redirect_undo(self):
        receipt = saver.apply(self.movie, self.backup)
        with self.assertRaises(ValueError):
            saver.undo(dict(receipt, asset="../天空岛"), self.backup)
        self.assertTrue(self.target.exists())
        journal = self.backup / saver.JOURNAL
        journal.rename(self.root / "redirect")
        journal.symlink_to(self.root / "redirect")
        with self.assertRaises(ValueError):
            saver.undo({}, self.backup)
        self.assertTrue(self.target.exists())

    @unittest.skipUnless(sys.platform == "darwin", "requires Darwin renamex_np")
    def test_publish_refuses_racing_empty_directory(self):
        source = self.root / "staged"
        source.mkdir()
        self.target.mkdir(parents=True)
        with self.assertRaises(ValueError):
            saver._move(source, self.target)
        self.assertTrue(source.exists())
        self.assertTrue(self.target.exists())

    @unittest.skipUnless(saver.available() and os.getenv("SCENEPACK_TEST_MOV"),
                         "supply a validated MOV for a native build in a temporary Library")
    def test_native(self):
        movie = Path(os.environ["SCENEPACK_TEST_MOV"]).resolve()
        self.assertEqual(saver.OUT, self.root / "Library/Screen Savers")
        self.assertEqual(saver.plan(movie)["status"], "ready")
        receipt = saver.apply(movie, self.backup)
        self.assertEqual(saver.plan(movie)["status"], "same")
        self.assertEqual(receipt["files"][saver.MOVIE], saver.digest(movie))
        self.assertEqual(saver.digest(saver.preview(receipt["asset"])), saver.digest(movie))
        saver.undo({}, self.backup)
        self.assertFalse(list(self.out.iterdir()))


if __name__ == "__main__":
    unittest.main()
