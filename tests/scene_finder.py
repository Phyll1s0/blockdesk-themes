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
import pack
import archive
from adapters import finder


class FinderUndo(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.base = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.root = self.base / "PackFinder"
        self.exe = self.root / finder.BINARY
        self.image = self.root / "background.png"
        self.dark = self.root / "background-dark.png"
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
        finder.BUNDLED.write_bytes(self.host)

    def launch(self, legacy=False):
        exe = self.legacy if legacy else self.exe
        self.running.add(exe)
        self.launches.append(exe)
        if not legacy:
            digest = finder._sha(self.image.read_bytes())
            if self.dark.exists():
                digest += " " + finder._sha(self.dark.read_bytes())
            (self.root / "active.txt").write_text("123 " + digest + " 1")

    def install(self, index):
        path = self.base / f"{index}.png"
        path.write_bytes(png((index, 20, 30)))
        backup = self.base / f"backup-{index}"
        return finder.apply(path, backup), backup

    def test_pair_single_and_stacked_undo(self):
        first = self.install(1)
        path = self.base / "1.png"
        source = self.base / "window-dark.png"
        original = png((19, 51, 67))
        source.write_bytes(original)
        self.assertEqual(finder.plan(path)["status"], "ready")
        second = self.install(2)
        self.assertEqual(self.dark.read_bytes(), original)
        self.assertEqual(finder.plan(self.base / "2.png")["status"], "same")
        source.write_bytes(png((20, 49, 50)))
        self.assertEqual(finder.plan(self.base / "2.png")["status"], "ready")
        source.unlink()
        third = self.install(3)
        self.assertFalse(self.dark.exists())
        finder.undo(*third)
        self.assertEqual(self.dark.read_bytes(), original)
        finder.undo(*second)
        self.assertFalse(self.dark.exists())
        finder.undo(*first)
        self.assertEqual(list(self.root.iterdir()), [])

    def test_dark_change_conflict_and_logout(self):
        original = png((9, 22, 30))
        (self.base / "window-dark.png").write_bytes(original)
        first = self.install(1)
        self.dark.write_bytes(png((9, 22, 31)))
        self.assertIn("跳过", finder.undo(*first))
        self.running.clear()
        self.assertIn("跳过", finder.undo(*first))
        self.dark.write_bytes(original)
        finder.undo(*first)
        self.assertEqual(list(self.root.iterdir()), [])

    def managed_install(self, i):
        tx = self.base / f"Packs/transactions/20260101-00000{i}-aaaaaaaaaa"
        backup = tx / "finder"
        backup.mkdir(parents=True)
        path = self.base / "window.png"
        path.write_bytes(png((10, 100, 200)))
        step = dict(key="finder")
        transaction = dict(created_ns=i, steps=[step], state="applying")
        record = tx / "receipt.json"
        record.write_bytes(archive.dump(transaction))
        result = finder.apply(path, backup)
        step["receipt"] = result
        transaction["state"] = "installed"
        record.write_bytes(archive.dump(transaction))
        return result, backup

    def test_upgrade_same_art_validates_backup_and_restores_full_legacy_state(self):
        first = self.managed_install(1)
        prior = finder._live()
        self.host = b"fixture v2"
        finder.BUNDLED.write_bytes(self.host)
        with patch.object(finder.subprocess, "run") as check:
            check.return_value.returncode = 0
            second = self.managed_install(2)
            self.assertEqual(self.exe.read_bytes(), self.host)
            previous = second[1] / "finder-backup/previous-host"
            self.assertFalse(previous.stat().st_mode & 0o111)
            previous.write_bytes(b"unexpected")
            with self.assertRaises(ValueError):
                finder.undo(*second)
            self.assertEqual(self.exe.read_bytes(), self.host)
            previous.write_bytes(b"fixture v1")
            check.return_value.returncode = 1
            with self.assertRaises(ValueError):
                finder.undo(*second)
            self.assertEqual(self.exe.read_bytes(), self.host)
            check.return_value.returncode = 0
            finder.undo(*second)
            self.assertEqual(finder._live(), prior)
            self.assertTrue(all(call.args[0][:3] == ["/usr/bin/codesign", "--verify", "--strict"]
                                for call in check.call_args_list))
        finder.undo(*first)
        self.assertEqual(list(self.root.iterdir()), [])

    def test_upgrade_requires_matching_active_records_and_host(self):
        state, backup = self.managed_install(1)
        path = self.base / "window.png"
        finder.BUNDLED.write_bytes(b"v2")
        local = backup / "finder-backup/receipt.json"
        tx = backup.parent / "receipt.json"
        for file in (local, tx, self.exe):
            with self.subTest(path=file):
                original = file.read_bytes()
                file.write_bytes(b"{}")
                self.assertEqual(finder.plan(path)["status"], "blocked")
                file.write_bytes(original)
        self.assertEqual(finder._live(), state["after"])

    def test_pack_roundtrip_validates_dark_inventory(self):
        light, dark = self.base / 'light.png', self.base / 'night.png'
        light.write_bytes(png((80, 90, 100)))
        dark.write_bytes(png((7, 8, 9)))
        bundle = self.base / 'finder.scenepack'
        def cli(*args):
            with patch.object(sys, 'argv', ['pack.py', *map(str, args)]):
                return pack.run(pack.args())
        create = ('create', bundle, '--id', 'test', '--name', '试用')
        with self.assertRaises(ValueError):
            cli(*create, '--finder-dark', dark)
        cli(*create, '--finder', light, '--finder-dark', dark)
        manifest = cli('check', bundle)['manifest']
        self.assertEqual(manifest['components']['finder'], {'dark': True})
        self.assertEqual(set(manifest['files']), {'finder/window.png', 'finder/window-dark.png'})
        row, = cli('plan', bundle, '--thumbs', self.base / 'preview')['rows']
        self.assertEqual(row['size'], light.stat().st_size + dark.stat().st_size)
        self.assertEqual([Path(p).read_bytes() for p in row['gallery']],
                         [light.read_bytes(), dark.read_bytes()])
        unpacked = self.base / 'editable'
        cli('unpack', bundle, unpacked)
        self.assertEqual((unpacked / 'finder/window-dark.png').read_bytes(), dark.read_bytes())
        rebuilt = self.base / 'copy.scenepack'
        cli('build', unpacked, rebuilt)
        self.assertEqual(bundle.read_bytes(), rebuilt.read_bytes())
        for invalid in ({'dark': 1}, {'dark': False}, {'dark': 'path'}, {'extra': True}):
            manifest['components']['finder'] = invalid
            with self.assertRaises(ValueError):
                archive.inventory(manifest)
        (unpacked / 'finder/window-dark.png').unlink()
        with self.assertRaises(ValueError):
            cli('build', unpacked, self.base / 'missing.scenepack')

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
