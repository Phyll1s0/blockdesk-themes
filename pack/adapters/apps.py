"""Opt-in, reversible application colors. All filenames and renderers live in the app."""
from pathlib import Path
import os
import stat
import tempfile

from archive import need, dump
from . import appfiles as templates
from . import editor_colors as editor
import palette

JOURNAL='colors.json'
CHANGED='配色文件已手动修改，已保留。'
SAFE='应用设置路径、权限或文件类型异常，已保留。'
LIMIT=2*1024*1024

def _paths(key):
    return [Path.home()/rel for rel in templates.files(key)]

def _check_dirs(p):
    home=Path.home()
    need(p.is_relative_to(home) and '..' not in p.parts,SAFE)
    for parent in p.parents:
        if parent==home:
            break
        if os.path.lexists(parent):
            st=parent.lstat()
            need(stat.S_ISDIR(st.st_mode) and st.st_uid==os.getuid() and not st.st_mode&0o022,SAFE)

def _read(p,*,limit=LIMIT):
    _check_dirs(p)
    if not os.path.lexists(p):return None
    flags=os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK
    info=p.lstat()
    need(stat.S_ISREG(info.st_mode) and info.st_size<=limit and info.st_nlink==1 and
         info.st_uid==os.getuid() and not info.st_mode&0o022,SAFE)
    with os.fdopen(os.open(p,flags),'rb') as f:
        need(os.path.samestat(os.fstat(f.fileno()),info),SAFE)
        buf=f.read(limit+1)
    need(len(buf)==info.st_size,SAFE)
    return buf

def _commit(p,before,after,*,limit=LIMIT):
    if before==after:return
    need(_read(p,limit=limit)==before,CHANGED)
    if after is None:
        p.unlink()
    else:
        need(len(after)<=limit,'应用配置超过大小限制，未写入。')
        p.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
        _check_dirs(p)
        with tempfile.TemporaryDirectory(dir=p.parent) as tmp:
            f=Path(tmp)/'next'
            with f.open('xb') as stream:
                stream.write(after)
                stream.flush()
                os.fsync(stream.fileno())
            if before is not None:
                f.chmod(p.lstat().st_mode & 0o777)
                need(_read(p,limit=limit)==before,CHANGED)
                os.replace(f,p)
            else:
                f.chmod(0o600)
                os.link(f,p)
                f.unlink()
    need(_read(p,limit=limit)==after,'应用配色写入后未能核对，请检查导入记录。')

def _record(folder,receipt):
    import uninstall
    journal=uninstall._read(folder/JOURNAL)
    need(isinstance(journal,dict) and journal.get('version')==1 and
         isinstance(journal.get('changes'),dict) and set(journal['changes'])<=set(templates.CATALOG)
         and (not receipt or all(receipt.get(k)==v for k,v in journal.items())),'应用配色记录异常。')
    for key,change in journal['changes'].items():
        need(isinstance(change,dict) and set(change)=={'before','after'},'配色恢复记录已损坏。')
        for spec in [change['before'],change['after']]:
            if spec is None:continue
            if key in templates.EDITORS:editor._fragment(spec)
            else:palette.validate(spec)
    return journal

def _latest(entries):
    current={}
    for folder,step in entries:
        journal=_record(folder/'apps',step.get('receipt'))
        for key,change in journal['changes'].items():
            current.setdefault(key,change['after'])
    return current

def managed():
    """Only still-installed, locally managed colors can follow a new import."""
    import lifecycle
    current=_latest([(d,s) for d,s in lifecycle._journals() if s['key']=='apps'])
    targets=[]
    look=None
    for row in templates.inventory():
        key=row['key']
        if key not in current or not row['installed']:continue
        spec=current[key]
        files=[_read(p) for p in _paths(key)]
        if key in templates.EDITORS:
            if not editor.present(files[0]):continue
            editor.detach(files[0],spec)
            if look is None:look=spec['look']
        elif not any(buf is not None for buf in files):
            continue
        else:
            need(files==templates.render(key,spec),row['name']+' · '+CHANGED)
        targets.append(key)
    return targets,look


def _spec(data,key):
    role=templates.CATALOG[key][2]
    return {'format':palette.FORMAT,**{k:palette.resolve(data,k,role) for k in palette.LOOKS}}

def _prepare(key,previous,colors,look):
    paths=_paths(key)
    files=[_read(p) for p in paths]
    pair=_spec(colors,key)
    if key in templates.EDITORS:
        raw=files[0]
        if editor.present(raw):
            need(previous is not None,'已有其他配色标记，未接管。')
            base=editor.detach(raw,previous)
            # Preserve the ability to undo if other settings were added meanwhile.
            if previous['created'] and base is not None:
                previous=dict(previous,created=False)
        else:
            previous=None
            base=raw
        spec=editor.describe(base,pair,look)
        output=[editor.install(base,spec)]
    else:
        if all(buf is None for buf in files):
            previous=None
        else:
            need(previous and files==templates.render(key,previous),CHANGED)
        spec=pair
        output=templates.render(key,spec)
    need(len(files)==len(output) and all(len(buf)<=LIMIT for buf in output),'配色输出过大。')
    return dict(before=previous,after=spec),list(zip(paths,files,output))

