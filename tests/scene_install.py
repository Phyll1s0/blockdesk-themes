"""Run the installer commit/rollback path entirely inside temporary directories."""
import os
from pathlib import Path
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
            install.inspect_targets(['cli'])
        self.assertTrue(self.target.read_bytes().endswith(b'local edits'))

    def test_refuse_redirected_target(self):
        self.target.unlink()
        self.target.symlink_to(self.source)
        with self.assertRaises(ValueError):
            install.inspect_targets(['cli'])


if __name__ == '__main__':
    unittest.main()
