#!/usr/bin/env python3
"""Run python3 -B tests/scene_finder.py. Only temporary files and fake processes."""
import contextlib
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from scene_pack import png
from adapters import finder


class FinderUndo(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.base = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.root = self.base / "PackFinder"
        self.exe = self.root / finder.BINARY
        self.image = self.root / "background.png"
        self.legacy = self.base / "Street"
        self.running = set()
        self.host = b"fixture v1"
        self.launches = []
        for target in ("subprocess.Popen", "os.kill"):
            stack.enter_context(patch(target, side_effect=AssertionError("no real processes")))
        stack.enter_context(patch.multiple(
            finder, ROOT=self.root, SUPPORT=self.base, LEGACY=self.legacy,
            BUNDLED=self.base / "fixture", _pids=lambda exe: [123] if exe in self.running else [],
            _prepare=lambda path, digest: self.host, _stop=self.running.discard,
            _launch=self.launch, _legacy=lambda: {"image": "legacy"}))
        stack.enter_context(patch.object(finder.sys, "platform", "darwin"))
        finder.BUNDLED.touch()

    def launch(self, legacy=False):
        exe = self.legacy if legacy else self.exe
        self.running.add(exe)
        self.launches.append(exe)
        if not legacy:
            digest = finder._sha(self.image.read_bytes())
            (self.root / "active.txt").write_text("123 " + digest + " 1")

    def install(self, index):
        path = self.base / f"{index}.png"
        path.write_bytes(png((index, 20, 30)))
        backup = self.base / f"backup-{index}"
        return finder.apply(path, backup), backup

    def test_logout_allows_cleanup_and_new_helper(self):
        state = self.install(1)
        self.running.clear()
        finder.undo(*state)
        self.assertEqual(list(self.root.iterdir()), [])
        self.host = b"fixture v2"
        self.install(2)
        self.assertEqual(self.exe.read_bytes(), self.host)

    def test_stacked_undo_after_logout_does_not_restart_either_helper(self):
        self.running.add(self.legacy)
        first = self.install(1)
        old = self.image.read_bytes()
        second = self.install(2)
        self.running.clear()
        finder.undo(*second)
        self.assertEqual(self.image.read_bytes(), old)
        finder.undo(*first)
        self.assertEqual(list(self.root.iterdir()), [])
        self.assertEqual(self.launches, [self.exe, self.exe])

    def test_active_session_still_restores_previous_helper(self):
        self.running.add(self.legacy)
        state = self.install(1)
        finder.undo(*state)
        self.assertEqual(self.running, {self.legacy})

    def test_interrupted_apply_recovers_previous_session(self):
        self.install(1)
        old = self.image.read_bytes()
        _, backup = self.install(2)
        self.running.clear()
        finder.undo({}, backup)
        self.assertEqual(self.image.read_bytes(), old)
        self.assertEqual(self.running, {self.exe})

    def test_changed_image_host_or_legacy_process_prevents_cleanup(self):
        state = self.install(1)
        self.running.clear()
        for file, value in [(self.image, png((2, 3, 4))), (self.exe, b"new host")]:
            with self.subTest(file=file.name):
                original = file.read_bytes()
                file.write_bytes(value)
                before = finder._live()
                self.assertIn("跳过", finder.undo(*state))
                self.assertEqual(finder._live(), before)
                file.write_bytes(original)
        self.running.add(self.legacy)
        before = finder._live()
        self.assertIn("跳过", finder.undo(*state))
        self.assertEqual(finder._live(), before)


if __name__ == "__main__":
    unittest.main()
