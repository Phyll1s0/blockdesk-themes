"""macOS 27 per-user aerials. No root, launch agents, UI scripting or system assets.

An aerial is the desktop background revealed by a direct lock. An individual Idle
choice is independent. Keep the on-disk format isolated here: Apple may change it.
"""
from pathlib import Path
from urllib.parse import unquote, urlparse
import datetime
import hashlib
import os
import platform
import plistlib
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import uuid

from archive import digest, dump, need, parse
from . import lock

ROOT = Path.home() / 'Library/Application Support/com.apple.wallpaper'
SYSTEM = Path('/System/Library/ExtensionKit/Extensions/WallpaperAerialsExtension.appex/Contents/Resources')
PLAYER = SYSTEM.parent / 'MacOS/WallpaperAerialsExtension'
AGENT = Path('/System/Library/CoreServices/WallpaperAgent.app/Contents/MacOS/WallpaperAgent')
GROUP = '0F87A9C3-B25F-485A-A5C5-BD6A7DF63C59'
SUBGROUP = '801A1DC2-ECD4-42FC-B0BF-DF23044DF66B'
PROVIDER = 'com.apple.wallpaper.choice.aerials'
SCOPES = ('AllSpacesAndDisplays', 'SystemDefault')
JOURNAL, BEFORE, OPTIONS = 'aerial.json', 'catalog-before.json', 'desktop-before.plist'
SHA = re.compile('[a-f0-9]{64}')
FORMAT = '暂时无法识别此 Mac 的墙纸设置，已保留原状。'
CHANGED = '墙纸设置在操作期间有变化，已保留现状，请重新检查。'
COMPLEX = '这台 Mac 设有不同空间或显示器的独立墙纸。可先在墙纸设置中开启「在所有空间中显示」。'
MISSING = '请先打开一次「系统设置 → 墙纸」，等系统载入墙纸后再重试。'
MANUAL = '系统墙纸目录已更新，景匣保留了现有素材和备份。'
LIMIT = 8 * 1024 * 1024


def available():
    return sys.platform == 'darwin' and platform.mac_ver()[0].split('.')[0] == '27'


def _paths():
    need(available(), '此动态锁屏适配当前支持 macOS 27。')
    need(os.getuid() == os.geteuid() != 0, '请用当前普通账户设置锁屏动画。')
    base = ROOT / 'aerials'
    for p in [ROOT, ROOT / 'Store', base, base / 'manifest', base / 'videos', base / 'thumbnails']:
        need(p.is_dir(), MISSING)
        _safe(p, directory=True)
    manifest,index = base / 'manifest/entries.json', ROOT / 'Store/Index.plist'
    need(manifest.is_file() and index.is_file(), MISSING)
    return manifest,index


def _safe(path, directory=False, limit=LIMIT):
    st = path.lstat()
    kind = stat.S_ISDIR(st.st_mode) if directory else (
        stat.S_ISREG(st.st_mode) and st.st_nlink == 1 and 0 < st.st_size <= limit)
    need(kind and path.resolve() == path and st.st_uid == os.getuid()
         and not st.st_mode & 0o022, '文件权限或位置不符合预期，已保留 ' + path.name)
    return st


def _read(file):
    _safe(file)
    return file.read_bytes()


def _sha(data):
    return hashlib.sha256(data).hexdigest()


def _plist(data):
    return plistlib.dumps(data, fmt=plistlib.FMT_BINARY, sort_keys=False)


def _replace(path, original, data):
    """Commit only against the exact snapshot used for planning."""
    st = _safe(path)
    with tempfile.TemporaryDirectory(dir=path.parent) as stage:
        tmp = Path(stage) / path.name
        with tmp.open('xb') as f:
            os.fchmod(f.fileno(), stat.S_IMODE(st.st_mode) & 0o644)
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        need(_read(path) == original, CHANGED)
        os.replace(tmp, path)


def _label(text):
    text = ' '.join(str(text).split())[:60]
    need(text and all(c.isprintable() for c in text), '请给锁屏动画取一个名称。')
    return text


def _identifier(key):
    need(isinstance(key, str) and SHA.fullmatch(key), '视频标识无效。')
    return str(uuid.uuid5(uuid.UUID(GROUP), key)).upper()


