"""Check the creator-facing JSON schemas against the shipped example inputs."""
import copy
import json
from pathlib import Path
import unittest

try:
    from jsonschema import Draft202012Validator
except ImportError:
    Draft202012Validator = None

ROOT = Path(__file__).resolve().parents[1]
SCHEMAS = ROOT / 'skills/scene-pack/references'


@unittest.skipUnless(Draft202012Validator, 'Optional developer dependency: jsonschema')
class SceneSchemas(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.validator = {}
        for key in ('manifest', 'bars', 'items', 'palette'):
            schema = json.loads((SCHEMAS / (key + '.schema.json')).read_bytes())
            Draft202012Validator.check_schema(schema)
            cls.validator[key] = Draft202012Validator(schema)

    def test_both_example_sets(self):
        for home in (ROOT / 'demo/harbor', ROOT / 'examples/fontaine'):
            for key, name in (('items', 'items/items.json'), ('bars', 'bars/bars.json'),
                              ('palette', 'palette.json')):
                with self.subTest(home=home.name, component=key):
                    self.validator[key].validate(json.loads((home / name).read_bytes()))

    def test_single_component_unlock_does_not_imply_wallpaper_or_login(self):
        file = 'entry/clip.mp4'
        pack = dict(format='scene.pack/3', name='Example', id='example', version='1.0.0',
                    components={'entry': dict(container='mp4', events=['unlock'])},
                    files={file: dict(bytes=12345, sha256='a'*64)})
        validate = self.validator['manifest']
        validate.validate(pack)
        for events in (['unlock', 'login'], ['login'], ['lock'], ['unlock', 'beforePassword']):
            changed = copy.deepcopy(pack)
            changed['components']['entry']['events'] = events
            self.assertEqual(validate.is_valid(changed), events == ['unlock', 'login'])
        for changes in [dict(format='scene.pack/2'), dict(files={}),
                        dict(files={'entry/clip.mov': pack['files'][file]})]:
            self.assertFalse(validate.is_valid({**pack, **changes}))

    def test_art_and_file_rules_are_declarative(self):
        bars = self.validator['bars']
        bars.validate({'art': ['mark', 'top-dark']})
        for art in ([], ['mark', 'mark'], ['../top'], ['top-dark-dark']):
            self.assertFalse(bars.is_valid(dict(art=art)))
        rules = self.validator['items']
        for invalid in [{'tag': 'notes', 'path': '~/Desktop'}, {'script': 'arbitrary'}]:
            self.assertFalse(rules.is_valid({'format': 'scene.items/1', 'rules': {'text': invalid}}))


if __name__ == '__main__':
    unittest.main()
