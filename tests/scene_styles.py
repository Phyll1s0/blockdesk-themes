"""End-to-end portable theme and application color tests with a private home."""
from contextlib import ExitStack
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from scene_pack import pack,engine,archive,png
from adapters import appfiles,apps,editor_colors
import palette,library,lifecycle,uninstall

class Styles(unittest.TestCase):
    def setUp(self):
        ctx=ExitStack()
        self.addCleanup(ctx.close)
        home=Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.home=home
        ctx.enter_context(patch.dict(os.environ,HOME=str(home)))
        ctx.enter_context(patch.object(tempfile,'tempdir',str(home)))
        state=home/'data'/'Packs'
        ctx.enter_context(patch.multiple(engine,STATE=state,HISTORY=state/'transactions'))
        ctx.enter_context(patch.object(library,'_cover',return_value=None))
        ctx.enter_context(patch('subprocess.Popen',side_effect=AssertionError('no applications')))
        ctx.enter_context(patch('os.kill',side_effect=AssertionError('no signals')))
        self.inventory=[dict(x,installed=True) for x in appfiles.inventory()]
        ctx.enter_context(patch.object(appfiles,'inventory',return_value=self.inventory))
        self.first=home/'First.scenepack'
        self.second=home/'Second.scenepack'
        self.cli('design',self.first,'--id','a','--name','深海','--accent','#146A92')
        self.cli('design',self.second,'--id','b','--name','雨林','--accent','#168956')
        self.all=list(appfiles.CATALOG)

    def cli(self,*args):
        with patch.object(sys,'argv',['pack.py',*map(str,args)]):
            return pack.run(pack.args())

    def apply(self,src,targets=None,look='dark'):
        return self.cli('apply',src,'--only','apps','--remember','--look',look,'--targets',*(targets or self.all))

    def file(self,key,index=0):
        return self.home/appfiles.files(key)[index]

    def test_unedited_share_retains_palette_bytes_and_library_identity(self):
        source=self.home/'compact.json'
        with zipfile.ZipFile(self.first) as z:
            data=json.loads(z.read('apps/palette.json'))
        source.write_text(json.dumps(data,separators=(',',':'))+'\n')
        authored=self.home/'authored.scenepack'
        self.cli('create',authored,'--id','harbor','--name','港口','--apps',source)
        first=self.cli('library','add',authored)
        for mode in ('full','clip'):
            out=self.home/(mode+'.scenepack')
            self.cli('share',authored,out,'--mode',mode)
            self.assertEqual(authored.read_bytes(),out.read_bytes())
            self.assertEqual(first['key'],self.cli('library','add',out)['key'])
        self.assertEqual(len(library.listing()['themes']),1)

    def test_palette_only_and_legacy_can_coexist(self):
        self.assertLess(self.first.stat().st_size,2200)
        m=self.cli('check',self.first)['manifest']
        self.assertEqual(m['format'],archive.FMT2)
        self.assertEqual(set(m['files']),{'apps/palette.json'})
        original=self.home/'first.png'
        original.write_bytes(png((129,200,212)))
        legacy=self.home/'Legacy.scenepack'
        self.cli('create',legacy,'--finder',original,'--terminal',original,'--id','mine','--name','海')
        before=legacy.read_bytes()
        self.assertTrue(self.cli('colors',legacy)['derived'])
        self.assertEqual(self.cli('check',legacy)['manifest']['format'],archive.FMT)
        out=self.home/'v2.scenepack'
        result=self.cli('upgrade',legacy,out)
        self.assertEqual(result['sharedImages'],1)
        self.assertEqual(before,legacy.read_bytes())
        plan=self.cli('plan',out,'--only','apps')
        self.assertEqual(plan['format'],'scene.pack/2')
        with zipfile.ZipFile(out) as z:
            self.assertIn('finder/window.png',z.namelist())
            self.assertNotIn('terminal/background.png',z.namelist())
        folder=self.home/'source'
        self.cli('unpack',out,folder)
        one,two=folder/archive.FILES['finder'],folder/archive.FILES['terminal']
        self.assertFalse(one.samefile(two))
        self.assertEqual(two.read_bytes(),original.read_bytes())
        rebuilt=self.home/'copy.scenepack'
        self.cli('build',folder,rebuilt)
        self.assertEqual(rebuilt.read_bytes(),out.read_bytes())
        two.write_bytes(png((51,52,53)))
        changed=self.home/'changed.scenepack'
        self.cli('build',folder,changed)
        self.assertNotIn('aliases',self.cli('check',changed)['manifest'])
        self.assertEqual(original.read_bytes(),one.read_bytes())
        self.assertFalse(self.cli('colors',out)['derived'])
        self.assertRaises(ValueError,self.cli,'share',legacy,self.home/'bad.scenepack','--expect','0'*64)
        self.assertRaises(FileExistsError,self.cli,'share',out,legacy)
        self.assertEqual(before,legacy.read_bytes())

    def test_compressed_desktop_and_size_choices(self):
        images=[self.home/(name+'.png') for name in ('dawn','night')]
        for n,file in enumerate(images):file.write_bytes(png((n,20,100)))
        zones=self.home/'zones.json'
        zones.write_bytes(archive.dump([dict(action='light',rect=[.4,.3,.1,.2])]))
        out=self.home/'all.scenepack'
        self.cli('design',out,'--id','studio','--name','日落','--accent','#73CABB','--art',images[0],
                 '--night',images[1],'--zones',zones,'--chrome',*images,'--finder',images[0],
                 '--finder-dark',images[1],'--terminal',images[1])
        with zipfile.ZipFile(out) as z:
            self.assertEqual(z.getinfo('desktop/scene.json').compress_type,zipfile.ZIP_DEFLATED)
            self.assertEqual(len(z.namelist()),5)
        m=self.cli('check',out)['manifest']
        self.assertEqual(len(m['aliases']),3)
        self.assertEqual(m['license'],'local-only')
        colors=self.home/'only.scenepack'
        self.cli('share',out,colors,'--mode','colors')
        self.assertEqual(self.cli('colors',out)['colors'],self.cli('colors',colors)['colors'])
        self.assertLess(colors.stat().st_size,out.stat().st_size)
        self.assertEqual(self.cli('check',colors)['manifest']['license'],'local-only')
        self.assertFalse(engine.STATE.exists())

    def test_share_combines_edits_only_for_matching_art(self):
        image=self.home/'art.png'
        image.write_bytes(png((1,2,3)))
        positions=self.home/'zones.json'
        positions.write_bytes(archive.dump([dict(action='light',rect=[.46,.52,.2,.1])]))
        original=self.home/'Day.scenepack'
        self.cli('design',original,'--id','day','--name','月亮','--accent','#397AAC',
                 '--art',image,'--zones',positions,'--chrome',image,'--terminal',image)
        before=original.read_bytes()
        with zipfile.ZipFile(original) as z:
            desktop=json.loads(z.read('desktop/scene.json'))
        edits=self.home/'edited.blockskin'
        desktop['hotspots'][0]['rect'][0]=.51
        desktop['material']='tape'
        edits.write_bytes(archive.dump(desktop))
        palette_file=self.home/'scheme.json'
        colors=self.cli('colors',self.second)['colors']
        colors['overrides']={'terminal':{'dark':{'accent':'#FFBE71'}}}
        palette_file.write_bytes(archive.dump(colors))
        final=self.home/'Merged.scenepack'
        self.cli('share',original,final,'--palette',palette_file,'--desktop-edits',edits,'--sync-colors')
        with zipfile.ZipFile(final) as z:
            combined=json.loads(z.read('desktop/scene.json'))
            self.assertEqual(combined['material'],'tape')
            self.assertEqual(combined['hotspots'],desktop['hotspots'])
            self.assertEqual(combined['palette'],colors['dark'])
            self.assertNotIn(bytes(self.home),z.read('desktop/scene.json'))
        c=self.cli('check',final)['manifest']['components']
        self.assertEqual(c['chrome']['palette'],colors['dark'])
        self.assertEqual(c['terminal']['cursor'],'#FFBE71')
        blocked=self.home/'blocked.scenepack'
        for change in [dict(name='另一套'),dict(localLight=False),dict(png='bad')]:
            edits.write_bytes(archive.dump(dict(desktop,**change)))
            self.assertRaises(ValueError,self.cli,'share',original,blocked,'--desktop-edits',edits)
            self.assertFalse(blocked.exists())
        self.assertRaises(ValueError,self.cli,'share',original,blocked,'--mode','colors','--sync-colors')
        self.assertEqual(original.read_bytes(),before)

    def test_reject_unchecked_refs_and_script_fields(self):
        m=self.cli('check',self.first)['manifest']
        for key,value in [('apps/palette.json','../file'),('chrome/1.png','chrome/1.png'),
                          ('desktop/scene.json','finder/window.png'),('finder/window.png','apps/palette.json')]:
            self.assertRaises(ValueError,archive.inventory,dict(m,aliases={key:value}))
        self.assertRaises(ValueError,archive.inventory,dict(m,format=archive.FMT))
        m=dict(m,components=dict(finder={},terminal={}))
        self.assertRaises(ValueError,archive.inventory,m)
        m['components']['apps']={}
        self.assertRaises(ValueError,archive.inventory,dict(m,aliases={
            'finder/window.png':'terminal/background.png','terminal/background.png':'finder/window.png'}))
        self.assertRaises(ValueError,archive.inventory,dict(m,components=dict(apps={'targets':['vscode']})))
        data=palette.seeded('#133878')
        for change in [dict(url='https://invalid'),dict(css='body{}'),dict(install=['code']),
                       dict(overrides={'editor':{'dark':{'ink':'url(A)'}}}),
                       dict(overrides={'shell':{}}),dict(overrides={'reading':{'light':{'ink':'#F3F3F3'}}})]:
            self.assertRaises(ValueError,palette.validate,{**data,**change})
        self.assertRaises(ValueError,palette.validate,dict(data,dark=data['light']))
        self.assertRaises(ValueError,palette.seeded,'#ABCDEF\n')

    def test_seed_and_manual_export_do_not_install(self):
        for c in ['#FFFFFF','#000000','#777777','#AFE551','#0000FF','#FF0000']:
            colors=palette.seeded(c)
            self.assertGreaterEqual(min(v for row in palette.audit(colors).values() for v in row.values()),4.5)
        out=self.home/'autumn.json'
        info=self.cli('palette','--accent','#1A7599','--signal','#E88140','--out',out)
        codes=self.cli('codes',out)
        for look in palette.LOOKS:
            self.assertRegex(codes[look]['slack'],r'^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6}){3}$')
            header,content=codes[look]['codex'].split(':',1)
            self.assertEqual(header,'codex-theme-v1')
            data=json.loads(content)
            self.assertEqual(data['variant'],look)
            self.assertEqual(data['theme']['ink'],info['colors'][look]['ink'])
        self.assertFalse(engine.STATE.exists())

    def test_explicit_targets_required_and_dry_run_read_only(self):
        self.assertRaises(ValueError,self.cli,'apply',self.first,'--only','apps')
        self.assertRaises(ValueError,self.cli,'apply',self.first,'--only','apps','--targets','/tmp/path')
        self.assertRaises(ValueError,self.apply,self.first,['vscode','vscode'])
        plan=self.cli('plan',self.first,'--only','apps','--targets','vscode','iterm','focus')
        self.assertEqual(len(plan['rows'][0]['paths']),3)
        self.assertFalse(engine.STATE.exists())
        self.assertFalse(self.file('vscode').exists())
        next(r for r in self.inventory if r['key']=='iterm')['installed']=False
        self.assertRaisesRegex(ValueError,'未找到',self.apply,self.first,['vscode','iterm'])
        self.assertFalse(self.file('vscode').exists())

    def test_jsonc_comments_preferences_and_external_edits_survive(self):
        original=b'\xef\xbb\xbf{ // note\r\n "editor.fontSize":15,"a":["//","x,}",],\r\n "workbench.colorCustomizations":{ /* protected */ "editor.background":"#001122", },\n}'
        path=self.file('vscode')
        path.parent.mkdir(parents=True)
        path.write_bytes(original)
        first=self.apply(self.first,['vscode'])
        self.assertEqual(path.read_bytes().count(b'editor.background'),1)
        self.assertIn(b'#001122',path.read_bytes())
        self.assertEqual(path.read_bytes().count(editor_colors.BEGIN.encode()),1)
        path.write_bytes(path.read_bytes().replace(b':15',b':21'))
        second=self.apply(self.second,['vscode'],'light')
        self.assertEqual(path.read_bytes().count(editor_colors.BEGIN.encode()),1)
        self.cli('undo',second['transaction'])
        self.assertIn(b':21',path.read_bytes())
        self.cli('undo',first['transaction'])
        self.assertEqual(path.read_bytes(),original.replace(b':15',b':21'))
        for p in engine.HISTORY.rglob('*.json'):
            self.assertNotIn(b'protected',p.read_bytes())
            self.assertNotIn(b'fontSize',p.read_bytes())

    def test_only_active_verified_profiles_follow_a_new_workspace(self):
        self.assertEqual(apps.managed(),([],None))
        self.apply(self.first,['vscode','iterm','typora'],'light')
        self.assertEqual(apps.managed(),(['vscode','iterm','typora'],'light'))
        self.file('iterm').unlink()
        self.assertEqual(apps.managed(),(['vscode','typora'],'light'))
        self.file('typora').write_text('personal changes')
        with self.assertRaisesRegex(ValueError,'手动修改'):apps.managed()
        self.assertEqual(self.file('typora').read_text(),'personal changes')
        self.assertFalse(self.file('iterm').exists())

    def test_reusable_all_apps_switch_off_then_undo(self):
        first=self.apply(self.first)
        saved=library.card(first['saved'])
        self.assertEqual(saved['targets'],self.all)
        paths=[self.home/p for key in self.all for p in appfiles.files(key)]
        originals=[p.read_bytes() for p in paths]
        self.assertEqual(self.apply(self.first)['changed'],[])
        self.assertEqual(self.cli('switch',first['saved'],'--dry-run')['rows'][0]['status'],'same')
        self.assertEqual(json.loads(self.file('iterm').read_bytes())['Profiles'][0]['Name'],'ScenePack Light')
        self.assertIn('prefers-color-scheme',self.file('common').read_text())
        self.assertIn('theme-dark',self.file('obsidian').read_text())
        self.assertEqual(len(json.loads(self.file('zed').read_bytes())['themes']),2)
        self.assertIn('color-scheme: light',self.file('typora').read_text())
        self.assertIn('background = #',self.file('ghostty').read_text())
        self.assertTrue(uninstall.run(True,True)['complete'])
        second=self.apply(self.second,self.all,'light')
        self.assertNotEqual(originals,[p.read_bytes() for p in paths])
        self.cli('switch',first['saved'])
        self.assertEqual(originals,[p.read_bytes() for p in paths])
        self.assertEqual(len(engine.history()),3)
        before=lifecycle.suspend(preview=True,limit={'apps'})
        self.assertEqual(before['checks'][0]['state'],'pending')
        self.assertEqual(originals,[p.read_bytes() for p in paths])
        partial=lifecycle.suspend(limit={'apps'},keep_apps=['vscode'])
        self.assertTrue(partial['complete'],partial)
        self.assertTrue(self.file('vscode').exists())
        self.assertFalse(self.file('iterm').exists())
        self.assertTrue(lifecycle.suspend(limit={'apps'})['complete'])
        self.assertTrue(all(not p.exists() for p in paths))
        self.assertEqual(lifecycle.suspend(limit={'apps'})['checks'][0]['state'],'clear')
        self.assertEqual(len(library.listing()['themes']),2)
        for row in engine.history():self.cli('undo',row['id'])
        self.assertTrue(all(not p.exists() for p in paths))
        self.assertEqual(engine.history(),[])
        self.assertEqual(set(self.cli('switch',second['saved'])['targets']),set(self.all))
        self.assertEqual(library.card(second['saved'])['look'],'light')

    def test_foreign_targets_and_malformed_editor_files_block_changes(self):
        target=self.file('vscode')
        target.parent.mkdir(parents=True)
        for bad in [b'{"bad"',b'{//comment',b'{"x":1,"x":2}',b'{"workbench.colorCustomizations":false}',b'{ /* ScenePack colors v1 */ }']:
            target.write_bytes(bad)
            self.assertRaises(ValueError,self.apply,self.first,['vscode'])
            self.assertEqual(target.read_bytes(),bad)
        target.unlink()
        target.symlink_to(self.first)
        self.assertRaises(ValueError,self.apply,self.first,['vscode'])
        target.unlink()
        target.parent.rmdir()
        target.parent.symlink_to(self.home)
        self.assertRaises(ValueError,self.apply,self.first,['vscode'])
        self.assertFalse((self.home/'settings.json').exists())
        path=self.file('iterm')
        path.parent.mkdir(parents=True)
        path.write_text('mine')
        self.assertRaises(ValueError,self.apply,self.first,['iterm'])
        self.assertEqual(path.read_text(),'mine')

    def test_manually_edited_block_and_app_file_report_conflicts(self):
        self.apply(self.first,['vscode','iterm','common'])
        path=self.file('iterm')
        path.write_text('keep this')
        code=self.file('vscode')
        edited=code.read_bytes().replace(b'editor.foreground',b'editor.other')
        code.write_bytes(edited)
        self.assertRaises(ValueError,self.apply,self.second,['vscode','common'])
        report=lifecycle.suspend(limit={'apps'})
        self.assertFalse(report['complete'])
        self.assertIn('VS Code',report['message'])
        self.assertIn('iTerm2',report['message'])
        self.assertFalse(self.file('common').exists())
        self.assertEqual(code.read_bytes(),edited)
        self.assertEqual(path.read_text(),'keep this')
        self.assertEqual(len(engine.history()),1)

    def test_mid_apply_failure_rolls_back_before_backup_cleanup(self):
        original=apps._commit
        def flaky(path,before,after):
            if path==self.file('common') and after is not None:raise OSError('disk unavailable')
            return original(path,before,after)
        with patch.object(apps,'_commit',side_effect=flaky):
            self.assertRaisesRegex(ValueError,'已撤销',self.apply,self.first,['vscode','common'])
        self.assertFalse(self.file('vscode').exists())
        self.assertFalse(engine.history())
        self.assertEqual(library.listing()['themes'][0]['selected'],[])
        self.assertTrue(uninstall.run(True,True)['complete'])
