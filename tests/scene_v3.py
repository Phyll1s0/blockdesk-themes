"""ScenePack v3 integration. Every native probe uses a fresh, private home."""
from contextlib import ExitStack
import json
import os
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import uuid
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import zlib

from scene_pack import archive,engine,pack,png
import barart,itemschema,library,lifecycle,uninstall,videos
from adapters import appfiles,apps,bars,desktop,entry,google,items
from adapters.attributes import INFO,FORK,TAGS,change,read

BASE=Path(__file__).resolve().parents[1]
SEA=BASE/'demo/harbor'
CITY=BASE/'examples/fontaine'
MOVIES=BASE/'demo/art'
MAC=sys.platform=='darwin' and os.geteuid()!=0
HOST=os.getenv('BLOCKDESK_ENGINE')


class PrivateHome(unittest.TestCase):
    def setUp(self):
        self.context=ctx=ExitStack()
        self.addCleanup(ctx.close)
        self.home=home=Path(ctx.enter_context(tempfile.TemporaryDirectory())).resolve()
        (home/'Library/Preferences').mkdir(parents=True)
        ctx.enter_context(patch.dict(os.environ,HOME=str(home),CFFIXED_USER_HOME=str(home)))
        self.assertEqual(home,Path.home())
        ctx.enter_context(patch.object(tempfile,'tempdir',str(home)))
        state=home/'Library/Application Support/Blockdesk Workshop/Packs'
        ctx.enter_context(patch.multiple(engine,STATE=state,HISTORY=state/'transactions'))
        ctx.enter_context(patch.object(library,'_cover',return_value=None))
        self.parts=home/'素材'
        self.parts.mkdir()
        self.out=home/'A.scenepack'
        self.other=home/'B.scenepack'

    def cli(self,*args):
        with patch.object(sys,'argv',['pack.py',*map(str,args)]):
            return pack.run(pack.args())

    def manifest(self,path):
        return self.cli('check',path)['manifest']

    def journal(self,receipt):
        directory=engine.HISTORY/receipt['transaction']
        txn=uninstall._read_transaction(directory)
        uninstall._verify_contents(directory,txn)
        return directory,txn['steps'][0]