def _url(identifier, ext):
    # Reserved non-resolving origin. No URL can come from a theme or receipt.
    return 'https://scenepack.invalid/' + identifier + '.' + ext


def _asset(key, name, order):
    identifier = _identifier(key)
    label = _label(name)
    return dict(id=identifier, accessibilityLabel=label, localizedNameKey=label,
                categories=[GROUP], subcategories=[SUBGROUP], preferredOrder=order,
                pointsOfInterest={}, showInTopLevel=True, includeInShuffle=False,
                shotID='SCENEPACK_' + identifier[:8], previewImage=_url(identifier, 'png'),
                **{'url-4K-SDR-240FPS': _url(identifier, 'mov')})


def _catalog(raw):
    doc = parse(raw)
    need(isinstance(doc, dict) and type(doc.get('version')) is int and 1 <= doc['version'] <= 3, FORMAT)
    for name in ('assets', 'categories'):
        rows = doc.get(name)
        need(isinstance(rows, list) and rows and all(
            isinstance(row, dict) and isinstance(row.get('id'), str) for row in rows)
            and len({row['id'] for row in rows}) == len(rows), FORMAT)
    return doc


def _strings(folder, locale):
    path = folder / 'TVIdleScreenStrings.bundle/Contents/Resources/Localizable.nocache.loctable'
    if path.is_file() and path.resolve() == path and path.stat().st_size <= 32 * 1024 * 1024:
        table = plistlib.loads(path.read_bytes())
        if isinstance(table, dict):
            return table.get(locale) or table.get(locale.split('_')[0]) or table.get('en', {})
    return {}


def _fallback_labels(doc):
    # A newer bundled catalog can have labels missing in the older downloaded
    # translation table. Do not edit either signed bundle.
    try:
        languages = subprocess.check_output(['/usr/bin/defaults','read','-g','AppleLanguages'],
                                             text=True, stderr=subprocess.DEVNULL, timeout=3)
        lang = re.search(r'[a-z]{2}(?:-[A-Za-z]+)*', languages)[0]
        locale = ('zh_CN' if lang.startswith('zh-Hans') else 'zh_TW' if lang.startswith('zh-Hant')
                  else lang.replace('-', '_'))
        local = _strings(ROOT / 'aerials/manifest', locale)
        newer = _strings(SYSTEM, locale)
        if not isinstance(local,dict) or not local or not isinstance(newer,dict):
            return
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, plistlib.InvalidFileException):
        return
    rows = doc['assets'] + doc['categories'] + [sub for row in doc['categories'] for sub in row.get('subcategories', [])]
    for row in rows:
        for k in ('localizedNameKey', 'localizedDescriptionKey'):
            key = row.get(k)
            if key and key not in local and isinstance(newer.get(key), str):
                row[k] = newer[key]


def _active_catalog(raw):
    downloaded = _catalog(raw)
    packaged = _catalog((SYSTEM / 'entries.json').read_bytes())
    if downloaded['version'] >= packaged['version']:
        return downloaded
    # Preserve the previously effective set, including newly bundled aerials.
    # Do not replace a third-party group or a video reference we don't know.
    for section in ['categories','assets']:
        items = {x['id']: x for x in packaged[section]}
        need(all(x['id'] in items and (section != 'assets' or
                 items[x['id']].get('url-4K-SDR-240FPS') == x.get('url-4K-SDR-240FPS'))
                 for x in downloaded[section]), MANUAL)
    _fallback_labels(packaged)
    return packaged


def _ours(doc):
    groups = [x for x in doc['categories'] if x['id'] == GROUP]
    rows = [r for r in doc['assets'] if GROUP in r.get('categories', [])]
    need(bool(rows) == bool(groups), MANUAL)
    for row in rows:
        i = row['id']
        need(str(uuid.UUID(i)).upper() == i and row.get('categories') == [GROUP]
             and row.get('subcategories') == [SUBGROUP] and row.get('previewImage') == _url(i,'png')
             and row.get('url-4K-SDR-240FPS') == _url(i,'mov'), MANUAL)
    return rows


