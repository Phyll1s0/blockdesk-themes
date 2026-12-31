"""Set up one reusable unpacked Chrome extension. No edits to the browser profile."""
from pathlib import Path
import os
from hashlib import sha256
from archive import need, parse, dump, LEGACY
from chrome_pack import ICONS
from . import apps, googleart
import palette

TRUSTED=Path(__file__).resolve().parents[1]/'google'
CORE=('manifest.json','palette.js','sync.js','surface.css')
NAMES=CORE+tuple(ICONS.values())

# Known signed build 1.0.0 only. Reject modified files; never trust executable
# bytes or a version string supplied by a scene archive.
OLD = {
    'manifest.json': 'c808b6758426522d54bb01ae9e22d116f34435bb7b79c65e588c4bab5ab2b5d3',
    'palette.js': '987a8a6664ec198caeba43c49e096b634fcc9b8a507fb9c40619854bfb7cc9c8',
    'sync.js': '5204c1aaaf4b9bbb90fb8bd89aa046bdbf025cd26e7277d1e3042cccdf6e1cbe',
    'surface.css': '0e5f153a16439463066e382948c620c4be871228bec38414016f7e72dd0d2a5d',
}

def folder():
    return apps._paths('google')[0].parent


PAGE=('tab.html','tab.js','tab.css')
TAB=PAGE+('quiet.png',)


def _templates(newtab):
    code={k:(TRUSTED/k).read_bytes() for k in (CORE+PAGE if newtab else CORE)}
    code.update({k:(LEGACY/'chrome/icons'/k).read_bytes() for k in ICONS.values()})
    manifest=parse(code['manifest.json'])
    manifest.update(icons=ICONS, version='1.1.1')
    if newtab:
        code['quiet.png']=(LEGACY/'chrome/icons/quiet.png').read_bytes()
        # Only the native settings switch can request this additional surface.
        manifest.update(name='景匣 · Google 与新标签页',version='1.2.1',
                        description='在本机跟随景匣主题。只装饰 Google 首页和搜索栏，并提供本地新标签页。搜索时将关键词发给 Google。',
                        chrome_url_overrides={'newtab':'tab.html'},
                        content_security_policy={'extension_pages':"default-src 'self'; object-src 'none'; img-src 'self' blob:; form-action https://www.google.com; frame-src 'none'; base-uri 'none'"})
    code['manifest.json']=dump(manifest)
    return code


def status(install=False,newtab=None):
    base=folder()
    path=base/'active.json'
    apps._check_dirs(path)
    config=apps._read(path)
    if config is not None:
        palette.validate(parse(config))
    entries=set(os.listdir(base)) if os.path.lexists(base) else set()
    existing=entries-{'active.json'}
    # Chrome may create caches next to a loaded unpacked extension.
    # They are never used by ScenePack. A modified template is still rejected.
    for name in ('_metadata','.DS_Store'):
        if name not in existing:continue
        if name=='_metadata':
            apps._check_dirs(base/name/'file')
            for child in (base/name).iterdir():
                need(child.name in ('computed_hashes.json','verified_contents.json','generated_indexed_rulesets') and
                     apps._read(child) is not None,'Google 扩展的缓存目录有其他内容，已保留。')
        else:apps._read(base/name)
        existing.remove(name)
    cache=googleart.inspect(base,existing)
    existing-=cache
    error='Google 同步目录包含额外文件或模板已更改，未覆盖。请检查原目录。'
    extended=existing in (set(NAMES+TAB),set(CORE+PAGE))
    need(not existing or extended or existing in (set(NAMES),set(CORE)),error)
    need(not cache or extended,error)
    old=_templates(extended)
    current={k:apps._read(base/k) for k in existing}
    upgrade=bool(existing and current!=old)
    if upgrade:
        # Both unmarked layouts were shipped before the geometric icon.
        # Only a complete known set can be upgraded. Never trust an index
        # supplied by the extension folder itself.
        earlier='582c564e55ca36f442eef71eb0a590405647cac5111aaac88bdf2cf5d26012ce' if extended else \
                'f5670a7a5e9f45dee3fd10ec418910a91e098ce3f8773038ba7cfa7bacf91b63'
        prior={'manifest.json':earlier,'tab.html':'ba597deb5bf890729f2fbce1c337f6ddff1b747560239ca64740875bf18abe03'}
        recognized=existing==set(CORE+PAGE if extended else CORE) and all(
            v is not None and (sha256(v).hexdigest()==prior[k] if k in prior else v==old[k])
            for k,v in current.items())
        legacy=not extended and existing==set(CORE) and all(
            v is not None and sha256(v).hexdigest()==OLD[k] for k,v in current.items())
        need(recognized or legacy,error)
    chosen=extended if newtab is None else newtab
    expected=_templates(chosen)
    if install and current!=expected:
        base.mkdir(mode=0o700,parents=True,exist_ok=True)
        apps._check_dirs(path)
        changed=[]
        try:
            if extended and not chosen:googleart.publish(base,False)
            # Only trusted bytes. New page assets must exist before publishing
            # the new manifest. Remove old assets after revoking the override.
            order=list(reversed(expected))+sorted(set(current)-set(expected))
            for k in order:
                if current.get(k)!=expected.get(k):
                    apps._commit(base/k,current.get(k),expected.get(k))
                    changed.append(k)
            result=status()
            need(not result['updateAvailable'],error)
            if existing:
                result.update(updated=True,message='已更新 Google 同步扩展。请在 Chrome 扩展页重新加载一次，并刷新旧标签页。')
            return result
        except Exception:
            for k in reversed(changed):
                if apps._read(base/k)==expected.get(k):
                    apps._commit(base/k,expected.get(k),current.get(k))
            raise
    return dict(folder=str(base),prepared=bool(existing),active=config is not None,newtab=extended,
                version=parse(old['manifest.json'])['version'],
                updateAvailable=upgrade,updated=False,
                message='可更新 Google 同步扩展。' if upgrade else
                '扩展文件已就位，首次使用请在 Chrome 确认加载。' if existing else '首次使用需要在 Chrome 加载一次。')


def prepare(newtab):
    result=status(install=True,newtab=newtab)
    if result['newtab']:result['illustrated']=googleart.publish(folder(),True)
    return result


def refresh():
    # A color-only user has neither a new tab page nor a visual cache.
    base=folder()
    if not os.path.lexists(base/'tab.html'):return
    if status()['newtab']:googleart.publish(base,True)


def removable():
    state=status()
    if not state['prepared']:return []
    extra=googleart.inspect(folder(),set(os.listdir(folder())))
    return list(NAMES)+list(TAB if state['newtab'] else ())+sorted(extra)
