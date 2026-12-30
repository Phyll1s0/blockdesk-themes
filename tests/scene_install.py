"""Run the installer commit/rollback path entirely inside temporary directories."""
from contextlib import redirect_stdout
from io import StringIO
import os
from pathlib import Path
import plistlib
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import install
from install import uninstall


class TestInstall(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.target = root / '.local/bin/scenepack'
        self.source = root / 'cli'
        self.source.write_text('#!/bin/bash\n# pack.py new')
        self.source.chmod(0o755)
        self.target.parent.mkdir(parents=True)
        self.target.write_text('#!/bin/bash\n# pack.py old')
        self.target.chmod(0o755)
        self.old = self.target.read_bytes()
        self.saved = root / 'old'
        self.sources = {'cli': self.source}
        for patcher in (patch.object(uninstall, 'TARGETS', {'cli': self.target}),
                        patch.object(uninstall.engine, 'STATE', root / 'Packs'),
                        patch.object(uninstall.engine, 'HISTORY', root / 'Packs/transactions')):
            patcher.start()
            self.addCleanup(patcher.stop)
        uninstall.record(['cli'])

    def test_update_writes_receipt_and_recycles_previous_copy(self):
        old = install.inspect_targets(['cli'])
        install.install(self.sources, old, trash=lambda path: path.rename(self.saved))
        self.assertEqual(self.target.read_bytes(), self.source.read_bytes())
        self.assertEqual(self.saved.read_bytes(), self.old)
        self.assertEqual(uninstall.installed()['cli'], uninstall.signature('cli'))
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_record_failure_rolls_back(self):
        with patch.object(uninstall, 'record', side_effect=OSError('simulated failure')):
            with self.assertRaises(OSError):
                install.install(self.sources, install.inspect_targets(['cli']), trash=self.fail)
        self.assertEqual(self.target.read_bytes(), self.old)
        self.assertEqual(uninstall.installed()['cli'], uninstall.signature('cli'))
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_edit_during_build_is_preserved(self):
        old = install.inspect_targets(['cli'])
        self.target.write_bytes(self.old + b' local edits')
        with self.assertRaises(ValueError):
            install.install(self.sources, old, trash=self.fail)
        with self.assertRaises(ValueError):
            install.changed_sources(self.sources, old)
        with self.assertRaises(ValueError):
            install.inspect_targets(['cli'])
        self.assertTrue(self.target.read_bytes().endswith(b'local edits'))

    def test_refuse_redirected_target(self):
        self.target.unlink()
        self.target.symlink_to(self.source)
        with self.assertRaises(ValueError):
            install.inspect_targets(['cli'])

    def test_reuse_only_identical_recorded_copies(self):
        previous = install.inspect_targets(['cli'])
        self.assertEqual(install.changed_sources(self.sources, previous), self.sources)
        self.source.write_bytes(self.old)
        with patch.object(install, 'check_destination', side_effect=AssertionError('unneeded write access')):
            self.assertEqual(install.inspect_targets(['cli'], defer_access=True), previous)
            self.assertEqual(install.changed_sources(self.sources, previous), {})
        with patch.object(uninstall, 'installed', return_value={}):
            self.assertEqual(install.changed_sources(self.sources, previous), self.sources)

    def test_destination_appearing_during_build_is_not_adopted(self):
        self.target.rename(self.saved)
        previous = install.inspect_targets(['cli'])
        shutil.copy(self.source, self.target)
        with self.assertRaises(ValueError):
            install.changed_sources(self.sources, previous)

    def test_running_app_stays_in_place_for_repeat_and_skill_install(self):
        root = self.source.parent
        app = root / 'Applications/景匣.app'
        skill = root / '.codex/skills/scene-pack'
        uninstall.TARGETS.update(app=app, skill=skill, workshop=root / 'legacy.app')
        exe = app / 'Contents/MacOS/Scene'
        exe.parent.mkdir(parents=True)
        exe.write_bytes(b'test binary')
        exe.chmod(0o755)
        (app / 'Contents/Info.plist').write_bytes(plistlib.dumps(
            dict(CFBundleIdentifier='studio.scenepack.importer', CFBundleExecutable='Scene')))
        uninstall.record(['app'])
        cli = root / 'scripts/scenepack'
        cli.parent.mkdir()
        shutil.copy(self.target, cli)
        original = (app.stat().st_ino, self.target.stat().st_ino)

        def build(command, **kwargs):
            # No process checks or stop commands may run for an unchanged app.
            self.assertEqual(command[:2], ['/bin/bash', root / 'pack/build.sh'])
            out = command[2]
            shutil.copytree(app, out / app.name)
            new_skill = out / skill.name
            (new_skill / 'scripts').mkdir(parents=True)
            (new_skill / 'scripts/pack.py').write_bytes(b'# skill')
            (new_skill / 'SKILL.md').write_text('name: scene-pack')

        with patch.object(install, 'ROOT', root), patch.object(install, 'verify_bundle') as verify, \
                patch.object(sys, 'argv', ['install', '--with-skill']), \
                patch.object(install.subprocess, 'check_output', return_value='27.3'), \
                patch.object(install.subprocess, 'run', side_effect=build), redirect_stdout(StringIO()):
            install.main()
            verify.assert_called_with(app)
            self.assertEqual(set(uninstall.installed()), {'app', 'cli', 'skill'})
            with patch.object(install, 'install', side_effect=AssertionError('unneeded replacement')):
                install.main()
            self.assertEqual(original, (app.stat().st_ino, self.target.stat().st_ino))
            # An invalid signature must still block reuse, even if the hashes match.
            verify.side_effect = [None, ValueError('invalid installed signature')]
            with self.assertRaisesRegex(ValueError, 'invalid installed signature'):
                install.main()


if __name__ == '__main__':
    unittest.main()
