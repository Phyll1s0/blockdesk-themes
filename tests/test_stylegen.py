"""Exercise the actual Skill authoring entry point and generated package reader."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT=Path(__file__).resolve().parents[1]
WRAPPER=ROOT/'skills/scene-pack/scripts/create_world.py'
PACK=ROOT/'skills/scene-pack/scripts/scene.py'

try:
    from PIL import Image
except ImportError:
    Image=None

@unittest.skipUnless(Image is not None,'optional creator requires Pillow')
class CreatorTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup);self.root=Path(temp.name)
        self.env=dict(os.environ,HOME=str(self.root),XDG_CONFIG_HOME=str(self.root/'cfg'),XDG_DATA_HOME=str(self.root/'data'))
    def cli(self,script,*args,ok=True):
        r=subprocess.run([sys.executable,'-I','-B',str(script),*map(str,args)],capture_output=True,text=True,env=self.env,timeout=90)
        if ok:
            self.assertEqual(r.returncode,0,r.stderr);return json.loads(r.stdout)
        self.assertNotEqual(r.returncode,0);return r.stderr
    def test_three_worlds_really_share_the_seven_component_format(self):
        rows=self.cli(WRAPPER,'list');self.assertEqual(set(rows),{'orbit','garden','atelier'})
        shapes=set();wallpapers=set()
        for style in rows:
            target=self.root/style; result=self.cli(WRAPPER,'create',target,'--style',style)
            pack=target/result['pack'];self.assertFalse(result['installed'])
            check=self.cli(PACK,'check',pack)['manifest'];self.assertEqual(check['format'],'scene.pack/3')
            self.assertEqual(set(check['components']),{'desktop','bars','items','finder','terminal','chrome','apps'})
            with zipfile.ZipFile(pack) as z:
                p=json.loads(z.read('apps/palette.json'));self.assertEqual(p['format'],'scene.colors/1')
                self.assertNotIn(str(self.root).encode(),z.read('manifest.json'))
                desk=json.loads(z.read('desktop/scene.json'));self.assertNotEqual(desk['png'],desk['nightPng'])
                self.assertNotIn(desk['png'],wallpapers);wallpapers.add(desk['png'])
                name='desktop/bar-terminal.png';self.assertEqual(z.read(check.get('aliases',{}).get(name,name)),(target/'assets/bar-terminal.png').read_bytes())
                self.assertTrue(check['components']['items']['icons'])
            with Image.open(target/'artwork-preview.jpg') as image:self.assertEqual(image.size,(1280,990))
            shapes.add(rows[style]['motif'])
            def luminance(hexcolor):
                rgb=[int(hexcolor[i:i+2],16)/255 for i in (1,3,5)]
                return sum(w*(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4) for w,c in zip((.2126,.7152,.0722),rgb))
            def contrast(a,b):
                lo,hi=sorted((luminance(a),luminance(b)));return (hi+.05)/(lo+.05)
            tokens=json.loads((target/'design-tokens.json').read_bytes())
            for role in tokens['phases'].values():
                self.assertGreaterEqual(min(contrast(role['ink'],role[key]) for key in ('base','surface')),4.5)
        self.assertEqual(len(shapes),3)
        self.assertFalse((self.root/'cfg').exists());self.assertFalse((self.root/'data').exists())
    def test_reproducible_recipe_and_scope(self):
        one=self.root/'one';two=self.root/'two'
        a=self.cli(WRAPPER,'create',one,'--style','garden','--seed',42,'--name','Reed Gate','--accent','#317999')
        b=self.cli(WRAPPER,'create',two,'--recipe',one/'recipe.json')
        self.assertEqual(a['sha256'],b['sha256'])
        self.assertEqual((one/a['pack']).read_bytes(),(two/b['pack']).read_bytes())
        previous=(one/'report.json').read_bytes()
        self.cli(WRAPPER,'create',one,'--style','atelier',ok=False)
        self.assertEqual((one/'report.json').read_bytes(),previous)
        self.assertFalse((self.root/'cfg').exists())
    @unittest.skipUnless((ROOT/'pack/skinpack_v4.py').is_file(),'v4 registry in integrated branch')
    def test_v4_component_art_and_exact_legacy_projection(self):
        target=self.root/'world';result=self.cli(WRAPPER,'create',target,'--style','atelier','--v4')
        self.assertTrue(result['v4_original_phase_art']);self.assertFalse(result['installed'])
        validator=ROOT/'pack/skinpack_v4.py';pack=target/result['v4_pack'];m=self.cli(validator,'validate',pack)
        self.assertEqual(m['format'],'scene.pack/4');self.assertFalse(m['components']['greeter']['required'])
        self.assertGreaterEqual(len(m['components']),12)
        with zipfile.ZipFile(pack) as z:
            refs=[m['components']['desktop']['variants'][phase]['assets']['background'] for phase in ('dawn','day','dusk','night')]
            self.assertEqual(len(set(refs)),4)
            self.assertEqual(len({z.read(name) for name in refs}),4)
            self.assertEqual(z.read('base.scenepack'),(target/result['pack']).read_bytes())
        compat=self.root/'compat.scenepack';report=self.cli(validator,'project',pack,compat)
        self.assertTrue(report['lossy']);self.assertEqual(set(report['lost_components']),set(m['components']))
        self.assertEqual(compat.read_bytes(),(target/result['pack']).read_bytes())

    def test_bad_recipe_rejected_without_output(self):
        file=self.root/'recipe.json';out=self.root/'out'
        for recipe in (
            {'format':'scene.creator/1','style':'garden','name':'bad','seed':-1,'accent':None},
            {'format':'scene.creator/1','style':'garden','name':'bad','seed':1,'accent':'not-color'},
            {'format':'scene.creator/1','style':'garden','name':'bad','seed':1,'accent':None,'exec':'never'},
        ):
            file.write_text(json.dumps(recipe));self.cli(WRAPPER,'create',out,'--recipe',file,ok=False);self.assertFalse(out.exists())
        file.write_text('{"format":"scene.creator/1","style":"garden","style":"orbit","name":"bad","seed":1,"accent":null}')
        self.cli(WRAPPER,'create',out,'--recipe',file,ok=False);self.assertFalse(out.exists())

if __name__=='__main__':unittest.main()
