"""A folder of ordinary assets is enough. Only these names enter the archive."""
import argparse
import hashlib
from pathlib import Path
import tempfile
import design
import itemschema,barart
import palette
from archive import dump, label, need, parse

HERE=Path(__file__).resolve().parent
GUIDES=(HERE/'guide.md',HERE.parent/'references/guide.md',HERE.parent/'skills/scene-pack/references/guide.md')
PICTURES={'art':'day.png','night':'night.png','finder':'finder.png',
          'finder_dark':'finder-dark.png','terminal':'terminal.png'}
OPTIONS={'palette':'palette.json','zones':'zones.json','appearance':'appearance.json','bars':'bars.json','items':'items.json'}
BROWSER=('chrome.png','chrome-2.png','chrome-3.png')
DEFAULT_ZONE=[{'action':'light','rect':[0.78,0.15,0.10,0.12]}]


def guide():
    for p in GUIDES:
        if p.is_file() and not p.is_symlink():
            return p.read_text(encoding='utf-8')
    raise ValueError('找不到创作指南，请重新安装完整的景匣或 Skill。')


def arguments(sub):
    sub.add_parser('guide',help='查看离线创作指南和素材清单')
    init=sub.add_parser('init',allow_abbrev=False,help='创建可直接打包的本地创作目录')
    init.add_argument('dir',type=Path)
    init.add_argument('--accent',default='#318E9C')
    init.add_argument('--world',action='store_true',help='带可替换的四时段场景、热点、菜单、主题栏和原生应用图标')
    init.add_argument('--minimal',action='store_true',help='配合 --world，只放四张场景和三份配置，不带应用配色和装饰图')
    make=sub.add_parser('make',allow_abbrev=False,help='从一个素材文件夹制作主题，不安装')
    make.add_argument('dir',type=Path)
    make.add_argument('out',type=Path)
    make.add_argument('--id')
    make.add_argument('--name')
    make.add_argument('--version',default='1.0.0')
    make.add_argument('--author')
    make.add_argument('--license',default='local-only')
    make.add_argument('--on-login',action='store_true',default=None,help='开机登录后复用解锁动画，不会打开系统登录项')


def start(folder,accent,world=False,minimal=False):
    need(not minimal or world,'--minimal 与 --world 一起使用。')
    doc=guide()
    colors=palette.seeded(accent)
    need(not folder.exists() and not folder.is_symlink(),'请指定一个新目录，已有文件会保留。')
    if world:
        candidates=(HERE/'starter',HERE.parent/'assets/world',HERE.parent/'skills/scene-pack/assets/world')
        source=next((p for p in candidates if (p/'world.json').is_file()),None)
        need(source is not None,'缺少四时段样例，请使用完整的 Skill。')
    folder.mkdir(mode=0o700)
    if minimal:
        # Same camera and click positions. Leave the graphical inventory and
        # all optional integrations to the author.
        for name in ('dawn.png','day.png','dusk.png','night.png','zones.json'):
            with (folder/name).open('xb') as stream:
                stream.write((source/name).read_bytes())
        recipe=parse((source/'world.json').read_bytes())
        recipe['components'].pop('launcher',None)
        for name,value in [('bars.json',{'appIcons':'system'}),('world.json',recipe)]:
            with (folder/name).open('xb') as stream:
                stream.write(dump(value))
        return dict(message='已创建四时段桌面，沿用 Mac 应用图标。把四张图换掉后再调 zones.json。',
                    path=str(folder),format=recipe['format'],included=sorted(p.name for p in folder.iterdir()))
    for name,data in [('创作指南.md',doc.encode()),('palette.json',dump(colors)),
                      ('zones.example.json',dump(DEFAULT_ZONE)),
                      ('bars.example.json',dump(dict(topCap=95,topFit='tile',dockCap=80,dockFit='stretch'))),
                      ('items.example.json',dump(dict(format=itemschema.KIND,style='paper',
                          rules=dict(folder=dict(color=accent),text=dict(tag='笔记',tagColor='blue')))))]:
        with (folder/name).open('xb') as stream:
            stream.write(data)
    if world:
        for file in sorted(source.iterdir()):
            if file.suffix in ('.json','.png') and file.is_file() and not file.is_symlink():
                with (folder/file.name).open('xb') as stream:
                    stream.write(file.read_bytes())
        return dict(message='已创建四时段样例。可直接 make。换图后重新定位热点，只想做桌面时可移走 palette.json。',
                    path=str(folder),format='scene.pack/4',included=sorted(p.name for p in folder.iterdir()))
    return dict(message='已创建创作目录。可以直接打包，也可以按指南添加图片或无声视频。',path=str(folder))


