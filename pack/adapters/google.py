"""Set up one reusable unpacked Chrome extension. No edits to the browser profile."""
from pathlib import Path
import os
from archive import need, parse
from . import apps
import palette

TRUSTED=Path(__file__).resolve().parents[1]/'google'
NAMES=('manifest.json','palette.js','sync.js','surface.css')


def folder():
    return apps._paths('google')[0].parent


def status(install=False):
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
    expected={k:(TRUSTED/k).read_bytes() for k in NAMES}
    error='Google 同步目录包含额外文件或模板已更改，未覆盖。请检查原目录。'
    if existing:
        need(existing==set(NAMES) and all(apps._read(base/k)==v for k,v in expected.items()),error)
    if install and not existing:
        # Publish code only from signed/bundled templates. The archive supplies RGB values only.
        base.mkdir(mode=0o700,parents=True,exist_ok=True)
        apps._check_dirs(path)
        created=[]
        try:
            for k in reversed(NAMES):
                apps._commit(base/k,None,expected[k])
                created.append(k)
            return status()
        except Exception:
            for k in created:
                if apps._read(base/k)==expected[k]:
                    apps._commit(base/k,expected[k],None)
            raise
    return dict(folder=str(base),prepared=bool(existing),active=config is not None,
                message='扩展文件已就位，首次使用请在 Chrome 确认加载。' if existing else '首次使用需要在 Chrome 加载一次。')
