#!/usr/bin/env python3
"""景匣 · ScenePack. Portable data and local installation are separate operations."""
import sys,os
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import argparse,shutil,tempfile
import videos
from archive import member,version,VIDEO_KEYS
from archive import FILES,FINDER_DARK,NAMES,META,inventory,parse,need,build,skin,dump
import worldpack
from worldpack import read
def create(a):
    c={};sources={}
    for k,rel in FILES.items():
        if k in VIDEO_KEYS:continue
        f=getattr(a,k)
        if not f:continue
        opt={};c[k]=opt
        if k=='bars':
            import barart
            barart.add(f,c,sources)
        elif k=='items':
            import itemschema
            itemschema.add(f,c,sources)
        elif k=='chrome':
            need(1<=len(f)<=3,'请提供 1–3 张 Chrome 背景')
            opt['images']=len(f)
            if a.desktop:opt['palette']=skin(a.desktop)['palette']
            for i,p in enumerate(f,1):sources['chrome/%d.png'%i]=p
        else:sources[rel]=f
    if a.finder_dark:
        need('finder' in c,'--finder-dark 需要同时提供 --finder 浅色背景')
        c['finder']['dark']=True
        sources[FINDER_DARK]=a.finder_dark
    colors={k:getattr(a,k) for k in ('fg','bg','cursor') if getattr(a,k)}
    if colors:
        need('terminal' in c,'需要同时指定 --terminal')
        c['terminal']=colors
    videos.update(c,sources,lock=a.lock,entry=a.entry,on_login=a.on_login)
    m=dict(format=version(c),id=a.id,name=a.name,version=a.version,components=c)
    for k in ('author','license'):
        if getattr(a,k):m[k]=getattr(a,k)
    if a.auto_apps:
        import palette
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp)
            app=folder/'palette.json'
            if a.desktop:data=palette.derive(skin(a.desktop)['palette'])
            else:data=palette.from_pack(m,folder)
            app.write_bytes(dump(data))
            c['apps']={}
            m['format']=version(c)
            sources[FILES['apps']]=app
            return build(m,sources,a.out)
    return build(m,sources,a.out)
def run(a):
    if os.name == 'nt' and a.command in ('library', 'switch', 'wear', 'apply', 'use-world',
                                         'review-items', 'undo', 'off', 'uninstall',
                                         'connection', 'google', 'wallpaper', 'saver-preview', 'chrome-verify'):
        raise ValueError('主题库和系统外观操作需要 Mac 版景匣。可用 check 检查主题包，或用 plan 预览组件。')
    if a.command=='uninstall' and not a.dry_run:
        import companion
        state,detail=companion.invoke('restore')
        need(state!='attention',detail or companion.RETRY)
    result=_run(a)
    # Companion surfaces project only committed local state. A browser cache
    # failure must never report a successful workspace transaction as undone.
    if a.command in ('wear','switch','apply','use-world','undo','off','uninstall') and not getattr(a,'dry_run',False):
        from adapters import google
        if os.path.lexists(google.folder()/'tab.html'):
            try:
                import engine,uninstall
                uninstall._safe_state()
                with engine.exclusive():google.refresh()
            except (ValueError,OSError,TypeError,KeyError,RuntimeError) as exc:
                warn='新标签页图片未同步，配色仍由扩展单独核对。'+str(exc)[:140]
                result['message']=(result.get('message','')+' '+warn).strip()
                result['googleWarning']=warn
        if a.command!='uninstall':
            import companion
            companion.project(a.command,result)
    return result


