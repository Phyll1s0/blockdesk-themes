#!/usr/bin/env python3
"""Local uninstall. Never take destinations or executable paths from receipts."""
import os
import sys
from pathlib import Path

if __name__ == '__main__':
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))

import hashlib
import json
import plistlib
import re
import secrets
import stat
import subprocess
import time

import engine
from archive import NAMES, digest, dump, need, parse

TARGETS = {
    'workshop': Path('/Applications/湖畔工坊.app'),
    'skill': Path.home() / '.codex/skills/scene-pack',
    'cli': Path.home() / '.local/bin/scenepack',
    'app': Path('/Applications/景匣.app'),  # remove the running importer last
}
BUNDLES = {'app': ('studio.scenepack.importer', 'Scene'),
           'workshop': ('studio.blockdesk.workshop', 'Workshop')}
NESTED_HOST = Path('Contents/Helpers/SceneDesktop.app')
TOKEN = re.compile(r'\d{8}-\d{6}-[0-9a-f]{10}')
SHA = re.compile('[0-9a-f]{64}')
EXISTS = os.path.lexists


def _no_links(path):
    # Darwin's /var and /tmp aliases are normal in a release staging directory.
    for p in (path, *path.parents):
        if p not in (Path('/var'), Path('/tmp')):
            need(not p.is_symlink(), '路径含有符号链接，已保留 ' + str(p))


def _regular(path):
    info = path.lstat()
    need(stat.S_ISREG(info.st_mode) and info.st_nlink == 1, '文件类型或链接异常 ' + str(path))
    return info


def _read(path):
    _no_links(path)
    info = _regular(path)
    need(info.st_uid == os.getuid() and not info.st_mode & 0o022 and info.st_size <= 256 * 1024,
         '恢复记录的权限或大小异常 ' + str(path))
    return parse(path.read_bytes())


def _walk(folder):
    """No recursive symlink resolution and no arbitrary device or hardlink reads."""
    need(stat.S_ISDIR(folder.lstat().st_mode), '目录类型异常 ' + str(folder))
    for p in sorted(folder.iterdir()):
        is_dir = stat.S_ISDIR(p.lstat().st_mode)
        if not is_dir:
            _regular(p)
        yield p, is_dir
        if is_dir:
            yield from _walk(p)


def _bundle(key, root):
    identifier, binary = BUNDLES[key]
    info = plistlib.loads((root / 'Contents/Info.plist').read_bytes())
    exe = root / 'Contents/MacOS' / binary
    need(info.get('CFBundleIdentifier') == identifier and info.get('CFBundleExecutable') == binary
         and exe.is_file() and os.access(exe, os.X_OK), '应用标识或可执行文件不匹配')


def signature(key, path=None):
    """Hash the exact installed tree, including empty directories and file names."""
    need(key in TARGETS, '未知的安装组件')
    root = TARGETS[key] if path is None else Path(path).absolute()
    _no_links(root)
    if key == 'cli':
        need(_regular(root).st_size <= 65536 and b'pack.py' in root.read_bytes()
             and os.access(root, os.X_OK), '无法确认命令行工具')
        return digest(root)
    rows = {str(p.relative_to(root)): None if is_dir else digest(p)
            for p, is_dir in _walk(root)}
    if key in BUNDLES:
        _bundle(key, root)
        if key == 'app' and EXISTS(root / NESTED_HOST):
            _bundle('workshop', root / NESTED_HOST)
    else:
        need(rows.get('scripts/pack.py') and rows.get('SKILL.md') and
             'name: scene-pack' in (root / 'SKILL.md').read_text(), '无法确认创作技能')
    return hashlib.sha256(dump(rows)).hexdigest()


def installed():
    path = engine.STATE / 'installation.json'
    _no_links(path)
    if not EXISTS(path):
        return {}
    data = _read(path)
    need(isinstance(data, dict) and data.get('version') == 1 and isinstance(data.get('items'), dict)
         and data['items']
         and all(k in TARGETS and isinstance(v, str) and SHA.fullmatch(v)
                 for k, v in data['items'].items()), '安装记录无法识别，请保留现有工具。')
    return data['items']


