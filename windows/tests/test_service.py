"""Run with Python 3.12+ after a build. All writes go to a temporary fake user."""
from pathlib import Path
import sys, os, tempfile, unittest, json, shutil, base64, zipfile, copy, hashlib, io
from contextlib import redirect_stdout

SRC=Path(__file__).resolve().parents[2]
APP=Path(os.environ.get('SCENE_APP',str(SRC.parent/'winbuild/app'))).resolve()
sys.path.insert(0,str(APP))
sys.path.insert(1,str(SRC/'tests'))
tmp=tempfile.TemporaryDirectory(prefix='景匣 Windows ')
ROOT=Path(tmp.name)
os.environ.update(SCENEPACK_DATA=str(ROOT/'数据'),LOCALAPPDATA=str(ROOT/'Local'),APPDATA=str(ROOT/'Roaming'))
import service as s, integrations as apps
from archive import parse,dump,FILES,need
from worldpack import v4
import layout_fixture

def request(op,**values):
    return s.action(dict(op=op,**values))

def draft(c):
    return copy.deepcopy({**c,'appearance':c['settings'],'name':c['name']+' · 副本','inputs':{}})

def input_file(p):
    name=hashlib.sha256(str(p).encode('utf-8')).hexdigest()[:32]+p.suffix
    dest=s.CACHE/'inputs'/name
    dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(p,dest)
    return name

class ServiceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.initial=request('load')
        cls.t,cls.s,*cls.others=cls.initial['themes']
    def test_01_library(self):
        self.assertEqual(self.initial['problems'],[])
        self.assertEqual(len(self.initial['themes']),6)
        self.assertEqual(set(self.t['components']),set(FILES))
        self.assertEqual(len(self.initial['types']),14)
        self.assertEqual(len(set(self.s['cover'].values())),4)
        for card in self.initial['themes']:
            self.assertFalse(card['blocked'])
            self.assertEqual(len(card['cover']),4)
            self.assertTrue(s.find(card['key']).exists())
            for p in v4.PHASES:self.assertTrue(s.source_asset(card['key'],'desktop',p).is_file())
    def test_02_pack_and_edit(self):
        for c in self.initial['themes']:
            with self.subTest(c=c['name']):
                result=s.edit(draft(c))
                self.assertEqual(result['format'],c['format'])
                self.assertEqual(result['name'],c['name']+' · 副本')
                self.assertTrue(s.find(result['key']).exists())
                self.assertFalse(result['builtin'])
                self.assertEqual(result['items'],c['items'])
                self.assertEqual(result['zones'],c['zones'])
                self.assertEqual(result['ui'],c['ui'])
                self.assertEqual(result['components'],c['components'])
                self.assertEqual(s.ingest(s.find(result['key']))['key'],result['key'])
                s.remove(result['key'])
                self.assertRaises(Exception,s.find,result['key'])
    def test_03_exports(self):
        for c in [self.t,self.s]:
            for mode in ['full','lite','colors','subset']:
                with self.subTest(mode=mode,name=c['name']):
                    dest=ROOT/(c['name']+' '+mode+'.scenepack')
                    r=request('export',dest=str(dest),key=c['key'],mode=mode,parts=['desktop','apps'])
                    self.assertEqual(dest.stat().st_size,r['size'])
                    with tempfile.TemporaryDirectory() as d:
                        m=s.worldpack.read(dest,Path(d))
                        parts=set(m['components'])
                    if mode=='full':self.assertEqual(s.archive.digest(dest),c['key'])
                    if mode=='lite':self.assertTrue(parts.isdisjoint({'lock','entry'}))
                    if mode=='colors':self.assertEqual(parts,{'apps'})
                    if mode=='subset':self.assertEqual(parts,{'desktop','apps'})
                    self.assertRaises(Exception,request,'export',key=c['key'],dest=str(dest),mode=mode)
    def test_04_four_phases_and_edit(self):
        d=draft(self.t)
        d.pop('key')
        d.update(name='江畔 · 一日',bars={},items={},customClock=True)
        d['schedule']['dawn']='04:20'
        d['inputs']={k:input_file(s.source_asset(self.s['key'],'desktop',k)) for k in v4.PHASES}
        result=s.edit(d)
        self.assertEqual(result['format'],v4.FMT)
        self.assertEqual(result['schedule']['dawn'],'04:20')
        self.assertEqual(len(set(result['cover'].values())),4)
        p=draft(result)
        p['inputs']['dusk']=input_file(s.source_asset(self.t['key'],'desktop','day'))
        result2=s.edit(p)
        def pixels(path):
            data=path.read_bytes();pos=8;blocks=[]
            while pos+12<=len(data):
                end=pos+int.from_bytes(data[pos:pos+4],'big')+12
                if data[pos+4:pos+8]==b'IDAT':blocks.append(data[pos+8:end-4])
                pos=end
            self.assertTrue(blocks)
            return b''.join(blocks)
        self.assertEqual(pixels(s.source_asset(result2['key'],'desktop','dusk')),pixels(s.source_asset(self.t['key'],'desktop','day')))
        p['zones']*=2
        self.assertRaises(Exception,s.edit,p)
    def test_05_skin(self):
        f=ROOT/'只用桌面.blockskin'
        with tempfile.TemporaryDirectory() as d:
            s.worldpack.read(s.find(self.t['key']),Path(d))
            shutil.copyfile(Path(d)/FILES['desktop'],f)
        c=s.ingest(f)
        self.assertEqual(c['components'],['desktop'])
        self.assertEqual(c['format'],'scene.pack/1')
    def test_06_folder(self):
        folder=ROOT/'新建主题'
        folder.mkdir()
        shutil.copyfile(s.source_asset(self.t['key'],'desktop','day'),folder/'day.png')
        c=request('folderMake',folder=str(folder))
        self.assertEqual(c['name'],folder.name)
        self.assertTrue('desktop' in c['components'])
    def test_07_author_layout(self):
        f=ROOT/'专属布局.scenepack'
        layout_fixture.build(f)
        c=s.ingest(f)
        self.assertEqual(c['format'],v4.FMT5)
        self.assertEqual(c['blocked'],['layout'])
        self.assertIn('assets/control.png',c['images'])
        self.assertEqual(c['layout']['entry'],'apps')
    def test_08_inputs(self):
        for token in ('','n/a','bad.png',None):self.assertRaises(Exception,s.selected_file,token)
        invalid=ROOT/'坏.scenepack'
        invalid.write_bytes(b'not a theme')
        before=s.index()
        self.assertRaises(Exception,s.ingest,invalid)
        self.assertEqual(before,s.index())
        self.assertRaises(Exception,s.remove,self.t['key'])
        self.assertRaises(Exception,s.find,'abc')
    def test_09_color_outputs(self):
        dirs=request('themeFiles',key=self.t['key'],dest=str(ROOT))
        self.assertGreaterEqual(len(list(Path(dirs['path']).glob('*/*'))),10)
        result=request('chrome',key=self.t['key'],dest=str(ROOT),phase='dawn')
        target=Path(result['path'])
        manifest=parse((target/'manifest.json').read_bytes())
        self.assertEqual(manifest['manifest_version'],3)
        self.assertTrue((target/manifest['theme']['images']['theme_ntp_background']).is_file())
        self.assertEqual(s.action({'op':'codes','palette':self.t['palette']})['codes'],self.t['codes'])
    def test_10_settings_roundtrip(self):
        keys=list(apps.LABELS)
        for key in keys:
            with self.subTest(app=key):
                path=apps.config(key)
                path.parent.mkdir(parents=True,exist_ok=True)
                self.assertTrue(path.is_relative_to(ROOT))
                raw=b'\xef\xbb\xbf'+('{\r\n// 我的偏好 \r\n"theme": "abc://",\r\n'+(
                    '"profiles": {"defaults": {"font":{"size":13}, "foreground":"#BBCCDD",}, "list":[]},'
                    if key=='terminal' else '"workbench.colorCustomizations":{"editor.background":"#BBCCDD",},')+
                    '\r\n/* keep this */\r\n}').encode('utf8')
                path.write_bytes(raw)
                request('integrate',target=key,look='dark',phase='night',key=self.t['key'])
                output=path.read_bytes()
                self.assertNotEqual(output,raw)
                for value in (b'#BBCCDD',b'// ',b'abc://',b'/* keep this */'):self.assertIn(value,output)
                self.assertTrue(output.startswith(b'\xef\xbb\xbf'))
                self.assertTrue(apps.info(key)['active'])
                self.assertFalse(request('suspend')['warnings'])
                self.assertTrue(apps.info(key)['paused'])
                self.assertEqual(path.read_bytes(),raw)
                self.assertFalse(request('resume')['warnings'])
                self.assertEqual(path.read_bytes(),output)
                request('follow',look='light',phase='day',key=self.s['key'])
                self.assertNotEqual(path.read_bytes(),output)
                request('restore',target=key)
                self.assertEqual(path.read_bytes(),raw)
                self.assertFalse(apps.info(key)['active'])
    def test_11_external_edits_win(self):
        for key in ('code','terminal'):
            f=apps.config(key);f.parent.mkdir(parents=True,exist_ok=True)
            f.write_bytes(b'{}')
            request('integrate',target=key,look='light',phase='day',key=self.t['key'])
            managed=f.read_bytes()
            user=b'{"myOtherSetting": true}';f.write_bytes(user)
            self.assertTrue(apps.info(key)['conflict'])
            self.assertRaises(Exception,request,'restore',target=key)
            self.assertTrue(request('follow',key=self.s['key'],phase='night',look='dark')['warnings'])
            self.assertEqual(f.read_bytes(),user)
            f.write_bytes(managed)
            request('restoreAll')
            self.assertEqual(f.read_bytes(),b'{}')
    def test_12_media_edit(self):
        d=draft(self.t)
        d.update(noEntry=True,noLock=True)
        c=s.edit(d)
        self.assertNotIn('lock',c['components'])
        self.assertNotIn('entry',c['components'])
        d=draft(c)
        d['inputs']={k:input_file(s.source_asset(self.t['key'],k,'day')) for k in ('lock','entry')}
        self.assertTrue(set(s.edit(d)['components'])>=set(('lock','entry')))

    def test_14_short_export(self):
        import windows_video
        if not windows_video.available():self.skipTest('Optional FFmpeg tools are not installed')
        for seconds in (5,15):
            dest=ROOT/('片段 '+str(seconds)+'.scenepack')
            request('export',mode='clip',key=self.t['key'],dest=str(dest),seconds=seconds)
            with tempfile.TemporaryDirectory() as tmp:
                m=s.worldpack.read(dest,Path(tmp))
                video=Path(tmp)/s.member(m['components'],'lock')
                info=windows_video.inspect(video)
                self.assertAlmostEqual(info['seconds'],min(seconds,10),delta=.3)
                self.assertEqual(info['width'],1280)
                self.assertEqual(info['codec'],'h264')
                self.assertEqual(m['components']['entry']['container'],'mov')
    def test_13_browser(self):
        import browser_theme as bt
        assets=bt.BASE
        request('browserPrepare',key=self.t['key'],newtab=False)
        self.assertNotIn('chrome_url_overrides',parse((assets/'manifest.json').read_bytes()))
        request('browserPrepare',key=self.t['key'],newtab=True)
        self.assertIn('chrome_url_overrides',parse((assets/'manifest.json').read_bytes()))
        def verify(format):
            cfg=(assets/'active.json').read_bytes()
            index=bt.googleart._index((assets/'tab-scene.json').read_bytes())
            self.assertEqual(index['colors'],bt.digest(cfg))
            self.assertEqual(index['format'],format)
            for row in index['phases'].values():
                self.assertEqual(row['file'],bt.googleart._name((assets/row['file']).read_bytes()))
        verify('scene.tab/2')
        request('suspend')
        self.assertFalse((assets/'active.json').exists())
        request('resume')
        verify('scene.tab/2')
        request('follow',key=self.s['key'],phase='night',look='dark')
        verify('scene.tab/1')
        self.assertEqual(len(list(assets.glob('wall-*.png'))),4)
        script=assets/'palette.js'
        old=script.read_bytes()
        script.write_bytes(old+b'\n')
        self.assertTrue(request('follow',key=self.t['key'],phase='day',look='light')['warnings'])
        self.assertEqual(script.read_bytes(),old+b'\n')
        script.write_bytes(old)
        request('browserDisable')
        self.assertFalse((assets/'active.json').exists())
        self.assertFalse(list(assets.glob('wall-*.png')))

    def test_15_new_components(self):
        original=self.t
        d=draft(original)
        d.pop('key')
        d['name']='文件柜和浏览器'
        d['items']={}
        d['bars']={}
        d['inputs']={k:input_file(s.source_asset(original['key'],k,'night')) for k in ['terminal','chrome','finder','finder-dark','bar-browser','icon-folder']}
        c=s.edit(d)
        self.assertEqual(set(c['components']),{'terminal','apps','items','finder','chrome','bars'})
        self.assertIn('finder-dark',c['images'])
        self.assertIn('bar-browser',c['images'])
        self.assertIn('icon-folder',c['images'])
        d=draft(c);d['items']={'folder':{'color':'#2388DD','tag':'夏天','tagColor':'blue'}}
        self.assertNotIn('icon-folder',s.edit(d)['images'])

    def test_16_bad_index(self):
        index=s.LIB/'index.json'
        original=index.read_bytes() if index.is_file() else None
        try:
            index.parent.mkdir(parents=True,exist_ok=True)
            for bad in (b'{',b'[]',b'{"bad": 42}'):
                index.write_bytes(bad)
                state=request('load')
                self.assertEqual(len(state['themes']),6)
                self.assertTrue(state['problems'])
                self.assertEqual(index.read_bytes(),bad)
        finally:
            if original is None:index.unlink()
            else:index.write_bytes(original)

    def test_17_active_theme_removal(self):
        card=s.edit(draft(self.t))
        f=apps.config('terminal')
        f.parent.mkdir(parents=True,exist_ok=True)
        f.write_bytes(b'{}')
        request('integrate',target='terminal',look='dark',phase='night',key=card['key'])
        self.assertRaises(Exception,s.remove,card['key'])
        request('suspend')
        self.assertRaises(Exception,s.remove,card['key'])
        self.assertTrue(s.find(card['key']).is_file())
        request('restoreAll')
        s.remove(card['key'])
        self.assertRaises(Exception,s.find,card['key'])

    def test_18_interrupted_export(self):
        from unittest import mock
        dest=ROOT/'未完成.scenepack'
        def partial(a,path):
            path.write_bytes(b'partial')
            raise IOError('disk full')
        with mock.patch.object(s,'build_export',partial):
            self.assertRaises(IOError,request,'export',key=self.t['key'],dest=str(dest))
        self.assertFalse(dest.exists())
        def competing(a,path):
            shutil.copyfile(s.find(self.s['key']),path)
            dest.write_bytes(b'my file')
        with mock.patch.object(s,'build_export',competing):
            self.assertRaises(FileExistsError,request,'export',key=self.s['key'],dest=str(dest))
        self.assertEqual(dest.read_bytes(),b'my file')

    def test_19_cli_plan(self):
        import subprocess,windows_video
        path=s.find(self.t['key'])
        output=ROOT/'命令行 预览'
        r=subprocess.run([sys.executable,'-I','-B','-X','utf8',str(APP/'engine/pack.py'),'plan',
                          str(path),'--thumbs',str(output)],capture_output=True,timeout=60)
        self.assertEqual(r.returncode,0,r.stderr+r.stdout[:500])
        report=parse(r.stdout)
        self.assertEqual(set(v['key'] for v in report['rows']),set(FILES))
        self.assertFalse(any(v['status']=='blocked' for v in report['rows']))
        self.assertTrue((output/'desktop-night.png').is_file())
        if windows_video.available():
            self.assertEqual(report['style']['videos']['entry']['seconds'],2.75)
            self.assertTrue((output/'entry.png').is_file())
            self.assertTrue((output/'lock.png').is_file())

    def test_20_required_boot_is_preserved_but_cannot_be_enabled(self):
        source=SRC/'examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack'
        incoming=ROOT/'须有开场.scenepack'
        with zipfile.ZipFile(source) as z,zipfile.ZipFile(incoming,'x') as out:
            for name in z.namelist():
                data=z.read(name)
                if name=='manifest.json':
                    manifest=parse(data)
                    manifest['components']['boot']['required']=True
                    data=dump(manifest)
                out.writestr(name,data)
        original=incoming.read_bytes()
        card=s.ingest(incoming)
        self.assertEqual(card['blocked'],['boot'])
        saved=s.find(card['key'])
        self.assertFalse(incoming.samefile(saved))
        incoming.write_bytes(b'changed by author')
        self.assertEqual(saved.read_bytes(),original)
        self.assertFalse((s.DATA/'settings.json').exists())

if __name__=='__main__':
    try:unittest.main(verbosity=2)
    finally:tmp.cleanup()
