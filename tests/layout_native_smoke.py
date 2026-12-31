"""Native v5 acceptance, not a mock. Uses real Wayland virtual-keyboard input.

Run as a non-root user on a fresh Linux CI host with Sway, GTK3 layer-shell,
Foot, Mousepad, grim and wtype installed. Only private, disposable XDG roots.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import stat
import subprocess
import tempfile
import time
import zipfile
from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / 'linux/scenepack'
W, H = 1280, 720
XDG = ('XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'XDG_STATE_HOME', 'XDG_DATA_HOME')


def read(path):
    return json.loads(path.read_text())


def wait_for(call, predicate, message, seconds=35):
    end = time.monotonic() + seconds
    last = None
    while time.monotonic() < end:
        try:
            last = call()
            if predicate(last):
                return last
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            last = str(exc)
        time.sleep(.12)
    raise AssertionError(f'{message}: {str(last)[:1800]}')


def tree_nodes(node):
    yield node
    for child in node.get('nodes', []) + node.get('floating_nodes', []):
        yield from tree_nodes(child)


def fingerprint(roots):
    """Snapshot directory presence and file bytes, not sensitive host paths."""
    records = []
    for root in roots:
        for f in sorted(root.rglob('*')):
            info = f.lstat()
            kind = stat.S_IFMT(info.st_mode)
            records.append((root.name, str(f.relative_to(root)), kind, stat.S_IMODE(info.st_mode),
                            hashlib.sha256(f.read_bytes()).hexdigest() if f.is_file() and not f.is_symlink() else None))
    return records


def assert_png(path):
    with Image.open(path) as im:
        assert im.size == (W, H), im.size
        assert len(im.convert('RGB').getcolors(maxcolors=W*H)) > 25, 'blank native capture'


def run_pack(pack, shots, name, side, collection, entry):
    with tempfile.TemporaryDirectory(prefix='scene-layout-native-') as tmp:
        outer = Path(tmp)
        root = outer / 'world'
        env = os.environ.copy()
        home = outer / 'home'; home.mkdir()
        env.update(HOME=str(home), LC_ALL='C.UTF-8', SCENEPACK_NATIVE_TEST_KEYS='1')
        for key in XDG:
            p = outer / key.lower(); p.mkdir(mode=0o700); env[key] = str(p)
        # Make the no-host-change check non-vacuous. This real user-owned file
        # is detectable by the app adapter but may not change on world launch.
        fixture = Path(env['XDG_CONFIG_HOME']) / 'kitty/kitty.conf'
        fixture.parent.mkdir()
        fixture.write_bytes(b'# host fixture\nfont_size 13\nforeground #123456\n')
        roots = [Path(env[k]) for k in XDG]
        before = fingerprint(roots)

        def cli(*args):
            return subprocess.check_output([str(CLI), *map(str, args)], env=env, text=True,
                                           stderr=subprocess.STDOUT, timeout=50)
        def world(*args):
            return cli('world', *args)
        def status():
            return json.loads(world('status', root))
        def edge():
            return read(root/'layout-edge.json')
        def window():
            return read(root/'layout-window.json')
        def tree():
            data = read(root/'session.json')
            raw = subprocess.check_output(['swaymsg', '-s', data['socket'], '-r', '-t', 'get_tree'], text=True, timeout=5)
            return list(tree_nodes(json.loads(raw)))
        def key(*args):
            # Actual virtual keyboard to explicit nested compositor only; never
            # send synthetic application events or invoke a hidden action API.
            data = read(root/'session.json')
            e = env.copy()
            e.update(XDG_RUNTIME_DIR=str(root/'runtime'), WAYLAND_DISPLAY=data['display'], GDK_BACKEND='wayland')
            e.pop('WAYLAND_SOCKET', None); e.pop('DISPLAY', None)
            subprocess.run(['wtype', '-s', '200', *args, '-s', '120'], env=e, check=True, timeout=12)
        def capture(suffix):
            # grim screenshot taken through actual Sway output.
            p = shots / f'{name}-{suffix}.png'
            time.sleep(.35)
            world('screenshot', root, p)
            assert_png(p)
            return p
        def popup_closed():
            wait_for(window, lambda x: x.get('mapped') is False,
                     'launcher did not unmap after user action')
        def focused_app(value):
            return value.get('focus_id')

        plan = json.loads(cli('import', pack, '--plan', '--headless', '--phase', 'day'))
        assert plan['package']['format'] == 'scene.pack/5', plan['package']
        assert not plan['session']['required_unsupported'], plan['session']
        assert 'kitty' in plan['host']['selected'], plan['host']
        with zipfile.ZipFile(pack) as source:
            manifest=json.loads(source.read('manifest.json'))
            assert plan['session']['native_layout']==manifest['ui'], 'review must expose exact authored layout'
        assert fingerprint(roots) == before, 'read-only review modified outer XDG'
        with (outer/'runner.log').open('w+') as log:
            proc = subprocess.Popen([str(CLI), 'import', str(pack), '--session', str(root), '--headless', '--size', f'{W}x{H}', '--time', '11:30'],
                                    env=env, stdout=log, stderr=log)
            try:
                first = wait_for(status, lambda s: s['backend'] == 'headless' and s['clock']['phase'] == 'day', 'real Sway session did not start')
                assert any(o.get('active') for o in first['outputs']), first
                day = wait_for(edge, lambda x: x.get('mapped') and x.get('phase') == 'day' and x.get('side') == side,
                               f'expected real {side} edge, phase day')
                width, height = day['width'], day['height']
                if side == 'bottom':
                    assert width > 1000 and 35 < height < 240, day
                else:
                    assert height > 500 and 35 < width < 480, day
                data = read(root/'session.json'); compositor_pid = data['pid']
                assert read(root/'assets/layout.json')==manifest['ui'], 'prepared UI differs from reviewed source'
                with zipfile.ZipFile(pack) as source:
                    desktop=manifest['components'].get('desktop',{})
                    for phase in ('dawn','day','dusk','night'):
                        assets=dict(desktop.get('assets',{})); assets.update(desktop.get('variants',{}).get(phase,{}).get('assets',{}))
                        if 'background' in assets:
                            assert (root/'assets'/(phase+'.png')).read_bytes()==source.read(assets['background']), 'phase art bytes changed'
                base_shot = capture('desktop-day')
                # Wait for GTK layer-shell and Sway committed geometry to settle.
                day=edge();width,height=day['width'],day['height']
                with Image.open(base_shot) as image:
                    bbox = (0, H-height, W, H) if side == 'bottom' else (W-width, 30, W, H)
                    assert len(image.convert('RGB').crop(bbox).getcolors(maxcolors=W*H)) > 10, 'edge capture uniform'

                # Open via a real user-facing runtime command, then use only
                # native keyboard events to filter, move focus and activate.
                world('catalog', root)
                shown = wait_for(window, lambda x: x.get('mapped') and x.get('id') == entry and x.get('collection') == collection and x.get('visible_count',0) >= 2,
                                 f'actual launcher {entry} not mapped')
                wait_for(status, lambda s: any(w.get('focused') and w.get('app_id')=='scenepack.layout-window' for w in s['windows']),
                         'GTK launcher is not focused by the real compositor')
                start_count = shown['visible_count']
                if collection == 'grid':
                    original = wait_for(window, lambda x: isinstance(focused_app(x), str) and focused_app(x).endswith('.desktop'),
                                        'first grid application did not receive focus')
                    original_id = focused_app(original)
                    assert original_id == 'foot.desktop', original
                    key('-k', 'Right')
                    moved = wait_for(window, lambda x: isinstance(focused_app(x), str) and focused_app(x).endswith('.desktop') and focused_app(x) != original_id,
                                     'Right arrow did not change actual grid focus')
                    assert focused_app(moved) != original_id
                    key('-k', 'Left')
                    wait_for(window, lambda x: focused_app(x) == original_id, 'Left arrow did not restore initial grid item')
                    ui_shot = capture('inventory-grid')
                else:
                    wait_for(window, lambda x: focused_app(x) == 'search', 'search field was not initially focused')
                    key('-d','8','zz-no-such-installed-app-8471')
                    wait_for(window, lambda x: x.get('query') == 'zz-no-such-installed-app-8471' and x.get('visible_count') == 0,
                             'typing an absent query did not filter the native list')
                    key('-M', 'ctrl', '-k', 'a', '-m', 'ctrl', '-k', 'BackSpace')
                    key('-d','8','foot')
                    filtered = wait_for(window, lambda x: x.get('query') == 'foot' and 0 < x.get('visible_count',0) <= start_count,
                                        'native search did not filter actual desktop entries')
                    assert filtered['visible_count'] > 0
                    key('-k','Down')
                    wait_for(window, lambda x: focused_app(x) == 'foot.desktop', 'Down arrow failed to focus first matching real app')
                    ui_shot = capture('search-command-list')

                # Compositor verifies the app independently from the renderer
                # state. `foot` is an OS-installed application, not a theme
                # image, and the exact discovered Foot entry uses the trusted phase-themed terminal broker.
                old_ids = {w.get('id') for w in tree() if w.get('app_id')}
                key('-k', 'Return')
                launched = wait_for(lambda:[w for w in tree() if w.get('app_id')=='scenepack.terminal' and w.get('id') not in old_ids], bool,
                                    'Enter did not launch an actual new Foot Wayland client')
                term = launched[0]; term_id = term['id']; term_pid = term.get('pid')
                popup_closed()
                assert term_pid and term['rect']['width']>100 and term['rect']['height']>100, term
                rect = term['rect']
                if side == 'bottom':
                    assert rect['y'] + rect['height'] <= H-height, (rect,day)
                else:
                    assert rect['x'] + rect['width'] <= W-width, (rect,day)
                launched_shot = capture('application-open')
                world('set', root, '23:11')
                wait_for(status, lambda s: s['clock']['phase']=='night', 'clock failed to reach night phase')
                night = wait_for(edge, lambda x:x.get('mapped') and x.get('phase')=='night' and x.get('side')==side,
                                 'real edge did not adapt to night phase')
                assert read(root/'session.json')['pid']==compositor_pid, 'compositor restarted instead of switching phase'
                assert any(w.get('id')==term_id and w.get('pid')==term_pid and w.get('app_id')=='scenepack.terminal' for w in tree()), 'original client did not persist through phase change'
                night_shot = capture('application-night')
                assert base_shot.read_bytes()!=ui_shot.read_bytes(), 'launcher frame identical to desktop'
                assert launched_shot.read_bytes()!=night_shot.read_bytes(), 'day/night native frame unchanged'
                # Verify the native edge changes materially, not just the clock
                # digits or an internal phase flag. Both original worlds have
                # distinct phase palettes; require >5% changed edge pixels.
                with Image.open(launched_shot) as a, Image.open(night_shot) as b:
                    diff=ImageChops.difference(a.convert('RGB').crop(bbox),b.convert('RGB').crop(bbox))
                    changed=sum(pixel!=(0,0,0) for pixel in diff.getdata())
                    assert changed > diff.width*diff.height*.05, 'night did not materially repaint native edge pixels'

                # Second entry path via compositor shortcut should open the
                # same native layout, not the legacy Wofi or v4 hotbar menu.
                key('-M','logo','-k','d','-m','logo')
                wait_for(window,lambda x:x.get('mapped') and x.get('id')==entry and x.get('phase')=='night',
                         'Super+d did not reopen the data-driven launcher')
                capture('launcher-night')
                key('-k','Escape')
                popup_closed()
                assert any(w.get('id')==term_id and w.get('pid')==term_pid for w in tree()), 'Escape closed the underlying application'
                assert fingerprint(roots)==before, 'private launch wrote outer XDG roots'

                world('exit',root)
                assert proc.wait(timeout=15)==0, 'normal compositor exit did not return success'
                assert not (root/'session.json').exists(), 'live state remained after exit'
                assert not Path(data['socket']).exists(), 'native IPC socket remained after exit'
                assert fingerprint(roots)==before, 'outer XDG changed after exit'
                print(f'PASS {name}: real {side} edge, {collection} keyboard navigation, Foot app, same-process day/night, keyboard close, clean exit, unchanged outer XDG.')
                return {'name':name,'source_sha256':hashlib.sha256(pack.read_bytes()).hexdigest(),
                        'edge':side,'collection':collection,'edge_geometry':day,'phase_after':night['phase'],
                        'native_client_app_id':term['app_id'], 'same_process_phase_change':True,
                        'outer_xdg_unchanged':True, 'normal_exit':True}
            except BaseException:
                log.flush(); log.seek(0); print('runner.log:',log.read()[-8000:])
                for n in ('sway.log','hotbar.log','layout.log','layout-edge.log','layout-window.log','layout-edge.json','layout-window.json'):
                    f=root/n
                    if f.exists(): print(n+':',f.read_text()[-8000:])
                raise
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try: proc.wait(timeout=15)
                    except subprocess.TimeoutExpired: proc.kill(); proc.wait()


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--voxel',type=Path,required=True)
    p.add_argument('--orbit',type=Path,required=True)
    p.add_argument('--shots',type=Path,required=True)
    a=p.parse_args()
    if os.geteuid()==0: raise RuntimeError('run native acceptance as an ordinary user')
    for program in ('sway','swaymsg','swaybar','swaybg','foot','mousepad','grim','wofi','wtype'):
        assert shutil.which(program), f'missing required native program {program}'
    a.shots.mkdir(parents=True,exist_ok=True)
    outcomes=[run_pack(a.voxel.absolute(),a.shots,'wildcamp','bottom','grid','inventory'),
              run_pack(a.orbit.absolute(),a.shots,'starbridge','right','list','command')]
    assert outcomes[0]['source_sha256']!=outcomes[1]['source_sha256']
    manifest={'format':'scene.layout-native-evidence/1','captures':{f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(a.shots.glob('*.png'))},'outcomes':outcomes}
    (a.shots/'native-evidence.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print('PASS both source packs on the same tested engine with distinct native layout and genuine user interactions.')

if __name__=='__main__':
    main()
