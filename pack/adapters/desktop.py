"""Use ScenePack's own helper, then a fixed installed host. Never resolve a pack-supplied path."""
from pathlib import Path
import os, shutil, subprocess, json, plistlib, re, sys, tempfile
from archive import need, digest, dump
HELPER=Path('Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop')
ADAPTER=Path('Contents/Resources/Engine/adapters/desktop.py')

def find_engine(module,applications):
    module=Path(module).resolve()
    candidates=[]
    if len(module.parents)>=5:
        outer=module.parents[4]
        if outer.suffix=='.app' and module==outer/ADAPTER:
            candidates.append(outer)
    candidates.append(applications/'景匣.app')
    for app in candidates:
        binary=app/HELPER
        if not binary.is_file() or binary.resolve()!=binary:continue
        try:
            info=plistlib.loads((app/'Contents/Info.plist').read_bytes())
            helper=plistlib.loads((binary.parents[1]/'Info.plist').read_bytes())
            if (info.get('CFBundleIdentifier')=='studio.scenepack.importer'
                    and helper.get('CFBundleIdentifier')=='studio.blockdesk.workshop'
                    and helper.get('CFBundleExecutable')=='Workshop'):return binary
        except (OSError,plistlib.InvalidFileException,AttributeError,ValueError):continue
    return applications/'湖畔工坊.app/Contents/MacOS/Workshop'

ENGINE=find_engine(__file__,Path('/Applications'))
SKINS=Path.home()/'Library/Application Support/Blockdesk Workshop/Skins'
ACTIVE=SKINS/'Active.blockskin'
BUNDLED=ENGINE.parents[1]/'Resources/Sixth.blockskin'
WORLD='World.json'
SLOTS=['Active.blockskin','Custom.blockskin','Previous.blockskin',WORLD]

def snapshot():
    out={}
    for f in SLOTS:
        p=SKINS/f
        need(not p.is_symlink() and (not p.exists() or p.is_file()),'桌面配置文件路径异常')
        out[f]=digest(p) if p.exists() else None
    return out

def call(*args):
    # Hosts before 0.16 could treat an unknown flag as a request to start the
    # desktop. Check the bundle without launching it, even for read-only probes.
    minimum={'--check-skin':(0,0,0),'--apply-skin':(0,0,0),
             '--host-state':(0,12,0),'--ensure-desktop':(0,12,0),'--quit-and-restore':(0,12,0),
             '--login-state':(0,12,0),'--login-set':(0,13,1),
             '--inventory-arrival':(0,18,0),'--gate-state':(0,16,0),'--gate-off':(0,16,0),'--gate-on':(0,17,0)}
    need(args and args[0] in minimum,'桌面组件不支持这项操作。')
    release=host_version()
    need(release and release>=minimum[args[0]],'请先更新景匣再检查这项设置。未启动桌面。')
    p=subprocess.run([str(ENGINE),*args],capture_output=True,text=True,timeout=30)
    need(p.returncode==0,p.stderr.strip()[:180] or '桌面宿主无法应用主题')
    return p.stdout.strip()

def token(p):
    return b'tape' if BUNDLED.exists() and digest(p)==digest(BUNDLED) else p.read_bytes()

def host_version():
    try:
        info=plistlib.loads((ENGINE.parent.parent/'Info.plist').read_bytes())
        version=info['CFBundleShortVersionString']
        if not isinstance(version,str) or not re.fullmatch(r'[0-9]+\.[0-9]+(?:\.[0-9]+)?',version):
            return None
        return tuple(map(int,(version+'.0').split('.')[:3]))
    except (OSError,plistlib.InvalidFileException,ValueError,TypeError,KeyError,AttributeError):
        return None

def _world_file():
    target=SKINS/WORLD
    need(not SKINS.is_symlink() and not target.is_symlink() and
         (not target.exists() or target.is_file() and target.stat().st_size<=44*1024**2),
         '景匣图鉴文件异常，已保留。')
    return digest(target) if target.exists() else None

