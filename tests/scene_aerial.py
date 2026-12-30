"""Synthetic macOS 27 catalogs. Never signal the user's wallpaper processes."""
from contextlib import ExitStack
import json
import os
from pathlib import Path
import plistlib
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from scene_pack import engine, pack, archive
from adapters import aerial as wall
import uninstall

ORIGINAL_RELOAD=wall._reload


class NativeLock(unittest.TestCase):
    def setUp(self):
        ctx = ExitStack()
        self.addCleanup(ctx.close)
        self.root = Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        ctx.enter_context(patch.dict(os.environ, HOME=str(self.root)))
        base = self.root/'com.apple.wallpaper'
        self.base = base/'aerials'
        self.index = base/'Store/Index.plist'
        self.manifest = self.base/'manifest/entries.json'
        self.system = self.root/'system'
        self.state = self.root/'Packs'
        for p in (self.index.parent,self.manifest.parent,self.system,self.base/'videos',self.base/'thumbnails'):
            p.mkdir(parents=True)
        self.cat = dict(version=1,categories=[dict(id='landscape',preferredOrder=0)],
                        assets=[dict(id='apple',categories=['landscape'])])
        self.manifest.write_bytes(archive.dump(self.cat))
        self.catalog = self.system/'entries.json'
        self.catalog.write_bytes(archive.dump(dict(self.cat,version=3,
            assets=self.cat['assets']+[dict(id='additional',categories=['landscape'])])))
        self.original = dict(Choices=[dict(Provider='default',Configuration=b'',Files=[])])
        self.idle = dict(Choices=[dict(Provider='com.apple.wallpaper.choice.screen-saver',Files=[],
             Configuration=wall._plist({'module':{'relative':'file:///Test/Night.saver'}}))])
        self.set_choices()
        self.clip = self.root/'first.mov'
        self.clip.write_bytes(b'silent test only' * 3)
        self.second = self.root/'second.mov'
        self.second.write_bytes(b'second media' * 5)
        self.key = wall._identifier(archive.digest(self.clip))
        self.tags = {}
        for module,name,value in (
            (engine,'STATE',self.state), (engine,'HISTORY',self.state/'transactions'),
            (wall,'ROOT',base),(wall,'SYSTEM',self.system),(wall,'available',lambda:True),
            (wall,'_loaded',lambda i:True),(wall,'_fallback_labels',lambda doc:None),
            (wall.lock,'inspect_asset',self.inspect),(wall,'_tag',self.tag),
            (wall,'_source_url',lambda f:self.tags.get(f.name)),
            (wall.os,'kill',self.forbidden)):
            ctx.enter_context(patch.object(module,name,value))
        self.reload=ctx.enter_context(patch.object(wall,'_reload'))
        self.confirm=ctx.enter_context(patch.object(wall,'_confirm'))

    def forbidden(self,*unused):
        raise AssertionError('unexpected live system operation')

    def set_choices(self,linked=False):
        item = dict(Type='linked',Linked=dict(Content=self.original)) if linked else dict(
            Type='individual',Desktop=dict(Content=self.original),Idle=dict(Content=self.idle))
        self.index.write_bytes(wall._plist(dict(AllSpacesAndDisplays=item,SystemDefault=item,Spaces={},Displays={})))

    def inspect(self, movie, poster=None):
        if poster:poster.write_bytes(b'cover')
        return 'test video'

    def tag(self,path,url):
        self.tags[path.name]=url

    def cli(self,*arguments):
        with patch.object(sys,'argv',['pack.py',*map(str,arguments)]):
            return pack.run(pack.args())

    def add(self):
        return self.cli('wallpaper','add','--clip','First',self.clip)

    def view(self):
        return plistlib.loads(self.index.read_bytes())['AllSpacesAndDisplays']

    def test_plan_is_read_only_and_import_undo_no_privileges(self):
        target=self.root/engine.FILES['lock']
        target.parent.mkdir()
        target.write_bytes(self.clip.read_bytes())
        manifest=dict(name='example',id='test',files={engine.FILES['lock']:{'bytes':target.stat().st_size}},
                      components={'lock':{}},version='1')
        original=self.index.read_bytes()
        plan=engine.plan(manifest,self.root,['lock'],native=True)
        self.assertEqual(plan['rows'][0]['status'],'ready')
        self.assertTrue(plan['rows'][0]['nativeLock'])
        self.assertEqual(original,self.index.read_bytes())
        self.assertFalse(self.state.exists())
        self.reload.assert_not_called()
        item=engine.apply(manifest,self.root,['lock'],plan['digest'],native=True)
        info=engine.history()[0]
        self.assertTrue(info['nativeLock'])
        self.assertFalse(info['admin'])
        self.assertEqual(wall.status()['active'],self.key)
        self.assertEqual(wall.status()['idle'],'Night')
        self.assertEqual(self.view()['Idle']['Content'],self.idle)
        self.assertEqual([x['id'] for x in json.loads(self.manifest.read_bytes())['assets']],
                         ['apple','additional',self.key])
        self.confirm.assert_called_once_with(self.key)
        self.assertEqual(engine.apply(manifest,self.root,['lock'],native=True)['changed'],[])
        self.assertEqual(len(engine.history()),1)
        report=uninstall.run()
        self.assertTrue(report['complete'],report)
        self.assertFalse(report['admin'])
        self.assertTrue(report['aerial'])
        engine.undo(item['transaction'])
        self.assertEqual(self.view()['Desktop']['Content'],self.original)
        self.assertEqual(self.manifest.read_bytes(),archive.dump(self.cat))
        self.assertFalse(list((self.base/'videos').iterdir()))
        self.assertFalse(list((self.base/'thumbnails').iterdir()))
        report=uninstall.run()
        self.assertTrue(report['complete'],report)

    def test_reactivate_existing_uses_current_wallpaper_and_idle_as_baseline(self):
        self.add()
        self.cli('wallpaper','restore')
        self.original=dict(Choices=[dict(Provider='user picture',Configuration=b'new art',Files=[])])
        self.set_choices(linked=True)
        self.cli('wallpaper','select',self.key)
        self.assertEqual(len(engine.history()),2)
        latest=engine.HISTORY/engine.history()[0]['id']/'lock'/wall.JOURNAL
        self.assertEqual(json.loads(latest.read_bytes())['added'],[])
        self.cli('wallpaper','restore')
        self.assertEqual(self.view()['Linked']['Content'],self.original)
        self.assertEqual(len(wall.status()['items']),1)
        self.assertIsNone(wall.status()['active'])

    def test_user_changes_to_automatic_saver_survive_off(self):
        import lifecycle
        self.add()
        data=plistlib.loads(self.index.read_bytes())
        for scope in wall.SCOPES:
            group=data[scope]=data[scope].copy()
            group['Type']='linked'
            group['Linked']=group.pop('Desktop')
            group.pop('Idle')
        self.index.write_bytes(wall._plist(data))
        before=self.index.read_bytes()
        dry=lifecycle.suspend(preview=True,limit={'lock','saver'})
        self.assertEqual([row['state'] for row in dry['checks']],['pending','clear'])
        self.assertEqual(before,self.index.read_bytes())
        result=lifecycle.suspend(limit={'lock','saver'})
        self.assertTrue(result['complete'],result)
        self.assertEqual(self.view()['Linked']['Content'],self.original)
        self.assertNotIn('Idle',self.view())
        self.assertEqual(len(engine.history()),1)

    def test_restore_rejected_by_wallpaper_agent_preserves_video(self):
        self.add()
        raw=self.index.read_bytes()
        self.reload.side_effect=lambda:self.index.write_bytes(raw)
        with self.assertRaisesRegex(ValueError,'系统没有保留'):
            self.cli('wallpaper','restore')
        self.assertEqual(self.index.read_bytes(),raw)
        self.assertTrue(wall.movie(self.key).is_file())
        self.assertEqual(len(engine.history()),1)

    def test_restart_only_the_agent_and_recheck_pid(self):
        procs=[(13,str(wall.PLAYER)),(47,str(wall.AGENT))]
        with patch.object(wall,'_processes',return_value=procs),patch.object(wall.os,'kill') as signal,patch.object(wall.time,'sleep'):
            ORIGINAL_RELOAD()
            signal.assert_called_once_with(47,wall.signal.SIGTERM)
        with patch.object(wall,'_processes',side_effect=[procs,[]]),patch.object(wall.os,'kill') as signal:
            ORIGINAL_RELOAD()
            signal.assert_not_called()

    def test_automatic_only_for_recognised_screen_saver(self):
        import lifecycle
        from adapters import saver
        key='a'*64
        with patch.object(saver,'OUT',self.root/'Library'/'Screen Savers'),patch.object(saver,'_snapshot',return_value={'own':1}):
            self.idle['Choices'][0]['Configuration']=wall._plist({'module':{'relative':saver._target(key).as_uri()}})
            self.set_choices()
            initial=self.index.read_bytes()
            self.assertFalse(lifecycle._saver(False,[]))
            self.assertEqual(self.index.read_bytes(),initial)
            entries=[(None,dict(adapter='saver',receipt=dict(asset=key,files=dict(own=1))))]
            self.assertTrue(lifecycle._saver(True,entries))
            self.assertEqual(self.index.read_bytes(),initial)
            self.assertTrue(lifecycle._saver(False,entries))
            self.assertEqual(self.view()['Linked']['Content'],self.original)
            self.assertFalse(lifecycle._saver(False,entries))

    def test_single_group_switch_and_deactivate(self):
        self.set_choices(linked=True)
        item=self.cli('wallpaper','add','--clip','day',self.clip,'--clip','night',self.second,'--pick','2')
        data=self.cli('wallpaper','status')
        self.assertEqual([x['name'] for x in data['items']],['day','night'])
        self.assertEqual(data['active'],data['items'][1]['id'])
        self.assertEqual(data['idle'],'跟随系统墙纸')
        self.assertEqual(self.cli('wallpaper','select',self.key)['active'],self.key)
        self.assertIsNone(self.cli('wallpaper','restore')['active'])
        self.assertEqual(self.view()['Linked']['Content'],self.original)
        self.assertEqual(len(wall.status()['items']),2)
        engine.undo(item['transaction'])
        self.assertEqual(wall.status()['items'],[])

    def test_multi_theme_undo_and_later_wallpaper(self):
        one=self.add()
        two=self.cli('wallpaper','add','--clip','Second',self.second)
        engine.undo(two['transaction'])
        self.assertEqual(wall.status()['active'],self.key)
        self.index.write_bytes(wall._patch(self.index.read_bytes(),select='later-user-choice'))
        later=self.index.read_bytes()
        engine.undo(one['transaction'])
        self.assertEqual(self.index.read_bytes(),later)

    def test_failure_after_settings_write_rolls_everything_back(self):
        self.confirm.side_effect=ValueError('cannot verify playback')
        with self.assertRaisesRegex(ValueError,'cannot verify playback'):
            self.add()
        self.assertEqual(self.view()['Desktop']['Content'],self.original)
        self.assertEqual(self.view()['Idle']['Content'],self.idle)
        self.assertEqual(self.manifest.read_bytes(),archive.dump(self.cat))
        self.assertFalse(engine.history())
        self.assertFalse(list((self.base/'videos').iterdir()))

    def test_reject_unrelated_edits_and_unknown_selections(self):
        self.add()
        with self.assertRaises(ValueError):self.cli('wallpaper','select','../../test.mov')
        modified=json.loads(self.manifest.read_bytes())
        modified['userData']='changed later'
        self.manifest.write_bytes(archive.dump(modified))
        with self.assertRaisesRegex(ValueError,'目录已更新'):engine.undo(engine.history()[0]['id'])
        self.assertEqual(json.loads(self.manifest.read_bytes()),modified)
        self.assertTrue((self.base/wall._sources(self.key)[0]).exists())

    def test_never_copy_over_foreign_file_or_link(self):
        ours=self.base/wall._sources(self.key)[0]
        ours.symlink_to(self.second)
        with self.assertRaisesRegex(ValueError,'同名'):self.add()
        self.assertTrue(ours.is_symlink())
        self.assertEqual(self.manifest.read_bytes(),archive.dump(self.cat))
        self.reload.assert_not_called()

    def test_refuse_unsafe_store_or_newer_catalog(self):
        props=plistlib.loads(self.index.read_bytes())
        props['Spaces']={'workspace':{}}
        self.index.write_bytes(wall._plist(props))
        self.assertEqual(wall.plan(self.clip)['status'],'blocked')
        self.set_choices()
        self.manifest.write_bytes(archive.dump(dict(self.cat,version=43)))
        self.assertEqual(wall.plan(self.clip)['status'],'blocked')
        self.manifest.write_bytes(archive.dump(dict(self.cat,assets=[dict(id='independent')])))
        self.assertEqual(wall.plan(self.clip)['status'],'blocked')
        self.reload.assert_not_called()

    def test_user_replaced_movie_preserved(self):
        item=self.add()
        movie=self.base/wall._sources(self.key)[0]
        movie.write_bytes(b'mine')
        with self.assertRaisesRegex(ValueError,'素材已改动'):engine.undo(item['transaction'])
        self.assertEqual(movie.read_bytes(),b'mine')
        self.assertTrue(engine.history())

    def test_local_mp4_is_converted_before_use(self):
        mp4=self.clip.with_suffix('.mp4')
        mp4.write_bytes(b'my source file' * 4)
        def convert(src,target):
            self.assertEqual(src,mp4)
            target.write_bytes(self.clip.read_bytes())
        with patch.object(wall,'_transcode',side_effect=convert):
            self.cli('wallpaper','add','--clip','Sky',mp4)
        self.assertEqual(wall.status()['active'],self.key)
        self.assertEqual(mp4.read_bytes(),b'my source file' * 4)

    def test_preview_checks_the_exact_local_video_without_switching(self):
        result=self.add()
        self.assertEqual(result['selected'],self.key)
        original=self.index.read_bytes()
        self.reload.reset_mock()
        preview=self.cli('wallpaper','preview',self.key)
        self.assertEqual(Path(preview['movie']).read_bytes(),self.clip.read_bytes())
        with self.assertRaises(ValueError):self.cli('wallpaper','preview','../../other')
        Path(preview['movie']).write_bytes(b'edited by user')
        with self.assertRaises(ValueError):self.cli('wallpaper','preview',self.key)
        self.assertEqual(original,self.index.read_bytes())
        self.reload.assert_not_called()

    def test_restore_never_trusts_a_divergent_journal(self):
        result=self.add()
        folder=self.state/'transactions'/result['transaction']/'lock'
        meta=json.loads((folder/wall.JOURNAL).read_bytes())
        meta['selected']='other'
        (folder/wall.JOURNAL).write_bytes(archive.dump(meta))
        before=self.index.read_bytes()
        with self.assertRaisesRegex(ValueError,'不匹配'):self.cli('wallpaper','restore')
        self.assertEqual(before,self.index.read_bytes())

    def test_failure_before_journal_is_safe_even_if_store_is_missing(self):
        self.manifest.unlink()
        with self.assertRaisesRegex(ValueError,'请先打开'):self.add()
        self.assertFalse(engine.history())
        self.reload.assert_not_called()
        self.assertTrue(uninstall.run()['complete'])

    def test_conflict_preserves_a_newer_wallpaper_and_idle(self):
        self.add()
        manifest=self.manifest.read_bytes()
        changed=self.index.read_bytes()
        with self.assertRaisesRegex(ValueError,'操作期间有变化'):
            wall._replace(self.index,b'a stale copy',b'bogus')
        self.assertEqual(changed,self.index.read_bytes())
        self.assertEqual(manifest,self.manifest.read_bytes())

    def test_apply_three_clips_and_switch_failure_restores_previous(self):
        third=self.root/'third.mov'
        third.write_bytes(b'third video'*7)
        trips=['--clip','one',self.clip,'--clip','two',self.second,'--clip','three',third]
        item=self.cli('wallpaper','add',*trips,'--pick','3')
        self.assertEqual(wall.status()['active'],item['selected'])
        self.assertEqual(len(wall.status()['items']),3)
        self.confirm.side_effect=ValueError('did not load')
        with self.assertRaisesRegex(ValueError,'did not load'):self.cli('wallpaper','select',self.key)
        self.assertEqual(wall.status()['active'],item['selected'])
        self.assertEqual(self.view()['Idle']['Content'],self.idle)
        self.confirm.side_effect=None
        engine.undo(item['transaction'])
        self.assertEqual(wall.status()['items'],[])
        self.assertEqual(self.view()['Desktop']['Content'],self.original)

    def test_repeat_input_reuses_verified_movie_even_after_source_rename(self):
        source=self.clip.with_suffix('.mp4')
        source.write_bytes(b'an ordinary video'*12)
        def encode(file,output):
            output.write_bytes(self.clip.read_bytes()+os.urandom(8))
        with patch.object(wall,'_transcode',side_effect=encode) as convert:
            one=self.cli('wallpaper','add','--clip','one',source,'--clip','also one',source)
            renamed=source.with_name('other.mp4')
            source.rename(renamed)
            two=self.cli('wallpaper','add','--clip','two',renamed)
            self.assertEqual(convert.call_count,1)
            self.assertEqual(one['selected'],two['selected'])
            self.assertEqual(two['changed'],[])
            noop=engine.HISTORY/two['transaction']
            report=uninstall.run()
            self.assertTrue(report['complete'],report)
            self.assertEqual(report['pending'],1)
            self.assertEqual(len(engine.history()),1)
            stray=noop/'lock'/'user-document'
            stray.write_bytes(b'please keep')
            self.assertFalse(uninstall.run()['complete'])
            self.assertTrue(stray.exists())
            self.assertEqual(len(wall.status()['items']),1)
            self.assertNotIn(str(source), (engine.HISTORY/one['transaction']/'receipt.json').read_text())
            old=wall.movie(one['selected'])
            old.write_bytes(b'changed')
            with self.assertRaisesRegex(ValueError,'内容已变化'):
                self.cli('wallpaper','add','--clip','three',renamed)
            self.assertEqual(convert.call_count,1)

    def test_source_modified_during_conversion_is_not_installed(self):
        source=self.clip.with_suffix('.mp4')
        source.write_bytes(b'ordinary video'*7)
        def encode(file,output):
            file.write_bytes(b'changed while encoding')
            output.write_bytes(self.clip.read_bytes())
        with patch.object(wall,'_transcode',side_effect=encode),self.assertRaisesRegex(ValueError,'转码期间'):
            self.cli('wallpaper','add','--clip','first',source)
        self.reload.assert_not_called()
        self.assertFalse(wall.status()['items'])
