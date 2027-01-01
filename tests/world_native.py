"""Real Swift selection + art journal + quick switch in an isolated home on macOS.
Never starts a desktop. Only the running-state probe is stubbed.
"""
from pathlib import Path
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import uuid
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]


def exercise(app, root, code, domain, workspaces=None):
    home=root/'home'
    (home/'Library/Preferences').mkdir(parents=True)
    os.environ.update(HOME=str(home),CFFIXED_USER_HOME=str(home))
    sys.path.insert(0,str(code))
    import archive, engine, library, pack, worldpack, uninstall
    from adapters import desktop

    assert desktop.SKINS.is_relative_to(home) and engine.STATE.is_relative_to(home)
    helper=root/'Test.app'
    shutil.copytree(app/'Contents/Helpers/SceneDesktop.app',helper)
    plist=helper/'Contents/Info.plist'
    meta=plistlib.loads(plist.read_bytes())
    meta['CFBundleIdentifier']=domain
    plist.write_bytes(plistlib.dumps(meta))
    subprocess.run(['/usr/bin/codesign','--force','--sign','-','--timestamp=none',
                    '--identifier',domain,str(helper)],check=True)
    exe=helper/'Contents/MacOS/Workshop'
    desktop.ENGINE=exe
    desktop.BUNDLED=helper/'Contents/Resources/Sixth.blockskin'
    assert exe.resolve().is_relative_to(root)
    original=desktop.call

    def safe(*args):
        if args==('--host-state','--check-location'):
            return 'running'
        assert args[0] in ('--check-skin','--apply-skin'),args
        return original(*args)

    def run(*args):
        with patch.object(sys,'argv',['pack.py',*map(str,args)]):
            return pack.run(pack.args())

    desktop.call=safe
    desktop.SKINS.mkdir(parents=True)
    seed=(app/'Contents/Resources/Tidal-Radio.blockskin').read_bytes()+b' \n\t'+b' '*int(uuid.uuid4().hex[:2],16)
    desktop.ACTIVE.write_bytes(seed)
    check=json.loads(subprocess.check_output([exe,'--design-read','active']))
    assert check['id']==hashlib.sha256(seed).hexdigest(), 'Home override ignored. Aborting.'
    original_state=desktop.snapshot()
    examples=app/'Contents/Resources/Worlds'
    a=examples/'Blockwild-Wayfarer-v4.scenepack'
    b=examples/'garden-v4.scenepack'
    c=app/'Contents/Resources/Tidal-Radio.scenepack'
    sys.path.append(str(ROOT/'tests'))
    import layout_fixture
    if workspaces is not None:
        import workspace_native
        workspace_native.exercise(root,home,run,*workspaces)
        return
    v5=root/'optional.scenepack'
    layout_fixture.build(v5,required=False,base=a)
    targets=[a,v5,b,c,a]
    transactions=[]
    previous=original_state
    companion=desktop.SKINS/worldpack.RECIPE
    for number,file in enumerate(targets):
        folder=root/('snapshot'+str(number))
        folder.mkdir()
        result=run('world',file,folder)
        before=desktop.snapshot()
        assert before==previous
        digest=result['digest']
        preview=run('plan',file,'--only','desktop','bars')
        assert preview['digest']==digest and all(r['status'] in ('ready','same') for r in preview['rows']),preview
        assert desktop.snapshot()==before
        reply=run('use-world',file,'--expect',digest)
        assert reply['complete'] and set(reply['changed'])<={'desktop','bars'},reply
        transactions.append((reply['transaction'],before))
        assert library.card(digest)['selected']==['desktop','bars']
        assert (library.path(digest)/library.PACK).read_bytes()==file.read_bytes()
        actual=json.loads(subprocess.check_output([exe,'--design-read','active']))
        assert actual['id']==archive.digest(folder/'verified.blockskin')
        assert companion.exists()==(file!=c)
        if file != c:
            assert companion.read_bytes()==(folder/worldpack.RECIPE).read_bytes()
            assert json.loads(companion.read_bytes())['desktopID']==actual['id']
        previous=desktop.snapshot()
        print('PASS ·',file.name,'journal, active skin, original bytes and recipe')
    for trans,before in reversed(transactions):
        run('undo',trans)
        assert desktop.snapshot()==before, (desktop.snapshot(),before)
        stored=engine.HISTORY/trans
        uninstall._verify_contents(stored,uninstall._read_transaction(stored))
    assert desktop.snapshot()==original_state
    assert len(library.listing()['themes'])==4
    print('PASS · A → optional v5 → B → legacy → A → reverse all five, native profiles and undo journals')


if __name__=='__main__':
    assert sys.platform=='darwin'
    app=Path(sys.argv[1]).resolve(strict=True)
    domain='studio.test.scenepack.worlds.'+uuid.uuid4().hex
    with tempfile.TemporaryDirectory() as tmp:
        try:
            assert len(sys.argv) in (2,4,5)
            pair=[Path(s).resolve(strict=True) for s in sys.argv[2:]] if len(sys.argv)>=4 else None
            exercise(app,Path(tmp).resolve(),app/'Contents/Resources/Engine',domain,pair)
        finally:
            subprocess.run(['/usr/bin/defaults','delete',domain],capture_output=True)
