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
