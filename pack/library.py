"""Local theme shelf. A preview is ephemeral. Only an explicit save or apply keeps a copy."""
import base64
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time

import archive
import barart
import itemschema
import engine
import palette
import uninstall
from adapters import appfiles
from archive import FILES, MIB, NAMES, digest, need
import worldpack
from worldpack import read

KEY = re.compile('[a-f0-9]{64}')
PACK = 'theme.scenepack'
META = 'card.json'
COVER = 'cover.png'
LIMIT = worldpack.v4.LIMIT_ARCHIVE
ERROR = '主题库里的副本有变化，已保留文件。请重新打开原主题包。'


def root():
    # These are user-owned packs, not disposable transaction backups.
    return engine.STATE.parent/'Themes'


def _private(p, directory=False, limit=LIMIT):
    uninstall._no_links(p)
    info=p.lstat()
    need(info.st_uid==os.getuid() and not info.st_mode & 0o022 and
         (stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode)
          and info.st_nlink==1 and 0<info.st_size<limit), ERROR)
    return info


def path(key):
    need(isinstance(key,str) and KEY.fullmatch(key),'主题编号无效，请从主题库中重新选择。')
    return root()/key


def card(key):
    folder=path(key)
    _private(root(),True)
    _private(folder,True)
    stored=uninstall._read(folder/META)
    m=stored['manifest']
    worldpack.validate_card(m)
    need(engine.fingerprint(m)==key and type(stored['updated']) is int,ERROR)
    items=stored['selected']
    need(isinstance(items,list) and (not items or engine.selected(m,items)==items), ERROR)
    need(type(stored['replace']) is bool and type(stored['native']) is bool, ERROR)
    if stored['replace']:
        need('desktop' in items,ERROR)
    workspace=stored.get('workspace',False)
    need(type(workspace) is bool,ERROR)
    if workspace:
        need(not stored['replace'] and not stored['native'] and 'desktop' in items and set(items)<=engine.WORKSPACE,ERROR)
    as_pack=stored.get('asPack',False)
    need(type(as_pack) is bool,ERROR)
    if as_pack:
        need(not workspace and not stored['replace'] and engine.pack_selection(items,stored['native']),ERROR)
    targets,look=stored.get('targets',[]),stored.get('look','dark')
    if 'apps' in items:
        need(appfiles.validate_targets(targets,look)==targets,ERROR)
    else:need(targets==[],ERROR)
    size=_private(folder/PACK).st_size
    need(size==stored['bytes'], ERROR)
    cover=stored.get('cover')
    if cover:
        _private(folder/COVER,limit=16*MIB)
        need(digest(folder/COVER)==cover,ERROR)
    swatches=stored.get('swatches',[])
    need(isinstance(swatches,list) and len(swatches) in (0,5) and
         all(isinstance(x,str) and re.fullmatch(r'#[0-9a-fA-F]{6}',x) for x in swatches),ERROR)
    info=worldpack.public(m)
    return dict(key=key,workspace=workspace,asPack=as_pack,targets=targets,look=look,name=info['name'],version=info['version'],author=info.get('author',''),
                swatches=swatches,videoSeconds=stored.get('videoSeconds') if type(stored.get('videoSeconds')) in (float,int) and 0<stored.get('videoSeconds')<=600 else None,
                components=[k for k in NAMES if k in m['components']],selected=items,
                replace=stored['replace'],native=stored['native'],updated=stored['updated'],
                size=size,hasCover=bool(cover),worldID=worldpack.identity(m),desktopID=m['files'].get(FILES['desktop'],{}).get('sha256'))


def listing():
    uninstall._safe_state()
    rows=[]
    skipped=0
    if os.path.lexists(root()):
        _private(root(),True)
        for entry in root().iterdir():
            if not KEY.fullmatch(entry.name):
                continue
            try:
                rows.append(card(entry.name))
            except (ValueError,OSError,KeyError,TypeError,AttributeError):
                skipped+=1
    return dict(themes=sorted(rows,key=lambda x:x['updated'],reverse=True),skipped=skipped)


def _cover(m,unpacked,dest):
    source=None
    if 'desktop' in m['components']:
        payload=archive.skin(unpacked/FILES['desktop']).get('png')
        if payload:
            source=base64.b64decode(payload,validate=True)
    if not source:
        for key in ('finder','terminal','chrome'):
            if key in m['components']:
                source=(unpacked/FILES[key]).read_bytes()
                break
    if not source:
        # Pick a recognizable mark for a standalone artwork/rule pack. Only
        # use validated members, never an arbitrary path supplied by a theme.
        layers=m['components'].get('bars',{}).get('art',[])
        icons=m['components'].get('items',{}).get('icons',[])
        candidates=['home','folder','mark','grid','home-dark','folder-dark','mark-dark','grid-dark']
        priority=[x for x in candidates if x in layers]
        if priority:source=(unpacked/barart.rel(priority[0])).read_bytes()
        elif icons:source=(unpacked/itemschema.filename('folder' if 'folder' in icons else icons[0])).read_bytes()
        elif layers:source=(unpacked/barart.rel(layers[0])).read_bytes()
    if not source:
        return None
    if sys.platform=='darwin':
        # Decode only a checked single-frame PNG. Supply our own paths.
        with tempfile.TemporaryDirectory() as tmp:
            pic=Path(tmp)/'input.png'
            pic.write_bytes(source)
            try:
                proc=subprocess.run(['/usr/bin/sips','-Z','550',str(pic),'--out',str(dest)],
                                    timeout=12,stdin=subprocess.DEVNULL,capture_output=True)
                if proc.returncode==0 and dest.is_file() and 0<dest.stat().st_size<2*MIB:
                    dest.chmod(0o600)
                    return digest(dest)
            except (OSError,subprocess.TimeoutExpired):
                pass
    dest.write_bytes(source)
    dest.chmod(0o600)
    return digest(dest)