def make_world(recipe,args,take,tmp):
    """Map a small set of author inputs onto the normal, strictly validated v4/v5 envelope."""
    import skinpack_v4 as v4
    need(args.art is not None,'四时段样例需要 day.png。只打包单个组件时，请把该组件放到单独的文件夹。')
    need(recipe.stat().st_size<=v4.LIMIT_META,'world.json 太大。')
    config=parse(recipe.read_bytes())
    keys={'format','phases','setup','interface','components','ui','play'}
    need(isinstance(config,dict) and set(config)<=keys,
         'world.json 只放 format、phases、setup、interface、components、ui 和 play。主题信息用 make 参数指定。')
    manifest=dict(config,base=v4.BASE,id=args.id,name=args.name,version=args.version,license=args.license)
    if args.author:manifest['author']=args.author
    base=tmp/v4.BASE
    sources={v4.BASE:base.resolve()}
    # inventory validates paths before the first lookup. Only a single file
    # in the source folder can be bound to an assets/<name>.png reference.
    for member in sorted(v4.inventory(manifest)-{v4.BASE}):
        name=member.split('/')[1]
        file=take(name)
        need(file is not None,'world.json 引用了缺失的素材 '+name+'。请放到 day.png 旁边或删除对应引用。')
        sources[member]=file.resolve()
    dest=args.out
    result=design.compose(argparse.Namespace(**{**vars(args),'out':base}),minimal=True)
    v4.build(manifest,sources,dest)
    result.update(format=manifest['format'],path=str(dest),bytes=dest.stat().st_size,
                  worldComponents=sorted(manifest['components']))
    return result


def make(a):
    folder=a.dir
    need(folder.is_dir() and not folder.is_symlink(),'请选择本机素材文件夹。')
    name=a.name if a.name is not None else folder.resolve().name
    need(label(name,36),'请给主题取一个 1 到 36 字的名字。')
    files={f.name:f for f in folder.iterdir() if not f.name.startswith('.')}
    used=set()
    def take(filename):
        source=files.get(filename)
        if source:
            need(source.is_file() and not source.is_symlink(),'请把实际文件放入素材目录，不能使用链接。')
            used.add(filename)
        return source
    opts={key:take(file) for key,file in {**PICTURES,**OPTIONS}.items()}
    pics=[take(file) for file in BROWSER]
    need(not any(pics[1:]) or pics[0] and pics[1],'Chrome 图片请从 chrome.png 开始连续编号。')
    opts['chrome']=[p for p in pics if p] or None
    for key in ['lock','entry']:
        sources=[take(key+ext) for ext in ['.mov','.mp4']]
        found=[p for p in sources if p]
        need(len(found)<=1,'同一位置只放一段视频，请在 '+key+'.mov 和 '+key+'.mp4 中选一段。')
        opts[key]=found[0] if found else None
    need(any(opts.values()) or any(f.startswith(('bar-','icon-')) and f.endswith('.png') for f in files),'没有找到可用素材。请按指南命名，例如 day.png 或 palette.json。')
    args=argparse.Namespace(**opts,out=a.out,name=name,id=a.id if a.id is not None else
        'scene-'+hashlib.sha256(name.encode()).hexdigest()[:12],version=a.version,author=a.author,license=a.license,
        material='alloy',on_login=a.on_login,signal=None,accent=None)
    notes=[]
    with tempfile.TemporaryDirectory() as tmp:
        args.bars=barart.folder_recipe(folder,files,used,Path(tmp),args.bars)
        args.bar_folder=folder
        args.items=itemschema.folder_recipe(files,used,Path(tmp),args.items)
        args.item_folder=folder
        if args.art and not args.zones:
            args.zones=Path(tmp)/'zones.json'
            args.zones.write_bytes(dump(DEFAULT_ZONE))
            notes.append('已在画面右上方放置灯光热点，可在桌面编辑器里移动。')
        recipe=take('world.json')
        result=make_world(recipe,args,take,Path(tmp)) if recipe else design.compose(args,minimal=True)
    unknown=set(files)-used-{'创作指南.md','zones.example.json','bars.example.json','items.example.json'}
    if unknown:notes.append('还有 '+str(len(unknown))+' 项不在素材清单里，未打包。')
    if not recipe and unknown & {'dawn.png','dusk.png'}:
        notes.append('清晨和黄昏需要 world.json，参考 init --world 生成的样例。')
    result.update(notes=notes,included=sorted(used))
    return result
