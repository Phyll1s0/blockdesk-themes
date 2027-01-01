"""Offline release checks. No publishing, installed app, GitHub account or running desktop."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import release_macos as release
sys.path.pop(0)


class MacRelease(unittest.TestCase):
    def test_channel_and_arch(self):
        tag, app, skill = release.asset_names('1.11.0', {'arm64'})
        self.assertEqual(tag, 'macos-v1.11.0')
        self.assertEqual(app, 'ScenePack-macOS-1.11.0-arm64.zip')
        self.assertEqual(skill, 'ScenePack-Skill-macOS-1.11.0.zip')
        self.assertTrue(release.asset_names('1.11.0', {'x86_64'})[1].endswith('-x86_64.zip'))
        for invalid in ('v1.2.3', '1.2', '1.2.3-beta', '01.2.3', '1.2.3/..', '1.0000001.1', '1.0.١'):
            with self.subTest(invalid), self.assertRaises(ValueError):
                release.asset_names(invalid, {'arm64'})
        for archs in (set(), {'arm64e'}, {'arm64', 'other'}):
            with self.assertRaises(ValueError):
                release.asset_names('1.11.0', archs)

    @unittest.skipUnless(sys.platform == 'darwin', 'Requires Apple Swift toolchain')
    def test_mac_updater_recognizes_released_names(self):
        with tempfile.TemporaryDirectory() as temp:
            check = Path(temp) / 'release'
            subprocess.run(['xcrun', 'swiftc', ROOT / 'pack/StudioReleases.swift',
                            ROOT / 'tests/mac_release.swift', '-o', check], check=True)
            tag, app, skill = release.asset_names('1.11.0', {'arm64'})
            universal = release.asset_names('1.11.0', {'arm64', 'x86_64'})[1]
            subprocess.run([check, tag, app, skill, universal], check=True)

    def test_skill_zip_matches_app_and_worktree(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            engine, folder, archive = root / 'Engine', root / 'scene-pack', root / 'scene-pack.zip'
            for name in ('Engine/pack.py', 'Engine/preview/Scene/Model.swift', 'Engine/starter/world.json',
                         'scene-pack/scripts/pack.py', 'scene-pack/scripts/preview/Scene/Model.swift',
                         'scene-pack/assets/world/world.json', 'scene-pack/scripts/scene.py', 'scene-pack/SKILL.md'):
                path = root / name
                path.parent.mkdir(exist_ok=True, parents=True)
                path.write_text(path.name)
            with zipfile.ZipFile(archive, 'w') as z:
                for path in folder.rglob('*'):
                    z.write(path, path.relative_to(root))
            release.verify_skill(archive, engine, folder)
            for file in (engine / 'pack.py', engine / 'preview/Scene/Model.swift',
                         engine / 'starter/world.json', folder / 'SKILL.md'):
                file.write_text('old')
                with self.subTest(file.name), self.assertRaises(ValueError):
                    release.verify_skill(archive, engine, folder)
                file.write_text(file.name)
            with zipfile.ZipFile(archive, 'a') as z:
                z.writestr('scene-pack/extra.txt', 'out of scope')
            with self.assertRaises(ValueError):
                release.verify_skill(archive, engine, folder)


if __name__ == '__main__':
    unittest.main()
