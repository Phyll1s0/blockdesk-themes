"""Publish only the trusted ScenePack templates, never scripts from a theme."""
import hashlib
from pathlib import Path
from archive import dump, parse, need, png
from adapters import google, googleart
from service import DATA, atomic, source_asset, catalog_card

BASE=DATA/'Google'
RECEIPT=DATA/'Connections/google-extension.json'
CHANGED='Google 扩展目录已有其他文件或内容已更改。景匣已保留这些内容。'

def status():
    if not RECEIPT.is_file():return dict(active=False,ready=False)
    record=parse(RECEIPT.read_bytes())
    return dict(active=record['active'],ready=True,newtab=record['newtab'],name=record.get('name',''),paused=record.get('paused',False))

def digest(data):return hashlib.sha256(data).hexdigest()

def previous():
    record=parse(RECEIPT.read_bytes()) if RECEIPT.is_file() else {'files':{}}
    files=record['files']
    need(not BASE.is_symlink() and not getattr(BASE,'is_junction',lambda:False)(),CHANGED)
    actual={x.name for x in BASE.iterdir()} if BASE.exists() else set()
    fileset=set(files)
    if '_metadata' in actual and (BASE/'_metadata').is_dir():actual.remove('_metadata')
    need(actual==fileset,CHANGED)
    for name in actual:
        p=BASE/name
        need(p.is_file() and not p.is_symlink() and p.stat().st_size<=12*1024*1024 and
             digest(p.read_bytes())==files[name],CHANGED)
        need(name in set(google.NAMES+google.TAB+('active.json',googleart.INDEX)) or googleart.WALL.fullmatch(name),CHANGED)
    return record

def artwork(card,colors):
    images=card['images']
    starts=card['schedule']
    transit=card['ui'].get('scene')=='transit'
    def read(role,phase):
        img=source_asset(card['key'],role,phase).read_bytes()
        need(len(img)<=googleart.LIMIT,'浏览器背景不能超过 12 MiB。')
        png(img,browser=True)
        return img
    if 'chrome' in images:
        gallery=[read(role,'day') for role in ('chrome','chrome-2','chrome-3') if role in images]
        return googleart._gallery((gallery,card['palette']['dark'],card['name']),colors,starts,transit)
    media={}
    phases={}
    for phase,start in starts.items():
        raw=read('desktop',phase)
        name=googleart._name(raw)
        media[name]=raw
        phases[phase]=dict(start=start,file=name)
    index=dump(dict(format='scene.tab/1',title=card['name'],colors=digest(colors),transit=transit,phases=phases))
    googleart._index(index)
    return index,media

def publish(a,mode):
    state=status()
    if mode=='resume' and not state.get('paused'):return state
    if mode!='prepare' and not state['active'] and not state.get('paused'):return state
    before=previous()
    enabled=mode not in ('disable','suspend')
    if mode=='resume':a=dict(a,key=before['key'],artKey=before['artKey'])
    tab=bool(a.get('newtab')) if mode=='prepare' else before['newtab']
    code=google._templates(tab)
    name=''
    if enabled:
        color=catalog_card(a['key'])
        colors=dump(color['palette'])
        code['active.json']=colors
        name=color['name']
        if tab:
            art=catalog_card(a.get('artKey') or a['key'])
            if 'chrome' in art['images'] or art['cover']:
                index,assets=artwork(art,colors)
                code.update(assets)
                code[googleart.INDEX]=index
                name=art['name']
    hashes={k:digest(v) for k,v in code.items()}
    # If an I/O operation fails, keep the old working set, including its palette.
    saved={k:(BASE/k).read_bytes() for k in before['files'] if hashes.get(k)!=before['files'][k]}
    updated=[]
    try:
        for k,body in code.items():
            if hashes[k]!=before['files'].get(k):
                atomic(BASE/k,body);updated.append(k)
        for k in before['files'].keys()-code.keys():
            (BASE/k).unlink();updated.append(k)
        atomic(RECEIPT,dump(dict(active=enabled,newtab=tab,name=name,files=hashes,paused=mode=='suspend',
                                 key=a.get('key') or before.get('key'),artKey=a.get('artKey') or before.get('artKey'))))
    except Exception:
        for k in reversed(updated):
            if k in saved:atomic(BASE/k,saved[k])
            else:(BASE/k).unlink(missing_ok=True)
        raise
    return status()
