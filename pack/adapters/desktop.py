"""Use only the installed, fixed desktop host. Preserve its previous and custom slots."""
from pathlib import Path
import os, shutil, subprocess, json, plistlib
from archive import need, digest, dump
ENGINE=Path('/Applications/湖畔工坊.app/Contents/MacOS/Workshop')
SKINS=Path.home()/'Library/Application Support/Blockdesk Workshop/Skins'
ACTIVE=SKINS/'Active.blockskin'
BUNDLED=ENGINE.parents[1]/'Resources/Sixth.blockskin'
SLOTS=['Active.blockskin','Custom.blockskin','Previous.blockskin']

def snapshot():
    out={}
    for f in SLOTS:
        p=SKINS/f
        need(not p.is_symlink() and (not p.exists() or p.is_file()),'桌面配置文件路径异常')
        out[f]=digest(p) if p.exists() else None
    return out

def call(*args):
    p=subprocess.run([str(ENGINE),*args],capture_output=True,text=True,timeout=30)
    need(p.returncode==0,p.stderr.strip()[:180] or '桌面宿主无法应用主题')

def token(p):
    return b'tape' if BUNDLED.exists() and digest(p)==digest(BUNDLED) else p.read_bytes()

def old_host():
    try:
        info=plistlib.loads((ENGINE.parent.parent/'Info.plist').read_bytes())
        version=info['CFBundleShortVersionString']
        return tuple(map(int,version.split('.')[:2])) < (0,11)
    except (OSError,plistlib.InvalidFileException,ValueError,TypeError,KeyError,AttributeError):
        return None

def plan(path):
    if not ENGINE.is_file():return dict(status='manual',detail='需要先安装湖畔工坊桌面宿主。可先导入其他部分。')
    try:
        call('--check-skin',str(path))
    except ValueError as exc:
        # Pre-0.11 hosts reject nightPng as an unknown field. Keep other native
        # diagnostics intact, including any errors from a current host.
        if (str(exc)=='请检查主题版本、字段、名称、底图和五个颜色值'
                and 'nightPng' in json.loads(path.read_bytes()) and old_host() is not False):
            return dict(status='blocked',detail='昼夜双图需要湖畔工坊 0.11.0+。请更新工坊后重新打开主题包。')
        raise
    if ACTIVE.exists() and ACTIVE.read_bytes()==token(path):return dict(status='same',detail='当前桌面和 Dock 已在使用此主题。')
    return dict(status='ready',detail='更换工坊桌面、交互区域和 Dock 外观，保留现有应用和快捷方式。')

def apply(path,backup):
    info=plan(path)
    if info['status']=='same':return dict(changed=False,detail=info['detail'])
    need(info['status']=='ready',info['detail'])
    before=snapshot()
    for k,v in before.items():
        if v:shutil.copyfile(SKINS/k,backup/k)
    state=dict(changed=True,before=before,detail='已选择桌面和 Dock，运行中的工坊会即时刷新。')
    import hashlib
    state['target']=hashlib.sha256(token(path)).hexdigest()
    (backup/'desktop.json').write_bytes(dump(state))
    call('--apply-skin',str(path))
    state['after']=snapshot()
    need(state['after'][SLOTS[0]]==state['target'],'桌面宿主未保存新主题')
    return state

def undo(receipt,backup):
    if not receipt:
        if not (backup/'desktop.json').exists():return '桌面未写入。'
        receipt=json.loads((backup/'desktop.json').read_text())
    before=receipt['before']
    now=snapshot()
    if now==before:return '桌面已恢复。'
    need(now[SLOTS[0]]==receipt['target'] and now==receipt.get('after',now),'桌面配置后来发生过变化，已保留。')
    for key in SLOTS:
        if before[key]:need(digest(backup/key)==before[key],'桌面备份校验失败')
    prev=backup/SLOTS[0]
    x=prev.read_bytes() if prev.exists() else b'lake'
    call('--apply-skin',x.decode() if x in (b'lake',b'orbit',b'tape') else str(prev))
    for key in SLOTS:
        p=SKINS/key
        if before[key]:
            tmp=backup/('restore-'+key)
            shutil.copyfile(backup/key,tmp); os.replace(tmp,p)
        else:p.unlink(missing_ok=True)
    need(snapshot()==before,'部分桌面配置未还原')
    return '已恢复工坊桌面和 Dock。'