def _run(a):
    cmd=a.command
    if cmd in ('init','make','guide'):
        import creator
        if cmd=='guide':return creator.guide()
        if cmd=='init':return creator.start(a.dir,a.accent,a.world,a.minimal)
        return creator.make(a)
    if cmd=='design':
        import design
        return design.compose(a)
    if cmd=='palette':
        import palette
        if a.image:
            samples=palette.suggest(a.image)
            colors=palette.from_swatches(samples)
        else:
            samples=[a.accent]
            colors=palette.seeded(a.accent,a.signal)
        if a.signal and a.image:colors=palette.seeded(samples[0],a.signal)
        if a.out:
            with a.out.open('xb') as f:f.write(dump(colors))
        return dict(colors=colors,swatches=samples,contrast=palette.audit(colors))
    if cmd=='codes':
        import palette
        from adapters import appfiles
        return appfiles.share_codes(palette.load(a.palette))
    if cmd=='connection':
        import engine,uninstall
        from adapters import apps
        uninstall._safe_state()
        return apps.companion(a.target)
    if cmd=='google':
        import engine,uninstall
        from adapters import google
        need(a.prepare or a.newtab is None,'选择新标签页模式时请加 --prepare。')
        if a.prepare:
            uninstall._safe_state()
            with engine.exclusive():return google.prepare(a.newtab)
        return google.status()
    if cmd=='apps':
        from adapters import appfiles
        return dict(apps=appfiles.inventory())
    if cmd in ('upgrade','share','colors'):
        import distribute
        if cmd=='colors':return distribute.inspect(a.file)
        return distribute.write_copy(a.file,a.out,mode=a.mode,colors=a.palette,expected=a.expect,
                                     upgrade=cmd=="upgrade",bars=a.bars,no_bars=a.no_bars,items=a.items,no_items=a.no_items,
                                     edits=a.desktop_edits,sync=a.sync_colors,seconds=a.seconds,
                                     lock=a.lock,entry=a.entry,no_lock=a.no_lock,no_entry=a.no_entry,on_login=a.on_login)
    if cmd in ('create','build'):
        if cmd=='create':m=create(a)
        else:
            f=a.dir/META
            need(not f.is_symlink() and f.stat().st_size<=65536,'清单异常')
            m=parse(f.read_bytes())
            if isinstance(m,dict) and m.get('format') in worldpack.v4.FORMATS:
                m=worldpack.build(a.dir,m,a.out)
                return dict(message='已生成 '+str(a.out),components=list(m['components']))
            paths={k:a.dir/k for k in inventory(m)}
            need(all(not p.parent.is_symlink() for p in paths.values()),'项目中不允许目录链接')
            m=build(m,paths,a.out)
        return dict(message='已生成 '+str(a.out),components=list(m['components']))
    if cmd in ('history','undo','plan','apply'):import engine
    if cmd=='history':return dict(items=engine.history())
    if cmd=='off':
        import lifecycle
        return lifecycle.off(a.dry_run,workspace=a.workspace)
    if cmd=='library':
        import library
        if a.action=='list':return library.listing()
        if a.action=='add':return library.add(a.file,a.expect)
        if a.action=='remove':return library.remove(a.key)
    if cmd=='switch':
        import library
        return library.switch(a.key,a.revision,a.dry_run)
    if cmd=='undo':return engine.undo(a.transaction)
    if cmd=='uninstall':
        import uninstall
        return uninstall.run(dry_run=a.dry_run,themes_only=a.themes_only)
    if cmd=='wallpaper':
        from adapters import aerial, saver
        if a.action=='status':return aerial.status()
        if a.action=='preview':return dict(movie=str(aerial.movie(a.identifier)))
        import engine,uninstall
        uninstall._safe_state()
        if a.action=='add':
            clips=[(name,Path(file)) for name,file in (a.clip or [])]
            if a.saver:
                clips=[(a.title or '主题视频',saver.preview(a.saver))]
            return engine.add_wallpapers(clips,a.pick-1)
        if a.action=='select':return engine.select_wallpaper(a.identifier)
        with engine.exclusive():
            if a.action=='restore':aerial.restore_original(engine.HISTORY)
        return aerial.status()
    if cmd=='saver-preview':
        from adapters.saver import preview
        return dict(movie=str(preview(a.key)))
    if cmd=='chrome-verify':
        from adapters.chrome import verify_export
        return dict(folder=str(verify_export(a.key)))
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp);m=read(a.file,root)
        if cmd in ('inspect','preview'):
            import proof
            return proof.inspect(m,root,a.against) if cmd=='inspect' else proof.preview(m,root,a)
        if cmd=='wear':
            import engine
            options=engine.workspace_options(m)
            keys,targets,look=options['selected'],options['targets'],options['look'] or 'dark'
            if a.dry_run:
                return engine.workspace_plan(m,root,keys,targets,look)
            return engine.apply(m,root,keys,a.expect,remember=a.file,workspace=True,follow=True,
                                targets=targets or None,look=look)
        if cmd=='use-world':
            import engine
            need('desktop' in m['components'],'这套主题没有桌面。')
            keys=engine.selected(m,[k for k in ('desktop','bars') if k in m['components']])
            return engine.apply(m,root,keys,a.expect,remember=a.file,quick=True)
        if cmd=='world':
            return worldpack.preview(m,root,a.dir,a.expect)
        if cmd=='review-items':
            import engine
            need('items' in m['components'] and (not a.expect or engine.fingerprint(m)==a.expect),'文件外观已变化，请重新打开主题。')
            return engine.items.review(root/FILES['items'],dict(folder=a.folder,mode=a.mode))
        if cmd=='preview-video':
            import engine
            need(engine.fingerprint(m)==a.expect and a.role in m['components'],'视频已变化，请重新打开主题。')
            need(a.dir.is_dir() and not a.dir.is_symlink() and not any(a.dir.iterdir()),'请指定空的预览目录。')
            path=root/member(m['components'],a.role)
            videos.validate(path,a.role,m['components'][a.role])
            out=a.dir/('video'+path.suffix)
            with path.open('rb') as original,out.open('xb') as copy:shutil.copyfileobj(original,copy,1024**2)
            return dict(name=out.name)
        if cmd=='unpack':
            need(not a.dir.exists() and not a.dir.is_symlink(),'请指定新的目录')
            if worldpack.WORLD in m:
                shutil.copytree(root/worldpack.OUTER,a.dir)
                return dict(message='已解包外层和原底包至 '+str(a.dir))
            (root/META).write_bytes(dump(m))
            shutil.copytree(root,a.dir)
            return dict(message='已解包至 '+str(a.dir))
        if cmd=='check':
            report='文件一致'
            for k in VIDEO_KEYS:
                if k not in m['components']:continue
                if sys.platform=='darwin':
                    report+='。'+NAMES[k]+' · '+videos.validate(root/member(m['components'],k),k,m['components'][k])
                else:report+='。'+NAMES[k]+'需在 Mac 上另行检查。'
            if worldpack.WORLD in m:
                return dict(message=report,manifest=worldpack.public(m),base=worldpack.base(m),roles=worldpack.support(m))
            return dict(message=report,manifest=m)
        keys=engine.selected(m,a.only if a.only else list(m['components']))
        if cmd=='plan':
            if a.targets:need('apps' in keys,'请同时选择 apps。')
            result=engine.plan(m,root,keys,a.thumbs,native=a.native_lock,targets=a.targets,look=a.look)
            if 'desktop' in keys and not a.only:
                result['worldID']=worldpack.identity(m)
                try:result['preset']=engine.workspace_preset(m)
                except (OSError,ValueError) as exc:result['presetIssue']=str(exc)[:240]
            if a.thumbs:
                import palette
                from adapters import appfiles
                result['style']=dict(colors=palette.from_pack(m,root),targets=appfiles.inventory(),
                                     bytes=a.file.stat().st_size,**videos.inspect(m,root))
            return result
        scope=None
        if a.item_folder or a.item_review or a.item_mode:
            need(a.item_folder and a.item_review,'请先用 review-items 核对文件夹，再传入 --item-folder 和 --item-review。')
            scope=dict(folder=a.item_folder,mode=a.item_mode or 'icons',review=a.item_review)
        return engine.apply(m,root,keys,a.expect,scope=scope,expected_desktop=a.bar_target,native=a.native_lock,
                            remember=a.file if a.remember else None,replace=a.replace,targets=a.targets,look=a.look,workspace=a.workspace,
                            follow=a.follow_managed,allow_restore=not a.follow_managed,as_pack=a.as_pack)