def _safe_state():
    need(os.name!='nt','Windows 请使用景匣桌面版管理主题。Mac 版的状态目录不可用。')
    need(os.geteuid() != 0 and os.geteuid() == os.getuid(), '请使用当前普通用户运行景匣。')
    for p in (engine.STATE.parent, engine.STATE, engine.HISTORY):
        _no_links(p)
        if EXISTS(p):
            info = p.lstat()
            need(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid()
                 and not info.st_mode & 0o022, '状态目录位置或权限异常 ' + str(p))
    lock = engine.STATE / '.import.lock'
    if EXISTS(lock):
        info = _regular(lock)
        need(not info.st_size and info.st_uid == os.getuid(), '导入锁异常，未进行操作。')


def record(keys):
    """Installer only. Never adopt unmentioned items on update."""
    need(keys and len(set(keys)) == len(keys) and set(keys) <= set(TARGETS), '安装项不正确')
    _safe_state()
    with engine.exclusive():
        items = installed()
        items.update({k: signature(k) for k in keys})
        if 'app' in keys and EXISTS(TARGETS['app'] / NESTED_HOST) and not EXISTS(TARGETS['workshop']):
            items.pop('workshop', None)  # installer has migrated the legacy host
        engine.save(engine.STATE / 'installation.json', dict(version=1, items=items))


def _trash(path):
    """Use the system Trash, never a permanent recursive delete or an overwrite."""
    _no_links(path)
    if Path('/usr/bin/trash').is_file():
        result = subprocess.run(['/usr/bin/trash', str(path)], stdin=subprocess.DEVNULL,
                                capture_output=True, timeout=90)
        need(not result.returncode and not EXISTS(path), '无法移至废纸篓 ' + str(path))
        return
    trash = Path.home() / '.Trash'
    _no_links(trash)
    need(trash.is_dir() and trash.stat().st_uid == os.getuid(), '无法访问废纸篓')
    dest = trash / ('景匣卸载-' + secrets.token_hex(8))
    dest.mkdir(mode=0o700)
    try:
        path.rename(dest / path.name)
    except OSError:
        dest.rmdir()
        raise


def _managed_login(target):
    if target != TARGETS['app'] / NESTED_HOST:
        return False
    version = plistlib.loads((target / 'Contents/Info.plist').read_bytes())['CFBundleShortVersionString']
    return tuple(map(int, version.split('.'))) >= (0, 13, 1)


def _quit_workshop(target):
    version = plistlib.loads((target / 'Contents/Info.plist').read_bytes())['CFBundleShortVersionString']
    need(tuple(map(int, version.split('.')[:2])) >= (0, 12), '请先更新桌面组件至 0.12 或以上版本。')
    binary = str(target / 'Contents/MacOS/Workshop')
    support = engine.STATE.parent
    if EXISTS(support / 'FinderFolders.plist'):
        need(plistlib.loads(_regular_plist(support / 'FinderFolders.plist')) == {},
             '请先在桌面菜单中恢复自定义文件夹图标，已保留应用与恢复记录。')
    login = subprocess.run([binary, '--login-state'], stdin=subprocess.DEVNULL, capture_output=True, timeout=10)
    # Only the current, receipt-verified embedded host can remove its own item.
    # Never run this for a preview, a theme reset or an older standalone host.
    if (_managed_login(target)
            and not login.returncode and login.stdout.strip() in (b'enabled', b'requiresApproval')):
        changed = subprocess.run([binary, '--login-set', 'off'], stdin=subprocess.DEVNULL,
                                 capture_output=True, timeout=10)
        need(not changed.returncode, '登录项未能关闭，请在景匣「自动化与锁屏」里关闭登录后自动启动。')
        login = subprocess.run([binary, '--login-state'], stdin=subprocess.DEVNULL, capture_output=True, timeout=10)
    need(not login.returncode and login.stdout.strip() in (b'notFound', b'notRegistered'),
         '请在景匣「自动化与锁屏」或系统设置中核对桌面组件的登录项。')
    result = subprocess.run([binary, '--quit-and-restore'], stdin=subprocess.DEVNULL, capture_output=True, timeout=15)
    need(not result.returncode, '未能确认系统 Dock 已还原，请先正常退出桌面组件。')
    walls = support / 'MenuBackdrop'
    if EXISTS(walls):
        _no_links(walls)
        need(not any(p.is_symlink() or EXISTS(p / 'Restore.plist') for p in walls.iterdir()),
             '仍有墙纸恢复记录，请接回显示器并在桌面菜单中关闭墙纸同步。')