def _append(doc, assets):
    if not _ours(doc):
        first = assets[0]
        group = dict(id=GROUP, localizedNameKey='景匣', localizedDescriptionKey='景匣',
                     preferredOrder=1+max(x['preferredOrder'] for x in doc['categories']),
                     previewImage=first['previewImage'], representativeAssetID=first['id'])
        group['subcategories'] = [dict(group, id=SUBGROUP, preferredOrder=0)]
        doc['categories'].append(group)
    doc['assets'].extend(assets)
    need(len({r['id'] for r in doc['assets']}) == len(doc['assets']), '同名墙纸已存在。')


def _slot(choice):
    return {'individual':'Desktop', 'linked':'Linked'}.get(choice.get('Type'))


def _index(raw):
    data = plistlib.loads(raw)
    need(isinstance(data, dict) and all(isinstance(data.get(s), dict) for s in SCOPES), FORMAT)
    need(not data.get('Spaces') and not data.get('Displays'), COMPLEX)
    for scope in SCOPES:
        group = data[scope]
        key = _slot(group)
        need(key and isinstance(group.get(key), dict) and isinstance(group[key].get('Content'), dict)
             and isinstance(group[key]['Content'].get('Choices'), list), FORMAT)
    return data


def _picked(group, key=None):
    items = group.get(key or _slot(group), {}).get('Content', {}).get('Choices', [])
    need(isinstance(items,list) and all(isinstance(x,dict) for x in items), FORMAT)
    if len(items) != 1 or items[0].get('Provider') != PROVIDER:
        return None
    raw = items[0].get('Configuration')
    need(isinstance(raw,bytes), FORMAT)
    config = plistlib.loads(raw)
    need(isinstance(config,dict) and isinstance(config.get('assetID'),str), FORMAT)
    return config['assetID']


def _selected(settings):
    ids = {_picked(settings[s]) for s in SCOPES}
    return ids.pop() if len(ids) == 1 else None


def _desktop(identifier):
    choice = dict(Provider=PROVIDER, Files=[], Configuration=_plist({'assetID': identifier}))
    return dict(Choices=[choice], Shuffle='$null', EncodedOptionValues=_plist({'values': {}}))


def _patch(raw, *, select=None, restore=None, owned=()):
    """Keep Idle, other metadata and the user's later wallpaper choices intact."""
    data = _index(raw)
    old = _index(restore) if restore else None
    # plistlib on Python 3.9 expects a naive UTC timestamp.
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    changed = False
    for scope in SCOPES:
        group = data[scope]
        if old is not None:
            need(_picked(group, 'Idle') not in owned, '该动画仍被单独用作屏保，请先在墙纸设置中切换屏保。')
            if _picked(group) not in owned:
                continue
            saved = old[scope]
            # The user can change the screen saver to Automatic after the
            # initial import. Keep today's layout, restore only the artwork.
            content = saved[_slot(saved)]['Content']
        else:
            content = _desktop(select)
        # Binary plists can intern a single dictionary for both scopes.
        group = data[scope] = group.copy()
        target = group[_slot(group)] = group[_slot(group)].copy()
        if target['Content'] != content:
            target.update(Content=content, LastSet=now, LastUse=now)
            changed = True
    return _plist(data) if changed else raw


def _idle(settings):
    top = settings[SCOPES[0]]
    if _slot(top) == 'Linked':
        return '跟随系统墙纸'
    items = top.get('Idle', {}).get('Content', {}).get('Choices', [])
    if len(items) == 1 and items[0].get('Provider') == 'com.apple.wallpaper.choice.screen-saver':
        try:
            url = plistlib.loads(items[0]['Configuration'])['module']['relative']
            return _label(Path(unquote(urlparse(url).path)).stem)
        except (KeyError, TypeError, ValueError, plistlib.InvalidFileException):
            pass
    return '保留系统选择'


def _processes():
    # Only this user's two Apple wallpaper processes, never loginwindow or Dock.
    rows = subprocess.check_output(['/bin/ps','-axo','uid=,pid=,comm='],text=True,timeout=5).splitlines()
    return [(int(pid), exe) for parts in (r.split(None, 2) for r in rows) if len(parts)==3
            for uid,pid,exe in [parts] if uid == str(os.getuid()) and exe in (str(AGENT),str(PLAYER))]