def args():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--result',type=Path,help=argparse.SUPPRESS)
    sub=p.add_subparsers(dest='command',required=True)
    import design,creator
    creator.arguments(sub)
    design.arguments(sub.add_parser('design',allow_abbrev=False,help='从一张图或一个色号制作带应用配色的新版主题'))
    a=sub.add_parser('create');a.add_argument('out',type=Path)
    for k in ('id','name','author','license'):a.add_argument('--'+k,required=k in ('id','name'))
    a.add_argument('--version',default='1.0.0')
    for k in NAMES:
        if k not in ('apps',*VIDEO_KEYS):a.add_argument('--'+k,type=Path,**({'nargs':'+'} if k=='chrome' else {}))
    videos.arguments(a)
    color_source=a.add_mutually_exclusive_group()
    color_source.add_argument('--apps',type=Path,help='日夜应用配色 JSON，生成 scene.pack/2')
    color_source.add_argument('--auto-apps',action='store_true',help='按桌面或终端生成日夜配色')
    a.add_argument('--finder-dark',type=Path,help='与 --finder 配套的深色访达 PNG')
    for k in ('fg','bg','cursor'):a.add_argument('--'+k)
    a=sub.add_parser('build');a.add_argument('dir',type=Path);a.add_argument('out',type=Path)
    a=sub.add_parser('inspect',allow_abbrev=False,help='只读包内清单、热点和 Mac 布局，不探测本机应用')
    a.add_argument('file',type=Path)
    a.add_argument('--against',type=Path,help='与旧包比较实际素材、组件选项和分时界面')
    a=sub.add_parser('preview',allow_abbrev=False,help='用 Mac 原生界面和示例应用离线出图，不更改系统设置')
    a.add_argument('file',type=Path)
    a.add_argument('dir',type=Path,help='未创建的预览目录')
    a.add_argument('--trial',action='store_true',help='同时生成可独立打开的试用窗口压缩包')
    for cmd in ('check','unpack','plan','apply'):
        a=sub.add_parser(cmd);a.add_argument('file',type=Path)
        if cmd=='unpack':a.add_argument('dir',type=Path)
        if cmd in ('plan','apply'):a.add_argument('--only',nargs='+',choices=NAMES,required=cmd=='apply')
        if cmd in ('plan','apply'):
            a.add_argument('--targets',nargs='+',help='选中 apps 时逐个明确目标，见 apps 命令')
            a.add_argument('--look',choices=('light','dark'),default='dark',help='编辑器使用的配色')
            a.add_argument('--native-lock', action='store_true',help='macOS 27 为当前账户应用动态墙纸，保留独立屏保')
        if cmd=='plan':a.add_argument('--thumbs',type=Path)
        if cmd=='apply':
            a.add_argument('--expect')
            a.add_argument('--bar-target',help='核对 plan 中的 barTarget，桌面已切换就停止')
            a.add_argument('--item-folder',type=Path)
            a.add_argument('--item-mode',choices=['icons','tags','both'])
            a.add_argument('--item-review')
            a.add_argument('--remember',action='store_true',help='在本机保存副本并记住所选组件')
            a.add_argument('--follow-managed',action='store_true',help='仅联动仍接入的应用，需额外还原时中止')
            scope=a.add_mutually_exclusive_group()
            scope.add_argument('--workspace',action='store_true',help='联动外观，收起旧访达、终端和配色，保留锁屏与开门')
            scope.add_argument('--as-pack',action='store_true',help='记住预览中核对过的外观与影片，保留未选择的项目')
            scope.add_argument('--replace',action='store_true',help='切换桌面后停用未选的景匣访达、终端与系统墙纸效果')
    a=sub.add_parser('wear',allow_abbrev=False,help='按包导入桌面、上下栏、访达、终端和本机已接入的配色，保留锁屏和个人视频')
    a.add_argument('file',type=Path)
    a.add_argument('--dry-run',action='store_true',help='列出将应用和收起的组件')
    a.add_argument('--expect',help='预览时的 digest')
    a=sub.add_parser('use-world',allow_abbrev=False,help='只切换已核对的桌面、应用图鉴和主题栏')
    a.add_argument('file',type=Path)
    a.add_argument('--expect',required=True)
    a=sub.add_parser('world',allow_abbrev=False,help='提取经校验的桌面和应用图鉴供景匣预览')
    a.add_argument('file',type=Path)
    a.add_argument('dir',type=Path,help='新的或空的目录，父目录须已存在')
    a.add_argument('--expect')
    a=sub.add_parser('review-items',allow_abbrev=False,help='查看这个本地文件夹里哪些图标或标签会改变，不写入')
    a.add_argument('file',type=Path)
    a.add_argument('folder',type=Path)
    a.add_argument('--mode',choices=['icons','tags','both'],default='icons')
    a.add_argument('--expect')
    a=sub.add_parser('preview-video',allow_abbrev=False,help='把检查过的单段视频复制到新的空目录用于预览')
    a.add_argument('file',type=Path)
    a.add_argument('role',choices=VIDEO_KEYS)
    a.add_argument('dir',type=Path)
    a.add_argument('--expect',required=True)
    a=sub.add_parser('palette',allow_abbrev=False,help='从颜色或本机 PNG 生成日夜配色和对比度报告')
    seed=a.add_mutually_exclusive_group(required=True)
    seed.add_argument('--accent')
    seed.add_argument('--image',type=Path)
    a.add_argument('--signal')
    a.add_argument('--out',type=Path)
    sub.add_parser('codes',help='生成供 Codex、Slack 自行导入的配色文本').add_argument('palette',type=Path)
    sub.add_parser('connection',allow_abbrev=False,help='仅核对景匣生成的应用配色').add_argument('target',choices=['codex','google'])
    a=sub.add_parser('google',allow_abbrev=False,help='检查 Google 配色连接')
    a.add_argument('--prepare',action='store_true',help='生成或更新固定目录，首次需在 Chrome 中加载')
    tab=a.add_mutually_exclusive_group()
    tab.add_argument('--newtab',dest='newtab',action='store_true',help='同时接管新标签页，展示已应用的本地场景')
    tab.add_argument('--search-only',dest='newtab',action='store_false',help='仅装饰 Google 首页和搜索栏')
    a.set_defaults(newtab=None)
    sub.add_parser('apps',help='只检查本机支持的应用和写入位置')
    sub.add_parser('colors',help='检查配色、对比度和体积').add_argument('file',type=Path)
    for verb in ('upgrade','share'):
        op=sub.add_parser(verb,allow_abbrev=False,help='默认保留完整原片。' if verb=='upgrade' else '默认无损截取约 15 秒锁屏，解锁片段保留完整。')
        op.add_argument('file',type=Path)
        op.add_argument('out',type=Path)
        op.add_argument('--mode',choices=('full','clip','lite','colors'),default='full' if verb=='upgrade' else 'clip',
                        help='full 完整原片，clip 原画短片，lite 不含视频，colors 仅配色')
        op.add_argument('--seconds',type=int,help='原画短片的锁屏时长，默认 15 秒。较短的原片完整保留。')
        videos.arguments(op,editing=True)
        for field in ('bars','items'):
            group=op.add_mutually_exclusive_group()
            group.add_argument('--'+field,type=Path)
            group.add_argument('--no-'+field,action='store_true')
        op.add_argument('--palette',type=Path)
        op.add_argument('--desktop-edits',type=Path,help='带上同一画面的桌面编辑文件 .blockskin')
        op.add_argument('--sync-colors',action='store_true',help='用深色色板同步桌面、终端与 Chrome 配色')
        op.add_argument('--expect')
    sub.add_parser('history');sub.add_parser('undo').add_argument('transaction')
    a=sub.add_parser('off',allow_abbrev=False,help='恢复系统外观，保留主题库、原文件和全部导入记录')
    a.add_argument('--dry-run',action='store_true',help='只核对状态，不改动系统')
    a.add_argument('--workspace',action='store_true',help='只暂停桌面、访达背景、终端和配色，保留锁屏与登录设置')
    a=sub.add_parser('library',allow_abbrev=False,help='管理本机主题库')
    lib=a.add_subparsers(dest='action',required=True)
    lib.add_parser('list')
    add=lib.add_parser('add',allow_abbrev=False)
    add.add_argument('file',type=Path)
    add.add_argument('--expect')
    remove=lib.add_parser('remove',allow_abbrev=False)
    remove.add_argument('key')
    remove.add_argument('--yes',action='store_true',required=True)
    a=sub.add_parser('switch',allow_abbrev=False,help='按上一次选择切换已保存的主题')
    a.add_argument('key')
    a.add_argument('--revision')
    a.add_argument('--dry-run',action='store_true')
    a=sub.add_parser('uninstall',allow_abbrev=False,help='预览或撤销所有主题，清理已登记的景匣安装')
    choice=a.add_mutually_exclusive_group(required=True)
    choice.add_argument('--dry-run',action='store_true',help='只查看范围，不修改任何文件')
    choice.add_argument('--yes',action='store_true',help='执行已确认的卸载')
    a.add_argument('--themes-only',action='store_true',help='仅撤销受管主题，保留应用和工具')
    wallpaper=sub.add_parser('wallpaper',allow_abbrev=False,help='设置和还原 macOS 27 锁屏动画')
    modes=wallpaper.add_subparsers(dest='action',required=True)
    modes.add_parser('status')
    add=modes.add_parser('add',allow_abbrev=False)
    src=add.add_mutually_exclusive_group(required=True)
    src.add_argument('--clip',action='append',nargs=2,metavar=('名称','视频'))
    src.add_argument('--saver',help='从已安装的主题屏保中选择')
    add.add_argument('--title')
    add.add_argument('--pick',type=int,default=1,help='使用第几段视频，默认为第一段')
    modes.add_parser('preview',help='查找已核验的本地视频，不更换墙纸').add_argument('identifier')
    modes.add_parser('select').add_argument('identifier')
    modes.add_parser('restore')
    sub.add_parser('saver-preview').add_argument('key')
    sub.add_parser('chrome-verify').add_argument('key')
    return p.parse_args()
if __name__=='__main__':
    os.umask(0o077)
    a=args()
    if a.result:
        print('景匣 · 系统授权仅用于更新共享航拍「红杉国家公园日出」。请在 Password 提示后输入本机管理员密码，输入时不会回显。',flush=True)
    try:out=run(a)
    except (Exception,KeyboardInterrupt) as e:out={'error':str(e)[:650] or '操作已取消。'}
    if a.command=='guide' and isinstance(out,str):
        print(out,end='');sys.exit(0)
    if a.result:
        import engine
        engine.save(a.result,out)
        print(out.get('error') or out.get('message','完成'))
    else:sys.stdout.buffer.write(dump(out))
    if not getattr(a,'dry_run',False) and out.get('complete') is False and 'error' not in out:
        sys.exit(2)
    sys.exit(int('error' in out))