def _regular_plist(path):
    need(_regular(path).st_size <= 1024 * 1024, '工坊记录过大，已保留。')
    return path.read_bytes()


def _active(step):
    return step.get('changed', True) and (not step.get('undone') or engine.undo_conflict(step.get('undoNote')))


def _read_transaction(folder):
    data = _read(folder / 'receipt.json')
    need(isinstance(data, dict) and isinstance(data.get('name'), str)
         and data.get('state') in ('applying', 'installed', 'partial', 'restored')
         and isinstance(data.get('steps'), list)
         and type(data.get('created_ns', 0)) is int, '导入记录异常')
    seen = set()
    for s in data['steps']:
        need(isinstance(s, dict) and s.get('key') in NAMES and s['key'] not in seen
             and all(type(s.get(k, False)) is bool for k in ('changed', 'undone'))
             and isinstance(s.get('receipt', {}), dict)
             and ('adapter' not in s or s['key'] == 'lock' and s['adapter'] in ('saver', 'aerial')),
             '组件恢复记录异常')
        seen.add(s['key'])
    return data


def _before_undo(step, folder):
    _no_links(folder)
    need(folder.is_dir(), '恢复目录缺失')
    # Reject links anywhere inside the journal before invoking an adapter.
    for _ in _walk(folder):
        pass
    key = step['key']
    if key == 'desktop':
        _no_links(engine.desktop.SKINS)
        need(not any(EXISTS(folder / ('restore-' + k)) for k in engine.desktop.SLOTS),
             '桌面恢复目录内还有临时文件，已保留。')
        # The desktop adapter may need to execute the installed host.
        container = 'app' if EXISTS(TARGETS['app'] / NESTED_HOST) else 'workshop'
        if EXISTS(TARGETS[container]):
            registered = installed().get(container)
            actual = signature(container)
            need(not registered or actual == registered, '桌面组件发生变化，请检查应用。')
    if key == 'chrome':
        base = engine.chrome.OUT
        _no_links(base)
        receipt = step.get('receipt')
        if not receipt and EXISTS(folder / 'chrome.json'):
            receipt = _read(folder / 'chrome.json')
        if receipt:
            item = receipt.get('key')
            need(isinstance(item, str) and re.fullmatch('[0-9a-f]{20}', item), 'Chrome 标识异常')
            index = base / (item + '.json')
            if EXISTS(index):
                need(_read(index) == receipt.get('hashes'), 'Chrome 索引已改变，已保留。')
            _no_links(base / item)
            need(not (EXISTS(base / item) and EXISTS(folder / 'chrome-export')),
                 'Chrome 备份位置已被占用。')