def _loaded(identifier):
    try:
        pids = [str(p) for p,exe in _processes() if exe == str(PLAYER)]
        if pids:
            result = subprocess.run(['/usr/sbin/lsof','-nP','-a','-p',','.join(pids),'-Fn',
                                     str(ROOT / 'aerials/videos' / (identifier + '.mov'))],
                                    capture_output=True,timeout=3)
            return result.returncode == 0
    except (OSError, subprocess.SubprocessError):
        pass
    return False


def _reload():
    # On 27.3 terminating the player first can make the agent write its
    # cached selection back over the new Index. Let it retire its own player.
    for pid,exe in _processes():
        if exe == str(AGENT) and (pid,exe) in _processes():
            try:
                os.kill(pid, signal.SIGTERM)
                time.sleep(0.55)
            except ProcessLookupError:
                pass


def _confirm(identifier):
    deadline = time.monotonic()+10
    while time.monotonic() < deadline:
        time.sleep(0.25)
        if not _loaded(identifier):
            continue
        manifest,index = _paths()
        if _selected(_index(_read(index))) == identifier and any(
                r['id'] == identifier for r in _ours(_catalog(_read(manifest)))):
            return
    raise ValueError('系统未加载这段视频，已停止应用。请检查墙纸设置后重试。')


def _sources(identifier):
    return ('videos/'+identifier+'.mov', 'thumbnails/'+identifier+'.png')


def _tag(file, url):
    subprocess.run(['/usr/bin/xattr','-w','SourceURL',url,str(file)],check=True,capture_output=True,timeout=6)
    need(_source_url(file)==url, '无法确认墙纸视频来源。')


def _source_url(file):
    result = subprocess.run(['/usr/bin/xattr','-p','SourceURL',str(file)],capture_output=True,timeout=6)
    return result.stdout.decode('utf8','replace').strip() if result.returncode == 0 else None


def _asset_ok(asset, exact=False):
    i = asset['id']
    for name in _sources(i):
        file = ROOT / 'aerials' / name
        _safe(file, limit=lock.MAX_BYTES)
        need(_source_url(file) == _url(i, file.suffix[1:]), '景匣的墙纸文件已变化，未覆盖。')
        if exact and file.suffix == '.mov':
            need(_identifier(digest(file)) == i, '墙纸视频内容已变化。')


def status():
    manifest,index = _paths()
    data = _index(_read(index))
    current = _selected(data)
    choices = []
    for row in _ours(_catalog(_read(manifest))):
        identifier = row['id']
        _asset_ok(row)
        choices.append(dict(id=identifier, name=_label(row['accessibilityLabel']),
                            thumbnail=str(ROOT / 'aerials' / _sources(identifier)[1])))
    selected = next((r for r in choices if r['id']==current), None)
    return dict(items=choices, active=selected and current, idle=_idle(data),
                loaded=bool(selected and _loaded(current)))


def movie(identifier):
    manifest,_ = _paths()
    row = next((r for r in _ours(_catalog(_read(manifest))) if r['id'] == identifier), None)
    need(row, '系统里未找到这段景匣动画。')
    _asset_ok(row, exact=True)
    return ROOT/'aerials'/_sources(identifier)[0]


def _switch(identifier):
    movie(identifier)
    _,index = _paths()
    before = _read(index)
    after = _patch(before, select=identifier)
    if before == after and _loaded(identifier):
        return
    if before != after:
        _replace(index,before,after)
    try:
        _reload()
        _confirm(identifier)
    except BaseException:
        if before != after:
            _restore_choice(index,before,{identifier})
        raise


def _restore_choice(index, backup, owned):
    now = _read(index)
    patched = _patch(now,restore=backup,owned=owned)
    if patched != now:
        _replace(index,now,patched)
        _reload()
        _verify_choice(index,patched)