class Portable(PrivateHome):
    def test_icon_only_folder_creation_no_implicit_components(self):
        original=CITY/'items/icon-folder.png'
        shutil.copy(original,self.parts/'icon-pdf.png')
        self.cli('make',self.parts,self.out)
        data=self.manifest(self.out)
        self.assertEqual(data['components'],{'items':{'icons':['pdf']}})
        with zipfile.ZipFile(self.out) as f:
            self.assertEqual(json.loads(f.read('finder/items.json'))['rules'],{'pdf':{'icon':True}})
            self.assertEqual(f.read('finder/icon-pdf.png'),original.read_bytes())
            self.assertNotIn(bytes(self.parts),f.read('finder/items.json'))
        rules=self.parts/'items.json'
        rules.write_text(json.dumps(dict(format=itemschema.KIND,rules={'pdf':{'tag':'报告'}})))
        self.cli('make',self.parts,self.other)
        with zipfile.ZipFile(self.other) as f:
            self.assertEqual(json.loads(f.read('finder/items.json'))['rules'],{'pdf':{'icon':True,'tag':'报告'}})
        self.assertNotIn('icon',rules.read_text())
        rules.write_text(json.dumps(dict(format=itemschema.KIND,rules={'pdf':{'color':'#617287'}})))
        with self.assertRaisesRegex(ValueError,'冲突'):self.cli('make',self.parts,self.home/'bad.scenepack')
        rules.unlink()
        (self.parts/'icon-pdf.png').rename(self.parts/'icon-unknown.png')
        with self.assertRaisesRegex(ValueError,'图标名'):self.cli('make',self.parts,self.home/'bad.scenepack')
        (self.parts/'icon-pdf.png').symlink_to(original)
        (self.parts/'icon-unknown.png').unlink()
        with self.assertRaisesRegex(ValueError,'链接'):self.cli('make',self.parts,self.home/'bad.scenepack')

    def test_only_codex_bundle_id_matches(self):
        info=self.home/'ChatGPT.app/Contents/Info.plist'
        info.parent.mkdir(parents=True)
        for bundle in ('com.openai.chat','com.openai.codex'):
            info.write_bytes(plistlib.dumps(dict(CFBundleIdentifier=bundle)))
            self.assertEqual(appfiles._installed('codex','ChatGPT',[self.home]),bundle=='com.openai.codex')
        (self.home/'ChatGPT.app').rename(self.home/'Codex.app')
        self.assertTrue(appfiles._installed('codex','ChatGPT',[self.home]))

    def test_starter_and_unrelated_files(self):
        d=self.home/'new'
        self.cli('init',d)
        self.assertTrue((d/'bars.example.json').is_file())
        self.assertEqual(self.cli('make',d,self.out)['notes'],[])
        self.assertEqual(set(self.manifest(self.out)['components']),{'apps'})
        with self.assertRaises(ValueError):self.cli('init',d)
        (d/'palette.json').unlink()
        (d/'private.txt').write_text('not for sharing')
        shutil.copy(d/'items.example.json',d/'items.json')
        self.assertEqual(len(self.cli('make',d,self.other)['notes']),1)
        self.assertEqual(self.manifest(self.other)['components'],{'items':{}})
        with zipfile.ZipFile(self.other) as archive_:
            self.assertEqual(set(archive_.namelist()),{'manifest.json','finder/items.json'})

    def test_single_component_only(self):
        for asset,key in [('day','desktop'),('finder','finder'),('terminal','terminal'),('chrome','chrome')]:
            with self.subTest(asset=asset):
                image=self.parts/(asset+'.png')
                image.write_bytes(png((17,122,168)))
                target=self.home/(asset+'.scenepack')
                self.cli('make',self.parts,target)
                self.assertEqual(set(self.manifest(target)['components']),{key})
                image.unlink()

    def test_layer_only_no_paths_no_implicit_apps(self):
        src=CITY/'bars/bar-home.png'
        shutil.copy(src,self.parts/src.name)
        shutil.copy(src,self.parts/'bar-home-dark.png')
        self.cli('make',self.parts,self.out)
        m=self.manifest(self.out)
        self.assertEqual(m['format'],archive.FMT3)
        self.assertEqual(m['components'],{'bars':{'art':['home','home-dark']}})
        self.assertNotIn(str(self.home),str(m))
        self.cli('share',self.out,self.other,'--mode','full')
        with zipfile.ZipFile(self.other) as z:
            aliases=json.loads(z.read('manifest.json')).get('aliases',{})
            self.assertEqual(len(aliases),1)
            key='desktop/bar-home.png'
            self.assertEqual(z.read(aliases.get(key,key)),src.read_bytes())
            self.assertNotIn(b'transactions',z.read('desktop/bars.json'))
        self.assertEqual(m['components'],self.manifest(self.other)['components'])

    def test_per_application_art_is_a_data_key(self):
        keys=['app.org.example.writer','app.org.example.writer-dark','plate']
        for k in keys:shutil.copy(CITY/'bars/bar-codex.png',self.parts/('bar-'+k+'.png'))
        self.cli('make',self.parts,self.out)
        m=self.manifest(self.out)
        self.assertEqual(m['components'],{'bars':{'art':keys}})
        out=self.home/'export'
        self.cli('unpack',self.out,out)
        self.assertTrue(all((out/barart.rel(k)).is_file() for k in keys))
        for key in ['app.','app.one','app.foo..bar','app.com.me/app','app.com.Me',
                    'app.org.chat-dark-dark','app.-a.b','app.com.a\n','app.com.'+'a'*42]:
            self.assertFalse(barart.valid(key),key)
        with self.assertRaises(ValueError):barart.validate_slots(['app.com.chat'+str(i) for i in range(25)])
        (self.parts/'bars.json').write_text('{"iconScale":54}')
        with self.assertRaises(ValueError):self.cli('make',self.parts,self.other)

    def test_native_icons_preserve_pack_art_and_reject_unknown_policies(self):
        shutil.copy(CITY/'bars/bar-codex.png',self.parts/'bar-app.org.example.writer.png')
        spec=self.parts/'bars.json'
        spec.write_text('{"appIcons":"system"}')
        self.cli('make',self.parts,self.out)
        self.assertEqual(self.manifest(self.out)['components'],{'bars':{'art':['app.org.example.writer']}})
        out=self.home/'export'
        self.cli('unpack',self.out,out)
        self.assertEqual(json.loads((out/'desktop/bars.json').read_text())['appIcons'],'system')
        self.assertTrue((out/barart.rel('app.org.example.writer')).is_file())
        spec.write_text('{"appIcons":"unknown"}')
        with self.assertRaises(ValueError):self.cli('make',self.parts,self.other)
        spec.write_text('{"appIcons":"theme"}')
        self.cli('make',self.parts,self.other)

    def test_manifest_rejects_paths_duplicates_unknown_behaviour(self):
        for options in [{'bars':{'art':['home','home']}},{'bars':{'art':['../file']}},
                        {'items':{'icons':['.ssh']}},{'items':{'path':'/etc'}},
                        {'entry':{'events':['login'],'container':'mov'}},
                        {'entry':{'events':['unlock','beforePassword'],'container':'mp4'}},
                        {'lock':{'container':'mkv'}},{'bars':{'script':'touch'}}]:
            with self.subTest(options=options),self.assertRaises(ValueError):
                archive.inventory(dict(format=archive.FMT3,id='a',name='a',version='1.0.0',components=options))

    def test_broken_or_unknown_artwork_requires_correction(self):
        path=self.parts/'bar-home.png'
        for name in ['bar-incorrect.png','bar-dock.png']:
            bad=self.parts/name
            shutil.copy(CITY/'bars'/path.name,bad)
            with self.assertRaises(ValueError):self.cli('make',self.parts,self.out)
            bad.unlink()
        path.symlink_to(CITY/'bars'/path.name)
        with self.assertRaises(ValueError):self.cli('make',self.parts,self.out)
        path.unlink()
        template=png((2,3,4))
        for data in (b'bad zlib',zlib.compress(b'a'),zlib.compress(bytes(1100000)),
                     zlib.compress((b'\x07'+bytes(1920))*360)):
            body=b'IDAT'+data
            path.write_bytes(template[:33]+struct.pack('>I',len(data))+body+struct.pack('>I',zlib.crc32(body))+template[-12:])
            with self.assertRaisesRegex(ValueError,'像素数据'):self.cli('make',self.parts,self.out)
        self.assertFalse(self.out.exists())

    def test_items_recipe_gates_icons(self):
        source=self.parts/'items.json'
        for rule in [{'path':'~/Desktop'},{'tagColor':'red'},{'tag':'../file'},
                     {'icon':True,'color':'#999999'},{'icon':False},{'tagColor':'violet','tag':'A'},
                     {'icon':True},{'icon':'icon-folder.png'}]:
            source.write_bytes(archive.dump(dict(format=itemschema.KIND,rules={'folder':rule})))
            with self.subTest(rule=rule),self.assertRaises(ValueError):self.cli('make',self.parts,self.out)
        self.cli('make',CITY/'items',self.out)
        self.assertEqual(self.manifest(self.out)['components'],{'items':{'icons':['folder']}})
        self.assertEqual(self.cli('plan',self.out)['rows'][0]['status'],'manual')
        with self.assertRaises(ValueError):self.cli('apply',self.out,'--only','items')
        self.assertFalse(engine.history())

    def test_codex_companion_routes_only_committed_targets(self):
        import companion
        self.assertFalse(companion.installed())  # Test homes never use the desktop's permission.
        with patch.object(companion,'invoke',return_value=('verified','两种颜色已核对。')) as send:
            for cmd in ('apply','wear','switch','use-world'):
                data={'targets':['vscode','codex'],'message':'已应用。'+companion.SYNCED}
                companion.project(cmd,data)
                self.assertEqual(data['codexStatus'],'verified')
                self.assertNotIn(companion.SYNCED,data['message'])
                send.assert_called_once_with('apply')
                send.reset_mock()
            for cmd,data in [('apply',{'targets':['google']}),('plan',{'targets':['codex']}),
                             ('undo',{'restoredTargets':['google']}),('switch',{'cleared':['桌面']})]:
                companion.project(cmd,data)
                send.assert_not_called()
            for cmd,data in [('wear',{'cleared':['应用配色']}),('off',{}),('undo',{'restoredTargets':['codex']})]:
                companion.project(cmd,data)
                send.assert_called_once_with('check')
                send.reset_mock()
            send.return_value=('unchanged','未重新打开外观设置。')
            repeat={'targets':['codex'],'changed':[]}
            companion.project('switch',repeat)
            send.assert_called_once_with('repeat')
            self.assertEqual(repeat['codexStatus'],'unchanged')
            self.assertNotIn('codexWarning',repeat)
            send.reset_mock()
            send.return_value=('attention','请允许控制 Codex。')
            data={'targets':['codex'],'complete':True,'transaction':'unchanged'}
            companion.project('wear',data)
            self.assertEqual(data['codexWarning'],'请允许控制 Codex。')
            self.assertTrue(data['complete'])
            self.assertEqual(data['transaction'],'unchanged')

    def test_google_trusted_template_only(self):
        self.assertFalse(google.status()['prepared'])
        self.assertFalse(google.folder().exists())
        self.assertTrue(self.cli('google','--prepare')['prepared'])
        self.assertFalse(google.status()['active'])
        base=google.folder()
        self.assertEqual(set(os.listdir(base)),set(google.NAMES))
        for name,data in google._templates(False).items():self.assertEqual((base/name).read_bytes(),data)
        chrome=base/'_metadata'
        chrome.mkdir()
        (chrome/'computed_hashes.json').write_bytes(b'{}')
        self.assertTrue(google.status()['prepared'])
        (base/'sync.js').write_bytes(b'changed by user')
        with self.assertRaises(ValueError):self.cli('google','--prepare')
        self.assertEqual((base/'sync.js').read_bytes(),b'changed by user')
        (base/'sync.js').unlink()
        (base/'sync.js').symlink_to(BASE/'pack/google/sync.js')
        with self.assertRaises(ValueError):google.status()

    def test_google_migrates_only_known_bundle_and_keeps_current_colors(self):
        self.cli('google','--prepare')
        base=google.folder()
        self.cli('create',self.out,'--apps',SEA/'palette.json','--id','radio','--name','电台')
        self.cli('apply',self.out,'--only','apps','--targets','google')
        before=(base/'active.json').read_bytes()
        for key in set(google.NAMES)-set(google.CORE):(base/key).unlink()
        old={key:('v0:'+key).encode() for key in google.CORE}
        for key,value in old.items():(base/key).write_bytes(value)
        with patch.dict(google.OLD,{k:google.sha256(v).hexdigest() for k,v in old.items()}):
            self.assertTrue(google.status()['updateAvailable'])
            for k,v in old.items():self.assertEqual((base/k).read_bytes(),v)
            commit=apps._commit
            def fail(path,a,b):
                if path.name=='manifest.json' and b!=old[path.name]:raise ValueError('simulated interruption')
                commit(path,a,b)
            with patch.object(apps,'_commit',side_effect=fail),self.assertRaisesRegex(ValueError,'simulated'):
                google.status(install=True)
            for k,v in old.items():self.assertEqual((base/k).read_bytes(),v)
            self.assertTrue(google.status(install=True)['updated'])
            self.assertFalse(google.status(install=True)['updated'])
        self.assertEqual((base/'active.json').read_bytes(),before)
        for key,data in google._templates(False).items():self.assertEqual((base/key).read_bytes(),data)

    def test_google_upgrades_clock_layout_only_if_known(self):
        self.cli('google','--prepare','--newtab')
        base=google.folder()
        old={k:b'known-1.2.1-'+k.encode() for k in google.PRIOR_121}
        for k,v in old.items():(base/k).write_bytes(v)
        hashes={k:google.sha256(v).hexdigest() for k,v in old.items()}
        with patch.dict(google.PRIOR_121,hashes):
            self.assertEqual(google.status()['version'],'1.2.1')
            (base/'tab.js').write_bytes(b'user modified')
            with self.assertRaises(ValueError):self.cli('google','--prepare')
            self.assertEqual((base/'tab.js').read_bytes(),b'user modified')
            (base/'tab.js').write_bytes(old['tab.js'])
            result=self.cli('google','--prepare')
            self.assertTrue(result['updated'] and result['newtab'])
            self.assertEqual(result['version'],'1.3.0')
        self.assertIn('aria-label="Google"',(base/'tab.html').read_text())
        self.assertFalse(google.status()['updateAvailable'])

    def test_browser_only_album_tracks_app_receipt_and_undo(self):
        from adapters import googleart
        self.context.enter_context(patch.object(appfiles,'inventory',
                                   return_value=[dict(row,installed=True) for row in appfiles.inventory()]))
        images=[png([23,12,80]),png([31,38,92]),png([113,108,214])]
        files=[self.home/(str(i)+'.png') for i in range(3)]
        for path,data in zip(files,images):path.write_bytes(data)
        self.cli('google','--prepare','--newtab')
        self.cli('create',self.out,'--id','album','--name','专图','--apps',SEA/'palette.json','--chrome',*files)
        self.cli('create',self.other,'--id','plain','--name','无图','--apps',CITY/'palette.json')
        first=self.cli('apply',self.out,'--remember','--only','apps','--targets','google')
        base=google.folder()
        index=base/googleart.INDEX
        def verify():
            data=googleart._index(index.read_bytes())
            self.assertEqual(data['format'],'scene.tab/2')
            self.assertEqual([(base/name).read_bytes() for name in data['gallery']],images)
            self.assertEqual({p.name for p in base.glob('wall-*.png')},set(data['gallery']))
            with self.assertRaises(ValueError):
                googleart._index(archive.dump(dict(data,gallery=['../escape.png'])))
            with self.assertRaises(ValueError):
                googleart._index(archive.dump(dict(data,palette=dict(data['palette'],base='url(invalid)'))))
        verify()
        second=self.cli('apply',self.other,'--only','apps','--targets','google')
        self.assertFalse(index.exists() or list(base.glob('wall-*.png')))
        self.cli('undo',second['transaction'])
        verify()
        self.cli('undo',first['transaction'])
        self.assertFalse(index.exists() or list(base.glob('wall-*.png')))

    def test_google_requires_explicit_tab_choice_and_keeps_user_files(self):
        root=google.folder()
        self.assertFalse(self.cli('google','--prepare')['newtab'])
        self.assertNotIn('chrome_url_overrides',json.loads((root/'manifest.json').read_bytes()))
        with self.assertRaises(ValueError):self.cli('google','--newtab')
        selected=self.cli('google','--prepare','--newtab')
        self.assertTrue(selected['newtab'] and selected['updated'])
        self.assertFalse(selected['illustrated'])
        config=json.loads((root/'manifest.json').read_bytes())
        self.assertEqual(config['chrome_url_overrides'],{'newtab':'tab.html'})
        self.assertNotIn('permissions',config)
        self.assertNotIn('web_accessible_resources',config)
        self.assertEqual(self.cli('google','--prepare')['version'],config['version'])
        self.assertEqual(set(google.removable()),set(google.NAMES+google.TAB))
        entry=root/'tab.html'
        original=entry.read_bytes()
        entry.write_bytes(b'custom')
        with self.assertRaises(ValueError):self.cli('google','--prepare','--search-only')
        self.assertEqual(entry.read_bytes(),b'custom')
        entry.write_bytes(original)
        self.assertFalse(self.cli('google','--prepare','--search-only')['newtab'])
        self.assertFalse(entry.exists())
        self.assertEqual(set(os.listdir(root)),set(google.NAMES))

    def test_only_matching_managed_desktop_reaches_local_tab(self):
        import base64,hashlib
        from adapters import googleart
        import skinpack_v4 as v4
        self.context.enter_context(patch.object(appfiles,'inventory',
                                   return_value=[dict(row,installed=True) for row in appfiles.inventory()]))
        self.cli('google','--prepare','--newtab')
        self.cli('create',self.out,'--apps',SEA/'palette.json','--id','day','--name','白天')
        self.cli('apply',self.out,'--only','apps','--targets','google')
        base=google.folder()
        config=json.loads((base/'active.json').read_bytes())
        images=[png([33,77,120]),png([14,28,49])]
        day,night=[base64.b64encode(x).decode() for x in images]
        dark=self.home/'Current.json'
        skin=self.home/'Active.blockskin'
        self.context.enter_context(patch.multiple(desktop,ACTIVE=skin,SKINS=self.home,WORLD=dark.name))
        skin.write_bytes(archive.dump({'png':day}))
        tint={m:{k:int(v[1:],16) for k,v in config[m].items()} for m in ('light','dark')}
        world=dict(format='scene.world/1',desktopID=archive.digest(skin),name='本地主题',palettes=tint,
                   phases={k:dict(start=v,parts={}) for k,v in v4.DEFAULT_PHASES.items()},
                   images={'night':night},interface={'scene':'transit'})
        world['phases']['night']['parts']={'desktop':{'assets':{'background':'night'}}}
        dark.write_bytes(archive.dump(world))
        steps=lifecycle._journals()+[(None,dict(key='desktop',receipt=dict(target=archive.digest(skin),world=archive.digest(dark))))]
        self.context.enter_context(patch.object(lifecycle,'_journals',return_value=steps))
        self.assertTrue(self.cli('google','--prepare')['illustrated'])
        index=base/googleart.INDEX
        self.assertTrue(json.loads(index.read_bytes())['transit'])
        self.assertEqual({f.read_bytes() for f in base.glob('wall-*.png')},set(images))
        self.assertNotIn(str(self.home),index.read_text())
        # An untracked replacement cannot be sent to Chrome, even if it is a PNG.
        skin.write_bytes(archive.dump({'png':night}))
        self.assertFalse(self.cli('google','--prepare')['illustrated'])
        self.assertFalse(index.exists())
        self.assertFalse(list(base.glob('wall-*.png')))
        changed=base/('wall-'+hashlib.sha256(images[0]).hexdigest()+'.png')
        changed.write_bytes(images[1])
        with self.assertRaises(ValueError):self.cli('google','--prepare')
        self.assertEqual(changed.read_bytes(),images[1])

    def test_palette_target_switch_and_undo(self):
        inventory=[dict(row,installed=True) for row in appfiles.inventory()]
        self.context.enter_context(patch.object(appfiles,'inventory',return_value=inventory))
        self.cli('google','--prepare')
        self.cli('create',self.out,'--apps',SEA/'palette.json','--id','radio','--name','电台')
        self.cli('create',self.other,'--apps',CITY/'palette.json','--id','city','--name','水城')
        one=self.cli('apply',self.out,'--only','apps','--targets','google','codex')
        self.journal(one)
        initial=self.cli('connection','codex')
        self.assertTrue(initial['active'])
        self.assertEqual(set(initial['codes']),{'dark','light'})
        path=google.folder()/'active.json'
        first=path.read_bytes()
        two=self.cli('apply',self.other,'--only','apps','--targets','google')
        self.assertNotEqual(path.read_bytes(),first)
        self.assertEqual(self.cli('connection','codex'),initial)
        self.cli('undo',two['transaction'])
        self.assertEqual(path.read_bytes(),first)
        self.assertEqual(set(self.cli('undo',one['transaction'])['restoredTargets']),{'codex','google'})
        self.assertFalse(self.cli('connection','codex')['active'])
        self.assertFalse(google.status()['active'])
        self.assertTrue(google.status()['prepared'])
        report=dict(chrome=False,preserved=[])
        auxiliary=set(uninstall._auxiliary(report))
        self.assertTrue({google.folder()/file for file in google.NAMES}<=auxiliary)
        self.assertTrue(report['chrome'])