def _verify_contents(folder, data):
    """Only move known adapter journals/backups with their matching transaction."""
    need(_read_transaction(folder) == data, '恢复记录已改变')
    children = list(_walk(folder))
    files = {'receipt.json'}
    dirs = set()
    def checked(name, expected):
        p = folder / name
        if EXISTS(p):
            need(expected and digest(p) == expected, '恢复资料发生变化，已保留 ' + str(p))
        files.add(name)

    for step in data['steps']:
        key = step['key']
        dirs.add(key)
        receipt = step.get('receipt') or {}
        if step.get('adapter') == 'aerial' and step.get('changed') is False:
            # An already selected clip creates no journal or backups. Only
            # the empty lock directory is allowed by the final walk below.
            need(receipt.get('changed') is False, '锁屏变更标记不匹配')
            continue
        marker = {'bars':engine.bars.JOURNAL,'entry':engine.entry.JOURNAL, 'apps':engine.apps.JOURNAL, 'finder':'finder-backup/receipt.json', 'desktop':'desktop.json',
                  'chrome':'chrome.json', 'lock':engine.aerial.JOURNAL if step.get('adapter') == 'aerial'
                  else engine.saver.JOURNAL if step.get('adapter') == 'saver'
                  else engine.lock.JOURNAL}.get(key)
        if marker:
            files.add(key + '/' + marker)
            if EXISTS(folder / key / marker):
                journal = _read(folder / key / marker)
                need(isinstance(journal, dict), '组件恢复记录异常')
                if receipt:
                    # Desktop writes intent before the host returns its final state.
                    need(all(receipt.get(k) == v for k, v in journal.items()), '组件恢复记录不匹配')
                else:
                    receipt = journal
        if key == 'items':
            files.add('items/'+engine.items.JOURNAL)
            if receipt or EXISTS(folder/key/engine.items.JOURNAL):
                for row in engine.items.record(folder/key,receipt)['rows']:
                    if 'previous' in row:checked('items/'+row['previous']+'.rsrc',row['previous'])
        elif key == 'bars':
            if receipt and receipt.get('changed') is not False:
                bar=engine.bars.record(folder/key,receipt)
                for field,v in bar['after'].items():
                    if field.startswith('art.') and v is not None:
                        sha=v.split(':')[1]
                        checked('bars/'+sha+'.png',sha)
        elif key == 'entry':
            if receipt.get('changed') is not False and (receipt or EXISTS(folder/key/engine.entry.JOURNAL)):
                selected=engine.entry.record(folder/key,receipt)['after']
                checked('entry/clip.' + selected['container'],selected['sha256'])
        elif key == 'apps':
            if receipt:
                engine.apps._record(folder/key,receipt)
        elif key == 'finder':
            for field, name in (('image','background.png'), ('dark','background-dark.png'), ('host','previous-host')):
                checked('finder/finder-backup/' + name, receipt.get('before', {}).get(field))
        elif key == 'terminal':
            files.update(('terminal/terminal/Restore.plist', 'terminal/terminal/Background.png'))
            if step.get('artwork'):
                checked('terminal/terminal/Background.png', step['artwork'])
        elif key == 'desktop':
            for name in engine.desktop.SLOTS:
                checked('desktop/' + name, receipt.get('before', {}).get(name))
        elif key == 'chrome':
            hashes = receipt.get('hashes', {})
            exported = folder / 'chrome/chrome-export'
            if EXISTS(exported):
                actual = engine.chrome.tree(exported)
                if actual.pop('theme/' + engine.chrome.THEME_CACHE, None):
                    with engine.chrome._directory(exported / 'theme') as theme:
                        engine.chrome._check_theme_cache(theme)
                need(actual == hashes, '回收的 Chrome 素材发生变化。')
                files.update('chrome/chrome-export/' + f for f in hashes)
                files.add('chrome/chrome-export/theme/' + engine.chrome.THEME_CACHE)
        elif step.get('adapter') == 'aerial':
            wall = engine.aerial
            if receipt:
                wall._validated(receipt, folder/'lock')
            for name,field in [(wall.BEFORE,'before'),(wall.OPTIONS,'options')]:
                checked('lock/'+name,receipt.get(field))
            for rel,expected in receipt.get('files',{}).items():
                checked('lock/removed-'+Path(rel).name,expected)
        elif step.get('adapter') == 'saver':
            for f in engine.saver.FILES:
                checked('lock/removed.saver/' + f, receipt.get('files', {}).get(f))
        else:
            checked('lock/' + engine.lock.BEFORE, receipt.get('before'))
            checked('lock/lock-next.mov', receipt.get('after'))
    dirs.update(str(p) for f in files for p in Path(f).parents)
    for p, is_dir in children:
        need(str(p.relative_to(folder)) in (dirs if is_dir else files), '恢复目录内还有其他文件，已保留。')