def _private_copy(source,dest):
    """A private snapshot, never a hard link. APFS can share unchanged blocks."""
    need(not source.is_symlink() and source.is_file() and not os.path.lexists(dest),'桌面备份路径异常。')
    if sys.platform=='darwin':
        import ctypes
        clone=getattr(ctypes.CDLL(None),'clonefile',None)
        # CLONE_NOFOLLOW | CLONE_NOOWNERCOPY. Either file may later be edited.
        if clone is not None and clone(os.fsencode(source),os.fsencode(dest),3)==0:
            need(not dest.is_symlink() and dest.is_file(),'桌面备份路径异常。')
            dest.chmod(0o600)
            return
    with source.open('rb') as src,dest.open('xb') as out:
        os.fchmod(out.fileno(),0o600)
        shutil.copyfileobj(src,out,1024*1024)


def _write_world(source,expected):
    target=SKINS/WORLD
    _world_file()
    if expected is None:
        target.unlink(missing_ok=True)
        return
    SKINS.mkdir(mode=0o700,parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=SKINS) as tmp:
        file=Path(tmp)/WORLD
        _private_copy(source,file)
        need(digest(file)==expected,'图鉴素材已变化，请重新预览。')
        os.replace(file,target)

def plan(path,world=None):
    if not ENGINE.is_file():return dict(status='manual',detail='请安装包含桌面组件的完整版景匣。可先导入其他部分。')
    version=host_version() or (0,0)
    try:
        call('--check-skin',str(path))
    except ValueError as exc:
        # Pre-0.11 hosts reject nightPng as an unknown field. Keep other native
        # diagnostics intact, including any errors from a current host.
        if (str(exc)=='请检查主题版本、字段、名称、底图和五个颜色值'
                and 'nightPng' in json.loads(path.read_bytes()) and version < (0,11)):
            return dict(status='blocked',detail='昼夜双图需要桌面组件 0.11.0+。请更新景匣后重新打开主题包。')
        if version < (0,13) and 'appearance' in json.loads(path.read_bytes()):
            return dict(status='blocked',detail='这套桌面包含编辑器动效设置，请先升级到景匣 1.3。')
        raise
    if world is not None and version < (0,18,0):
        return dict(status='blocked',detail='这套主题需要景匣 1.8 的应用图鉴。可先在图鉴中体验。')
    if world is not None and version < (0,20,0) and 'interface' in json.loads(world.read_bytes()):
        return dict(status='blocked',detail='这套主题指定了独立的界面样式。请先升级到景匣 1.10。')
    same=(ACTIVE.exists() and ACTIVE.read_bytes()==token(path)
          and _world_file()==(digest(world) if world is not None else None))
    if version >= (0,12):
        running=call('--host-state','--check-location')
        if running=='other':
            return dict(status='manual',detail='正在运行其他版本的桌面。请先停止桌面，再重新检查此主题。')
        need(running in ('stopped','running'),'无法确认景匣桌面运行状态。')
        if running=='stopped':
            action='主题已保存，将启动景匣桌面。' if same else '将切换主题并启动景匣桌面。'
            return dict(status='ready',start=True,detail=action+'运行期间默认自动隐藏系统 Dock，自动读取这套主题的设置。撤销时会退出本次启动的桌面并恢复 Dock。')
        if same:return dict(status='same',detail='景匣桌面正在使用此主题。右键桌面空白处可开关「动态桌面」。')
        return dict(status='ready',detail='将刷新桌面、物件和 Dock。右键桌面空白处可开关「动态桌面」。')
    if same:return dict(status='same',detail='已保存此主题。请手动打开旧版桌面组件，或升级景匣以使用动态桌面。')
    return dict(status='ready',detail='更换桌面、交互区域和 Dock 外观。需手动启动旧版桌面组件，升级景匣后可使用动态桌面。')

