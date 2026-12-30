"""User-requested local copies only. No publishing, device choices or credentials."""
from pathlib import Path
import tempfile

from archive import FMT2, FILES, LIMITS, build, dump, inventory, need, read, skin
import palette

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


def write_copy(src,dest,mode='full',colors=None,expected=None,*,edits=None,sync=False):
    import engine
    need(mode in ('full','lite','colors'),'请选择完整包、无视频包或配色包。')
    need(mode!='colors' or not (edits or sync),'仅配色包不包含桌面编辑与其他组件。')
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        m=read(src,root)
        need(not expected or engine.fingerprint(m)==expected,'原主题有变化，请重新预览。')
        data=palette.load(colors) if colors else palette.from_pack(m,root)
        m.pop('aliases',None)
        m.pop('files')
        m['format']=FMT2
        m['components']['apps']={}
        if mode=='colors':
            m['components']={'apps':{}}
        elif mode=='lite':
            m['components'].pop('lock',None)
        _combine(root,m['components'],data,edits,sync)
        target=root/FILES['apps']
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(dump(data))
        sources={name:root/name for name in inventory(m)}
        final=build(m,sources,dest)
        return dict(message='已另存新版主题，原包保留。',path=str(dest),format=FMT2,
                    bytes=dest.stat().st_size,originalBytes=src.stat().st_size,
                    digest=engine.fingerprint(final),components=list(final['components']),
                    sharedImages=len(final.get('aliases',{})),contrast=palette.audit(data))

def inspect(src):
    import engine
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        m=read(src,root)
        data=palette.from_pack(m,root)
        return dict(format=m['format'],colors=data,contrast=palette.audit(data),digest=engine.fingerprint(m),
                    bytes=src.stat().st_size,videoBytes=m['files'].get(FILES['lock'],{}).get('bytes',0),
                    components=list(m['components']),derived='apps' not in m['components'])