def _scan(report, themes_only):
    records, installed_items = [], {}
    history = engine.HISTORY
    if history.is_dir():
        for folder in history.iterdir():
            if not TOKEN.fullmatch(folder.name):
                report['preserved'].append('未登记的文件 ' + str(folder))
                continue
            try:
                data = _read_transaction(folder)
                _verify_contents(folder, data)
                records.append((folder, data))
            except Exception as e:
                report['problems'].append(f'{folder.name} 无法核验导入记录，已保留。{e}')
    records.sort(key=lambda item: item[1].get('created_ns', item[0].stat().st_mtime_ns), reverse=True)
    steps = [s for _, data in records for s in data['steps']]
    report['pending'] = sum(any(map(_active, r['steps'])) for _, r in records)
    report['admin'] = any(s['key'] == 'lock' and s.get('adapter') not in ('saver','aerial') and _active(s) for s in steps)
    report['aerial'] = any(s.get('adapter') == 'aerial' and _active(s) for s in steps)
    report['chrome'] = any(s['key'] == 'chrome' for s in steps)
    report['saver'] = any(s.get('adapter') == 'saver' for s in steps)
    report['backups'] = len(records)
    if EXISTS(engine.STATE):
        known = {'transactions', 'installation.json', '.import.lock', 'Chrome'}
        if EXISTS(engine.STATE/engine.entry.ACTIVE):
            try:
                active=engine.entry.current()
                need(any(folder.name==active['record'] and any(step['key']=='entry' and _active(step)
                        for step in r['steps']) for folder,r in records),'当前解锁视频缺少对应的导入记录。')
                known.add(engine.entry.ACTIVE)
            except Exception as exc:report['problems'].append(str(exc))
        for p in engine.STATE.iterdir():
            if p.name not in known:
                report['preserved'].append('未登记的文件 ' + str(p))
    if not themes_only:
        try:
            installed_items = installed()
            for k, path in TARGETS.items():
                if not EXISTS(path):
                    continue
                if k not in installed_items:
                    report['preserved'].append('未登记的安装 ' + str(path))
                    continue
                need(signature(k) == installed_items[k], '安装内容已改变 ' + str(path))
                report['planned'].append(str(path))
            if 'app' in installed_items:
                for p in _auxiliary(report, preview=True):
                    report['planned'].append(str(p))
        except Exception as e:
            report['problems'].append('保留已安装的应用和工具。' + str(e))
    return records, installed_items


