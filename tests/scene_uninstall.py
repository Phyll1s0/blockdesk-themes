"""Isolated import/uninstall tests. All apps, homes, adapters and Trash are synthetic."""
import contextlib
import io
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from scene_pack import png, pack, engine, archive
import uninstall


class Removal(unittest.TestCase):
    def setUp(self):
        ctx = contextlib.ExitStack()
        self.addCleanup(ctx.close)
        self.root = Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        ctx.enter_context(patch.dict(os.environ, HOME=str(self.root)))
        self.assertEqual(Path.home(), self.root)
        self.support = self.root / 'Library/Application Support/Blockdesk Workshop'
        state = self.support / 'Packs'
        self.targets = {k:self.root / 'install' / p.name for k,p in uninstall.TARGETS.items()}
        self.trash = self.root / 'trash'
        self.trash.mkdir()
        self.events = []
        self.adapters = {k:Mock(undo=Mock(return_value='ok')) for k in archive.NAMES}
        self.command = Mock(side_effect=self.dispatch)
        for module, name, value in (
            (engine, 'STATE', state), (engine, 'HISTORY', state / 'transactions'),
            (engine, 'MODULES', self.adapters), (engine.desktop, 'SKINS', self.support / 'Skins'),
            (engine.chrome, 'OUT', state / 'Chrome'), (engine.chrome, 'LIVE', self.support / 'Chrome'),
            (engine.lock, 'HISTORY', state / 'transactions'), (engine.lock, 'SLOT', self.root / 'fake.mov'),
            (engine.lock, 'INDEX', self.root / 'fake.plist'), (engine.saver, 'OUT', self.root / 'savers'),
            (engine.saver, 'undo', Mock(return_value='ok')),
            (uninstall, 'TARGETS', self.targets), (uninstall, '_trash', self.recycle),
            (tempfile, 'tempdir', str(self.root)), (sys, 'stdin', io.StringIO()),
            (subprocess, 'Popen', Mock(side_effect=AssertionError('no native process'))),
            (subprocess, 'run', self.command), (os, 'kill', Mock(side_effect=AssertionError('no signal')))):
            ctx.enter_context(patch.object(module, name, value))

    def dispatch(self, args, **kwargs):
        self.assertTrue(Path(args[0]).is_relative_to(self.root))
        self.assertIn(args[1], ('--login-state','--quit-and-restore'))
        self.events.append(args[1])
        return subprocess.CompletedProcess(args, 0, stdout=b'notRegistered\n')

    def recycle(self, path):
        self.assertTrue(path.resolve().is_relative_to(self.root))
        self.events.append(path.name)
        path.rename(self.trash / path.name)

    def cli(self, *args):
        with patch.object(sys, 'argv', ['pack.py', *map(str, args)]):
            return pack.run(pack.args())

    def transaction(self, index, *keys):
        folder = engine.HISTORY / ('20260102-123456-%010x' % index)
        steps = []
        for k in keys:
            step = dict(key=k) if isinstance(k, str) else k
            (folder / step['key']).mkdir(parents=True)
            steps.append(step)
        engine.save(folder / 'receipt.json', dict(name='test', created_ns=index, state='installed', steps=steps))
        return folder

    def bundle(self, folder, kind):
        identifier, executable = uninstall.BUNDLES[kind]
        target = folder / 'Contents/MacOS' / executable
        target.parent.mkdir(parents=True)
        target.write_bytes(b'fixture')
        target.chmod(0o700)
        (folder / 'Contents/Info.plist').write_bytes(plistlib.dumps(dict(
            CFBundleIdentifier=identifier, CFBundleExecutable=executable, CFBundleShortVersionString='0.12.0')))

    def install(self, merged=True):
        self.bundle(self.targets['app'], 'app')
        self.host = self.targets['app'] / uninstall.NESTED_HOST if merged else self.targets['workshop']
        self.bundle(self.host, 'workshop')
        (self.targets['skill'] / 'scripts').mkdir(parents=True)
        (self.targets['skill'] / 'scripts/pack.py').write_text('fixture')
        (self.targets['skill'] / 'SKILL.md').write_text('name: scene-pack')
        self.targets['cli'].write_text('fixture pack.py')
        self.targets['cli'].chmod(0o700)
        uninstall.record([k for k,p in self.targets.items() if p.exists()])

    def test_no_state_no_changes(self):
        self.targets['skill'].mkdir(parents=True)
        for flag in ('--dry-run','--yes'):
            result = self.cli('uninstall', flag)
            self.assertTrue(result['preserved'])
            self.assertFalse(self.support.exists())
            self.assertTrue(self.targets['skill'].exists())
            self.assertFalse(self.events)

    def test_merge_preview_then_restore_only_then_uninstall(self):
        self.install()
        first = self.transaction(1, 'terminal')
        custom = self.support / 'Skins/Custom.blockskin'
        prefs = self.root / 'Library/Preferences/studio.scenepack.importer.plist'
        cache = self.root / 'Library/Caches/studio.scenepack.importer/Cache.db'
        for p in (custom, prefs, cache):
            p.parent.mkdir(parents=True)
            p.write_bytes(plistlib.dumps({'autoHideChromeNewTabFooter':True}))
        before = engine.chrome.tree(self.root)
        plan = self.cli('uninstall','--dry-run')
        self.assertTrue(plan['complete'], plan)
        self.assertEqual(plan['pending'], 1)
        self.assertEqual(engine.chrome.tree(self.root), before)
        self.assertFalse(self.events)
        result = self.cli('uninstall','--yes','--themes-only')
        self.assertTrue(result['complete'], result)
        self.assertEqual(self.events, [first.name])
        self.assertEqual(set(uninstall.installed()), {'app','cli','skill'})
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'], result)
        self.assertEqual(self.events[1:3], ['--login-state','--quit-and-restore'])
        self.assertEqual(self.command.call_args.args[0][0], str(self.host / 'Contents/MacOS/Workshop'))
        self.assertFalse(any(p.exists() for p in (*self.targets.values(), prefs, cache, engine.STATE)))
        self.assertTrue(custom.exists())
        self.assertTrue((self.trash / self.targets['app'].name / uninstall.NESTED_HOST).exists())

    def test_merged_host_settings_and_empty_slots(self):
        self.install()
        (self.support / 'Skins').mkdir()
        prefs = self.root / 'Library/Preferences/studio.blockdesk.workshop.plist'
        prefs.parent.mkdir(parents=True)
        prefs.write_bytes(plistlib.dumps({'DesktopMotionTuning':b'{}', 'DisableDesktopMotion':False}))
        self.assertIn(str(prefs), self.cli('uninstall','--dry-run')['planned'])
        self.assertTrue(prefs.exists())
        self.assertTrue(self.cli('uninstall','--yes','--themes-only')['complete'])
        self.assertTrue(prefs.exists())
        self.assertTrue(self.cli('uninstall','--yes')['complete'])
        self.assertTrue((self.trash / prefs.name).exists())
        self.assertFalse(self.support.exists())

    def test_unlock_movies_only_recycle_prepared_copies_on_full_removal(self):
        self.install()
        clips = self.support / 'UnlockClips'
        folder = clips / '00000000-0000-4000-B000-000000000001'
        clips.mkdir(mode=0o700)
        folder.mkdir(mode=0o700)
        original = self.root / 'my-recording.mov'
        original.write_bytes(b'local movie')
        clip = folder / (archive.digest(original) + '.mov')
        clip.write_bytes(original.read_bytes())
        clip.chmod(0o600)
        self.assertIn(str(clips), self.cli('uninstall','--dry-run')['planned'])
        self.assertTrue(self.cli('uninstall','--yes','--themes-only')['complete'])
        self.assertTrue(clip.exists())
        self.assertTrue(self.cli('uninstall','--yes')['complete'])
        self.assertEqual((self.trash / clips.name / folder.name / clip.name).read_bytes(), original.read_bytes())
        self.assertTrue(original.exists())

    def test_unknown_or_changed_unlock_movies_survive(self):
        self.install()
        clips = self.support / 'UnlockClips'
        folder = clips / '00000000-0000-4000-B000-000000000002'
        clips.mkdir(mode=0o700)
        folder.mkdir(mode=0o700)
        clip = folder / ('0'*64 + '.mov')
        original = self.root / 'test.mov'
        original.write_bytes(b'my own file')
        clip.symlink_to(original)
        self.assertNotIn(str(clips), self.cli('uninstall','--dry-run')['planned'])
        clip.unlink()
        clip.write_bytes(b'edited')
        clip.chmod(0o600)
        plan = self.cli('uninstall','--dry-run')
        self.assertNotIn(str(clips), plan['planned'])
        self.assertTrue(any('解锁片段已修改' in s for s in plan['preserved']))
        self.assertTrue(self.cli('uninstall','--yes')['complete'])
        self.assertEqual(clip.read_bytes(), b'edited')
        self.assertEqual(original.read_bytes(), b'my own file')

    def test_scoped_design_cleanup(self):
        self.install()
        prefs = self.root / 'Library/Preferences/studio.blockdesk.workshop.plist'
        prefs.parent.mkdir(parents=True)
        theme='a'*64
        record=dict(id=theme,revision="stamp",design={"zones":[]})
        prefs.write_bytes(plistlib.dumps({'SceneDesignV1.'+theme:archive.dump(record)}))
        self.assertIn(str(prefs),self.cli("uninstall","--dry-run")["planned"])
        record["id"]='c'*64
        prefs.write_bytes(plistlib.dumps({'SceneDesignV1.'+theme:archive.dump(record)}))
        self.assertNotIn(str(prefs),self.cli("uninstall","--dry-run")["planned"])
        self.assertTrue(self.cli("uninstall","--yes")["preserved"])
        self.assertTrue(prefs.exists())

    def test_recognize_arrival_and_mirror_but_keep_pending_appearance(self):
        self.install()
        base = self.root / 'Library/Preferences'
        base.mkdir(parents=True)
        manager = base / 'studio.scenepack.importer.plist'
        host = base / 'studio.blockdesk.workshop.plist'
        values = dict(InventoryArrivalV1='both', SceneCodexVerifiedColorsV1=b'x'*32, PackAppChoicesV1=['google','codex'])
        host.write_bytes(plistlib.dumps({'MirrorDockApplications':True}))
        manager.write_bytes(plistlib.dumps(values))
        preview = self.cli('uninstall','--dry-run')
        self.assertTrue({str(host), str(manager)} <= set(preview['planned']))
        manager.write_bytes(plistlib.dumps(dict(values, PackAppChoicesV1=['some.local.path'])))
        self.assertNotIn(str(manager), self.cli('uninstall','--dry-run')['planned'])
        manager.write_bytes(plistlib.dumps(dict(values, InventoryArrivalV1='unknown')))
        self.assertNotIn(str(manager), self.cli('uninstall','--dry-run')['planned'])
        manager.write_bytes(plistlib.dumps(dict(values, SceneCodexRestoreV1=b'pending')))
        self.assertIn(str(manager), self.cli('uninstall','--dry-run')['planned'])
        with patch.object(uninstall.time,'sleep'):
            self.assertNotIn(manager, list(uninstall._auxiliary({'preserved':[]})))
        self.assertTrue(manager.is_file())

    def test_inventory_clean_install_keeps_unknown_settings(self):
        self.install()
        prefs = self.root / 'Library/Preferences/studio.scenepack.inventory.plist'
        prefs.parent.mkdir(parents=True)
        values = {f'Inventory.{key}.'+'a'*64:value for key,value in (
            ('Favorites',['com.apple.finder','']),('Order','name'),('ReturnToScene',True),
            ('SideRail',True),('HUDSize','compact'),('OpenScene',True),('DesktopHUD',True))}
        prefs.write_bytes(plistlib.dumps(values))
        self.assertIn(str(prefs),self.cli('uninstall','--dry-run')['planned'])
        self.assertNotIn(str(prefs),self.cli('uninstall','--themes-only','--dry-run')['planned'])
        prefs.write_bytes(plistlib.dumps(dict(values,Unknown='keep')))
        self.assertNotIn(str(prefs),self.cli('uninstall','--dry-run')['planned'])
        self.assertTrue(self.cli('uninstall','--yes')['complete'])
        self.assertTrue(prefs.exists())

    def test_late_dock_plist_flush_and_empty_color_directory(self):
        self.install()
        prefs = self.root / 'Library/Preferences/studio.blockdesk.workshop.plist'
        prefs.parent.mkdir(parents=True)
        prefs.write_bytes(plistlib.dumps({'WorkshopDockRestoreV2': {'autohide':'absent'}}))
        (self.support / 'AppColors/Obsidian').mkdir(parents=True)
        elapsed=0
        def flush(delay):
            nonlocal elapsed
            elapsed+=delay
            if elapsed>5:
                prefs.write_bytes(plistlib.dumps({'MirrorDockApplications':True}))
        with patch.object(uninstall.time,'sleep',side_effect=flush):
            result=self.cli('uninstall','--yes')
        self.assertTrue(result['complete'])
        self.assertFalse(prefs.exists())
        self.assertFalse((self.support / 'AppColors').exists())

    def test_protect_unresolved_dock_settings(self):
        self.install()
        prefs = self.root / 'Library/Preferences/studio.blockdesk.workshop.plist'
        prefs.parent.mkdir(parents=True)
        prefs.write_bytes(plistlib.dumps({'WorkshopDockRestoreV2':{'key':'test'}}))
        with patch.object(uninstall.time,'sleep'):
            result=self.cli('uninstall','--yes')
        self.assertTrue(any('Dock 恢复记录' in note for note in result['preserved']))
        self.assertTrue(prefs.exists())

    def test_standalone_host_and_retry_on_refused_exit(self):
        self.install(merged=False)
        folder = self.transaction(1, 'terminal')
        self.command.side_effect = [subprocess.CompletedProcess([], 0, stdout=b'notRegistered'),
                                    subprocess.CompletedProcess([], 2)]
        result = self.cli('uninstall','--yes')
        self.assertFalse(result['complete'])
        self.assertTrue(folder.exists() and all(p.exists() for p in self.targets.values()))
        self.assertFalse(list(self.trash.iterdir()))
        self.command.side_effect = self.dispatch
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'], result)
        self.assertFalse(self.support.exists())
        self.adapters['terminal'].undo.assert_called_once()

    def install_managed_login(self):
        self.install()
        info = self.host / 'Contents/Info.plist'
        data = plistlib.loads(info.read_bytes())
        data['CFBundleShortVersionString'] = '0.13.1'
        info.write_bytes(plistlib.dumps(data))
        uninstall.record(['app'])

    def test_only_confirmed_full_uninstall_releases_managed_login(self):
        self.install_managed_login()
        self.transaction(1, 'terminal')
        plan = self.cli('uninstall', '--dry-run')
        self.assertIn('登录后自动启动', plan['message'])
        themes = self.cli('uninstall', '--yes', '--themes-only')
        self.assertTrue(themes['complete'], themes)
        self.command.assert_not_called()
        self.command.side_effect = [subprocess.CompletedProcess([], 0, stdout=value)
                                    for value in (b'enabled', b'notRegistered', b'notRegistered', b'stopped')]
        result = self.cli('uninstall', '--yes')
        self.assertTrue(result['complete'], result)
        binary = str(self.host / 'Contents/MacOS/Workshop')
        self.assertEqual([call.args[0] for call in self.command.call_args_list], [
            [binary, '--login-state'], [binary, '--login-set', 'off'],
            [binary, '--login-state'], [binary, '--quit-and-restore']])

    def test_preserve_app_if_login_removal_fails_or_cannot_be_verified(self):
        self.install_managed_login()
        folder = self.transaction(1, 'terminal')
        for responses in ([(0, b'requiresApproval'), (2, b'')],
                          [(0, b'enabled'), (0, b'notRegistered'), (0, b'enabled')]):
            self.command.side_effect = [subprocess.CompletedProcess([], code, stdout=value)
                                        for code, value in responses]
            result = self.cli('uninstall', '--yes')
            self.assertFalse(result['complete'])
            self.assertIn('登录项', result['message'])
            self.assertTrue(self.host.exists() and folder.exists())
            self.assertFalse(list(self.trash.iterdir()))
            self.assertEqual(self.command.call_args_list[1].args[0][1:], ['--login-set', 'off'])
            self.command.reset_mock()

    def test_manual_login_item_and_unrecognized_auxiliary(self):
        self.install()
        art = self.root / 'Library/Caches/studio.scenepack.importer/me.scenepack'
        art.parent.mkdir(parents=True)
        art.write_bytes(b'mine')
        self.command.side_effect = [subprocess.CompletedProcess([], 0, stdout=b'enabled')]
        result = self.cli('uninstall','--yes')
        self.assertFalse(result['complete'])
        self.assertIn('登录项',result['message'])
        self.assertTrue(self.host.exists() and art.exists())
        self.command.side_effect = self.dispatch
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'], result)
        self.assertTrue(result['preserved'])
        self.assertTrue(art.exists())

    def test_conflict_respects_dependencies_but_reverts_others(self):
        old = self.transaction(3, 'finder','terminal')
        new = self.transaction(6, 'finder')
        self.adapters['finder'].undo.return_value = '已跳过访达，组件已改变'
        report = self.cli('uninstall','--yes')
        self.assertFalse(report['complete'])
        self.assertEqual(report['pending'], 2)
        self.assertTrue(old.exists() and new.exists())
        self.assertEqual(self.adapters['finder'].undo.call_args.args[1], new / 'finder')
        self.adapters['finder'].undo.assert_called_once()
        self.adapters['terminal'].undo.assert_called_once()
        self.adapters['finder'].undo.return_value = 'ok'
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'], result)
        self.assertEqual(self.events, [new.name, old.name])
        self.adapters['terminal'].undo.assert_called_once()

    def test_legacy_skipped_profile_rechecked_and_partial_cli_exit(self):
        folder = self.transaction(5, dict(key='terminal', undone=True, undoNote='保留已编辑的终端项目。'))
        self.adapters['terminal'].undo.return_value = '保留已编辑的终端项目。'
        stream = io.TextIOWrapper(io.BytesIO())
        with patch.object(sys, 'argv', ['pack.py','uninstall','--yes']), patch.object(sys,'stdout', stream), \
             patch.object(os, 'umask'), patch.object(sys,'path', list(sys.path)), self.assertRaises(SystemExit) as err:
            runpy.run_path(pack.__file__, run_name='__main__')
        self.assertEqual(err.exception.code, 2)
        result = archive.parse(stream.buffer.getvalue())
        self.assertFalse(result['complete'])
        self.assertNotIn('error', result)
        self.assertTrue(folder.exists())
        self.adapters['terminal'].undo.return_value = 'ok'
        self.assertTrue(self.cli('uninstall','--yes')['complete'])
        self.assertFalse(folder.exists())

    def test_user_edits_and_links(self):
        self.install()
        folder = self.transaction(1, 'desktop')
        path = self.targets['skill'] / 'draft.txt'
        path.write_bytes(b'mine')
        self.assertFalse(self.cli('uninstall','--dry-run')['complete'])
        self.assertFalse(self.cli('uninstall','--yes')['complete'])
        self.assertTrue(path.exists())
        self.assertFalse(self.events)
        other = folder / 'desktop/other'
        other.write_text('mine')
        self.assertFalse(self.cli('uninstall','--yes','--themes-only')['complete'])
        other.unlink()
        link = folder / 'desktop/Custom.blockskin'
        link.symlink_to(path)
        self.assertFalse(self.cli('uninstall','--yes','--themes-only')['complete'])
        link.unlink()
        os.link(path, link)
        self.assertFalse(self.cli('uninstall','--yes','--themes-only')['complete'])
        self.assertFalse(self.events)
        self.adapters['desktop'].undo.assert_not_called()

    def test_malformed_or_relocated_receipt(self):
        self.install()
        tx = self.transaction(9, 'terminal')
        engine.save(tx / 'receipt.json', dict(name='broken', state='partial', steps=[{'key':'../../other'}]))
        self.assertFalse(self.cli('uninstall','--yes')['complete'])
        self.assertTrue(tx.exists())
        engine.save(engine.STATE / 'installation.json', dict(version=1, items={'/unknown':'0' * 64}))
        with self.assertRaises(ValueError):
            uninstall.installed()
        self.assertFalse(self.events)

    def test_authorization_only_for_legacy_lock(self):
        folder = self.transaction(2, 'lock')
        self.assertTrue(self.cli('uninstall','--dry-run')['admin'])
        self.assertFalse(self.cli('uninstall','--yes')['complete'])
        self.adapters['lock'].undo.assert_not_called()
        engine.save(folder / 'receipt.json', dict(name='saver', state='installed',
                    steps=[dict(key='lock',adapter='saver')]))
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'] and result['saver'] and not result['admin'], result)
        engine.saver.undo.assert_called_once()

    def test_real_export_under_temporary_home_and_manual_browser_boundary(self):
        self.adapters['chrome'] = engine.chrome
        path = self.root / 'browser.png'
        path.write_bytes(png((55,66,77)))
        bundle = self.root / 'browser.scenepack'
        self.cli('create',bundle,'--id','browser','--name','Browser','--chrome',path)
        info = self.cli('apply',bundle,'--only','chrome')
        exported = Path(info['folders'][0])
        js = exported / 'newtab/tab.js'
        initial = js.read_bytes()
        js.write_bytes(initial + b'changed')
        result = self.cli('uninstall','--yes')
        self.assertFalse(result['complete'])
        self.assertTrue(js.exists())
        js.write_bytes(initial)
        result = self.cli('uninstall','--yes')
        self.assertTrue(result['complete'] and result['chrome'], result)
        self.assertIn('手动移除',result['message'])
        self.assertFalse(exported.exists())
        self.assertTrue(bundle.exists() and path.exists())
        self.command.assert_not_called()


if __name__ == '__main__':
    unittest.main()