def keep(source,m,unpacked):
    """Caller holds the import lock. Never remember or execute from an external path."""
    key=engine.fingerprint(m)
    folder=path(key)
    if os.path.lexists(folder):
        card(key)
        # Verify even when adding a matching source to an existing shelf.
        if source!=folder/PACK:
            with tempfile.TemporaryDirectory() as tmp:
                need(read(folder/PACK,Path(tmp))==m,ERROR)
        return key
    root().mkdir(mode=0o700,exist_ok=True)
    _private(root(),True)
    need(source.suffix.lower()=='.scenepack' and stat.S_ISREG(source.lstat().st_mode)
         and source.stat().st_size<LIMIT,'请选择本地主题包，不能使用链接。')
    with tempfile.TemporaryDirectory(dir=root()) as tmp:
        folder_tmp=Path(tmp)/'copy'
        folder_tmp.mkdir(mode=0o700)
        target=folder_tmp/PACK
        shutil.copyfile(source,target)
        target.chmod(0o600)
        check=Path(tmp)/'check'
        check.mkdir()
        need(read(target,check)==m,'复制时主题包已改变，请重新检查。')
        entry=dict(manifest=m,selected=[],replace=False,native=False,updated=time.time_ns(),
                   bytes=target.stat().st_size,cover=_cover(m,unpacked,folder_tmp/COVER))
        if 'lock' in m['components'] and sys.platform=='darwin':
            import videos
            try:entry['videoSeconds']=videos.probe(check/archive.member(m['components'],'lock'))['seconds']
            except (OSError,ValueError):pass
        if 'apps' in m['components'] and not entry['cover']:
            scheme=palette.load(check/FILES['apps'])['dark']
            entry['swatches']=[scheme[k] for k in ('base','surface','accent','signal','ink')]
        engine.save(folder_tmp/META,entry)
        need(not os.path.lexists(folder), ERROR)
        folder_tmp.rename(folder)
    return key


def remember(key,selected,replace,native,targets=None,look='dark',*,workspace=False,as_pack=False):
    card(key)
    target=path(key)/META
    stored=uninstall._read(target)
    if 'apps' in selected:targets=appfiles.validate_targets(targets,look)
    desired=dict(selected=engine.selected(stored['manifest'],selected),replace=replace,targets=targets or [],look=look,
                 native=native and 'lock' in selected,workspace=workspace,asPack=as_pack)
    if all(stored.get(k)==v for k,v in desired.items()):return
    stored.update(desired,updated=time.time_ns())
    engine.save(target,stored)


def add(src,expected=None):
    uninstall._safe_state()
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        m=read(src,folder)
        need(not expected or engine.fingerprint(m)==expected,'预览后主题包已改变，请重新打开。')
        with engine.exclusive():
            key=keep(src,m,folder)
            return dict(key=key,message='已存入主题库，未更改 Mac 设置。')


def remove(key):
    """Move only an intact, user-selected library copy to Trash. Leave the original alone."""
    uninstall._safe_state()
    with engine.exclusive():
        item=card(key)
        folder=path(key)
        need(set(f.name for f in folder.iterdir())==({META,PACK,COVER} if item['hasCover'] else {META,PACK}),ERROR)
        with tempfile.TemporaryDirectory() as tmp:
            need(engine.fingerprint(read(folder/PACK,Path(tmp)))==key,ERROR)
        uninstall._trash(folder)
    return dict(message='主题库副本已移到废纸篓。原文件、正在使用的效果和编辑记录都保留。')


def switch(key,expected=None,preview=False):
    """Only repeat previously confirmed choices. A saved-only pack always opens in Preview."""
    uninstall._safe_state()
    item=card(key)
    keys=item['selected']
    need(keys,'请先在主题库打开预览，选择要启用的组件。')
    need(expected is None or str(item['updated'])==expected,'主题选择有变化，请刷新主题库。')
    if 'lock' in keys:
        need(item['native'] and engine.aerial.available(),'请在预览里检查此系统的锁屏模式。')
    src=path(key)/PACK
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        m=read(src,folder)
        need(key==engine.fingerprint(m),ERROR)
        if preview:
            if item['workspace']:
                return engine.workspace_plan(m,folder,keys,item['targets'],item['look'])
            plan=engine.plan(m,folder,keys,native=item['native'],targets=item['targets'] or None,look=item['look'])
            return dict(**plan,selected=keys,replace=item['replace'],asPack=item['asPack'])
        return engine.apply(m,folder,keys,key,native=item['native'],remember=src,
                            replace=item['replace'],snapshot=item,targets=item['targets'] or None,look=item['look'],
                            workspace=item['workspace'],as_pack=item['asPack'])