def _auxiliary(report, preview=False):
    """Only known settings of the importer and its managed embedded desktop."""
    library = Path.home() / 'Library'
    if engine.STATE != library / 'Application Support/Blockdesk Workshop/Packs':
        return
    identifier = BUNDLES['app'][0]
    prefs = library / 'Preferences' / (identifier + '.plist')
    cache = library / 'Caches' / identifier
    inventory = library / 'Preferences/studio.scenepack.inventory.plist'
    desktop = library / 'Preferences' / (BUNDLES['workshop'][0] + '.plist')
    merged = EXISTS(TARGETS['app'] / NESTED_HOST) and not EXISTS(TARGETS['workshop'])
    # Remove only our exact code files. Keep later edits, user-owned palettes
    # and any Chrome-created cache data. This only runs on full uninstall.
    from adapters import google
    google_root=google.folder()
    if EXISTS(google_root):
        try:
            connection=google.status()
            if connection['prepared']:
                report['chrome']=True
                for name in google.removable():yield google_root/name
        except (OSError,ValueError) as exc:
            message=f'{google_root}（{exc}）'
            if message not in report['preserved']:report['preserved'].append(message)
    clips = engine.STATE.parent / 'UnlockClips'
    if merged and EXISTS(clips):
        # The exporter owns exactly one private, content-addressed movie per
        # wallpaper UUID. Never follow a link or remove the original recording.
        try:
            _no_links(clips)
            def private_folder(path):
                info = path.lstat()
                need(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid()
                     and not info.st_mode & 0o077, '解锁视频目录权限有变化')
            private_folder(clips)
            for folder in clips.iterdir():
                private_folder(folder)
                need(re.fullmatch(r'[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}', folder.name),
                     '解锁视频目录中有其他内容')
                files = list(folder.iterdir())
                need(len(files) == 1 and re.fullmatch(r'[0-9a-f]{64}\.mov', files[0].name),
                     '解锁视频目录中有其他文件')
                movie = files[0]
                info = _regular(movie)
                need(info.st_uid == os.getuid() and not info.st_mode & 0o077
                     and 0 < info.st_size <= 48 * 1024 * 1024 and digest(movie) == movie.stem,
                     '解锁片段已修改')
            yield clips
        except (OSError, ValueError) as exc:
            message = f'{clips}（{exc}）'
            if message not in report['preserved']:
                report['preserved'].append(message)
    for path in ((prefs, cache, desktop, inventory) if merged else (prefs, cache)):
        if not EXISTS(path):
            continue
        try:
            _no_links(path)
            entries = [(path, path == cache)]
            if path in (prefs, desktop, inventory):
                data = plistlib.loads(_regular_plist(path))
                if path in (desktop, prefs) and not preview:
                    # Restoration has already been verified through preferences.
                    # The on-disk plist on macOS can lag by several seconds.
                    # Only the original owner can clear a recovery marker.
                    marker = 'WorkshopDockRestoreV2' if path == desktop else 'SceneCodexRestoreV1'
                    for _ in range(50):
                        if not isinstance(data, dict) or marker not in data:
                            break
                        time.sleep(0.2)
                        if not EXISTS(path):
                            break
                        _no_links(path)
                        data = plistlib.loads(_regular_plist(path))
                    if not EXISTS(path):
                        continue
                    need(not isinstance(data, dict) or marker not in data,
                         'Dock 恢复记录仍在，保留以便下次还原' if path == desktop else 'Codex 原配色仍待还原')
                allowed = {'autoHideChromeNewTabFooter', 'UnlockGateEnabled', 'SceneAppDefaultsV1', 'SceneAppLookV1', 'GoogleLinkedV1','GoogleVerifiedVersionV2','SceneCodexFollowV1'}
                if path == desktop:
                    allowed = {'ConfirmedSystemAppearance', 'DisableDesktopMotion', 'DesktopMotionTuning'}
                    # The running host owns this marker until it confirms Dock restoration.
                    # Never move pending recovery data, even after a successful exit.
                    if preview:
                        allowed.add('WorkshopDockRestoreV2')
                def known_setting(key, value):
                    if path == inventory:
                        field = re.fullmatch(r'Inventory\.([A-Za-z]+)\.[a-f0-9]{64}', key)
                        if not field:
                            return False
                        kind = field.group(1)
                        if kind == 'Favorites':
                            return (isinstance(value, list) and len(value) <= 8
                                    and all(isinstance(v, str) and len(v) <= 255 and '/' not in v for v in value))
                        if kind == 'Order':
                            return value in ('wheel', 'running', 'category', 'name')
                        if kind == 'HUDSize':
                            return value in ('small', 'compact', 'original')
                        return (kind in ('OpenScene','ReturnToScene','SideRail','SideFolded','DesktopHUD')
                                and isinstance(value, bool))
                    if path == prefs:
                        if key == 'PackAppChoicesV1':
                            from adapters import appfiles
                            return (isinstance(value, list) and len(value) <= len(appfiles.CATALOG) and
                                    all(isinstance(v, str) and v in appfiles.CATALOG for v in value))
                        if key == 'InventoryArrivalV1':
                            return value in ('off', 'login', 'unlock', 'both')
                        if key == 'SceneCodexVerifiedColorsV1':
                            return isinstance(value, bytes) and len(value) == 32
                        # Only the installed helper may clear a pending restore.
                        # In preview list the file conditionally, never delete
                        # a still-present backup from the final cleanup pass.
                        if key == 'SceneCodexRestoreV1':
                            return preview and isinstance(value, bytes) and 0 < len(value) < 65536
                    if path == desktop and key == 'MirrorDockApplications':
                        return isinstance(value, bool)
                    if key in allowed or key.startswith(('NS', 'Apple', 'com.apple.')):
                        return True
                    if path != desktop or not re.fullmatch(r'SceneDesignV1\.[a-f0-9]{64}', key):
                        return False
                    if not isinstance(value, bytes) or len(value) > 16384:
                        return False
                    record = json.loads(value)
                    return (isinstance(record, dict) and set(record) == {'id', 'revision', 'design'}
                            and record.get('id') == key.split('.')[-1] and isinstance(record['design'], dict))
                need(isinstance(data, dict) and all(known_setting(k,v) for k,v in data.items()), '未知偏好设置')
            else:
                entries.extend(_walk(path))
                known = {'Cache.db', 'Cache.db-shm', 'Cache.db-wal', 'fsCachedData',
                         'com.apple.metal', 'com.apple.metalfe', 'com.apple.nsurlsessiond'}
                need(all(p.name in known for p in path.iterdir()), '缓存中还有其他文件')
            for p, _ in entries:
                info = p.lstat()
                need(info.st_uid == os.getuid() and not info.st_mode & 0o022, '目录或文件权限异常')
                need(p.suffix.lower() not in ('.scenepack','.blockskin','.png','.mov'), '包含用户素材')
            yield path
        except (ValueError, OSError, plistlib.InvalidFileException, RecursionError) as exc:
            message = f'{path}（{exc}）'
            if message not in report['preserved']:
                report['preserved'].append(message)