def _verify_choice(index, expected):
    """Wait for the relaunched agent and check both scopes, ignoring use dates."""
    wanted=_index(expected)
    def matches():
        actual=_index(_read(index))
        return all(_slot(actual[s])==_slot(wanted[s])
                   and actual[s][_slot(actual[s])]['Content']['Choices'] ==
                   wanted[s][_slot(wanted[s])]['Content']['Choices'] for s in SCOPES)
    need(matches(),'系统没有保留墙纸选择，素材和恢复记录已保留。请重试。')


def _transcode(movie, target):
    encoder = Path(__file__).parent.parent / 'encode'
    args = [str(encoder)] if encoder.is_file() else [
        '/usr/bin/swift','-suppress-warnings',str(encoder.with_suffix('.swift'))]
    res = subprocess.run(args+[str(movie),str(target)], stdin=subprocess.DEVNULL,
                         capture_output=True, text=True,timeout=720)
    need(not res.returncode, res.stderr.strip()[-250:] or '本机无法转换这段视频，请换一个横向视频。')


def _prepare(movie, target, poster):
    movie = Path(movie).absolute()
    lock._regular(movie)
    need(movie.suffix.lower() in ('.mov','.mp4'), '请选择本机 MOV 或 MP4 视频。')
    if movie.suffix.lower()=='.mov':
        try:
            lock.inspect_asset(movie,poster)
        except ValueError:
            if poster.exists():
                poster.unlink()
        else:
            return movie
    _transcode(movie,target)
    lock.inspect_asset(target,poster)
    return target


def source_plan(movie, poster, native):
    import videos
    detail=videos.validate(movie,'lock',{'container':movie.suffix[1:]},poster)
    need(native and available(),'普通视频需用 macOS 27 锁屏动画。共享航拍和独立屏保请使用分层 HEVC MOV。')
    manifest,index=_paths()
    _active_catalog(_read(manifest))
    _selected(_index(_read(index)))
    return dict(status='ready',detail='启用时给系统生成兼容副本，原片保留。同时更换系统墙纸。'+detail)


def plan(movie, poster=None):
    try:
        manifest,index = _paths()
        rows = _ours(_active_catalog(_read(manifest)))
        current = _selected(_index(_read(index)))
        movie = Path(movie)
        detail = lock.inspect_asset(movie, poster)
        wanted = _identifier(digest(movie))
        existing = next((r for r in rows if r['id']==wanted), None)
        if existing:
            _asset_ok(existing, exact=True)
            if wanted==current and _loaded(wanted):
                return dict(status='same',detail='系统已选用并加载这段锁屏动画。')
        return dict(status='ready',detail='按锁屏键播放。同步更换系统墙纸，保留空闲计时。无需管理员密码。'+detail)
    except (ValueError, OSError, KeyError, TypeError, plistlib.InvalidFileException) as exc:
        return dict(status='blocked',detail=str(exc) or FORMAT)


def _new_file(source, dest, expected, url):
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        scratch = Path(tmp)/dest.name
        shutil.copyfile(source,scratch)
        scratch.chmod(0o600)
        need(digest(scratch)==expected, '复制时素材有变化，请重试。')
        _tag(scratch,url)
        os.link(scratch,dest)  # fail on any collision, including a dangling symlink


def _backup(path, data):
    with path.open('xb') as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())


def _installed(history):
    """Only consult completed entries with matching journals and intact backups."""
    for folder in history.iterdir():
        if not re.fullmatch(r'\d{8}-\d{6}-[0-9a-f]{10}',folder.name):
            continue
        _safe(folder, directory=True)
        entry = parse(_read(folder/'receipt.json'))
        if entry.get('state') != 'installed':
            continue
        for step in entry.get('steps',[]):
            if step.get('adapter') != 'aerial' or step.get('undone') or not step.get('changed',True):
                continue
            meta = step['receipt']
            journal = parse(_read(folder/'lock'/JOURNAL))
            need(isinstance(journal,dict) and all(meta.get(k)==v for k,v in journal.items()), '锁屏恢复记录不匹配。')
            _,prefs = _validated(journal,folder/'lock')
            yield entry['created_ns'],journal,prefs


