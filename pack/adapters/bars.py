"""Merge only declared visual controls through the versioned desktop editor."""
import copy
import json
import re
from pathlib import Path
import shutil
import barart
import subprocess

from archive import digest, dump, need, parse
from theme import validate_bars
from . import desktop

JOURNAL='bars.json'
ERROR='桌面上沿和 Dock 的恢复记录异常，已保留当前设置。'


def layer(path,key):
    return path.parent/Path(barart.rel(key)).name


def preview(path,thumbs):
    settings,slots=barart.load(path)
    files={}
    if thumbs:
        for k in slots:
            image=thumbs/('bar-'+k+'.png')
            with layer(path,k).open('rb') as src,image.open('xb') as out:shutil.copyfileobj(src,out)
            files[k]=str(image)
    return dict(bars=settings,barImages=files,barSlots=slots)


def _flatten(bars):
    result=bars.copy()
    art=result.pop('art',{})
    need(isinstance(art,dict) and all(map(barart.valid,art)),ERROR)
    result.update({'art.'+key:v for key,v in art.items()})
    return result


def _check(patch):
    native={}
    for k,v in patch.items():
        if k.startswith('art.'):
            need(barart.valid(k[4:]) and isinstance(v,str) and
                 re.fullmatch(r'\d{8}-\d{6}-[a-f0-9]{10}:[a-f0-9]{64}',v),ERROR)
        else:native[k]=v
    if native:validate_bars(native)


def _unclaimed(state,old,declared,exclude):
    """Walk intact local receipts only as far back as the last personal edit."""
    import lifecycle
    remaining={k:v for k,v in old.items() if k not in declared}
    if not remaining:return {}
    for folder,step in lifecycle._journals(exclude):
        if step['key']!='bars':continue
        receipt=step.get('receipt',{})
        if receipt.get('id')!=state['id']:continue
        owned=record(folder/'bars',receipt)
        for key in list(remaining.keys() & owned['after'].keys()):
            if remaining[key]!=owned['after'][key]:
                # Never cross an out-of-band edit to the same setting.
                del remaining[key]
            else:
                remaining[key]=owned['before'][key]
        if not remaining:break
    # A non-empty restored artwork reference belongs to another import.
    # Do not revive older layers or change a manually attached reference.
    return {k:v for k,v in remaining.items() if old[k]!=v and (v is None or not k.startswith('art.'))}


def _patch(path,state,backup=None,*,workspace=False):
    settings,slots=barart.load(path) if path is not None else ({},[])
    old=_flatten(state['design']['appearance'].get('bars',{}))
    if workspace:
        owned=set(settings)|{'art.'+slot for slot in slots}
        settings.update(_unclaimed(state,old,owned,backup.parent if backup else None))
    for slot in slots:
        key='art.'+slot
        image=layer(path,slot)
        sha=digest(image)
        if old.get(key,'').endswith(':'+sha):
            import engine
            file=engine.HISTORY/old[key].split(':')[0]/'bars'/(sha+'.png')
            if file.is_file() and file.resolve()==file and digest(file)==sha:continue
        settings[key]=(backup.parent.name if backup else 'preview')+':'+sha
    total={k[4:] for k,v in {**old,**settings}.items() if k.startswith('art.') and v is not None}
    barart.validate_slots(sorted(total))
    return settings


def _call(value=None,*,source=None):
    need((desktop.host_version() or ())>=(0,17,0),'桌面上沿与 Dock 需要景匣 1.7 或更高版本。')
    args=[str(desktop.ENGINE),'--design-write' if value else '--design-read',str(source) if source else 'active']
    try:
        p=subprocess.run(args,input=json.dumps(value,separators=(",",":")).encode() if value else b'',capture_output=True,timeout=15)
    except subprocess.TimeoutExpired as exc:raise ValueError('桌面编辑器暂时没有响应，请稍后重试。') from exc
    need(p.returncode==0,p.stderr.decode(errors='replace').strip()[:160] or '无法读取当前主题的外观。')
    state=parse(p.stdout)
    need(isinstance(state,dict) and re.fullmatch('[a-f0-9]{64}',str(state.get('id'))) and
         isinstance(state.get('revision'),str) and isinstance(state.get('design'),dict)
         and isinstance(state['design'].get('appearance'),dict),'请重新打开景匣并检查桌面设置。')
    bars=state['design']['appearance'].get('bars')
    if bars is not None:_check(_flatten(bars))
    return state