def _recover(records, report, *, retiring_desktop=False):
    blocked = set()
    for folder, data in records:
        if not any(map(_active, data['steps'])):
            continue
        # Older versions marked a skipped Finder / Terminal operation as
        # undone. Let that adapter recheck it in case the conflict was resolved.
        for s in data['steps']:
            if s.get('undone') and _active(s):
                s['undone'] = False
        try:
            engine.reverse(folder, data, blocked=blocked, check=_before_undo, retiring_desktop=retiring_desktop)
            report['pending'] -= 1
            report['restored'].append(folder.name)
        except ValueError as exc:
            report['problems'].append(folder.name + ' ' + str(exc))


def _host(items):
    if 'app' in items and EXISTS(TARGETS['app'] / NESTED_HOST):
        return TARGETS['app'] / NESTED_HOST
    if 'workshop' in items and EXISTS(TARGETS['workshop']):
        return TARGETS['workshop']


def _cleanup(records, items, report):
    # Retain even successfully restored backups until every component and
    # the host have completed restoration. Always recheck after any prompts.
    if items:
        need(installed() == items, '安装记录已改变。')
        for key, expected in items.items():
            if EXISTS(TARGETS[key]):
                need(signature(key) == expected, '安装内容已改变 ' + str(TARGETS[key]))
        host = _host(items)
        if host:
            _quit_workshop(host)
    need(not EXISTS(engine.STATE/engine.entry.ACTIVE),'解锁视频仍在使用，已保留导入记录。')
    for folder, data in records:
        _verify_contents(folder, data)
    for folder, _ in records:
        _trash(folder)
        report['removed'].append(str(folder))
    if items and 'app' in items and EXISTS(TARGETS['app'] / NESTED_HOST):
        skins = engine.STATE.parent / 'Skins'
        if not skins.is_symlink() and skins.is_dir() and not any(skins.iterdir()):
            skins.rmdir()
        elif EXISTS(skins):
            report['preserved'].append('原有桌面素材 ' + str(skins))
    for p in (engine.HISTORY, engine.STATE / 'Chrome', engine.STATE.parent / 'PackFinder'):
        if not p.is_symlink() and p.is_dir() and not any(p.iterdir()):
            p.rmdir()
        elif EXISTS(p):
            report['preserved'].append('其他数据 ' + str(p))
    if not items:
        return
    if 'app' in items:
        for p in _auxiliary(report):
            if str(p) in report['planned']:
                _trash(p)
                report['removed'].append(str(p))
    if 'app' in items:
        from adapters import google
        base=google.folder()
        if base.parent == engine.STATE.parent/'AppColors' and not base.parent.is_symlink():
            directories=[base.parent/'Obsidian', base.parent]
            if str(base/'manifest.json') in report['planned']:
                directories.insert(0,base)
            for directory in directories:
                if (not directory.is_symlink() and directory.is_dir() and directory.stat().st_uid==os.getuid()
                        and not any(directory.iterdir())):
                    directory.rmdir()
    for k, path in TARGETS.items():
        if k not in items or not EXISTS(path):
            continue
        need(signature(k) == items[k], '文件已改变，已保留 ' + str(path))
        _trash(path)
        report['removed'].append(str(path))
    receipt = engine.STATE / 'installation.json'
    need(installed() == items, '安装记录已改变。')
    _trash(receipt)
    report['removed'].append(str(receipt))