def _conversions(history, existing):
    # AVAssetWriter timestamps a new MOV even for identical input. Remember
    # only an input digest, never the user's source path. A match is a hint:
    # the MOV's own content, id and SourceURL are still checked before use.
    found = {}
    if existing:
        for _,record,_ in _installed(history):
            for source,i in record.get('conversions',{}).items():
                if i in existing:
                    found[source] = record['files'][_sources(i)[0]]
    return found


def apply(clips, folder, picked=0):
    """Install one or more named clips. The engine journals this as a single step."""
    manifest,index = _paths()
    _safe(folder,directory=True)
    need(1 <= len(clips) <= 3 and 0 <= picked < len(clips), '请选一至三段视频。')
    with tempfile.TemporaryDirectory() as tmp:
        previous = _read(manifest)
        doc = _active_catalog(previous)
        existing = {row['id']:row for row in _ours(doc)}
        reuse = _conversions(folder.parent.parent,existing)
        staged,prepared = [],{}
        for i,(title,source) in enumerate(clips):
            source = Path(source).absolute()
            lock._regular(source)
            need(source.suffix.lower() in ('.mov','.mp4'), '请选择本机 MOV 或 MP4 视频。')
            raw = digest(source)
            if raw in prepared:
                staged.append(prepared[raw])
                continue
            if raw in reuse or _identifier(raw) in existing:
                key = reuse.get(raw,raw)
                movie,poster = None,None
            else:
                dest = Path(tmp)/str(i)
                poster = dest.with_suffix('.png')
                movie = _prepare(source,dest.with_suffix('.mov'),poster)
                key = raw if movie==source else digest(movie)
                need(movie==source or raw==digest(source), '转码期间原片有变化，请重新选择。')
            prepared[raw] = (_label(title),movie,poster,key,raw)
            staged.append(prepared[raw])
        need(_read(manifest)==previous, CHANGED)
        first = not existing
        added, files, urls, conversions = [], {}, {}, {}
        for title,movie,poster,key,raw in staged:
            i = _identifier(key)
            if i in existing:
                _asset_ok(existing[i], exact=True)
                continue
            if key != raw:
                conversions[raw] = i
            if any(r['id']==i for r in added):
                continue
            entry = _asset(key,title,len(existing)+len(added))
            added.append(entry)
            video,png = _sources(i)
            files.update({video:movie,png:poster})
            urls.update({video:_url(i,'mov'),png:_url(i,'png')})
            if first and len(added)==1:
                tile = 'thumbnails/'+SUBGROUP+'.png'
                files[tile],urls[tile] = poster,urls[png]
        selected = _identifier(staged[picked][3])
        if added:
            _append(doc,added)
        modified = dump(doc) if added else previous
        need(len(modified) <= LIMIT, '墙纸目录过大，请先整理。')
        before = _read(index)
        next_index = _patch(before, select=selected)
        if not added and next_index==before:
            _switch(selected)
            return dict(changed=False,selected=selected,detail='系统已选用这段锁屏动画。')
        need(all(not os.path.lexists(ROOT/'aerials'/f) for f in files), '同名墙纸素材已存在，已保留。')
        hashes = {f:digest(p) for f,p in files.items()}
        need(all(_identifier(hashes[_sources(r['id'])[0]])==r['id'] for r in added), '视频在准备过程中有变化，请重试。')
        record = dict(version=1,before=_sha(previous),after=_sha(modified),options=_sha(before),
                      selected=selected,added=[i['id'] for i in added],files=hashes,urls=urls)
        if conversions:
            record['conversions'] = conversions
        _backup(folder/BEFORE,previous)
        _backup(folder/OPTIONS,before)
        _backup(folder/JOURNAL,dump(record))
        for f,src in files.items():
            _new_file(src,ROOT/'aerials'/f,hashes[f],urls[f])
        if added:
            _replace(manifest,previous,modified)
        if next_index != before:
            _replace(index,before,next_index)
        _reload()
        _confirm(selected)
        return dict(**record,changed=True,detail='锁屏动画已应用，系统已加载视频。用平常的锁屏键即可查看。')


