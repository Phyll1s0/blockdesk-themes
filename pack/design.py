"""Build a portable theme from artwork or a single swatch. No system mutations."""
import base64
from pathlib import Path
import tempfile

from archive import FILES,FINDER_DARK,FMT2,FMT3,MIB,build,dump,need,parse,png
import palette
import videos
from archive import version


def arguments(command):
    command.add_argument('out',type=Path)
    command.add_argument('--id',required=True)
    command.add_argument('--name',required=True)
    command.add_argument('--version',default='1.0.0')
    command.add_argument('--license',default='local-only')
    command.add_argument('--author')
    src=command.add_mutually_exclusive_group()
    src.add_argument('--palette',type=Path,help='已有的日夜色板')
    src.add_argument('--accent',help='从一个 #RRGGBB 强调色起步')
    command.add_argument('--signal',help='搭配 --accent 指定灯光色')
    command.add_argument('--art',type=Path,help='交互桌面的白天 PNG，搭配 --zones')
    command.add_argument('--night',type=Path)
    command.add_argument('--zones',type=Path)
    command.add_argument('--appearance',type=Path)
    command.add_argument('--bars',type=Path)
    command.add_argument('--items',type=Path)
    command.add_argument('--material',choices=('tape','alloy'),default='alloy')
    command.add_argument('--finder',type=Path)
    command.add_argument('--finder-dark',type=Path)
    command.add_argument('--terminal',type=Path)
    command.add_argument('--chrome',type=Path,nargs='+')
    videos.arguments(command)


def _input(path,limit=65536):
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=limit,'输入须为符合大小要求的本地文件。')
    return path.read_bytes()


def _png(path):
    raw=_input(path,12*MIB)
    png(raw)
    return base64.b64encode(raw).decode('ascii')


def compose(a,*,minimal=False):
    need(bool(a.zones)==bool(a.art),'请同时提供桌面图 --art 和根据画面标出的热点 --zones。只想取色可用 palette --image。')
    need(a.art or not (a.night or a.appearance),'夜景和桌面动效需要日景与热点。')
    need(not a.signal or a.accent,'请同时指定 --accent。')
    need(not a.finder_dark or a.finder,'访达深色图需要配套浅色图。')
    need(not a.chrome or len(a.chrome)<=3,'Chrome 支持 1–3 张图。')
    seed=a.night or a.art or a.finder_dark or a.finder or a.terminal or (a.chrome and a.chrome[0])
    need(a.palette or a.accent or seed or a.bars or a.items or a.lock or a.entry,'请至少提供一项素材、色板或色号。')
    include_palette=bool(a.palette or a.accent or (seed and not minimal))
    colors=palette.load(a.palette) if a.palette else (palette.seeded(a.accent,a.signal) if a.accent else
        palette.from_swatches(palette.suggest(seed)) if seed and (include_palette or a.art or a.terminal or a.chrome) else None)
    components={}
    manifest=dict(format=FMT2,id=a.id,name=a.name,version=a.version,license=a.license,components=components)
    if a.author:manifest['author']=a.author
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        paths={}
        if include_palette:
            swatches=folder/'palette.json'
            swatches.write_bytes(dump(colors))
            paths[FILES['apps']]=swatches
            components['apps']={}
        if a.items:
            import itemschema
            itemschema.add(a.items,components,paths,override=getattr(a,'item_folder',None))
        if a.bars:
            import barart
            barart.add(a.bars,components,paths,override=getattr(a,'bar_folder',None))
        if a.art:
            desktop=dict(format='blockdesk.skin/1',name=a.name,scene='embedded',material=a.material,
                         palette=colors['dark'],hotspots=parse(_input(a.zones)),png=_png(a.art))
            if a.night:desktop['nightPng']=_png(a.night)
            if a.appearance:
                appearance=parse(_input(a.appearance))
                tuning=appearance.get('tuning') if isinstance(appearance,dict) else None
                need(isinstance(tuning,dict),'appearance.json 缺少桌面效果配置 tuning。')
                for key,lo in [('density',0.25),('speed',0.5)]:
                    value=tuning.get(key)
                    need(type(value) in (int,float) and lo<=value<=2,
                         f'appearance.json 的 tuning.{key} 应在 {lo} 到 2 之间。关闭动效时也要保留有效值。')
                desktop['appearance']=appearance
            local=folder/'scene.json'
            local.write_bytes(dump(desktop))
            paths[FILES['desktop']]=local
            components['desktop']={}
        if a.finder:
            components['finder']={}
            paths[FILES['finder']]=a.finder
            if a.finder_dark:
                paths[FINDER_DARK]=a.finder_dark
                components['finder']['dark']=True
        if a.terminal:
            p=palette.resolve(colors,'dark','terminal')
            components['terminal']=dict(fg=p['ink'],bg=p['base'],cursor=p['accent'])
            paths[FILES['terminal']]=a.terminal
        if a.chrome:
            components['chrome']=dict(images=len(a.chrome),palette=colors['dark'])
            for i,file in enumerate(a.chrome,1):paths['chrome/%d.png'%i]=file
        videos.update(components,paths,lock=a.lock,entry=a.entry,on_login=a.on_login)
        manifest['format']=FMT3 if minimal else version(components)
        final=build(manifest,paths,a.out)
        return dict(message='已生成并复核主题包，未启用。',components=list(components),format=final['format'],
                    path=str(a.out),bytes=a.out.stat().st_size,sharedImages=len(final.get('aliases',{})),
                    contrast=palette.audit(colors) if colors else {},**videos.inspect(final,folder,details=False))