def _retire_lock():
    state = engine.STATE
    lock = state / '.import.lock'
    # Called while holding the importer flock. No recursive directory removals.
    if list(state.iterdir()) == [lock] and _regular(lock).st_size == 0:
        lock.unlink()
        for p in (state, state.parent):
            if not any(p.iterdir()):
                p.rmdir()


def _run(dry_run, themes_only):
    report = dict(dryRun=dry_run, themesOnly=themes_only, removed=[], preserved=[],
                  problems=[], planned=[], restored=[])
    records, items = _scan(report, themes_only)
    problems = report['problems']
    if not dry_run and not problems and EXISTS(engine.STATE):
        try:
            if report['admin']:
                need(sys.stdin.isatty(), '需在本机终端运行，才能授权恢复共享航拍缓存。')
            _recover(records, report, retiring_desktop=not themes_only and _host(items) is not None)
            if not problems:
                _cleanup(records, items, report)
                if not themes_only:
                    _retire_lock()
        except Exception as exc:
            problems.append(str(exc) or '无法安全完成卸载。')
    report['complete'] = not problems
    lines = []
    if dry_run:
        lines.append(f"待撤销 {report['pending']} 批导入。确认恢复后，将把 {len(records)} 份记录和备份移至废纸篓。")
        if report['planned']:
            tools=[path.name for path in TARGETS.values() if str(path) in report['planned']]
            if tools:
                lines.append('将移到废纸篓的安装项有 ' + '、'.join(tools) + '。')
            other=len(report['planned'])-len(tools)
            if other:
                lines.append(f'另有 {other} 项已核对的本机设置、缓存或配套文件会移到废纸篓。')
            if not problems and _managed_login(_host(items)):
                lines.append('如已开启，将关闭景匣桌面的登录后自动启动。')
            if _host(items):
                lines.append('将正常退出桌面组件并检查系统 Dock 是否还原。')
        if report['admin']:
            lines.append('还原 macOS 15 共享航拍需在本机终端授权，影响使用该航拍的其他账户。')
        if report['aerial']:
            lines.append('收回景匣的锁屏动画。若你已换用其他墙纸，保留你的选择。')
        if str(engine.STATE.parent / 'UnlockClips') in report['planned']:
            lines.append('解锁视频的无声副本会移至废纸篓，原录屏保留。')
    else:
        lines.append(f"已撤销 {len(report['restored'])} 批导入，已将 {len(report['removed'])} 项移至废纸篓。")
    if problems:
        lines.append('有未解决的项目。' + ' '.join(problems[:3]))
        lines.append('请保留恢复资料并检查 ' + str(engine.STATE))
    if themes_only:
        lines.append('保留应用和工具。')
    if EXISTS(engine.STATE.parent/'Themes'):
        lines.append('保留「我的主题」中的本地副本，可在封面菜单里单独移除。')
    if report['chrome']:
        lines.append('如果 Chrome 仍加载景匣扩展，请在浏览器中手动移除，再按需恢复标签栏主题。')
    if report['saver']:
        lines.append('如曾选择景匣屏保，请在系统设置中另选屏保。')
    report['preserved'].extend(problems)
    if len(report['preserved']) > len(problems):
        lines.append('保留 ' + '、'.join(report['preserved'][:len(report['preserved'])-len(problems)][:5]) + '。')
    report['message'] = '\n'.join(lines)
    return report


def run(dry_run=True, themes_only=False):
    _safe_state()
    if dry_run or not EXISTS(engine.STATE):
        return _run(dry_run, themes_only)
    with engine.exclusive():
        result = _run(False, themes_only)
    return result


if __name__ == '__main__':
    os.umask(0o077)
    try:
        need(sys.argv[1:2] == ['record'], '用法：uninstall.py record app workshop skill cli')
        record(sys.argv[2:])
    except Exception as exc:
        sys.exit(str(exc))
