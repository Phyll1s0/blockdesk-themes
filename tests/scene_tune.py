#!/usr/bin/env python3
"""Exercise the CLI against an isolated, fake desktop helper. Never run the installed app."""
import json
import os
import plistlib
from pathlib import Path
import subprocess
import tempfile
import unittest


class TuneCLI(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        app = root / '离线测试 景匣.app'
        source = (Path(__file__).resolve().parents[1] / 'scripts/scenepack').read_text()
        source = source.replace('/Applications/景匣.app', str(app))
        self.assertNotIn('/Applications/', source)
        self.cli = root / 'scenepack'
        self.cli.write_text(source)
        engine = app / 'Contents/Resources/Engine/pack.py'
        engine.parent.mkdir(parents=True)
        engine.touch()
        (app/'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleShortVersionString':'9.8.7'}))
        helper = app / 'Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop'
        helper.parent.mkdir(parents=True)
        self.status = helper.with_name('status.json')
        self.calls = helper.with_name('calls.jsonl')
        self.current = dict(look='auto', style='stars', density=1.5, speed=1.1, ripple=False, glow=True)
        self.status.write_text(json.dumps(dict(running=False, enabled=False, tuning=self.current)))
        helper.write_text(r'''#!/usr/bin/python3 -I
import json, sys
from pathlib import Path
here = Path(__file__).parent
args = sys.argv[1:]
with (here / "calls.jsonl").open("a") as f:
    print(json.dumps(args), file=f)
if args == ["--motion-status"]:
    print((here / "status.json").read_text())
elif len(args) in (2, 3) and args[0] == "--tune":
    print(json.dumps(dict(tuning=json.loads(args[1]), enabled=False, running=False)))
else:
    sys.exit(91)
''')
        helper.chmod(0o700)

    def run_tune(self, *args, expected=0):
        self.calls.unlink(missing_ok=True)
        env = dict(os.environ, desktop='/bin/false', SCENEPACK_DESKTOP='/bin/false')
        result = subprocess.run(['/bin/bash', str(self.cli), 'tune', *args],
                                text=True, capture_output=True, timeout=10, env=env)
        self.assertEqual(result.returncode, expected, result.stderr)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()] if self.calls.exists() else []
        return calls, result.stdout

    def test_mac_version_uses_bundle_without_launching_desktop(self):
        for option in ('version','--version','-V'):
            reply=subprocess.check_output(['/bin/bash',self.cli,option],text=True,timeout=5)
            self.assertEqual(reply.strip(),'景匣 Mac 9.8.7')
        self.assertFalse(self.calls.exists())

    def test_partial_update_while_stopped(self):
        calls, output = self.run_tune('--look=night', '--ripple', 'on')
        self.assertEqual(calls[0], ['--motion-status'])
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[1][0], '--tune')
        wanted = dict(self.current, look='night', ripple=True)
        self.assertEqual(json.loads(calls[1][1]), wanted)
        self.assertEqual(json.loads(output), dict(tuning=wanted, enabled=False, running=False))

    def test_current_identity_guards_against_a_theme_switch(self):
        status=json.loads(self.status.read_text())
        status.update(themeID="a"*64,revision="default")
        self.status.write_text(json.dumps(status))
        calls,_=self.run_tune("--density","1.4")
        self.assertEqual(calls[1][-1],"a"*64+":default")
        status["themeID"]="../../not-a-theme"
        self.status.write_text(json.dumps(status))
        calls,_=self.run_tune("--density","1.4",expected=1)
        self.assertEqual(calls,[["--motion-status"]])

    def test_all_flags_and_bounds(self):
        for density, speed in [(0.25, 2), (2, 0.5), (1.2, 0.9)]:
            calls, _ = self.run_tune('--look', 'day', '--style', 'bubbles', '--density', str(density),
                                     '--speed', str(speed), '--ripple', 'on', '--glow', 'off')
            self.assertEqual(json.loads(calls[1][1]), dict(look='day', style='bubbles', density=density,
                                                         speed=speed, ripple=True, glow=False))

    def test_usage_and_bad_arguments_do_not_invoke_helper(self):
        calls, help_text = self.run_tune('--help')
        self.assertFalse(calls)
        self.assertIn('--glow', help_text)
        for args in [[], ['--look', 'dark'], ['--style', 'unknown'], ['--density', '0.249'],
                     ['--speed', '0.49'], ['--speed', '2.0001'], ['--density', 'nan'], ['--speed=inf'],
                     ['--glow', 'yes'], ['--ripple'], ['--look', 'auto', '--look=night'],
                     ['--style', 'stars', '--desktop', '/bin/false'], ['--g', 'on']]:
            with self.subTest(args=args):
                calls, _ = self.run_tune(*args, expected=2)
                self.assertFalse(calls)

    def test_unreadable_status_never_overwrites_preferences(self):
        for raw in ['malformed', '{}', '{"tuning": null}', '{"tuning": {"speed": 1}}',
                    json.dumps(dict(tuning=dict(self.current, density=True))),
                    json.dumps(dict(tuning=dict(self.current, unknown='value')))]:
            with self.subTest(raw=raw):
                self.status.write_text(raw)
                calls, _ = self.run_tune('--speed=1', expected=1)
                self.assertEqual(calls, [['--motion-status']])


if __name__ == '__main__':
    unittest.main()
