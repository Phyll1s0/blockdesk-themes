#!/usr/bin/env python3
"""Run python3 -B tests/chrome_export.py. All export, template checks and images stay in a temporary directory."""
import json
import os
import struct
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'pack'))
from scene_pack import png
from adapters import chrome
from archive import dump


class ChromeExport(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        paths = patch.multiple(chrome, OUT=self.root/'Packs/Chrome', LIVE=self.root/'mock-live')
        paths.start()
        self.addCleanup(paths.stop)
        self.source = self.root/'1.png'
        for i in range(1, 4):
            self.source.with_name(f'{i}.png').write_bytes(png((11, i, 33)))

    def export(self, **options):
        state = chrome.apply(self.source, options, self.root)
        self.key = state['key']
        self.folder = chrome.OUT/self.key
        self.index = self.folder.with_suffix('.json')

    def reject(self):
        with self.assertRaises(ValueError):
            chrome.verify_export(self.key)

    def test_blank_favicon_and_visible_management_marks(self):
        self.export()
        for part in ('theme','newtab','google-site'):
            folder=self.folder/part
            manifest=json.loads((folder/'manifest.json').read_bytes())
            self.assertEqual(set(manifest['icons']),{'16','32','48','128'})
            for size,name in manifest['icons'].items():
                self.assertEqual(struct.unpack('>II',(folder/name).read_bytes()[16:24]),(int(size),int(size)))
        page=self.folder/'newtab'
        self.assertIn('href="quiet.png"',(page/'index.html').read_text())
        self.assertEqual(chrome.verify_export(self.key),self.folder)
        (page/'quiet.png').write_bytes(png((22,33,44)))
        self.index.write_bytes(dump(chrome.tree(self.folder)))
        self.reject()

    def test_unmarked_export_is_still_verifiable_without_rewriting(self):
        self.key=chrome.identity(self.source,{})
        chrome.OUT.mkdir(parents=True,exist_ok=True)
        self.folder=chrome.OUT/self.key
        chrome._render(self.folder,self.source,{},icons=False)
        before=chrome.tree(self.folder)
        self.folder.with_suffix('.json').write_bytes(dump(before))
        self.assertEqual(chrome.verify_export(self.key),self.folder)
        self.assertEqual(before,chrome.tree(self.folder))
        self.assertFalse((self.folder/'newtab/quiet.png').exists())

    def test_preserves_gallery_modes_default_and_custom_palettes(self):
        colors = dict(accent='#FEDcab', base='#0a0b0c', ink='#bbaacc', signal='#FF9910', surface='#566677')
        for count in (1, 2, 3):
            for options in ({'images': count}, {'images': count, 'palette': colors}):
                with self.subTest(options=options):
                    self.export(**options)
                    before = chrome.tree(chrome.OUT)
                    self.assertEqual(chrome.verify_export(self.key), self.folder)
                    self.assertEqual(chrome.plan(self.source, options)['status'], 'same')
                    self.assertEqual(chrome.tree(chrome.OUT), before)
        self.assertFalse(chrome.LIVE.exists())

    def test_rejects_invalid_missing_and_renamed_keys(self):
        self.export()
        for key in (None, 0, '', '../' + self.key, 'A' * 20, 'g' * 20, '0' * 19, self.key + '\n', '0' * 20):
            with self.subTest(key=key), self.assertRaises(ValueError):
                chrome.verify_export(key)
        self.key = '0' * 20
        self.folder.rename(chrome.OUT/self.key)
        self.index.rename(chrome.OUT/(self.key + '.json'))
        self.reject()

    def test_browser_cache_is_allowed_only_for_original_theme_and_undo(self):
        self.export()
        path = self.folder/'theme'/'Cached Theme.pak'
        payload = struct.pack('<IIHHHIHI', 5, 0, 1, 0, 9, 24, 0, 28) + b'data'
        path.write_bytes(payload)
        self.assertEqual(chrome.verify_export(self.key),self.folder)
        self.assertEqual(chrome.plan(self.source,{})['status'],'same')
        extra = self.folder/'newtab'/path.name
        extra.write_bytes(payload)
        self.reject()
        extra.unlink()
        path.write_bytes(payload[:-1])
        self.reject()
        path.unlink()
        path.symlink_to(self.source)
        self.reject()
        path.unlink()
        path.write_bytes(payload)
        chrome.undo({},self.root)
        self.assertFalse(self.folder.exists())
        self.assertEqual((self.root/'chrome-export/theme'/path.name).read_bytes(),payload)

    def test_rejects_missing_corrupt_or_duplicate_index(self):
        self.export()
        self.index.unlink()
        self.reject()
        for content in (b'{}', b'not json', b'{"a":1,"a":2}', b'x' * 65537):
            self.index.write_bytes(content)
            self.reject()

    def test_modified_script_is_rejected_even_with_updated_index(self):
        self.export(images=3)
        (self.folder/'newtab/tab.js').write_text('// modified')
        self.reject()
        self.index.write_bytes(dump(chrome.tree(self.folder)))
        self.reject()
        self.assertEqual(chrome.plan(self.source, {'images': 3})['status'], 'blocked')

    def test_rejects_forged_permissions_even_with_updated_index(self):
        self.export()
        for part in ('theme', 'newtab', 'google-site'):
            with self.subTest(part=part):
                path = self.folder/part/'manifest.json'
                original = path.read_bytes()
                config = json.loads(original)
                config['permissions'] = ['tabs']
                path.write_bytes(dump(config))
                self.index.write_bytes(dump(chrome.tree(self.folder)))
                self.reject()
                path.write_bytes(original)

    def test_rejects_changed_asset_style_or_markup_with_updated_index(self):
        self.export(images=2)
        for relative in ('newtab/index.html', 'newtab/palette.css', 'google-site/home.css',
                         'newtab/eclipse.png', 'theme/scene.png', 'google-site/scene.png'):
            with self.subTest(relative=relative):
                path = self.folder/relative
                original = path.read_bytes()
                path.write_bytes(png((8, 9, 10)) if path.suffix == '.png' else original + b'/* edited */')
                self.index.write_bytes(dump(chrome.tree(self.folder)))
                self.reject()
                path.write_bytes(original)

    def test_rejects_links_at_each_level_even_when_contents_match(self):
        self.export()
        for path in (chrome.OUT.parent, chrome.OUT, self.folder, self.index, self.folder/'newtab',
                     self.folder/'newtab/scene.png', self.folder/'newtab/tab.js', self.folder/'theme/manifest.json'):
            with self.subTest(path=path):
                saved = path.rename(self.root/'saved')
                path.symlink_to(saved)
                try:
                    self.reject()
                finally:
                    path.unlink()
                    saved.rename(path)
        self.assertEqual(chrome.verify_export(self.key), self.folder)

    def test_rejects_unindexed_directory_dangling_link_fifo_and_hardlink(self):
        self.export()
        extra = self.folder/'newtab/unexpected'
        extra.mkdir()
        self.reject()
        extra.rmdir()
        extra.symlink_to(self.root/'missing')
        self.reject()
        extra.unlink()
        js = self.folder/'newtab/tab.js'
        os.link(js, self.root/'outside')
        self.reject()
        js.unlink()
        os.mkfifo(js)
        self.reject()


if __name__ == '__main__':
    unittest.main()
