"""Author artwork is addressed by fixed visual slots, never by a manifest path."""
from pathlib import Path
import re

ROLES=('top','mark','dock','slot','plate','hover','selected','running','active',
       'folder','home','grid','fold','unfold','browser','editor','codex','terminal','mail','music','notes','photos','settings')
SLOTS=frozenset((*ROLES,*(name+'-dark' for name in ROLES)))
FILES={'desktop/bar-'+name+'.png':name for name in SLOTS}

def valid(name):
    if not isinstance(name,str):return False
    if name in SLOTS:return True
    key=name.removesuffix('-dark')
    return (len(key)<=72 and not key.endswith('-dark') and
            re.fullmatch(r'app\.[a-z0-9][a-z0-9_-]{0,39}(?:\.[a-z0-9][a-z0-9_-]{0,39}){1,7}',key) is not None)

def slot_for(filename):
    if filename.startswith('desktop/bar-') and filename.endswith('.png'):
        name=filename[12:-4]
        if valid(name):return name
    return None

def rel(slot):
    return 'desktop/bar-'+slot+'.png'

def validate_slots(names):
    from archive import need
    need(isinstance(names,list) and all(valid(n) for n in names)
         and sum(n not in SLOTS for n in names)<=24
         and len(names)==len(set(names)),'请检查 bar- 文件名，不可重复。单独指定应用的图片最多 24 张，含夜图。')
    return names

def load(path):
    from archive import parse,need
    from theme import validate_bars
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=4096,'bars.json 需要一份不超过 4 KiB 的本地文件。')
    raw=parse(path.read_bytes())
    need(isinstance(raw,dict) and raw,'bars.json 至少填一个图层或一项设置。')
    slots=validate_slots(raw.pop('art',[]))
    if raw or not slots:validate_bars(raw)
    return raw,sorted(slots)

def add(source,components,paths,*,override=None):
    from archive import need,FILES as MEMBERS
    _,names=load(source)
    components['bars']={'art':names} if names else {}
    paths[MEMBERS['bars']]=source
    for slot in names:
        name=rel(slot)
        file=(override or source.parent)/Path(name).name
        need(file.is_file() and not file.is_symlink(),'上下栏缺少 '+file.name+'，请把原图放在 bars.json 旁。')
        paths[name]=file

def folder_recipe(folder,files,used,work,source):
    from archive import dump,need
    pictures={n[4:-4] for n in files if n.startswith('bar-') and n.endswith('.png')}
    validate_slots(sorted(pictures))
    if not pictures:return source
    opts,names=load(source) if source else ({},[])
    need(set(names)<=pictures,'bars.json 声明了未放入文件夹的图层。')
    for name in pictures:
        file='bar-'+name+'.png'
        need(files[file].is_file() and not files[file].is_symlink(),'请提供本地上下栏原图，不使用链接。')
        used.add(file)
    path=work/'bars.json'
    path.write_bytes(dump(dict(opts,art=sorted(pictures))))
    return path

def dimensions(slot,w,h):
    from archive import need
    role=slot.removesuffix('-dark')
    if role in ('dock','top'):
        need(128<=w<=8192 and 16<=h<=1024 and w>=2*h and w*h<=4194304,
             '桌面上沿和 Dock 请用宽度至少两倍于高度的横幅 PNG，宽 128–8192、高 16–1024，最多 419 万像素。')
    elif role in ('running','active'):
        need(8<=w<=1024 and 4<=h<=512,'指示灯 PNG 宽 8–1024，高 4–512。')
    else:need(16<=w<=1024 and 16<=h<=1024 and max(w,h)<=2*min(w,h),'上下栏图标请用 16–1024 像素的近方形 PNG。')
