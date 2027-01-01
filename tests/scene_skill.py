"""Exercise the source Skill and optionally its unzipped distribution as a user would."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'skills/scene-pack'


class SkillTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()
        self.roots = [SOURCE]
        if os.environ.get('SCENEPACK_TEST_SKILL'):
            self.roots.append(Path(os.environ['SCENEPACK_TEST_SKILL']).resolve())

    def run_cli(self, skill, *args, expected_status=0):
        cli = skill / 'scripts/scene.py'
        env = dict(os.environ, HOME=str(self.home), USERPROFILE=str(self.home), CFFIXED_USER_HOME=str(self.home))
        result = subprocess.run([sys.executable, '-I', '-B', cli, *args], env=env, cwd=self.home,
                                timeout=90, capture_output=True, encoding='utf-8', check=False)
        self.assertEqual(result.returncode, expected_status, (result.stdout + result.stderr)[-300:])
        return json.loads(result.stdout)

    def rejected(self, skill, message, *args):
        env = dict(os.environ, HOME=str(self.home), CFFIXED_USER_HOME=str(self.home))
        result = subprocess.run([sys.executable, '-IB', skill/'scripts/scene.py', *args],
                                env=env, cwd=self.home, timeout=90, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr+result.stdout)

    def test_author_path_and_private_preview(self):
        for i,skill in enumerate(self.roots):
            folder=self.home/f'小屋{i}'
            init=self.run_cli(skill,'init',folder,'--world')
            self.assertCountEqual(init['included'],[p.name for p in folder.iterdir()])
            self.assertIn('palette.json',init['included'])
            dest=self.home/f'预览{i}.scenepack'
            result=self.run_cli(skill,'make',folder,dest)
            self.assertEqual(result['format'],'scene.pack/4')
            self.assertEqual(result['notes'],[])
            info=self.run_cli(skill,'inspect',dest)
            self.assertFalse(info['applied'])
            self.assertEqual(info['appIcons'],'system')
            self.assertNotIn('warnings',info)
            self.assertEqual(len(info['hotspots']),5)
            self.assertEqual(len(info['launcher']),4)
            self.assertEqual({p['inventory'] for p in info['launcher'].values()},{'hotbar'})
            self.assertNotIn(str(self.home),json.dumps(info,ensure_ascii=False))
            self.assertEqual(info['launcher']['dawn']['style']['font']['effective'],'mono')
            self.assertFalse(any(r['blocked'] for r in info['roles']))
            readback=self.home/f'world{i}'
            self.assertEqual(self.run_cli(skill,'world',dest,readback)['digest'],info['digest'])
            self.rejected(skill,'新的或空的','world',dest,readback)
            self.rejected(skill,'已有文件','init',folder,'--world')
            self.assertEqual(info['digest'],self.run_cli(skill,'inspect',dest)['digest'])

    def test_seven_files_and_role_diff(self):
        for i,skill in enumerate(self.roots):
            folder=self.home/f'棚屋{i}'
            prior=self.home/f'旧{i}.scenepack'
            current=self.home/f'新{i}.scenepack'
            result=self.run_cli(skill,'init',folder,'--world','--minimal')
            self.assertCountEqual(result['included'],['dawn.png','day.png','dusk.png','night.png',
                                                      'zones.json','world.json','bars.json'])
            self.run_cli(skill,'make',folder,prior)
            self.assertEqual(self.run_cli(skill,'inspect',prior)['components'],['bars','desktop'])
            # Same config and paths, different picture only in the outer layer.
            (folder/'dusk.png').write_bytes((folder/'dawn.png').read_bytes())
            self.run_cli(skill,'make',folder,current)
            diff=self.run_cli(skill,'inspect',current,'--against',prior)['comparison']
            self.assertEqual(diff['base']['same'],['bars','desktop'])
            self.assertEqual(diff['world']['changed'],['desktop'])
            self.assertNotIn('launcher',diff['world']['missing'])
            self.assertEqual(diff['settings']['changed'],[])

    def test_v6_local_play_recipe_roundtrip_and_unsafe_fields(self):
        for i,skill in enumerate(self.roots):
            folder=self.home/f"play-{i}"
            self.run_cli(skill,"init",folder,"--world")
            recipe=folder/"world.json"
            row=json.loads(recipe.read_bytes());row["format"]="scene.pack/6"
            row["play"]=dict(format="scene.play/1",module="garden",required=False,plots=6,growth_seconds=12,fishing_seconds=5,
                             palette=dict(grass="#43695A",soil="#926645",water="#487C82",crop="#D4DCA0",highlight="#F2C976"))
            recipe.write_text(json.dumps(row))
            pack=self.home/f"play-{i}.scenepack"
            self.run_cli(skill,"make",folder,pack)
            self.assertEqual(self.run_cli(skill,"check",pack)["manifest"]["format"],"scene.pack/6")
            with zipfile.ZipFile(pack) as z:
                self.assertEqual(json.loads(z.read("manifest.json"))["play"],row["play"])
            row["play"]["script"]="unknown executable"
            recipe.write_text(json.dumps(row))
            bad=self.home/f"bad-play-{i}.scenepack"
            self.run_cli(skill,"make",folder,bad,expected_status=1)
            self.assertFalse(bad.exists())

    def test_launch_layer_override_and_duplicate_warning(self):
        for i,skill in enumerate(self.roots):
            folder=self.home/f'夜色{i}'
            self.run_cli(skill,'init',folder,'--world')
            grid=folder/'bar-grid.png'
            grid.unlink()
            (folder/'bar-home.png').write_bytes((folder/'lamp.png').read_bytes())
            recipe=json.loads((folder/'world.json').read_bytes())
            recipe['components']['launcher']['style']['spacing']=8
            (folder/'world.json').write_text(json.dumps(recipe))
            dest=self.home/f'重复{i}.scenepack'
            self.run_cli(skill,'make',folder,dest)
            info=self.run_cli(skill,'inspect',dest)
            self.assertTrue(info['dockButtons']['dusk']['identical'])
            self.assertIn('bar-grid.png',info['warnings'][0])
            self.assertEqual(info['launcher']['day']['style']['spacing']['state'],'fallback')
            grid.write_bytes((skill/'assets/world/bar-grid.png').read_bytes())
            fixed=self.home/f'分开{i}.scenepack'
            self.run_cli(skill,'make',folder,fixed)
            report=self.run_cli(skill,'inspect',fixed,'--against',dest)
            self.assertNotIn('warnings',report)
            self.assertEqual(report['comparison']['base']['changed'],['bars'])
            self.assertEqual(report['comparison']['world']['changed'],[])

    def test_world_author_errors_leave_no_partial_pack(self):
        for i,skill in enumerate(self.roots):
            folder=self.home/f'灯火{i}'
            dest=self.home/f'灯火{i}.scenepack'
            self.run_cli(skill,'init',folder,'--world')
            file=folder/'appearance.json'
            original=file.read_bytes()
            motion=json.loads(original)
            for key,low in [('density','0.25'),('speed','0.5')]:
                motion['tuning'][key]=0.1
                file.write_text(json.dumps(motion))
                self.rejected(skill,'tuning.'+key+' 应在 '+low,'make',folder,dest)
                motion=json.loads(original)
            file.write_bytes(original)
            (folder/'dawn.png').unlink()
            self.rejected(skill,'dawn.png','make',folder,dest)
            (folder/'dawn.png').symlink_to(folder/'dusk.png')
            self.rejected(skill,'不能使用链接','make',folder,dest)
            self.assertFalse(dest.exists())

    def test_launcher_preserves_spaces_and_exit_status(self):
        for index, skill in enumerate(self.roots):
            folder = self.home / f'海岸 来信 {index}'
            self.run_cli(skill, 'init', folder)
            self.assertTrue((folder / 'palette.json').is_file())
            # A second init must report the engine's refusal to overwrite the folder.
            self.assertIn('error', self.run_cli(skill, 'init', folder, expected_status=1))

    @unittest.skipUnless(os.name == 'nt', 'Windows command dispatch')
    def test_windows_rejects_mac_integrations_before_reading_posix_state(self):
        for skill in self.roots:
            for args in [('connection', 'google'), ('google', '--prepare'), ('wallpaper', 'restore')]:
                with self.subTest(command=args):
                    error = self.run_cli(skill, *args, expected_status=1)['error']
                    self.assertIn('Mac', error)
                    self.assertNotIn('geteuid', error)
        self.assertFalse((self.home / 'Library').exists())

    def test_bundled_references_and_prompt(self):
        for skill in self.roots:
            for file in [skill / 'SKILL.md', *sorted((skill / 'references').glob('*.md'))]:
                for ref in re.findall(r'\]\(([^)#\s]+)(?:#[^)]*)?\)', file.read_text(encoding='utf8')):
                    if '://' not in ref:
                        self.assertTrue((file.parent / ref).is_file(), (file.name, ref))
            self.assertIn('$scene-pack',(skill/'agents/openai.yaml').read_text(encoding='utf8'))
            self.assertIn('通用', (skill / 'SKILL.md').read_text(encoding='utf8'))
            for name in ['manifest', 'palette', 'bars', 'items']:
                schema = json.loads((skill / 'references' / (name + '.schema.json')).read_bytes())
                self.assertFalse(schema['additionalProperties'])

    def test_design_share_read_and_no_install(self):
        equivalent = []
        for index, skill in enumerate(self.roots):
            dest = self.home / str(index)
            dest.mkdir()
            file, colors = dest / '原包.scenepack', dest / '配色.scenepack'
            args = ['--id','harbor','--name','港口','--palette',ROOT/'demo/harbor/palette.json',
                    '--finder', ROOT/'demo/art/finder-day.png','--finder-dark', ROOT/'demo/art/finder.png']
            self.run_cli(skill,'design',file,*args)
            self.run_cli(skill,'share',file,colors,'--mode','colors')
            info=self.run_cli(skill,'colors',colors)
            self.assertEqual(info['format'],'scene.pack/2')
            self.assertEqual(info['components'],['apps'])
            self.assertLess(info['bytes'],2500)
            self.assertGreaterEqual(min(info['contrast']['reading'].values()),4.5)
            self.assertEqual(self.run_cli(skill,'check',file)['manifest']['license'],'local-only')
            plan=self.run_cli(skill,'plan',colors,'--only','apps','--targets','common')
            self.assertEqual(plan['rows'][0]['status'],'ready')
            self.assertEqual(plan['digest'],info['digest'])
            with zipfile.ZipFile(colors) as archive:
                self.assertEqual(set(archive.namelist()),{'manifest.json','apps/palette.json'})
                self.assertNotIn(bytes(self.home),archive.read('manifest.json'))
            if os.name == 'nt':
                self.assertIn('Mac', self.run_cli(skill, 'library', 'list', expected_status=1)['error'])
            else:
                self.assertEqual(self.run_cli(skill,'library','list')['themes'],[])
            self.assertFalse((self.home / 'Library/Application Support/Blockdesk Workshop').exists())
            equivalent.append(colors.read_bytes())
        self.assertEqual(equivalent[0],equivalent[-1])

    def test_create_portable_theme_from_two_png_files(self):
        files=self.home/'素材'
        files.mkdir()
        icon=(ROOT/'examples/fontaine/items/icon-folder.png').read_bytes()
        (files/'icon-folder.png').write_bytes(icon)
        (files/'bar-home.png').write_bytes((ROOT/'demo/harbor/bars/bar-home.png').read_bytes())
        for n,skill in enumerate(self.roots):
            dest=self.home/('custom'+str(n)+'.scenepack')
            self.run_cli(skill,'make',files,dest)
            data=self.run_cli(skill,'check',dest)['manifest']
            self.assertEqual(data['format'],'scene.pack/3')
            self.assertEqual(data['components'],{'items':{'icons':['folder']},'bars':{'art':['home']}})
            self.assertNotIn('apps',data['components'])
            with zipfile.ZipFile(dest) as z:
                self.assertEqual(z.read('finder/icon-folder.png'),icon)
                self.assertNotIn(bytes(self.home),z.read('finder/items.json'))
                self.assertNotIn(bytes(self.home),z.read('desktop/bars.json'))
            slim=self.home/('only'+str(n)+'.scenepack')
            self.run_cli(skill,'share',dest,slim,'--mode','full','--no-items')
            self.assertEqual(list(self.run_cli(skill,'check',slim)['manifest']['components']),['bars'])
            if os.name == 'nt':
                self.assertIn('Mac', self.run_cli(skill, 'library', 'add', slim, expected_status=1)['error'])
                self.assertFalse((self.home / 'Library').exists())
            else:
                self.run_cli(skill,'library','add',slim)
                self.assertTrue(self.run_cli(skill,'library','list')['themes'][0]['hasCover'])
            self.assertEqual(self.run_cli(skill,'history')['items'],[])

    def test_color_only_demo_is_reproducible(self):
        for skill in self.roots:
            output=self.home / ('fontaine-'+str(self.roots.index(skill))+'.scenepack')
            scheme=ROOT/'examples/fontaine/palette.json'
            self.run_cli(skill,'design',output,'--id','fontaine-colors','--name','枫丹 · 湖光',
                         '--version','1.7.0','--license','MIT','--palette',scheme)
            self.assertLess(output.stat().st_size,2200)
            self.assertEqual(self.run_cli(skill,'colors',output)['colors'],json.loads(scheme.read_bytes()))
            codes=self.run_cli(skill,'codes',scheme)
            self.assertTrue(codes['dark']['codex'].startswith('codex-theme-v1:'))
            self.assertEqual(len(codes['light']['slack'].split(',')),4)


if __name__=='__main__':
    unittest.main()
