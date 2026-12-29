#!/usr/bin/env python3
"""景匣 · ScenePack. Portable data and local installation are separate operations."""
import sys,os
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import argparse,json,shutil,tempfile,traceback
from archive import FMT,FILES,FINDER_DARK,NAMES,META,inventory,parse,need,read,build,skin,dump
def create(a):
    c={};sources={}
    for k,rel in FILES.items():
        f=getattr(a,k)
        if not f:continue
        opt={};c[k]=opt
        if k=='chrome':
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
    m=dict(format=FMT,id=a.id,name=a.name,version=a.version,components=c)
    for k in ('author','license'):
        if getattr(a,k):m[k]=getattr(a,k)
    return build(m,sources,a.out)
def run(a):
    cmd=a.command
    if cmd in ('create','build'):
        if cmd=='create':m=create(a)
        else:
            f=a.dir/META
            need(not f.is_symlink() and f.stat().st_size<=65536,'清单异常')
            m=parse(f.read_bytes())
            paths={k:a.dir/k for k in inventory(m)}
            need(all(not p.parent.is_symlink() for p in paths.values()),'项目中不允许目录链接')
            m=build(m,paths,a.out)
        return dict(message='已生成 '+str(a.out),components=list(m['components']))
    if cmd in ('history','undo','plan','apply'):import engine
    if cmd=='history':return dict(items=engine.history())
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
        with engine.exclusive():
            if a.action=='select':aerial._switch(a.identifier)
            elif a.action=='restore':aerial.restore_original(engine.HISTORY)
        return aerial.status()
    if cmd=='saver-preview':
        from adapters.saver import preview
        return dict(movie=str(preview(a.key)))
    if cmd=='chrome-verify':
        from adapters.chrome import verify_export
        return dict(folder=str(verify_export(a.key)))
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp);m=read(a.file,root)
        if cmd=='unpack':
            need(not a.dir.exists() and not a.dir.is_symlink(),'请指定新的目录')
            (root/META).write_bytes(dump(m))
            shutil.copytree(root,a.dir)
            return dict(message='已解包至 '+str(a.dir))
        if cmd=='check':
            report='文件一致'
            if 'lock' in m['components']:
                if sys.platform=='darwin':
                    from adapters.lock import inspect_asset
                    report+='。'+inspect_asset(root/FILES['lock'])
                else:report+='。锁屏兼容性需在 Mac 上另行检查。'
            return dict(message=report,manifest=m)
        keys=engine.selected(m,a.only if a.only else list(m['components']))
        if cmd=='plan':return engine.plan(m,root,keys,a.thumbs,native=a.native_lock)
        return engine.apply(m,root,keys,a.expect,native=a.native_lock)
def args():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--result',type=Path,help=argparse.SUPPRESS)
    sub=p.add_subparsers(dest='command',required=True)
    a=sub.add_parser('create');a.add_argument('out',type=Path)
    for k in ('id','name','author','license'):a.add_argument('--'+k,required=k in ('id','name'))
    a.add_argument('--version',default='1.0.0')
    for k in NAMES:a.add_argument('--'+k,type=Path,**({'nargs':'+'} if k=='chrome' else {}))
    a.add_argument('--finder-dark',type=Path,help='与 --finder 配套的深色访达 PNG')
    for k in ('fg','bg','cursor'):a.add_argument('--'+k)
    a=sub.add_parser('build');a.add_argument('dir',type=Path);a.add_argument('out',type=Path)
    for cmd in ('check','unpack','plan','apply'):
        a=sub.add_parser(cmd);a.add_argument('file',type=Path)
        if cmd=='unpack':a.add_argument('dir',type=Path)
        if cmd in ('plan','apply'):a.add_argument('--only',nargs='+',choices=NAMES,required=cmd=='apply')
        if cmd in ('plan','apply'):
            a.add_argument('--native-lock', action='store_true',help='macOS 27 为当前账户应用动态墙纸，保留独立屏保')
        if cmd=='plan':a.add_argument('--thumbs',type=Path)
        if cmd=='apply':a.add_argument('--expect')
    sub.add_parser('history');sub.add_parser('undo').add_argument('transaction')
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
    if a.result:
        import engine
        engine.save(a.result,out)
        print(out.get('error') or out.get('message','完成'))
    else:sys.stdout.buffer.write(dump(out))
    if a.command=='uninstall' and not a.dry_run and not out.get('complete') and 'error' not in out:
        sys.exit(2)
    sys.exit(int('error' in out))
