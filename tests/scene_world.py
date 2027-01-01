"""Cross-platform envelope and read-only inventory boundary on macOS."""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'pack'))
import archive, engine, pack, worldpack, library, distribute
import skinpack_v4 as v4
sys.path.insert(0,str(ROOT/'tests'))
import layout_fixture

BLOCK = ROOT/'examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack'
ORBIT = ROOT/'examples/original-worlds/orbit/orbit-v4.scenepack'
BASE = ROOT/'tests/fixtures/Blockwild-Wayfarer.scenepack'


class MacWorld(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp=Path(folder.name).resolve()
        state=self.tmp/'Library/Application Support/Blockdesk Workshop/Packs'
        for p in [patch.dict(os.environ,HOME=str(self.tmp)),patch.multiple(engine,STATE=state,HISTORY=state/'transactions'),
                  patch('subprocess.Popen',side_effect=AssertionError('no native probes in these tests')),
                  patch.object(library,'_cover',return_value=None)]:
            p.start()
            self.addCleanup(p.stop)

    def cli(self,*args):
        with patch.object(sys,'argv',['pack.py',*map(str,args)]):
            return pack.run(pack.args())

    def load(self,path,folder):
        target=self.tmp/folder
        target.mkdir()
        return worldpack.read(path,target)

    @unittest.skipIf(os.name=='nt','Mac restore snapshots use POSIX 0600 permissions and file symlinks')
    def test_restore_images_are_independent_even_when_cloned(self):
        a,b=self.tmp/'a',self.tmp/'b'
        a.write_bytes(b'original')
        engine.desktop._private_copy(a,b)
        self.assertFalse(a.samefile(b))
        self.assertEqual(b.stat().st_mode & 0o777,0o600)
        a.write_bytes(b'personal edit')
        self.assertEqual(b.read_bytes(),b'original')
        with self.assertRaises(ValueError):engine.desktop._private_copy(a,b)
        link=self.tmp/'link'
        link.symlink_to(a)
        with self.assertRaises(ValueError):engine.desktop._private_copy(link,self.tmp/'bad')

    def test_new_workspace_request_is_declarative_and_stages_base_once(self):
        current=self.tmp/'scoped.scenepack'
        def preset(m):
            m['setup']=dict(mode='workspace',start='scene')
            pic=next(n for n in m['files'] if n.startswith('assets/'))
            m['components'].setdefault('launcher',{}).setdefault('assets',{})['map']=pic
        self.edit_outer(BLOCK,current,preset)
        with patch.object(archive,'read',wraps=archive.read) as read_base:
            m=self.load(current,'scoped')
            self.assertEqual(read_base.call_count,1)
        recipe=worldpack.recipe(m,self.tmp/'scoped')
        self.assertEqual(recipe['start'],'scene')
        for part in recipe['phases'].values():
            self.assertIn(part['parts']['launcher']['assets']['map'],recipe['images'])
        opts=engine.workspace_options(m)
        self.assertTrue(opts['recommended'])
        self.assertEqual(opts['targets'],[])
        self.assertNotIn('apps',opts['selected'])
        self.assertFalse(library.root().exists())
        self.assertFalse(engine.STATE.exists())
        original=self.load(BLOCK,'legacy')
        self.assertNotIn('start',worldpack.recipe(original,self.tmp/'legacy'))
        self.assertFalse(engine.workspace_options(original)['recommended'])

    def test_desktop_interface_is_portable_optional_and_inert(self):
        design = dict(scene='transit',menu='broadcast',inventory='storage',rail='rack',
                      wheel='segments',channel='07',
                      entry=dict(effect='tuner',durationMs=1100,events=['switch','unlock']))
        def change(m):
            m['components'].setdefault('launcher',{'style':{'font':'system'}})
            m['interface']=design
        src=self.tmp/'station.scenepack'
        self.edit_outer(BLOCK,src,change)
        current=self.load(src,'stage')
        self.assertEqual(worldpack.recipe(current,self.tmp/'stage')['interface'],design)
        self.assertEqual(next(row for row in worldpack.support(current) if row['key']=='interface')['state'],'native')
        older=self.load(BLOCK,'older')
        self.assertNotIn('interface',worldpack.recipe(older,self.tmp/'older'))
        self.assertNotEqual(worldpack.identity(current),worldpack.identity(older))
        with zipfile.ZipFile(src) as z:manifest=archive.parse(z.read('manifest.json'))
        for k,v in design.items():
            if k!='channel':v4.inventory(dict(manifest,interface={k:v}),with_files=True)
        bad=[[],None,{},dict(channel='07'),dict(scene='broadcast'),dict(rail='url'),
             dict(command='open'),dict(scene='transit',channel='１２')]
        for change in [dict(effect='login'),dict(events=['boot']),dict(events=[]),
                       dict(events=['switch','switch']),dict(events=[[]]),dict(durationMs=True),
                       dict(durationMs=499),dict(durationMs=1801),dict(path='/tmp/file')]:
            bad.append(dict(entry=dict(design['entry'],**change)))
        for value in bad:
            with self.subTest(invalid=value), self.assertRaises(ValueError):
                v4.inventory(dict(manifest,interface=value),with_files=True)

    def test_no_remote_setup_privileges_or_non_launcher_chart(self):
        original=json.loads(zipfile.ZipFile(BLOCK).read('manifest.json'))
        base=dict(mode='workspace',start='scene')
        for extra in [None,True,{},dict(base,mode='replace'),dict(base,start='login'),
                      dict(base,targets=['vscode']),dict(base,login=True),dict(base,command='echo'),
                      dict(base,sideRail=True),dict(base,lock=True)]:
            with self.assertRaisesRegex(ValueError,'setup'):
                v4.inventory(dict(original,setup=extra),with_files=True)
        original['components']['desktop'].setdefault('assets',{})['map']='assets/map.png'
        with self.assertRaisesRegex(ValueError,'slots'):
            v4.inventory(original)

    def edit_outer(self,src,output,mutate):
        with zipfile.ZipFile(src) as z,zipfile.ZipFile(output,'x') as out:
            for item in z.namelist():
                data=z.read(item)
                if item=='manifest.json':
                    row=archive.parse(data)
                    mutate(row)
                    data=archive.dump(row)
                out.writestr(item,data)

    def test_open_preview_every_sample_without_install(self):
        examples=[BLOCK,*ROOT.glob('examples/original-worlds/*/*-v4.scenepack')]
        self.assertEqual(len(examples),4)
        for i,file in enumerate(examples):
            out=self.tmp/str(i)
            out.mkdir()
            result=self.cli('world',file,out)
            self.assertIn(len(result['roles']),(13,15))
            self.assertEqual(result['components'],['desktop','bars'])
            self.assertFalse(any(r['blocked'] for r in result['roles']))
            recipe=json.loads((out/worldpack.RECIPE).read_bytes())
            self.assertEqual(recipe['desktopID'],archive.digest(out/'verified.blockskin'))
            self.assertEqual(set(recipe['phases']),set(v4.PHASES))
            self.assertEqual(set(recipe['palettes']),{'original','light','dark'})
            self.assertNotEqual(recipe['palettes']['light']['base'],recipe['palettes']['dark']['base'])
            self.assertNotIn('overrides',recipe['palettes'])
            for name in recipe['images']:
                self.assertTrue(v4.ASSET_PATH.fullmatch(name))
            self.assertFalse(any(p.suffix in ('.mov','.mp4','.scenepack') for p in out.iterdir()))
            self.assertNotIn('/Users/',json.dumps(recipe))
        self.assertFalse(engine.STATE.exists())
        self.assertFalse(library.root().exists())

    def test_exact_round_trip_and_color_projection(self):
        raw=self.tmp/'project'
        self.cli('unpack',ORBIT,raw)
        self.assertFalse((raw/worldpack.OUTER).exists())
        copy=self.tmp/'copy.scenepack'
        self.cli('build',raw,copy)
        self.assertEqual(copy.read_bytes(),ORBIT.read_bytes())
        before=self.load(ORBIT,'before')
        colors=self.tmp/'colors.scenepack'
        result=distribute.write_copy(ORBIT,colors,mode='colors',expected=engine.fingerprint(before))
        self.assertEqual(result['format'],archive.FMT2)
        with zipfile.ZipFile(colors) as output:
            self.assertNotIn('base.scenepack',output.namelist())
            self.assertEqual({entry.create_system for entry in output.infolist()}, {3})
        self.assertEqual(set(self.load(colors,'colors')['components']),{'apps'})

    def test_full_copy_keeps_roles_and_assets(self):
        for mode in ['full','lite','clip']:
            file=self.tmp/(mode+'.scenepack')
            result=distribute.write_copy(BLOCK,file,mode=mode)
            self.assertEqual(result['format'],v4.FMT)
            data=self.load(file,mode)
            self.assertEqual(result['digest'],engine.fingerprint(data))
            orig=v4.validate(BLOCK)
            self.assertEqual(worldpack.public(data)['components'],orig['components'])
            with zipfile.ZipFile(file) as new,zipfile.ZipFile(BLOCK) as old:
                for slot in orig['files']:
                    if slot!=v4.BASE:self.assertEqual(new.read(slot),old.read(slot))

    def test_same_base_distinct_world_digest(self):
        initial=self.load(BLOCK,'original')
        alt=self.tmp/'second.scenepack'
        self.edit_outer(BLOCK,alt,lambda d:d['components']['launcher']['style'].update(spacing=18))
        second=self.load(alt,'alternate')
        self.assertEqual(worldpack.base(initial),worldpack.base(second))
        self.assertNotEqual(engine.fingerprint(initial),engine.fingerprint(second))
        self.assertNotEqual(worldpack.identity(initial),worldpack.identity(second))
        self.assertRaises(ValueError,self.cli,'use-world',alt,'--expect',engine.fingerprint(initial))
        self.assertFalse(engine.STATE.exists())
        self.assertFalse(library.root().exists())

    def test_required_boot_is_visible_but_blocks_every_write(self):
        item=self.tmp/'mandatory.scenepack'
        self.edit_outer(BLOCK,item,lambda d:d['components']['boot'].update(required=True))
        row=self.load(item,'check')
        self.assertEqual([r['key'] for r in worldpack.support(row) if r['blocked']],['boot'])
        self.assertRaisesRegex(ValueError,'boot',worldpack.can_apply,row,['desktop'])
        self.assertRaisesRegex(ValueError,'boot',worldpack.can_apply,row,['terminal'])
        if os.name=='nt':
            self.assertRaisesRegex(ValueError,'Mac',self.cli,'use-world',item,'--expect',engine.fingerprint(row))
            self.assertRaisesRegex(ValueError,'Mac',self.cli,'apply',item,'--only','terminal')
            self.assertRaisesRegex(ValueError,'Windows',library.add,item)
            self.assertFalse(engine.STATE.exists())
            return
        with self.assertRaisesRegex(ValueError,'boot'):
            self.cli('use-world',item,'--expect',engine.fingerprint(row))
        with self.assertRaisesRegex(ValueError,'boot'):
            self.cli('apply',item,'--only','terminal')
        self.assertFalse(engine.STATE.exists())
        saved=library.add(item)
        self.assertEqual(library.card(saved['key'])['selected'],[])
        self.assertEqual((library.path(saved['key'])/library.PACK).read_bytes(),item.read_bytes())

    def test_legacy_keeps_unchanged_identity(self):
        data=self.load(BASE,'base')
        self.assertEqual(worldpack.identity(data),data['files'][archive.FILES['desktop']]['sha256'])
        self.assertFalse(worldpack.support(data))
        out=self.tmp/'manual'
        out.mkdir()
        result=self.cli('world',BASE,out)
        self.assertEqual(engine.fingerprint(data),result['digest'])
        self.assertFalse((out/'World.json').exists())
        self.assertFalse(engine.STATE.exists())

    def test_no_downgrade_of_damaged_or_nested_world(self):
        bad=self.tmp/'tainted.scenepack'
        self.edit_outer(BLOCK,bad,lambda d:d['files'][v4.BASE].update(sha256='0'*64))
        self.assertRaises(ValueError,self.load,bad,'bad')
        self.assertEqual(list((self.tmp/'bad').iterdir()),[])
        def nested(d):
            d['files'][v4.BASE]=dict(bytes=BLOCK.stat().st_size,sha256=archive.digest(BLOCK))
        other=self.tmp/'nested.scenepack'
        self.edit_outer(BLOCK,other,nested)
        final=self.tmp/'invalid.scenepack'
        with zipfile.ZipFile(other) as src,zipfile.ZipFile(final,'x') as dest:
            for name in src.namelist():
                dest.writestr(name,BLOCK.read_bytes() if name==v4.BASE else src.read(name))
        self.assertRaises(ValueError,self.load,final,'nested')

    def test_quick_apply_scope_and_existing_choices(self):
        row=self.load(BLOCK,'base')
        key=engine.fingerprint(row)
        self.assertRaises(ValueError,engine.apply,row,self.tmp/'base',['desktop','terminal'],key,remember=BLOCK,quick=True)
        if os.name=='nt':
            self.assertRaisesRegex(ValueError,'Windows',library.add,BLOCK)
            self.assertRaisesRegex(ValueError,'Mac',self.cli,'use-world',BLOCK,'--expect',key)
            with self.assertRaisesRegex(ValueError,'Windows'):
                with engine.exclusive():
                    self.fail('Windows must not acquire a Mac state lock')
            self.assertFalse(engine.STATE.exists())
            return
        library.add(BLOCK)
        library.remember(key,['desktop','terminal'],False,False)
        def check_plan(m,root,keys,*args,**kwargs):
            self.assertEqual(keys,['desktop','bars'])
            return dict(rows=[dict(name=k,key=k,status='same') for k in keys])
        with patch.object(engine,'plan',side_effect=check_plan):
            response=self.cli('use-world',BLOCK,'--expect',key)
            self.assertEqual(response['changed'],[])
            self.assertEqual(library.card(key)['selected'],['desktop','terminal'])

    def test_missing_or_reused_preview_out_is_rejected(self):
        out=self.tmp/'out'
        out.mkdir()
        marker=out/'keep'
        marker.write_text('unchanged')
        self.assertRaises(ValueError,self.cli,'world',BLOCK,out)
        self.assertEqual(marker.read_text(),'unchanged')
        self.assertEqual(list(out.iterdir()),[marker])


    def test_layout_preview_keeps_native_assets_and_blocks_required_edges(self):
        source=self.tmp/'list.scenepack'
        m=layout_fixture.build(source,vertical=True)
        target=self.tmp/'ui'
        target.mkdir()
        view=self.cli('world',source,target)
        live=json.loads((target/worldpack.RECIPE).read_bytes())
        self.assertEqual(live['layout'],m['ui'])
        self.assertIn('assets/control.png',live['images'])
        self.assertEqual([r['key'] for r in view['roles'] if r['blocked']],['layout'])
        self.assertRaisesRegex(ValueError,'layout',worldpack.can_apply,self.load(source,'check'),['desktop'])
        if os.name=='nt':
            self.assertRaisesRegex(ValueError,'Mac',self.cli,'use-world',source,'--expect',view['digest'])
            self.assertRaisesRegex(ValueError,'Windows',library.add,source)
            self.assertFalse(engine.STATE.exists())
            return
        with self.assertRaisesRegex(ValueError,'layout'):
            self.cli('use-world',source,'--expect',view['digest'])
        self.assertFalse(engine.STATE.exists())
        card=library.add(source)
        self.assertEqual((library.path(card['key'])/library.PACK).read_bytes(),source.read_bytes())
        self.assertEqual(library.card(card['key'])['selected'],[])

    def test_optional_layout_survives_packaging_and_binds_approval(self):
        file=self.tmp/'option.scenepack'
        layout_fixture.build(file,required=False)
        content=self.load(file,'option')
        worldpack.can_apply(content,['desktop'])
        self.assertFalse(any(r['blocked'] for r in worldpack.support(content)))
        out=self.tmp/'expanded'
        self.cli('unpack',file,out)
        rebuilt=self.tmp/'rebuilt.scenepack'
        self.cli('build',out,rebuilt)
        self.assertEqual(rebuilt.read_bytes(),file.read_bytes())
        other=self.tmp/'other.scenepack'
        layout_fixture.build(other,vertical=True,required=False)
        identity=engine.fingerprint(content)
        self.assertRaises(ValueError,self.cli,'use-world',other,'--expect',identity)
        package=self.tmp/'export.scenepack'
        result=distribute.write_copy(file,package,mode='full',expected=identity)
        self.assertEqual(result['format'],v4.FMT5)
        self.assertEqual(v4.validate(package)['ui'],v4.validate(file)['ui'])
        with zipfile.ZipFile(package) as a,zipfile.ZipFile(file) as b:
            self.assertEqual(a.read('assets/control.png'),b.read('assets/control.png'))

    def test_layout_no_unknown_commands_paths_or_automatic_launch(self):
        source=self.tmp/'test.scenepack'
        layout_fixture.build(source)
        for index,bad in enumerate([dict(id='run'),dict(id='terminal',args='data'),dict(id='workspace',number=4),
                                    dict(id='open',surface='bar'),dict(id='open',surface='../path'),
                                    dict(id='preview_phase',phase='winter'),dict(id='close')]):
            broken=self.tmp/(str(index)+'.scenepack')
            self.edit_outer(source,broken,lambda m:m['ui']['surfaces']['bar']['root']['children'][2].update(action=bad))
            with self.assertRaises(ValueError):
                self.load(broken,str(index))
        for key in ['onLoad','timer','script','css','command','url']:
            tree=layout_fixture.tree()
            tree[key]='data'
            with self.assertRaises(ValueError):
                v4.layout_schema.validate(tree)
        self.assertFalse(engine.STATE.exists())

    def test_layout_limits_and_no_silent_projection(self):
        for failure in ['deep','wide','control','version','required','edge','image']:
            with self.subTest(failure=failure):
                tree=layout_fixture.tree()
                item=tree['surfaces']['apps']['root']
                if failure=='deep':
                    for i in range(13):
                        item['children'].append(dict(type='row',children=[]))
                        item=item['children'][-1]
                    item['children'].append(dict(type='spacer'))
                elif failure=='wide':item['children']+=[dict(type='spacer')]*128
                elif failure=='control':item['children'][1]['label']='a\n'
                elif failure=='version':tree['format']='scene.layout/2'
                elif failure=='required':tree['required']=1
                elif failure=='edge':tree['surfaces']['bar']['root']=dict(type='search',label='Search')
                else:tree['surfaces']['bar']['root']['children'][0]['asset']='../picture'
                with self.assertRaises(ValueError):
                    v4.layout_schema.validate(tree)

if __name__=='__main__':
    unittest.main()
