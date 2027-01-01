"""Theme shelf, repeatable switches and off. Never touches live desktop, settings or login items."""
import base64
from contextlib import ExitStack
import json
import os
from pathlib import Path
import plistlib
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

from scene_pack import archive,engine,pack,png,FixtureAdapter
import library, lifecycle,uninstall


class ShelfFixture(unittest.TestCase):
    def setUp(self):
        ctx=ExitStack()
        self.addCleanup(ctx.close)
        self.root=Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.state=self.root/'Support'/'Packs'
        ctx.enter_context(patch.dict(os.environ,HOME=str(self.root)))
        ctx.enter_context(patch.object(tempfile,'tempdir',str(self.root)))
        self.events=[]
        self.adapters={key:FixtureAdapter(key,self.events) for key in archive.NAMES}
        ctx.enter_context(patch.multiple(engine,STATE=self.state,HISTORY=self.state/'transactions',MODULES=self.adapters))
        ctx.enter_context(patch.object(library,'_cover',self.cover))
        ctx.enter_context(patch('subprocess.Popen',side_effect=AssertionError('live settings forbidden')))
        ctx.enter_context(patch('os.kill',side_effect=AssertionError('no native signals')))
        self.a=self.create('a',1)
        self.b=self.create('b',2)
        self.c=self.create('c',3,False)

    @staticmethod
    def cover(m,unpacked,dest):
        dest.write_bytes((unpacked/archive.FILES['finder']).read_bytes())
        return archive.digest(dest)

    def cli(self,*parts):
        with patch.object(sys,'argv',['pack.py',*map(str,parts)]):
            return pack.run(pack.args())

    def create(self,name,n,terminal=True):
        art=self.root/(name+'.png')
        art.write_bytes(png((30,40,n)))
        # Same ID, same title and same version. Only the content differs.
        result=self.root/(name+'.scenepack')
        self.cli('create',result,'--id','sun','--name','同名桌面','--finder',art,
                 '--desktop',Path(__file__).resolve().parents[1]/'examples/orbit.blockskin',
                 *(['--terminal',art] if terminal else []))
        return result

    def store(self,src):
        return self.cli('library','add',src)['key']

    def activate(self,src,*keys):
        return self.cli('apply',src,'--remember','--only',*keys)['saved']

    def test_reviewed_pack_scope_has_no_implicit_resets(self):
        a=self.cli('plan',self.a)
        self.assertTrue(a['worldID'])
        self.events.clear()
        args=['apply',self.a,'--remember','--as-pack','--only','desktop','finder','terminal']
        with self.assertRaises(ValueError):self.cli(*args)
        with self.assertRaises(ValueError):self.cli(*args,'--expect','d'*64)
        with self.assertRaises(ValueError):self.cli(*args,'--expect',a['digest'],'--native-lock')
        self.assertFalse(self.events)
        first=self.cli(*args,'--expect',a['digest'])
        card=library.card(first['saved'])
        self.assertTrue(first['asPack'] and card['asPack'])
        self.assertEqual(a['worldID'],first['worldID'])
        self.assertFalse(card['workspace'] or card['replace'] or card['native'])
        before={k:v.value for k,v in self.adapters.items()}
        self.assertEqual(self.cli('switch',card['key'])['changed'],[])
        b=self.cli('plan',self.c)
        self.cli('apply',self.c,'--remember','--as-pack','--expect',b['digest'],'--only','desktop','finder')
        self.assertEqual(before['terminal'],self.adapters['terminal'].value)
        self.assertNotEqual(before['finder'],self.adapters['finder'].value)
        self.assertTrue(self.cli('switch',card['key'],'--dry-run')['asPack'])
        self.cli('switch',card['key'],'--revision',card['updated'])
        self.assertEqual(before,{k:v.value for k,v in self.adapters.items()})
        self.assertEqual(card,library.card(card['key']))

    def test_pack_scope_is_limited_to_reviewed_user_effects(self):
        self.assertTrue(engine.pack_selection(['desktop','entry'],False))
        self.assertTrue(engine.pack_selection(['desktop','lock','entry'],True))
        for selection,native in [(['desktop','items'],False),(['desktop','chrome'],False),
                                (['desktop','lock'],False),(['desktop'],True),(['entry'],False)]:
            self.assertFalse(engine.pack_selection(selection,native))
        key=self.activate(self.a,'desktop','terminal')
        for extra in [dict(workspace=True),dict(replace=True),dict(native=True),dict(asPack=1)]:
            path=library.path(key)/library.META
            data=uninstall._read(path)
            altered=dict(data,asPack=True)
            altered.update(extra)
            engine.save(path,altered)
            with self.assertRaises(ValueError):library.card(key)
            engine.save(path,data)

    def test_workspace_import_switch_and_idempotent_reapply(self):
        a=self.cli('wear',self.a,'--dry-run')
        self.assertEqual(a['selected'],['desktop','finder','terminal'])
        self.assertTrue(a['workspace'])
        self.assertEqual(a['targets'],[])
        self.assertFalse(self.state.exists())
        self.assertFalse(library.root().exists())
        first=self.cli('wear',self.a,'--expect',a['digest'])
        key=first['saved']
        self.assertTrue(library.card(key)['workspace'])
        self.assertFalse(library.card(key)['replace'])
        before={k:v.value for k,v in self.adapters.items()}
        second=self.cli('wear',self.b)
        self.assertTrue(second['complete'])
        self.assertNotEqual(before,{k:v.value for k,v in self.adapters.items()})
        card=library.card(key)
        dry=self.cli('switch',key,'--dry-run')
        self.assertTrue(dry['workspace'])
        self.assertEqual(dry['selected'],card['selected'])
        self.assertEqual({c['key'] for c in dry['restore']['checks']},{'apps'})
        self.cli('switch',key,'--revision',card['updated'])
        self.assertEqual({k:v.value for k,v in self.adapters.items()},before)
        self.assertEqual(library.card(key),card)
        self.assertEqual(len(engine.history()),3)
        self.assertEqual(self.cli('switch',key)['changed'],[])
        self.assertEqual(len(engine.history()),3)

    def test_import_sheet_checks_real_restores_and_detects_later_changes(self):
        # The new package omits Terminal. Nothing to remove on a fresh Mac.
        fresh=self.cli('plan',self.c)['preset']
        self.assertEqual(fresh['restoring'],[])
        self.assertFalse(self.state.exists())
        with patch.object(lifecycle,'_terminal',return_value=True) as pause:
            self.assertEqual(self.cli('plan',self.c)['preset']['restoring'],['terminal'])
            with self.assertRaisesRegex(ValueError,'旧效果有变化'):
                self.cli('apply',self.c,'--workspace','--follow-managed','--remember',
                         '--only',*fresh['selected'])
            self.assertTrue(all(call.args[0] is True for call in pause.call_args_list))
            self.assertFalse(any(op=='apply' for op,_ in self.events))
            self.assertFalse(library.root().exists())
        # An explicitly confirmed change still supports this omission.
        ok=self.cli('apply',self.c,'--workspace','--remember','--only',*fresh['selected'])
        self.assertTrue(ok['complete'])

    def test_workspace_cleanup_only_after_successful_preflight(self):
        self.cli('wear',self.a)
        self.events.clear()
        with patch.object(lifecycle,'_terminal',side_effect=ValueError('manual change')):
            with self.assertRaisesRegex(ValueError,'manual change'):
                self.cli('wear',self.c)
            self.assertFalse(any(op=='apply' for op,_ in self.events))
        self.assertEqual(len(library.listing()['themes']),1)
        with patch.object(lifecycle,'_terminal',return_value=True) as stop:
            result=self.cli('wear',self.c)
            self.assertEqual([call.args[0] for call in stop.call_args_list],[True,False])
            self.assertEqual(result['cleared'],['终端配置'])
        self.assertTrue(result['complete'])

    def test_workspace_block_cross_scope_and_tampered_card(self):
        for args in [('--only','finder'),('--only','desktop','--native-lock')]:
            with self.assertRaisesRegex(ValueError,'联动'):
                self.cli('apply',self.a,'--workspace',*args)
        key=self.cli('wear',self.a)['saved']
        meta=library.path(key)/library.META
        original=uninstall._read(meta)
        for fields in [dict(workspace='true'),dict(replace=True),dict(native=True),dict(selected=['finder'])]:
            engine.save(meta,dict(original,**fields))
            with self.assertRaises(ValueError):
                self.cli('switch',key)
        engine.save(meta,original)
        self.assertFalse(library.listing()['skipped'])

    def test_workspace_changed_while_switching_preserves_old_state(self):
        first=self.cli('wear',self.a)
        before={k:v.value for k,v in self.adapters.items()}
        self.adapters['terminal'].fail=True
        with self.assertRaisesRegex(ValueError,'已撤销'):
            self.cli('wear',self.b)
        self.assertEqual({k:v.value for k,v in self.adapters.items()},before)
        self.assertEqual(library.card(first['saved'])['selected'],['desktop','finder','terminal'])
        self.assertEqual(len(engine.history()),1)

    def test_preview_and_shelf_are_separate(self):
        plan=self.cli('plan',self.a)
        self.assertFalse(library.root().exists())
        self.assertEqual(self.cli('library','list')['themes'],[])
        self.assertFalse(self.state.exists())
        self.events.clear()
        key=self.store(self.a)
        self.assertEqual(plan['digest'],key)
        self.assertEqual(key,self.store(self.a))
        self.assertNotEqual(key,self.store(self.b))
        self.assertEqual(len(library.listing()['themes']),2)
        self.assertEqual(engine.history(),[])
        self.assertFalse(self.events)
        self.assertRaisesRegex(ValueError,'选择',self.cli,'switch',key)
        self.assertFalse(self.events)

    def test_palette_shelf_caches_only_bounded_swatch_values(self):
        dest=self.root/'palette.scenepack'
        self.cli('design',dest,'--id','sun','--name','暮色','--accent','#318E9C')
        with patch.object(library,'_cover',return_value=None):
            key=self.store(dest)
        card=library.card(key)
        self.assertEqual(len(card['swatches']),5)
        self.assertEqual(card['components'],['apps'])
        self.assertFalse(card['hasCover'])
        meta=library.path(key)/library.META
        record=json.loads(meta.read_bytes())
        record['swatches'][0]='not-a-color'
        engine.save(meta,record)
        self.assertEqual(library.listing(),dict(skipped=1,themes=[]))

    def test_verified_copy_and_choice_outlive_source(self):
        first=self.activate(self.a,'finder','terminal')
        second=self.activate(self.b,'finder')
        before=(library.path(first)/library.PACK).read_bytes()
        self.a.unlink()
        self.b.unlink()
        self.events.clear()
        dry=self.cli('switch',first,'--dry-run')
        self.assertEqual(dry['selected'],['finder','terminal'])
        self.assertEqual(self.events,[('plan','finder'),('plan','terminal')])
        self.events.clear()
        self.assertEqual(self.cli('switch',first)['changed'],['finder'])
        self.assertEqual(self.cli('switch',first)['changed'],[])
        self.assertEqual(len(engine.history()),3)
        self.assertEqual(self.cli('switch',second)['changed'],['finder'])
        self.assertNotIn(('apply','terminal'),self.events)
        self.assertEqual((library.path(first)/library.PACK).read_bytes(),before)
        self.assertEqual(library.listing()['themes'][0]['key'],second)

    def test_changed_revision_cannot_escalate_selection(self):
        key=self.activate(self.a,'finder')
        old=library.card(key)
        self.activate(self.a,'finder','terminal')
        self.events.clear()
        with self.assertRaisesRegex(ValueError,'刷新'):
            self.cli('switch',key,'--revision',old['updated'])
        self.assertFalse(self.events)
        self.assertEqual(library.card(key)['selected'],['finder','terminal'])

    def test_changing_pack_after_preview_rejected_before_copy(self):
        first=self.cli('plan',self.a)
        self.a.write_bytes(self.b.read_bytes())
        self.assertRaises(ValueError,self.cli,'library','add',self.a,'--expect',first['digest'])
        self.assertRaises(ValueError,self.cli,'apply',self.a,'--expect',first['digest'],'--remember','--only','finder')
        self.assertFalse(library.root().exists())

    def test_failed_switch_does_not_turn_off_existing_or_replace_selection(self):
        key=self.activate(self.b,'finder','terminal')
        self.activate(self.a,'finder','terminal')
        before={k:v.value for k,v in self.adapters.items()}
        self.adapters['terminal'].fail=True
        with patch.object(lifecycle,'suspend',side_effect=AssertionError('stopped old theme')):
            with self.assertRaisesRegex(ValueError,'已撤销'):
                self.cli('apply',self.b,'--remember','--replace','--only','desktop','finder','terminal')
        self.assertEqual({k:v.value for k,v in self.adapters.items()},before)
        self.assertEqual(library.card(key)['selected'],['finder','terminal'])
        self.assertFalse(library.card(key)['replace'])
        self.assertEqual(len(engine.history()),2)

    def test_whole_switch_stops_only_omitted_effects_after_commit(self):
        self.activate(self.a,'desktop','finder','terminal')
        self.events.clear()
        calls=[]
        def clear(limit):
            self.assertEqual(limit,{'terminal','lock'})
            self.assertEqual(self.events[-1],('apply','finder'))
            calls.append(limit)
            return dict(checks=[dict(name='终端配置',state='changed')],problems=[])
        with patch.object(lifecycle,'suspend',side_effect=clear):
            out=self.cli('apply',self.c,'--remember','--replace','--only','desktop','finder')
        self.assertTrue(out['complete'])
        self.assertEqual(out['cleared'],['终端配置'])
        self.assertTrue(library.card(out['saved'])['replace'])
        self.assertEqual(len(calls),1)
        with self.assertRaisesRegex(ValueError,'桌面'):
            self.cli('apply',self.c,'--replace','--only','finder')

    def test_changed_copy_cannot_trigger_other_assets(self):
        key=self.activate(self.a,'finder')
        stored=library.path(key)/library.PACK
        self.events.clear()
        saved=stored.read_bytes()
        stored.write_bytes(self.b.read_bytes())
        self.assertRaises(ValueError,self.cli,'switch',key)
        self.assertRaises(ValueError,self.store,self.a)
        self.assertFalse(self.events)
        stored.write_bytes(saved)
        stored.unlink()
        stored.symlink_to(self.a)
        self.assertEqual(library.listing()['skipped'],1)
        self.assertRaises(ValueError,self.cli,'switch',key)
        self.assertRaises(ValueError,self.cli,'library','remove',key,'--yes')
        self.assertRaises(ValueError,self.cli,'switch','../../outside')
        self.assertTrue(self.a.is_file())

    def test_remove_only_intact_library_copy(self):
        key=self.activate(self.a,'finder')
        current=engine.history()
        extra=library.path(key)/'user-files'
        extra.write_text('keep')
        with patch.object(uninstall,'_trash',side_effect=lambda p:p.rename(self.root/'recycled')) as trash:
            self.assertRaises(ValueError,self.cli,'library','remove',key,'--yes')
            trash.assert_not_called()
            extra.unlink()
            self.cli('library','remove',key,'--yes')
            trash.assert_called_once()
        self.assertTrue(self.a.is_file())
        self.assertEqual(current,engine.history())
        self.assertEqual(library.listing()['themes'],[])

    def test_untrusted_parent_is_never_followed(self):
        self.state.parent.mkdir(parents=True)
        target=self.root/'unrelated'
        target.mkdir()
        library.root().symlink_to(target)
        self.assertRaises(ValueError,self.store,self.a)
        self.assertRaises(ValueError,library.listing)
        self.assertFalse(list(target.iterdir()))