@unittest.skipUnless(MAC,'Uses real macOS Finder forks only in a disposable home')
class FinderUpdates(PrivateHome):
    def setUp(self):
        super().setUp()
        if HOST:
            helper=Path(HOST).resolve().parents[4]/'Resources/Engine/adapters/marks-helper'
            if helper.is_file():self.context.enter_context(patch.object(items,'HELPER',helper))
        self.cli('make',CITY/'items',self.out)
        self.cli('make',SEA/'items',self.other)
        self.test=self.parts/'notes.md'
        self.test.write_text('original')
        self.sub=self.parts/'小屋'
        self.sub.mkdir()
        self.nested=self.sub/'nested.txt'
        self.nested.write_text('do not recurse')
        (self.parts/'link.md').symlink_to(self.test)
        (self.parts/'App.app').mkdir()
        self.pdf=self.parts/'book.pdf'
        self.pdf.write_bytes(b'unchanged')
        os.link(self.pdf,self.parts/'hard.pdf')
        self.custom=self.parts/'custom.md'
        self.custom.write_text('custom')
        self.initialTags=plistlib.dumps(['Keep\n6','Private\n4'],fmt=plistlib.FMT_BINARY)
        with items._open(self.custom) as fd:change(fd,FORK,None,b'custom fork')
        with items._open(self.test) as fd:change(fd,TAGS,None,self.initialTags)
        self.before=self.snapshot()

    def attrs(self,path):
        with items._open(path,folder=path.is_dir()) as fd:
            return (read(fd,INFO),read(fd,TAGS),read(fd,FORK,8*1024**2))

    def snapshot(self):
        icon=self.sub/items.ICON
        return {p:self.attrs(p) for p in [self.test,self.custom,self.nested,self.sub]+([icon] if icon.exists() else [])}

    def review(self,path,mode='both'):
        return self.cli('review-items',path,self.parts,'--mode',mode)

    def apply(self,path,mode='both',review=None):
        token=(review or self.review(path,mode))['review']
        receipt=self.cli('apply',path,'--only','items','--item-mode',mode,'--item-folder',self.parts,
                         '--item-review',token,'--remember')
        return receipt,self.journal(receipt)

    def test_modes_and_file_scope(self):
        for mode in ['icons','tags','both']:
            with self.subTest(mode=mode):
                review=self.review(self.out,mode)
                self.assertEqual(review['icons'],0 if mode=='tags' else 2)
                self.assertEqual(review['tags'],0 if mode=='icons' else 3)
                self.assertFalse(any(r['name'] in ('App.app','book.pdf','hard.pdf','link.md') for r in review['rows']))
                receipt,_=self.apply(self.out,mode,review)
                info,tags,fork=self.attrs(self.test)
                if mode!='tags':
                    self.assertTrue(info[8]&4)
                    self.assertIn(b'icns',fork)
                    self.assertTrue((self.sub/items.ICON).is_file())
                else:self.assertIsNone(fork)
                if mode!='icons':self.assertEqual(plistlib.loads(tags),['Keep\n6','Private\n4','手记\n3'])
                self.assertEqual(self.attrs(self.custom)[2],b'custom fork')
                self.assertEqual(self.attrs(self.nested),self.before[self.nested])
                self.cli('undo',receipt['transaction'])
                self.assertEqual(self.snapshot(),self.before)
                self.assertEqual(self.test.read_text(),'original')

    def test_changed_preview_or_same_path_replacement(self):
        review=self.review(self.out)
        self.test.rename(self.parts/'old.backup')
        self.test.write_text('new identity')
        with self.assertRaisesRegex(ValueError,'重新核对'):self.apply(self.out,review=review)
        self.assertEqual(self.attrs(self.test),(None,None,None))
        self.assertFalse((self.sub/items.ICON).exists())

    def test_switch_art_and_tag_without_stacking(self):
        a,_=self.apply(self.out)
        first=self.snapshot()
        self.assertEqual(self.review(self.out)['count'],0)
        change_list=self.review(self.other)
        self.assertEqual(change_list['icons'],2)
        self.assertEqual(next(r for r in change_list['rows'] if r['name']=='notes.md')['replaces'],'手记')
        b,_=self.apply(self.other,review=change_list)
        second=self.snapshot()
        self.assertNotEqual(first[self.test][2],second[self.test][2])
        self.assertNotEqual(first[self.sub/items.ICON],second[self.sub/items.ICON])
        self.assertEqual(plistlib.loads(second[self.test][1]),['Keep\n6','Private\n4','笔记\n2'])
        self.assertTrue(items.pause(lifecycle._journals(),True))
        self.assertEqual(second,self.snapshot())
        self.cli('undo',b['transaction'])
        self.assertEqual(first,self.snapshot())
        self.cli('undo',a['transaction'])
        self.assertEqual(self.snapshot(),self.before)
        self.apply(self.out)
        self.apply(self.other)
        self.assertTrue(items.pause(lifecycle._journals(),False))
        self.assertEqual(self.snapshot(),self.before)
        self.assertFalse(lifecycle._journals())

    def test_user_edit_is_not_replaced(self):
        a,_=self.apply(self.out,'icons')
        old=self.attrs(self.test)[2]
        with items._open(self.test) as fd:change(fd,FORK,old,b'my icon')
        self.assertEqual(self.review(self.other,'icons')['icons'],1)
        with self.assertRaises(ValueError):self.cli('undo',a['transaction'])
        self.assertEqual(self.attrs(self.test)[2],b'my icon')
        self.assertEqual(self.test.read_text(),'original')

    def test_partial_folder_creation_cleans_up(self):
        original=items.change
        def fail(fd,key,old,new):
            if key==INFO and new==items.HIDDEN:raise OSError('injected failure')
            return original(fd,key,old,new)
        with patch.object(items,'change',side_effect=fail),self.assertRaises(ValueError):
            self.apply(self.out,'icons')
        self.assertEqual(self.snapshot(),self.before)


