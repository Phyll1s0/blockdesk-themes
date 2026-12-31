"""Publish locally managed scene PNGs for an explicitly enabled new-tab page.

Only local extension pages see these resources. No extension API exposes them
to web pages. File names are derived here, never taken from an imported pack.
"""
import base64
import re
from hashlib import sha256

from archive import dump, need, parse
from . import apps, desktop

INDEX='tab-scene.json'
WALL=re.compile(r'wall-([0-9a-f]{64})\.png\Z')
LIMIT=8*1024**2
UNSAFE='新标签页的本地图片已被修改，文件已保留。'


def _name(data):
    return 'wall-'+sha256(data).hexdigest()+'.png'


def _index(data):
    """Only our own strictly typed descriptor is eligible for replacement."""
    from skinpack_v4 import PHASES, TIME, HASH
    try:
        obj=parse(data)
        need(isinstance(obj,dict) and set(obj)=={'format','colors','title','phases','transit'} and
             obj['format']=='scene.tab/1' and type(obj['transit']) is bool and
             isinstance(obj['colors'],str) and HASH.fullmatch(obj['colors']) and
             isinstance(obj['title'],str) and 0<len(obj['title'])<=96 and obj['title'].isprintable() and
             isinstance(obj['phases'],dict) and set(obj['phases'])==set(PHASES),UNSAFE)
        for row in obj['phases'].values():
            need(isinstance(row,dict) and set(row)=={'start','file'} and
                 TIME.fullmatch(row['start']) and WALL.fullmatch(row['file']),UNSAFE)
        need(data==dump(obj),UNSAFE)
        return obj
    except (ValueError,AttributeError,KeyError,TypeError,RecursionError) as e:
        raise ValueError(UNSAFE) from e


def inspect(base,entries):
    photos={k for k in entries if WALL.fullmatch(k)}
    # Up to one set on each side of an interrupted switch.
    need(len(photos)<=8,UNSAFE)
    for name in photos:
        data=apps._read(base/name,limit=LIMIT)
        need(data is not None and _name(data)==name,UNSAFE)
    if INDEX in entries:
        _index(apps._read(base/INDEX))
        photos.add(INDEX)
    return photos


def _capture():
    """No arbitrary wallpaper, personal file, application path or lock footage."""
    import lifecycle
    from skinpack_v4 import PHASES, validate_png
    if not apps.companion('google')['active']:return None,{}
    raw=apps._read(apps._paths('google')[0])
    if raw is None:return None,{}
    pair=parse(raw)
    snapshot=next((item.get('receipt',{}) for _,item in lifecycle._journals()
                   if item['key']=='desktop'),{})
    if not snapshot.get('world') or not snapshot.get('target'):return None,{}
    source=apps._read(desktop.SKINS/desktop.WORLD,limit=44*1024**2)
    base=apps._read(desktop.ACTIVE,limit=32*1024**2)
    if not source or not base or sha256(source).hexdigest()!=snapshot['world'] or \
            sha256(base).hexdigest()!=snapshot['target']:return None,{}
    scene=parse(source)
    if scene.get('format')!='scene.world/1' or scene.get('desktopID')!=snapshot['target']:return None,{}
    palettes=scene.get('palettes',{})
    for mode in ('light','dark'):
        if palettes.get(mode)!={k:int(v[1:],16) for k,v in pair[mode].items()}:
            return None,{}
    skin=parse(base)
    result=dict(format='scene.tab/1',title=scene['name'],colors=sha256(raw).hexdigest(),
                phases={},transit=scene.get('interface',{}).get('scene')=='transit')
    media={}
    for key in PHASES:
        phase=scene['phases'][key]
        ref=phase['parts'].get('desktop',{}).get('assets',{}).get('background')
        encoded=scene['images'].get(ref) if ref else None
        if not encoded and key in ('night','dusk'):encoded=skin.get('nightPng')
        encoded=encoded or skin.get('png')
        if not encoded or len(encoded)>(LIMIT+2)//3*4:return None,{}
        data=base64.b64decode(encoded,validate=True)
        if len(data)>LIMIT:return None,{}
        name=_name(data)
        if name not in media:
            validate_png(data)
            media[name]=data
        result['phases'][key]=dict(file=name,start=phase['start'])
    payload=dump(result)
    _index(payload)
    return payload,media


def publish(base,enabled):
    """Write by content hash first, then atomically switch the small descriptor."""
    old=inspect(base,set(p.name for p in base.iterdir()))
    current=apps._read(base/INDEX)
    data,media=_capture() if enabled else (None,{})
    for name,value in media.items():
        if name not in old:apps._commit(base/name,None,value,limit=LIMIT)
    apps._commit(base/INDEX,current,data)
    for name in old-set(media)-{INDEX}:
        current=apps._read(base/name,limit=LIMIT)
        need(current is not None and _name(current)==name,UNSAFE)
        apps._commit(base/name,current,None,limit=LIMIT)
    return data is not None
