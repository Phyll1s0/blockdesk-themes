"""Publish locally managed scene PNGs for an explicitly enabled new-tab page.

Only local extension pages see these resources. No extension API exposes them
to web pages. File names are derived here, never taken from an imported pack.
"""
import base64
import re
from hashlib import sha256

from archive import COLORS, color, dump, need, parse
from . import apps, desktop

INDEX='tab-scene.json'
WALL=re.compile(r'wall-([0-9a-f]{64})\.png\Z')
LIMIT=12*1024**2
UNSAFE='新标签页的本地图片已被修改，文件已保留。'


def _name(data):
    return 'wall-'+sha256(data).hexdigest()+'.png'


def _index(data):
    """Only our own strictly typed descriptor is eligible for replacement."""
    from skinpack_v4 import PHASES, TIME, HASH
    try:
        obj=parse(data)
        need(isinstance(obj,dict),UNSAFE)
        fields={'format','colors','title','phases','transit'}
        gallery=obj.get('format')=='scene.tab/2'
        if gallery:
            fields.update(('gallery','palette'))
            images=obj.get('gallery')
            colors=obj.get('palette')
            need(isinstance(images,list) and 1<=len(images)<=3 and
                 all(isinstance(i,str) and WALL.fullmatch(i) for i in images) and
                 isinstance(colors,dict) and set(colors)==set(COLORS) and all(color(v) for v in colors.values()),UNSAFE)
        need(set(obj)==fields and (gallery or obj['format']=='scene.tab/1') and type(obj['transit']) is bool and
             isinstance(obj['colors'],str) and HASH.fullmatch(obj['colors']) and
             isinstance(obj['title'],str) and 0<len(obj['title'])<=96 and obj['title'].isprintable() and
             isinstance(obj['phases'],dict) and set(obj['phases'])==set(PHASES),UNSAFE)
        for row in obj['phases'].values():
            need(isinstance(row,dict) and set(row)=={'start','file'} and
                 TIME.fullmatch(row['start']) and WALL.fullmatch(row['file']) and
                 (not gallery or row['file'] in images),UNSAFE)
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


def _browser_art(folder, pair, target=None):
    """The committed receipt, not a title or timestamp, identifies the pack.
    Re-read the validated shelf copy only when it advertises browser artwork.
    Missing shelf copies cannot cause a previous theme's artwork to survive.
    """
    import engine, library, palette, tempfile, uninstall
    from . import chrome
    from pathlib import Path
    from archive import png
    if folder is None:return None
    key=uninstall._read_transaction(folder).get('digest')
    if not isinstance(key,str) or not library.KEY.fullmatch(key) or not library.path(key).exists():return None
    card=library.card(key)
    if 'chrome' not in card['components']:return None
    if target is not None and card['desktopID']!=target:return None
    if target is None and 'apps' not in card['components']:return None
    with tempfile.TemporaryDirectory() as temp:
        source=Path(temp)
        m=library.read(library.path(key)/library.PACK,source)
        need(engine.fingerprint(m)==key,library.ERROR)
        if target is None and apps._spec(palette.load(source/'apps/palette.json'),'google')!=pair:return None
        options=m['components']['chrome']
        colors=chrome.palette(options)
        gallery=[]
        for n in range(1,options.get('images',1)+1):
            image=(source/'chrome'/f'{n}.png').read_bytes()
            need(len(image)<=LIMIT,UNSAFE)
            png(image,browser=True)
            gallery.append(image)
        return gallery,colors,card['name']


def _gallery(dedicated,raw,starts,transit):
    images,colors,title=dedicated
    media={_name(i):i for i in images}
    first=next(iter(media))
    phases={k:dict(start=v,file=first) for k,v in starts.items()}
    payload=dump(dict(format='scene.tab/2',title=title,colors=sha256(raw).hexdigest(),
                      transit=transit,phases=phases,gallery=list(media),palette=colors))
    _index(payload)
    return payload,media


def _capture():
    """No arbitrary wallpaper, personal file, application path or lock footage."""
    import lifecycle
    from skinpack_v4 import PHASES, validate_png
    if not apps.companion('google')['active']:return None,{}
    raw=apps._read(apps._paths('google')[0])
    if raw is None:return None,{}
    pair=parse(raw)
    entries=lifecycle._journals()
    folder,snapshot=next(((directory,item.get('receipt',{})) for directory,item in entries
                          if item['key']=='desktop'),(None,{}))
    # Browser-only and pre-world packs can carry dedicated art too. Use only
    # the latest matching Google transaction, never a previous desktop's art.
    first=next((d for d,s in entries if s['key']=='desktop' or
                (s['key']=='apps' and 'google' in s.get('receipt',{}).get('changes',{}))),None)
    if not snapshot.get('world') or first!=folder:
        from skinpack_v4 import DEFAULT_PHASES
        dedicated=_browser_art(first,pair)
        if dedicated:
            return _gallery(dedicated,raw,DEFAULT_PHASES,False)
        if not snapshot.get('world'):return None,{}
    if not snapshot.get('target'):return None,{}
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
    dedicated=_browser_art(folder,pair,snapshot['target']) if first==folder else None
    if dedicated:
        starts={k:scene['phases'][k]['start'] for k in PHASES}
        return _gallery(dedicated,raw,starts,result['transit'])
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
