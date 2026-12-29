"""Verify that separate desktop helper processes agree after changing themes."""
import copy
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid


def exercise(helper, stage, other):
    home = stage / 'home'
    if not home.is_dir() or home.resolve().parent != stage or home != Path(os.environ.get('CFFIXED_USER_HOME', '.')).resolve():
        raise RuntimeError('Run the bridge test from tests/studio.sh with an isolated home.')
    skins = home / 'Library/Application Support/Blockdesk Workshop/Skins'
    skins.mkdir(parents=True, exist_ok=False)
    current = skins / 'Active.blockskin'
    # Unique whitespace also gives these fixtures IDs that cannot be confused
    # with a live selection in case a platform ignores the home override.
    first = stage / 'Tidal-Radio.blockskin'
    padding = bytes(b' \n\t\r'[n % 4] for n in os.urandom(64))
    a = first.read_bytes() + b'\n ' + padding
    b = other.read_bytes() + b'\n\n' + padding
    current.write_bytes(a)
    second = stage / 'verified.blockskin'
    second.write_bytes(b)
    env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home))

    def call(target='active', new=None, reject=False):
        command = '--design-read' if new is None else '--design-write'
        output = subprocess.run([helper, command, target], env=env, timeout=15, capture_output=True,
                                input=json.dumps(new, ensure_ascii=False).encode() if new else b'')
        if reject:
            assert output.returncode == 2 and not output.stdout
            return
        assert output.returncode == 0, output.stderr.decode(errors='replace')[-240:]
        return json.loads(output.stdout)

    clean = call()
    if clean['id'] != hashlib.sha256(a).hexdigest() or clean['revision'] != 'default':
        raise RuntimeError('The helper did not use the isolated home, refusing to write.')
    other_clean = call(second)
    assert other_clean['id'] == hashlib.sha256(b).hexdigest() and other_clean['revision'] == 'default'
    stars, bubbles = copy.deepcopy(clean), copy.deepcopy(other_clean)
    stars['design']['appearance']['tuning'].update(style='stars', look='night', speed=0.65)
    bubbles['design']['appearance']['tuning'].update(style='bubbles', look='auto', density=1.35, speed=0.85)
    bubbles['design']['appearance']['dockSize'] = 62
    bubbles['design']['colors']['accent'] = 0x7DDEFA
    b_saved = call(second, bubbles)
    assert call() == clean and call(second) == b_saved
    a_saved = call(new=stars)
    assert call() == a_saved and call(second) == b_saved
    call(new=clean, reject=True)
    call(new=b_saved, reject=True)
    current.write_bytes(b)
    assert call() == b_saved and b_saved['design'] == bubbles['design']
    call(new=a_saved, reject=True)
    current.write_bytes(a)
    assert call() == a_saved and a_saved['design'] == stars['design']
    assert current.read_bytes() == a and second.read_bytes() == b
    print('PASS · helper process isolation, pre-import save, A → B → A, stale editor rejection')


if __name__ == '__main__':
    binary, stage, other = (Path(arg).resolve(strict=True) for arg in sys.argv[1:])
    # CFFIXED_USER_HOME redirects the active file but cfprefsd can still use
    # the real account's preferences. Launch a uniquely named, unbundled copy
    # so UserDefaults.standard cannot touch the installed app's domain.
    domain = 'studio.test.bridge.' + str(uuid.uuid4())
    probe = stage / domain
    shutil.copy(binary, probe)
    try:
        exercise(probe, stage, other)
    finally:
        subprocess.run(['/usr/bin/defaults', 'delete', domain], capture_output=True)