def _values(state,keys):
    current=_flatten(state['design']['appearance'].get('bars',{}))
    return {k:current.get(k) for k in keys}


def _set(state,values):
    changed=copy.deepcopy(state)
    appearance=changed['design']['appearance']
    bars=appearance.setdefault('bars',{})
    for k,v in values.items():
        if k.startswith('art.'):
            art=bars.setdefault('art',{})
            if v is None:art.pop(k[4:],None)
            else:art[k[4:]]=v
            if not art:bars.pop('art')
        elif v is None:bars.pop(k,None)
        else:bars[k]=v
    if not bars:appearance.pop('bars')
    saved=_call(changed)
    need(saved['id']==state['id'] and _values(saved,values)==values,'未能确认桌面上沿和 Dock 的外观。')


def plan(path,*,desktop_file=None,workspace=False):
    # A and B have independent per-app artwork budgets. Test a combined
    # import against B, then bind the write to B even if A was active.
    state=_call(source=desktop_file)
    patch=_patch(path,state,workspace=workspace)
    if desktop_file:
        need(state['id']==digest(desktop_file),'这套桌面已变化，请重新打开主题。')
        try:active=_call()['id']
        except (OSError,ValueError):active=None
    else:active=state['id']
    if _values(state,patch)==patch:
        return dict(status='same',activeDesktop=active,barTarget=state['id'],detail='这套桌面的外观设置已就位。')
    if workspace:
        return dict(status='ready',activeDesktop=active,barTarget=state['id'],
                    detail='联动本主题上下栏，收起有导入记录的旧图案，保留手动编辑。')
    return dict(status='ready',activeDesktop=active,barTarget=state['id'],
                detail='只修改所选景匣桌面的对应样式。单独应用时保存到当前桌面，下次启动景匣桌面后也会保留。')


def apply(path,backup,*,target=None,workspace=False):
    state=_call()
    need(not target or state['id']==target,'桌面已切换，未把图案写入其他主题。请重新预览。')
    patch=_patch(path,state,backup,workspace=workspace)
    before=_values(state,patch)
    changed={k:v for k,v in patch.items() if before[k]!=v}
    if not changed:return dict(changed=False,detail='桌面上沿和 Dock 已就位。')
    data=dict(id=state['id'],before={k:before[k] for k in changed},after=changed)
    with (backup/JOURNAL).open('xb') as f:f.write(dump(data))
    for k,v in changed.items():
        if k.startswith('art.') and v is not None:
            sha=v.split(':')[1]
            dest=backup/(sha+'.png')
            if not dest.exists():
                with layer(path,k[4:]).open('rb') as src,dest.open('xb') as out:shutil.copyfileobj(src,out)
            need(not dest.is_symlink() and digest(dest)==sha,ERROR)
    _set(state,changed)
    return dict(data,detail='已保存所选桌面上沿和 Dock 样式。')


def record(backup,receipt):
    path=backup/JOURNAL
    need(path.is_file() and not path.is_symlink() and path.stat().st_size<=32768,ERROR)
    data=parse(path.read_bytes())
    need(isinstance(data,dict) and set(data)=={'id','before','after'} and
         re.fullmatch('[a-f0-9]{64}',str(data['id'])) and isinstance(data['before'],dict) and
         isinstance(data['after'],dict) and data['before'].keys()==data['after'].keys()
         and (not receipt or all(receipt.get(k)==v for k,v in data.items())),ERROR)
    written={k:v for k,v in data['after'].items() if v is not None}
    _check(written)
    need(all(v.split(':')[0]==backup.parent.name for k,v in written.items() if k.startswith('art.')),ERROR)
    need(all(v is not None or data['before'][k] is not None for k,v in data['after'].items()),ERROR)
    original={k:v for k,v in data['before'].items() if v is not None}
    if original:_check(original)
    return data


def undo(receipt,backup):
    if not receipt and not (backup/JOURNAL).exists():return '桌面上沿与 Dock 未写入。'
    data=record(backup,receipt)
    state=_call()
    need(state['id']==data['id'],'已切换到另一套桌面，保留当前设置。')
    now=_values(state,data['after'])
    if now==data['before']:return '桌面上沿和 Dock 已还原。'
    need(now==data['after'],'桌面上沿或 Dock 样式后来改过，已保留。')
    _set(state,data['before'])
    return '已还原桌面上沿和 Dock 的所选样式。'