def _plan(path,targets,look,exclude=None):
    import lifecycle
    targets=templates.validate_targets(targets,look)
    colors=palette.load(path)
    enabled={row['key'] for row in templates.inventory() if row['installed']}
    entries=[(folder,s) for folder,s in lifecycle._journals(exclude) if s['key']=='apps']
    known=_latest(entries)
    changes={}
    writes=[]
    for key in targets:
        if key=='google':
            from . import google
            google.status()
        name=templates.CATALOG[key][0]
        need(key in enabled,'未找到 '+name+'，请取消勾选或先安装该应用。')
        try:
            change,items=_prepare(key,known.get(key),colors,look)
        except (OSError,ValueError) as exc:
            raise ValueError(name+' · '+str(exc)) from exc
        if any(was!=now for _,was,now in items):
            changes[key]=change
            writes.extend(items)
    return changes,writes

def plan(path,targets=None,look='dark'):
    data=palette.load(path)
    item=dict(status='ready',detail='先看日夜配色，再选要适配的应用。只改你点选的项目。',colors=data,
              targets=templates.inventory(),contrast=palette.audit(data),codes=templates.share_codes(data))
    if targets is not None:
        changes,writes=_plan(path,targets,look)
        item.update(status='ready' if changes else 'same',paths=[str(p) for p,old,new in writes if old!=new],
                    detail='、'.join(templates.CATALOG[k][0] for k in targets)+' · '+
                    ('只写入所选配色。' if changes else '配色文件已就位。'))
    return item

def apply(path,targets,look,backup):
    changes,writes=_plan(path,targets,look,backup.parent)
    journal=dict(version=1,changes=changes)
    with (backup/JOURNAL).open('xb') as f:
        f.write(dump(journal));f.flush();os.fsync(f.fileno())
    for destination,before,after in writes:
        _commit(destination,before,after)
    return dict(**journal,changed=bool(changes),detail='已核对应用配色文件。按应用提示选择主题。')

def _revert(key,spec,previous,preview=False):
    paths=_paths(key)
    raw=[_read(p) for p in paths]
    if key in templates.EDITORS:
        if not editor.present(raw[0]):return False
        if previous is not None:
            try:
                editor.detach(raw[0],previous)
                return False
            except ValueError:pass
        clean=editor.detach(raw[0],spec)
        if previous is not None:
            previous=dict(previous,created=clean is None)
            desired=[editor.install(clean,previous)]
        else:desired=[clean]
    else:
        expected=templates.render(key,spec)
        desired=templates.render(key,previous) if previous else [None]*len(raw)
        need(all(buf is None or buf==before or buf==after for buf,before,after in zip(raw,expected,desired)),CHANGED)
        # A user-deleted file stays absent. Failed partial writes are already at 'before'.
        desired=[None if buf is None else value for buf,value in zip(raw,desired)]
    if not preview:
        for p,one,two in zip(paths,raw,desired):
            _commit(p,one,two)
    return raw!=desired

def undo(receipt,backup):
    if not receipt and not os.path.lexists(backup/JOURNAL):return '配色未写入。'
    journal=_record(backup,receipt)
    issues=[]
    for key,change in journal['changes'].items():
        try:_revert(key,change['after'],change['before'])
        except (OSError,ValueError) as exc:issues.append(templates.CATALOG[key][0]+' · '+str(exc))
    need(not issues,' '.join(issues))
    return '已撤销本次应用配色。'

def pause(entries,preview,keep=()):
    issues=[]
    changed=False
    for key,spec in _latest(entries).items():
        if key in keep:continue
        try:changed=_revert(key,spec,None,preview) or changed
        except (OSError,ValueError) as exc:issues.append(templates.CATALOG[key][0]+' · '+str(exc))
    need(not issues,' '.join(issues))
    return changed


def companion(key):
    """Return only a managed, matching local palette. Never import an arbitrary clipboard file."""
    import lifecycle
    from archive import parse
    need(key in ('google','codex'),'请检查要连接的应用。')
    raw=_read(_paths(key)[0])
    if raw is None:return dict(active=False)
    known=_latest([(d,step) for d,step in lifecycle._journals() if step['key']=='apps'])
    need(known.get(key) and [raw]==templates.render(key,known[key]),CHANGED)
    return dict(active=True,**({'codes':parse(raw)} if key=='codex' else {}))