def _validated(record, folder):
    need(record.get('version')==1 and all(isinstance(record.get(k),str) and SHA.fullmatch(record[k])
         for k in ('before','after','options')), '锁屏恢复记录已损坏。')
    identifiers = record['added']
    need(isinstance(identifiers,list) and len(identifiers) <= 3, FORMAT)
    conversions = record.get('conversions',{})
    need(isinstance(conversions,dict) and len(conversions)<=3 and all(
        SHA.fullmatch(key) and i in identifiers for key,i in conversions.items()), FORMAT)
    expected = set()
    for i in identifiers:
        need(isinstance(i,str) and str(uuid.UUID(i)).upper()==i, FORMAT)
        video,png = _sources(i)
        need(_identifier(record['files'][video])==i, FORMAT)
        expected.update((video,png))
        need(record['urls'][video]==_url(i,'mov') and record['urls'][png]==_url(i,'png'), FORMAT)
    tile = 'thumbnails/'+SUBGROUP+'.png'
    if tile in record['files']:
        need(identifiers and record['urls'][tile]==_url(identifiers[0],'png'), FORMAT)
        expected.add(tile)
    need(expected == set(record['files']) == set(record['urls'])
         and all(SHA.fullmatch(x) for x in record['files'].values()), FORMAT)
    saved, prefs = _read(folder/BEFORE),_read(folder/OPTIONS)
    need(_sha(saved)==record['before'] and _sha(prefs)==record['options'], '原墙纸备份已变化，无法还原。')
    _index(prefs)
    known = set(identifiers) | {a['id'] for a in _ours(_catalog(saved))}
    need(record['selected'] in known, FORMAT)
    return saved,prefs


def undo(receipt, folder):
    _safe(folder,directory=True)
    if not os.path.lexists(folder/JOURNAL):
        need(not receipt, '锁屏恢复记录缺失。')
        return '锁屏动画未写入。'
    manifest,index = _paths()
    record = parse(_read(folder/JOURNAL))
    need(not receipt or all(receipt.get(k)==v for k,v in record.items()), '锁屏恢复记录不匹配。')
    saved,prefs = _validated(record,folder)
    live = _read(manifest)
    owned = set(record['added'])
    if _sha(live) not in (record['before'],record['after']):
        # Apple can refresh the catalog. Never replace an independent edit.
        fresh = _catalog(live)
        need(not any(x['id'] in owned for x in fresh['assets']), MANUAL)
        if 'thumbnails/'+SUBGROUP+'.png' in record['files']:
            need(not any(x['id'] == GROUP for x in fresh['categories']), MANUAL)
    pending = []
    for rel,expected in record['files'].items():
        file = ROOT / 'aerials' / rel
        if os.path.lexists(file):
            _safe(file,limit=lock.MAX_BYTES)
            need(digest(file)==expected and _source_url(file)==record['urls'][rel], '锁屏素材已改动，已保留动画和备份。')
            out = folder / ('removed-'+file.name)
            need(not os.path.lexists(out), '恢复目录已有同名文件，未覆盖。')
            pending.append((file,out))
    current = _read(index)
    restored = _patch(current,restore=prefs,owned=owned | {record['selected']})
    if restored != current:
        _replace(index,current,restored)
    if _sha(live) == record['after'] and live != saved:
        _replace(manifest,live,saved)
    if current!=restored or live!=saved:
        _reload()
    if current!=restored:
        _verify_choice(index,restored)
    for file,out in pending:
        os.rename(file,out)
    return '已收回景匣锁屏动画。' + ('原墙纸已恢复。' if current!=restored else '保留当前墙纸选择。')


def restore_original(history, *, preview=False):
    """Deactivate the gallery without removing its video files or consuming undo."""
    manifest,index = _paths()
    ids = {r['id'] for r in _ours(_catalog(_read(manifest)))}
    if _selected(_index(_read(index))) not in ids:
        return
    candidates = []
    for created,_,prefs in _installed(history):
        if _selected(_index(prefs)) not in ids:
            candidates.append((created,prefs))
    need(candidates, '未找到可验证的墙纸备份。请在系统设置里选用其他墙纸。')
    backup=max(candidates,key=lambda x:x[0])[1]
    if preview:
        _patch(_read(index),restore=backup,owned=ids)
        return
    _restore_choice(index,backup,ids)
    need(_selected(_index(_read(index))) not in ids, '尚未确认原墙纸，已保留动画。')