@unittest.skipUnless(MAC and HOST,'Set BLOCKDESK_ENGINE to a disposable build of the desktop host')
class NativeLayers(PrivateHome):
    def test_layer_merge_and_three_exact_undos(self):
        # cfprefsd can ignore HOME and CFFIXED_USER_HOME on the same account.
        # Give this disposable helper a unique executable/defaults domain.
        original=Path(HOST).resolve()
        with patch.object(desktop,'ENGINE',original):release=desktop.host_version()
        self.assertGreaterEqual(release,(0,17,0))
        domain='studio.test.layers.'+str(uuid.uuid4())
        probe=self.home/domain
        shutil.copy(original,probe)
        self.addCleanup(subprocess.run,['/usr/bin/defaults','delete',domain],capture_output=True)
        self.context.enter_context(patch.object(desktop,'ENGINE',probe))
        self.context.enter_context(patch.object(desktop,'host_version',return_value=release))
        self.assertEqual(bars._call()['revision'],'default','Non-empty test domain. Refusing to write.')
        def now():return bars._call()['design']['appearance'].get('bars',{})
        self.assertFalse(now())
        changes=[]
        for source,target in [(CITY,self.out),(SEA,self.other)]:
            self.cli('make',source/'bars',target)
            changes.append(now())
            row=self.cli('plan',target,'--only','bars')['rows'][0]
            self.assertEqual(row['barTarget'],row['activeDesktop'])
            with self.assertRaisesRegex(ValueError,'桌面在预览后'):
                self.cli('apply',target,'--only','bars','--bar-target','0'*64)
            self.assertEqual(changes[-1],now())
            result=self.cli('apply',target,'--only','bars','--remember','--bar-target',row['barTarget'])
            self.assertEqual(result['changed'],['bars'])
            self.journal(result)
            self.assertEqual(len(now()['art']),38)
            prefs=subprocess.run(['/usr/bin/defaults','export',domain,'-'],capture_output=True,check=True)
            self.assertIn('SceneDesignV1.'+bars._call()['id'],plistlib.loads(prefs.stdout))
            self.assertEqual(self.cli('plan',target)['rows'][0]['status'],'same')
        changes.append(now())
        self.assertNotEqual(changes[1]['art']['top'],changes[2]['art']['top'])
        shutil.copy(CITY/'bars/bar-home.png',self.parts/'bar-home.png')
        single=self.home/'one.scenepack'
        self.cli('make',self.parts,single)
        self.cli('apply',single,'--only','bars')
        self.assertEqual({k for k,v in now()['art'].items() if v!=changes[-1]['art'][k]},{'home'})
        for expected in reversed(changes):
            self.cli('undo',engine.history()[0]['id'])
            self.assertEqual(now(),expected)