class Pause(unittest.TestCase):
    def setUp(self):
        ctx=ExitStack()
        self.addCleanup(ctx.close)
        self.root=Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.state=self.root/'Packs'
        ctx.enter_context(patch.multiple(engine,STATE=self.state,HISTORY=self.state/'transactions'))
        ctx.enter_context(patch('subprocess.Popen',side_effect=AssertionError('no real apps')))
        ctx.enter_context(patch('os.kill',side_effect=AssertionError('no real processes')))
        self.calls=[]
        self.host='running'
        self.login='enabled'
        self.gate='on'
        self.finder=True
        self.inventory="both"
        self.wall=False
        def host(*a):
            self.calls.append(a[0])
            if a[0]=='--host-state':return self.host
            if a==('--quit-and-restore',):
                self.host='stopped'
                return self.host
            if a==('--login-state',):return self.login
            if a==('--login-set','off'):
                self.login='notRegistered'
                return self.login
            if a==('--inventory-arrival',):return self.inventory
            if a==('--inventory-arrival','off'):
                self.inventory='off'
                return self.inventory
            if a==('--gate-state',):return self.gate
            if a==('--gate-off',):
                self.gate='off'
                return self.gate
            raise AssertionError(a)
        def stop(exe):
            self.finder=False
        ctx.enter_context(patch.object(lifecycle.desktop,'host_version',return_value=(0,18,0)))
        ctx.enter_context(patch.object(lifecycle.desktop,'call',side_effect=host))
        ctx.enter_context(patch.object(lifecycle.finder,'_live',side_effect=lambda:dict(running=self.finder)))
        self.guard=ctx.enter_context(patch.object(lifecycle.finder,'_managed'))
        ctx.enter_context(patch.object(lifecycle.finder,'_stop',side_effect=stop))
        ctx.enter_context(patch.object(lifecycle.aerial,'available',return_value=False))
        ctx.enter_context(patch.object(uninstall,'_trash',side_effect=AssertionError('off cannot trash')))
        self.term=ctx.enter_context(patch.object(lifecycle.terminal,'_run',return_value=dict(status='ok',changed=True)))

    def transaction(self,i,key='terminal'):
        folder=engine.HISTORY/('20261230-102030-%010d'%i)
        token='1'*35+str(i)
        sub=folder/key/key
        sub.mkdir(parents=True)
        engine.save(folder/'receipt.json',dict(name='demo',state='installed',created_ns=i,
                        steps=[dict(key=key,changed=True,receipt=dict(token=token))]))
        (sub/'Restore.plist').write_bytes(plistlib.dumps(dict(token=token)))
        return folder

    def test_terminal_reuses_only_existing_owned_artwork_entries(self):
        original=self.transaction(1)
        reused=self.transaction(2)
        unrelated=self.transaction(3)
        image=self.root/'theme.png'
        image.write_bytes(png((1,2,3)))
        for folder in (original,reused,unrelated):
            info=folder/'receipt.json'
            tx=json.loads(info.read_bytes())
            step=tx['steps'][0]
            step['artwork']=archive.digest(image) if folder!=unrelated else '0'*64
            step['receipt']['reused']=folder==reused
            engine.save(info,tx)
        pending=self.transaction(4)
        (pending/'receipt.json').write_text('incomplete transaction')
        lifecycle.terminal.apply(image,{},pending/'terminal')
        args=self.term.call_args.args
        self.assertEqual(args[0],'apply')
        self.assertEqual(args[5:],(str(pending/'terminal'),str(original/'terminal'),'1'*36))
        (original/'terminal/terminal/Restore.plist').write_bytes(plistlib.dumps(dict(token='invalid')))
        self.assertRaises(ValueError,lifecycle.terminal.apply,image,{},pending/'terminal')
        self.assertEqual(self.term.call_count,1)

    def test_pause_workspace_never_touches_authentication_or_saver(self):
        before=(self.login,self.gate,self.inventory)
        preview=lifecycle.off(True,workspace=True)
        self.assertEqual({row['key'] for row in preview['checks']},{'desktop','finder','terminal','apps'})
        self.assertTrue(preview['complete'])
        self.assertEqual((self.host,self.finder),('running',True))
        result=lifecycle.off(workspace=True)
        self.assertTrue(result['workspace'] and result['complete'])
        self.assertEqual((self.host,self.finder),('stopped',False))
        self.assertTrue(all(row['state']=='clear' for row in lifecycle.off(workspace=True)['checks']))
        self.assertEqual(before,(self.login,self.gate,self.inventory))
        self.assertNotIn('--login-set',self.calls)
        self.assertNotIn('--gate-off',self.calls)
        self.assertNotIn('--inventory-arrival',self.calls)

    def test_off_dry_run_and_repeat(self):
        result=lifecycle.off(True)
        self.assertTrue(result['complete'])
        self.assertEqual({row['key'] for row in result['checks'] if row['state']=='pending'},
                         {'login','gate','desktop','finder','inventory'})
        self.assertFalse(self.state.exists())
        self.assertEqual((self.host,self.login,self.gate,self.finder),('running','enabled','on',True))
        self.assertEqual(self.inventory,'both')
        result=lifecycle.off()
        self.assertTrue(result['complete'])
        self.assertEqual((self.host,self.login,self.gate,self.finder),('stopped','notRegistered','off',False))
        again=lifecycle.off()
        self.assertTrue(all(r['state']=='clear' for r in again['checks']))
        self.assertEqual(self.calls.count('--login-set'),1)
        self.assertEqual(self.calls.count('--gate-off'),1)
        self.assertEqual(self.inventory,'off')
        self.term.assert_not_called()

    def test_newest_first_unchanged_journals_and_report_chrome(self):
        first=self.transaction(1)
        last=self.transaction(2)
        self.transaction(3,'chrome')
        history=engine.history()
        result=lifecycle.off()
        self.assertTrue(result['complete'])
        self.assertTrue(result['chrome'])
        self.assertIn('Chrome',result['message'])
        self.assertEqual(engine.history(),history)
        self.assertEqual(self.term.call_args[0][0:4:2],('pause','1'*35+'2'))
        self.assertEqual(self.term.call_args[0][1::2],(str(last/'terminal'),str(first/'terminal')))

    def test_changed_helper_and_terminal_conflict_do_not_skip_other_effects(self):
        self.transaction(1)
        self.guard.side_effect=ValueError('unexpected finder helper')
        self.term.return_value=dict(status='attention',changed=False,detail='edited settings')
        result=lifecycle.off()
        self.assertFalse(result['complete'])
        self.assertTrue(self.finder)
        self.assertEqual((self.host,self.login,self.gate),('stopped','notRegistered','off'))
        self.assertEqual(len(result['problems']),2)

    def test_changed_terminal_receipt_cannot_write(self):
        path=self.transaction(1)/'terminal/terminal/Restore.plist'
        path.write_bytes(plistlib.dumps(dict(token='invalid')))
        result=lifecycle.off()
        self.assertFalse(result['complete'])
        self.term.assert_not_called()
        self.assertTrue(path.is_file())
        self.assertEqual(self.host,'stopped')
