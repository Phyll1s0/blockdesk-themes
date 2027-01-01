"""Exercise two or three complete workspaces in world_native's private Mac fixture.

Use the installed Swift profile and Finder decoders. All Terminal preferences,
app color files, library copies and desktop journals belong to the fixture.
No Finder process, login, lock or visible desktop is started.
"""
from pathlib import Path
import json
import plistlib
import subprocess
from unittest.mock import patch


def exercise(root,home,run,a,b,c=None):
    import archive,engine,library,lifecycle,uninstall
    from adapters import desktop,terminal,finder,apps,appfiles,aerial,bars,google,googleart
    assert finder.ROOT.is_relative_to(home) and engine.STATE.is_relative_to(home)
    assert all(path.is_relative_to(home) for k in appfiles.CATALOG for path in apps._paths(k))
    # Compile the exact store implementation against a private synthetic file.
    # Refuse to run if the production entry point ever changes.
    fixture=root/'terminal.plist'
    fixture.write_bytes(plistlib.dumps({}))
    swift=(Path(__file__).resolve().parents[1]/'pack/adapters/terminal.swift').read_text()
    ctor='let store=Store(fixture:nil)'
    assert swift.count(ctor)==1
    source=root/'test-store.swift'
    source.write_text(swift.replace(ctor,'let store=Store(fixture:URL(fileURLWithPath:'+json.dumps(str(fixture))+'))'))
    subprocess.run(['/usr/bin/swiftc',str(source),'-o',str(root/'terminal-helper')],check=True)
    running=set()
    def launch(legacy=False):
        assert not legacy
        running.add(finder.ROOT/finder.BINARY)
        marks=[archive.digest(finder.ROOT/v) for v in finder.ART.values() if (finder.ROOT/v).exists()]
        (finder.ROOT/'active.txt').write_text('4927 '+' '.join(marks)+' 1')
    system=dict(host='running',login='enabled',gate='on',inventory='both')
    native=desktop.call
    def host(*args):
        if args[0] in ('--apply-skin','--check-skin'):return native(*args)
        if args[0]=='--host-state':return system['host']
        if args==('--quit-and-restore',):system['host']='stopped'
        elif args in (('--ensure-desktop',),('--ensure-desktop','--enter-world')):system['host']='running'
        elif args==('--login-state',):return system['login']
        elif args==('--login-set','off'):system['login']='notRegistered';return system['login']
        elif args==('--gate-state',):return system['gate']
        elif args==('--gate-off',):system['gate']='off';return system['gate']
        elif args==('--inventory-arrival',):return system['inventory']
        elif args==('--inventory-arrival','off'):system['inventory']='off';return 'off'
        else:raise AssertionError(args)
        return system['host']
    # Synthetic catalog: exercise every adapter regardless of which apps
    # happen to be installed on the machine running this test.
    targets=list(appfiles.CATALOG)
    apps_list=[dict(t,installed=True) for t in appfiles.inventory()]
    def snapshot():
        finder_state=finder._live()
        assert finder_state['running']
        assert apps.managed()==(targets,'dark')
        settings=plistlib.loads(fixture.read_bytes())
        current=settings['Default Window Settings']
        assert current==settings['Startup Window Settings']
        artwork=bars._call()['design']['appearance']['bars']
        # Snapshot the image digests, not the changing journal locations.
        artwork['art']={slot:ref.split(':')[-1] for slot,ref in artwork.get('art',{}).items()}
        return (archive.digest(desktop.ACTIVE),archive.digest(desktop.SKINS/desktop.WORLD),
                artwork,finder_state,current,
                [archive.digest(p) for k in targets for p in apps._paths(k)])
    with patch.object(terminal,'__file__',str(root/'terminal.py')), \
         patch.object(desktop,'call',side_effect=host),patch.object(aerial,'available',return_value=False), \
         patch.object(appfiles,'inventory',return_value=apps_list), \
         patch.multiple(finder,_launch=launch,_stop=running.discard,_pids=lambda p:[4927] if p in running else []):
        all_keys=['desktop','bars','finder','terminal','apps']
        first=run('apply',a,'--only',*all_keys,'--remember','--workspace','--targets',*targets)
        assert first['complete'],first
        old=snapshot()
        preview=run('wear',b,'--dry-run')
        assert preview['targets']==targets and preview['selected']==all_keys
        assert old==snapshot()
        second=run('wear',b,'--expect',preview['digest'])
        assert second['complete']
        new=snapshot()
        assert old[:2]!=new[:2] and old[3]!=new[3] and old[4]!=new[4]
        assert run('switch',first['saved'])['complete'] and snapshot()==old
        assert run('switch',second['saved'])['complete'] and snapshot()==new
        count=len(engine.history())
        assert run('switch',second['saved'])['changed']==[] and len(engine.history())==count
        assert len(plistlib.loads(fixture.read_bytes())['Window Settings'])==2
        print(f'PASS · two desktops, Finder, Terminal profile reuse, {len(targets)} app targets, A → B → A → B → B')
        if c is not None:
            def cache(transit):
                page=google.folder()
                index=json.loads((page/googleart.INDEX).read_bytes())
                assert index['transit'] is transit and len(index['phases'])==4
                images=set(index.get('gallery',[])) or {state['file'] for state in index['phases'].values()}
                assert (index['format']=='scene.tab/2')==bool(index.get('gallery'))
                assert images=={p.name for p in page.glob('wall-*.png')}
                return images
            assert run('google','--prepare','--newtab')['illustrated']
            old_images=cache(False)
            preview=run('wear',c,'--dry-run')
            assert preview['targets']==targets and preview['selected']==all_keys
            assert cache(False)==old_images and snapshot()==new
            third=run('wear',c,'--expect',preview['digest'])
            assert third['complete'] and not third.get('googleWarning'),third
            line=snapshot()
            images=cache(True)
            assert not old_images.intersection(images)
            assert all(line[i]!=new[i] and line[i]!=old[i] for i in (0,1,2,3,4))
            for saved,expected in [(first,old),(third,line),(second,new)]:
                reply=run('switch',saved['saved'])
                assert reply['complete'] and not reply.get('googleWarning'),reply
                assert snapshot()==expected
                current=cache(saved is third)
                if saved is second:assert current==old_images
                if saved is third:assert current==images
                assert system==dict(host='running',login='enabled',gate='on',inventory='both')
            print('PASS · C → A → C → B, including Google artwork, no stale PNGs')
        # Re-use the *same* desktop ID but with no bundled layers, and
        # verify that all obsolete layers can be detached and restored.
        compact=root/'no-art.scenepack'
        run('create',compact,'--id','bare','--name','Only desktop','--desktop',desktop.ACTIVE)
        clear=run('apply',compact,'--workspace','--only','desktop')
        assert 'bars' in clear['changed'] and clear['complete']
        if c is not None:
            assert not (google.folder()/googleart.INDEX).exists()
            assert not list(google.folder().glob('wall-*.png'))
        assert not bars._call()['design']['appearance'].get('bars',{}).get('art')
        assert not finder._live()['running'] and apps.managed()[0]==[]
        folder=engine.HISTORY/clear['transaction']
        uninstall._verify_contents(folder,uninstall._read_transaction(folder))
        assert run('switch',second['saved'])['complete']
        assert snapshot()==new
        assert run('off','--workspace','--dry-run')['complete']
        assert run('off','--workspace')['complete']
        assert system==dict(host='stopped',login='enabled',gate='on',inventory='both')
        assert not finder._live()['running'] and apps.managed()[0]==[]
        assert run('switch',first['saved'])['complete']
        assert snapshot()==old
        count=len(library.listing()['themes'])
        assert run('off','--dry-run')['complete'] and system['host']=='running'
        assert run('off')['complete']
        assert system==dict(host='stopped',login='notRegistered',gate='off',inventory='off')
        assert not running and apps.managed()[0]==[]
        assert all(check['state']=='clear' for check in run('off')['checks'])
        if c is not None:
            assert not (google.folder()/googleart.INDEX).exists()
            assert not list(google.folder().glob('wall-*.png'))
        assert count==len(library.listing()['themes'])
        assert run('switch',second['saved'])['complete']
        assert snapshot()==new
        assert system==dict(host='running',login='notRegistered',gate='off',inventory='off')
        print('PASS · retained desktop without old layers, pause, resume, full off twice and clean reactivation')