@unittest.skipUnless(MAC,'Native AVFoundation inspection and stream verification')
class Movies(PrivateHome):
    def setUp(self):
        super().setUp()
        if HOST:
            helper=Path(HOST).resolve().parents[4]/'Resources/Engine/adapters/video-helper'
            if helper.is_file():
                self.context.enter_context(patch.object(videos,'__file__',str(helper.parents[1]/'videos.py')))
        self.enabled=False
        def gate(*args):
            if args==('--host-state','--check-location'):return 'running'
            if args==('--login-state',):return 'notRegistered'
            if args==('--gate-on',):self.enabled=True
            elif args==('--gate-off',):self.enabled=False
            else:self.assertEqual(args,('--gate-state',))
            return 'on' if self.enabled else 'off'
        self.context.enter_context(patch.object(desktop,'call',side_effect=gate))
        self.context.enter_context(patch.object(desktop,'host_version',return_value=(0,17,0)))

    def test_two_roles_default_originals_and_verified_cut(self):
        for asset in ['entry.mov','lock.mp4']:shutil.copy(MOVIES/asset,self.parts/asset)
        before={p.name:archive.digest(p) for p in self.parts.iterdir()}
        self.cli('make',self.parts,self.out,'--on-login')
        m=self.manifest(self.out)
        self.assertEqual(m['components'],{'lock':{'container':'mp4'},'entry':{'container':'mov','events':['unlock','login']}})
        with zipfile.ZipFile(self.out) as z:
            self.assertEqual(z.read('entry/clip.mov'),(MOVIES/'entry.mov').read_bytes())
            self.assertEqual(z.read('lock/aerial.mp4'),(MOVIES/'lock.mp4').read_bytes())
        r=self.cli('share',self.out,self.other,'--mode','clip')
        self.assertFalse(r['clip']['trimmed'])
        self.assertEqual(r['clip']['requestedSeconds'],15)
        short=self.home/'short.scenepack'
        r=self.cli('share',self.out,short,'--mode','clip','--seconds','3','--unlock-only')
        self.assertTrue(r['clip']['trimmed'])
        self.assertGreater(r['clip']['verifiedFrames'],50)
        self.assertAlmostEqual(r['clip']['seconds'],3,delta=.2)
        self.assertEqual(self.manifest(short)['components']['entry']['events'],['unlock'])
        with zipfile.ZipFile(short) as z:
            self.assertEqual(z.read('entry/clip.mov'),(MOVIES/'entry.mov').read_bytes())
        self.assertEqual({p.name:archive.digest(p) for p in self.parts.iterdir()},before)

    def test_events_no_implicit_login_or_other_system_steps(self):
        shutil.copy(MOVIES/'entry.mov',self.parts/'entry.mov')
        self.cli('make',self.parts,self.out,'--on-login')
        self.assertFalse(entry.current())
        initial=self.cli('plan',self.out)['rows'][0]
        self.assertTrue(initial['needsLogin'] and initial['onLogin'])
        result=self.cli('apply',self.out,'--only','entry')
        self.journal(result)
        self.assertTrue(self.enabled)
        self.assertEqual(entry.current()['events'],['unlock','login'])
        self.assertEqual(self.cli('plan',self.out)['rows'][0]['status'],'same')
        self.cli('share',self.out,self.other,'--unlock-only')
        again=self.cli('apply',self.other,'--only','entry')
        self.assertEqual(entry.current()['events'],['unlock'])
        self.cli('undo',again['transaction'])
        self.assertEqual(entry.current()['events'],['unlock','login'])
        self.cli('undo',result['transaction'])
        self.assertFalse(self.enabled)
        self.assertIsNone(entry.current())

    def test_ambiguity_bad_media_and_empty_copy(self):
        for file in ('lock.mov','lock.mp4'):shutil.copy(MOVIES/file,self.parts/file)
        with self.assertRaisesRegex(ValueError,'一段视频'):self.cli('make',self.parts,self.out)
        (self.parts/'lock.mov').unlink()
        with self.assertRaisesRegex(ValueError,'解锁视频'):self.cli('make',self.parts,self.out,'--on-login')
        (self.parts/'lock.mp4').rename(self.parts/'entry.mp4')
        with self.assertRaisesRegex(ValueError,'0.5'):self.cli('make',self.parts,self.out)
        (self.parts/'entry.mp4').unlink()
        shutil.copy(MOVIES/'entry.mov',self.parts/'entry.mov')
        self.cli('make',self.parts,self.out)
        with self.assertRaisesRegex(ValueError,'至少一项'):self.cli('share',self.out,self.other,'--mode','lite')
        self.assertFalse(self.other.exists())


if __name__=='__main__':unittest.main()
