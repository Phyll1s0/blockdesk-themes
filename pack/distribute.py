"""User-requested local copies only. No publishing, device choices or credentials."""
from pathlib import Path
import tempfile

from archive import FMT3, FILES, LIMITS, build, dump, inventory, need, skin
import worldpack
from worldpack import read
import palette
import videos
from archive import member,version,VIDEO_KEYS

def _combine(root, components, data, edits, sync):
    """An editor draft may replace only the layout of its own verified scene."""
    need(not edits or 'desktop' in components,'只可给含桌面的主题带上已有编辑。')
    if (edits or sync) and 'desktop' in components:
        source=root/FILES['desktop']
        base=skin(source)
        recipe=base.copy()
        if edits:
            need(not edits.is_symlink() and edits.is_file() and
                 0<edits.stat().st_size<=LIMITS[FILES['desktop']],'请选择当前主题的本机桌面编辑文件。')
            draft=skin(edits)
            need(all(base.get(k)==draft.get(k) for k in ('name','scene','png','nightPng')),
                 '桌面编辑与原主题画面不符。请重新打开这套主题。')
            bars=draft.get('appearance',{}).pop('bars',None)
            if bars:
                import barart
                target=root/FILES['bars']
                existing,slots=barart.load(target) if 'bars' in components else ({},[])
                if slots:bars['art']=slots
                target.write_bytes(dump(dict(existing,**bars)))
                components.setdefault('bars',{})
            for field in ('appearance','hotspots','material','palette'):
                if field in draft:
                    recipe[field]=draft[field]
        if sync:
            recipe['palette']=data['dark']
        if recipe!=base:
            source.write_bytes(dump(recipe))
    if sync and 'chrome' in components:
        components['chrome']['palette']=data['dark']
    if sync and 'terminal' in components:
        row=palette.resolve(data,'dark','terminal')
        components['terminal']=dict(bg=row['base'],fg=row['ink'],cursor=row['accent'])


def write_copy(src,dest,mode='full',colors=None,expected=None,*,upgrade=False,bars=None,no_bars=False,items=None,no_items=False,edits=None,sync=False,seconds=None,
               lock=None,entry=None,no_lock=False,no_entry=False,on_login=None):
    import engine
    need(mode in ('full','clip','lite','colors'),'请选择原画短片、完整原片、无视频或仅配色。')
    need(mode=='clip' or seconds is None,'只有原画短片模式支持 --seconds。')
    need(mode in ('full','clip') or not (lock or entry or no_lock or no_entry or on_login is not None),
         '当前模式不含视频。请改选原画短片或完整原片。')
    need(not (bars and no_bars or items and no_items),'不能同时移除和替换同一个组件。')
    need(mode!='colors' or not (edits or sync or bars or no_bars or items or no_items),'仅配色包不包含桌面编辑与其他组件。')
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        m=read(src,root)
        need(not expected or engine.fingerprint(m)==expected,'原主题有变化，请重新预览。')
        data=palette.load(colors) if colors else palette.from_pack(m,root)
        original=m
        m=worldpack.base(m)
        m.pop('aliases',None)
        m.pop('files')
        c=m['components']
        if colors or upgrade or mode=='colors':c['apps']={}
        paths={member(c,k):root/member(c,k) for k in VIDEO_KEYS if k in c}
        clip=None
        if mode=='colors':
            m['components']={'apps':{}}
        elif mode=='lite':
            for k in VIDEO_KEYS:c.pop(k,None)
        else:
            videos.update(c,paths,lock=lock,entry=entry,no_lock=no_lock,no_entry=no_entry,on_login=on_login)
            need(seconds is None or 'lock' in c,'主题中没有锁屏视频，无法指定截取秒数。')
            if mode=='clip' and 'lock' in c:
                name=member(c,'lock')
                # A stream copy must not silently strip audio or other tracks.
                videos.validate(paths[name],'lock',c['lock'])
                paths[name],clip=videos.shorten(paths[name],root,15 if seconds is None else seconds)
        _combine(root,m['components'],data,edits,sync)
        if no_bars:c.pop('bars',None)
        if no_items:c.pop('items',None)
        if bars:
            import barart
            barart.add(bars,c,paths)
        if items:
            import itemschema
            itemschema.add(items,c,paths)
        need(m['components'],'当前选择会移除包内的全部素材，请保留至少一项。')
        if mode=='colors' or m['format']!=FMT3:m['format']=version(m['components'])
        target=root/FILES['apps']
        # The original JSON bytes participate in the nested package's
        # identity. Changing whitespace alone would create a new shelf card.
        if 'apps' in c and (not target.is_file() or palette.load(target)!=data):
            target.parent.mkdir(exist_ok=True)
            target.write_bytes(dump(data))
        sources={name:paths.get(name,root/name) for name in inventory(m)}
        if worldpack.WORLD in original and mode!='colors':
            rebuilt = root/'edited.scenepack'
            final = build(m,sources,rebuilt)
            final[worldpack.WORLD]=worldpack.rebuild(original,root,rebuilt,dest)
        else:
            final=build(m,sources,dest)
        return dict(message='已另存新版主题，原包保留。',path=str(dest),format=worldpack.public(final)['format'],mode=mode,clip=clip,
                    **videos.inspect(final,root,details=False),
                    bytes=dest.stat().st_size,originalBytes=src.stat().st_size,
                    digest=engine.fingerprint(final),components=list(final['components']),
                    sharedImages=len(final.get('aliases',{})),contrast=palette.audit(data))

def inspect(src):
    import engine
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        m=read(src,root)
        data=palette.from_pack(m,root)
        return dict(format=worldpack.public(m)['format'],colors=data,contrast=palette.audit(data),digest=engine.fingerprint(m),
                    bytes=src.stat().st_size,**videos.inspect(m,root),
                    components=list(m['components']),derived='apps' not in m['components'])