def apply(path,backup,*,world=None):
    info=plan(path,world)
    if info['status']=='same':return dict(changed=False,detail=info['detail'])
    need(info['status']=='ready',info['detail'])
    before=snapshot()
    for k,v in before.items():
        if v:
            _private_copy(SKINS/k,backup/k)
            need(digest(backup/k)==v,'桌面备份与原文件不一致，请重新切换。')
    state=dict(changed=True,before=before,detail='已选择桌面和 Dock，运行中的桌面会即时刷新。')
    import hashlib
    state['target']=hashlib.sha256(token(path)).hexdigest()
    state['world']=digest(world) if world is not None else None
    (backup/'desktop.json').write_bytes(dump(state))
    changed=before[WORLD]!=state['world']
    if changed:_write_world(world,state['world'])
    if changed or before[SLOTS[0]]!=state['target']:
        try:call('--apply-skin',str(path))
        except Exception:
            if changed and _world_file()==state['world']:
                _write_world(backup/WORLD,before[WORLD])
            raise
    state['after']=snapshot()
    need(state['after'][SLOTS[0]]==state['target'] and state['after'][WORLD]==state['world'],'桌面宿主未保存新主题')
    if info.get('start'):
        enter = changed and world is not None and 'interface' in json.loads(world.read_bytes())
        launched=call('--ensure-desktop','--enter-world') if enter else call('--ensure-desktop')
        if launched!='running':
            need(re.fullmatch(r'[0-9]+-[0-9]+',launched),'无法确认本次启动的桌面。')
            state.update(launched=launched,detail='已启动景匣桌面。右键桌面空白处可开关「动态桌面」。')
            tmp=backup/'desktop-next.json'
            tmp.write_bytes(dump(state))
            os.replace(tmp,backup/'desktop.json')
    return state

def undo(receipt,backup,*,retiring=False):
    if not receipt:
        if not (backup/'desktop.json').exists():return '桌面未写入。'
        receipt=json.loads((backup/'desktop.json').read_text())
    # Receipts from 1.7 predate the optional companion file.
    before={WORLD:None,**receipt['before']}
    after={WORLD:None,**receipt['after']} if receipt.get('after') else None
    now=snapshot()
    # Toggling to a built-in skin and back may change only the previous
    # slot. On full removal this fixed token is disposable. A changed active
    # skin, custom file, world, or arbitrary previous file is still a conflict.
    if retiring and after and now!=after:
        previous='Previous.blockskin'
        path=SKINS/previous
        if (dict(after,**{previous:now[previous]})==now and now[previous]
                and path.stat().st_size in (4,5) and path.read_bytes() in (b'lake',b'orbit',b'tape')
                and snapshot()==now):
            after=now
    launched=receipt.get('launched')
    if launched and now==after:
        need(isinstance(launched,str) and re.fullmatch(r'[0-9]+-[0-9]+',launched),'桌面启动记录无效。')
        need((host_version() or (0,0)) >= (0,12),'请先恢复包含桌面组件 0.12.0 或更高版本的景匣。')
        call('--quit-and-restore',launched)
    if now==before:return '桌面已恢复。'
    if after is None and now==dict(before,**{WORLD:receipt.get('world')}):
        _write_world(backup/WORLD,before[WORLD])
        return '已恢复景匣图鉴。'
    need(now[SLOTS[0]]==receipt['target'] and (now==after if after else now[WORLD]==receipt.get('world')),
         '桌面配置后来发生过变化，已保留。')
    for key in SLOTS:
        if before[key]:need(digest(backup/key)==before[key],'桌面备份校验失败')
    prev=backup/SLOTS[0]
    x=prev.read_bytes() if prev.exists() else b'lake'
    if now[WORLD]!=before[WORLD]:_write_world(backup/WORLD,before[WORLD])
    call('--apply-skin',x.decode() if x in (b'lake',b'orbit',b'tape') else str(prev))
    for key in SLOTS:
        if key==WORLD:continue
        p=SKINS/key
        if before[key]:
            tmp=backup/('restore-'+key)
            shutil.copyfile(backup/key,tmp); os.replace(tmp,p)
        else:p.unlink(missing_ok=True)
    need(snapshot()==before,'部分桌面配置未还原')
    return '已恢复景匣桌面和 Dock。'
