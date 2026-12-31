"""Opt-in, one-folder Finder decoration. A portable rule never chooses any files."""
from contextlib import contextmanager
import base64
import hashlib
import os
from pathlib import Path
import plistlib
import re
import stat
import subprocess
import sys
import tempfile

from archive import digest,dump,need,parse
from itemschema import COLORS,EXTENSIONS,TYPES,rules
from .attributes import INFO,FORK,TAGS,change,read

JOURNAL='items.json'
HELPER=Path(__file__).with_name('marks-helper')
ICON='Icon\r'
HIDDEN=bytes(8)+b'\x40'+bytes(23)
LIMIT=100
ERROR='文件外观的恢复记录异常，已保留文件。'
DRIFT='文件夹或文件已变动，请重新核对范围。'


def _run(*args):
    need(sys.platform=='darwin','请在 Mac 上使用访达文件外观。')
    # A source Skill runs the same two bundled files as the compiled helper.
    # Stdin contains only local source, never data from the theme.
    if HELPER.is_file():
        cmd=[str(HELPER)]
        source=b''
    else:
        cmd=['/usr/bin/swift','-']
        source=b'\n'.join(HELPER.with_name(x).read_bytes() for x in ('MarkArt.swift','marks.swift'))
    try:r=subprocess.run(cmd+list(map(str,args)),input=source,capture_output=True,timeout=50)
    except subprocess.TimeoutExpired as exc:raise ValueError('预览超时，请选择更小的文件夹。') from exc
    need(r.returncode==0,'请检查图标 PNG，并选择本机普通文件夹。跳过云盘、应用包和受保护的位置。')
    return r.stdout


def _hash(data):
    return hashlib.sha256(data).hexdigest()


def _encode(data):
    return base64.b64encode(data).decode('ascii') if data is not None else None


def _decode(value):
    return base64.b64decode(value,validate=True) if value is not None else None


def preview(path,thumbs):
    data=rules(path)
    names=data['rules']
    if thumbs and sys.platform=='darwin' and any('icon' in r or 'color' in r for r in names.values()):
        _run('preview',path,thumbs)
    rows=[]
    for key,rule in names.items():
        row=dict(kind=key,name=TYPES[key][0],**rule)
        if thumbs and ('icon' in rule or 'color' in rule):
            image=thumbs/('icon-'+key+'.png')
            if image.is_file():row['image']=str(image)
            if rule.get('icon'):
                # The rendered preview can differ from the authored PNG. Keep
                # the checked original separately for lossless editing.
                original=thumbs/('source-icon-'+key+'.png')
                with original.open('xb') as dest:
                    dest.write((path.parent/('icon-'+key+'.png')).read_bytes())
                row['original']=str(original)
        rows.append(row)
    return dict(rules=rows,itemStyle=data.get('style','glass'))


def plan(path,scope=None):
    data=rules(path)
    if scope is None:
        return dict(status='manual',detail='含 '+str(len(data['rules']))+' 类图标或标签。选文件夹后先看明细，只改这一层。不会改变全系统的文件图标。')
    result=review(path,scope)
    need(scope.get('review')==result['review'] and result['count']>0,DRIFT)
    return dict(status='ready',detail='将更新已核对的 '+str(result['count'])+' 项。')


def _identity(s):
    return [s.st_dev,s.st_ino,int(s.st_birthtime*1000000)]


def _name(name):
    return isinstance(name,str) and name not in ('.','..') and not name.startswith('.') and bool(name) and name.isprintable() and '/' not in name


def _kind(name,folder):
    return 'folder' if folder else EXTENSIONS.get(Path(name).suffix[1:].lower())


def _safe(info,folder):
    return (stat.S_ISDIR(info.st_mode) if folder else stat.S_ISREG(info.st_mode) and info.st_nlink==1 and
            not info.st_mode&0o111) and info.st_uid==os.getuid() and bool(info.st_mode&0o200)


@contextmanager
def _open(name,parent=None,*,folder=False,identity=None):
    if parent is not None:need(_name(name) or name==ICON,DRIFT)
    # Portable commands import this adapter but never open Finder items.
    flags=os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC
    fd=os.open(name,flags|(os.O_DIRECTORY if folder else 0),dir_fd=parent)
    try:
        info=os.fstat(fd)
        need(_safe(info,folder) and (identity is None or _identity(info)==identity),DRIFT)
        yield fd
    finally:os.close(fd)


def _directory(folder):
    import engine
    root=Path(folder).expanduser().absolute()
    need(not root.is_symlink() and root.is_dir(),'请选择本机的普通文件夹，不使用替身或链接。')
    root=root.resolve(strict=True)
    need(root!=Path('/') and root!=Path.home().resolve() and root!=engine.STATE.parent and engine.STATE.parent not in root.parents
         and root!=Path.home()/'Library' and not any(p.suffix.lower() in ('.app','.framework','.bundle','.photoslibrary','.saver') for p in [root,*root.parents]),
         '请指定一个存放文档的子文件夹。不会处理整个主目录、应用包或景匣内部文件。')
    return root


def _has_icon(fd,folder):
    info=read(fd,INFO,32)
    if info is not None:
        need(len(info)==32,'已有自定义属性。')
        if info[8]&4:return True
    if folder:
        try:os.stat(ICON,dir_fd=fd,follow_symlinks=False)
        except FileNotFoundError:return False
        return True
    try:return read(fd,FORK,0) is not None
    except ValueError:return True


def _tag_data(before,tag):
    try:tags=[] if before is None else plistlib.loads(before)
    except Exception as exc:raise ValueError('文件已有特殊标签，已保留。') from exc
    need(isinstance(tags,list) and len(tags)<=32 and all(isinstance(t,str) for t in tags),'文件已有特殊标签，已保留。')
    if any(t.split('\n')[0].casefold()==tag.split('\n')[0].casefold() for t in tags):return before
    return plistlib.dumps(tags+[tag],fmt=plistlib.FMT_BINARY)


def _previous(root,identity,exclude):
    import lifecycle
    known={}
    for directory,step in lifecycle._journals(exclude):
        if step['key']!='items':continue
        data=record(directory/'items',step['receipt'])
        if data['folder']!=str(root) or data['identity']!=identity:continue
        for row in data['rows']:
            target=known.setdefault((row['name'],tuple(row['identity'])),{})
            for key in ('icon','tag'):
                if key in row:target.setdefault(key,row)
    return known


def _resource(fd,folder):
    if not folder:return read(fd,FORK,8*1024**2)
    with _open(ICON,fd) as icon:
        need(os.fstat(icon).st_size==0 and read(icon,INFO,32) in (None,HIDDEN),DRIFT)
        return read(icon,FORK,8*1024**2)


def _prior(record):
    return _decode(record.get('baseline',record['before']))


def _after(record):
    return _tag_data(_prior(record),record['tag'])


def _entry(parent,name,ruleset,mode,known,sources):
    info=os.stat(name,dir_fd=parent,follow_symlinks=False)
    folder=stat.S_ISDIR(info.st_mode)
    kind=_kind(name,folder)
    rule=ruleset.get(kind)
    if not rule or not _safe(info,folder):return None
    record=dict(name=name,kind=kind,identity=_identity(info))
    with _open(name,parent,folder=folder,identity=record['identity']) as fd:
        previous=known.get((name,tuple(record['identity'])),{})
        if mode!='tags' and kind in sources:
            prior=previous.get('icon')
            if not _has_icon(fd,folder):
                record.update(icon=True,source=sources[kind])
            elif prior and sources[kind]!=prior.get('source'):
                try:raw=_resource(fd,folder)
                except (OSError,ValueError):raw=None
                flags=read(fd,INFO,32)
                if raw and _hash(raw)==prior['icon'] and flags and flags[8]&4:
                    record.update(icon=True,source=sources[kind],previous=prior['icon'])
        if mode!='icons' and 'tag' in rule:
            tag=rule['tag']+'\n'+str(COLORS.index(rule.get('tagColor','none')))
            before=read(fd,TAGS,1024)
            prior=previous.get('tag')
            if prior and before==_after(prior):
                base=_prior(prior)
                if _tag_data(base,tag) not in (base,before):
                    record.update(tag=tag,before=_encode(before),baseline=_encode(base),replaces=prior['tag'])
            elif _tag_data(before,tag)!=before:
                record.update(tag=tag,before=_encode(before))
    return record if 'tag' in record or 'icon' in record else None


def _scan(path,scope,exclude):
    root=_directory(scope['folder'])
    mode=scope['mode']
    need(mode in ('icons','tags','both'),'请选择图标、标签或两者。')
    spec=rules(path)
    sources={k:_hash(dump([k,'png',digest(path.parent/('icon-'+k+'.png'))] if 'icon' in rule
                   else [k,spec.get('style','glass'),rule.get('color')]))
             for k,rule in spec['rules'].items() if 'icon' in rule or 'color' in rule}
    rows=[]
    with _open(root,folder=True) as parent:
        identity=_identity(os.fstat(parent))
        known=_previous(root,identity,exclude)
        eligible=parse(_run('eligible',root))
        visible=[n for n in os.listdir(parent) if _name(n)]
        need(isinstance(eligible,list) and len(visible)<=2000,'请选择更小的文件夹。')
        allowed=set(eligible)
        for name in sorted(visible):
            if name not in allowed:continue
            try:entry=_entry(parent,name,spec['rules'],mode,known,sources)
            except (ValueError,OSError):continue
            if entry:rows.append(entry)
            need(len(rows)<=LIMIT,'一次最多核对 100 项。请选一个更小的子文件夹。')
    return dict(folder=str(root),identity=identity,mode=mode,rows=rows,skipped=len(visible)-len(rows))


def _review(path,scope,exclude=None):
    data=_scan(path,scope,exclude)
    icons={p.name:digest(p) for p in path.parent.glob('icon-*.png')}
    token=_hash(dump([data,digest(path),icons]))
    return token,data


def review(path,scope):
    token,data=_review(path,scope)
    rows=[dict(name=r['name'],kind=r['kind'],icon=bool(r.get('icon')),tag=r.get('tag','').split('\n')[0],replaces=r.get('replaces','').split('\n')[0]) for r in data['rows']]
    return dict(review=token,folder=data['folder'],mode=data['mode'],count=len(rows),rows=rows,skipped=data['skipped'],
                icons=sum(r['icon'] for r in rows),tags=sum(bool(r['tag']) for r in rows))


def _flag(fd,show):
    before=read(fd,INFO,32)
    buf=bytearray(before or bytes(32))
    need(len(buf)==32,DRIFT)
    if show:buf[8]|=4
    else:buf[8]&=0xfb
    change(fd,INFO,before,bytes(buf) if any(buf) else None)


def _apply_icon(fd,folder,resource):
    need(not _has_icon(fd,folder),DRIFT)
    if folder:
        new=os.open(ICON,os.O_RDWR|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o600,dir_fd=fd)
        try:
            change(new,FORK,None,resource)
            change(new,INFO,None,HIDDEN)
        except Exception:
            # A failed first write must not leave a visible empty Icon file.
            info=os.fstat(new)
            if (info.st_nlink==1 and info.st_size==0 and read(new,FORK,8*1024**2) in (None,resource)
                    and read(new,INFO,32) in (None,HIDDEN)
                    and os.path.samestat(info,os.stat(ICON,dir_fd=fd,follow_symlinks=False))):
                os.unlink(ICON,dir_fd=fd)
            raise
        finally:os.close(new)
    else:change(fd,FORK,None,resource)
    _flag(fd,True)


def _swap(fd,folder,old,new):
    if folder:
        with _open(ICON,fd) as icon:
            need(os.fstat(icon).st_size==0 and read(icon,INFO,32) in (None,HIDDEN),DRIFT)
            change(icon,FORK,old,new)
    else:change(fd,FORK,old,new)


def _backup(folder,sha):
    import uninstall
    need(isinstance(sha,str) and uninstall.SHA.fullmatch(sha),ERROR)
    file=folder/(sha+'.rsrc')
    need(0<uninstall._regular(file).st_size<=8*1024**2,ERROR)
    raw=file.read_bytes()
    need(_hash(raw)==sha,ERROR)
    return raw


def _owned(fd,expected):
    fork=read(fd,FORK,8*1024**2)
    need(fork and _hash(fork)==expected,'已保留后来改过的图标。')
    return fork


def _restore_icon(fd,folder,sha,preview):
    if not _has_icon(fd,folder):return False
    if folder:
        with _open(ICON,fd) as icon:
            current=os.fstat(icon)
            need(current.st_size==0 and read(icon,INFO,32) in (None,HIDDEN),'已保留后来改过的文件夹图标。')
            _owned(icon,sha)
            if not preview:
                need(os.path.samestat(current,os.stat(ICON,dir_fd=fd,follow_symlinks=False)),DRIFT)
                os.unlink(ICON,dir_fd=fd)
    else:
        raw=_owned(fd,sha)
        if not preview:change(fd,FORK,raw,None)
    if not preview:_flag(fd,False)
    return True


def _refresh(root):
    try:_run('refresh',root)
    except (OSError,ValueError):pass


def apply(path,scope,backup):
    import engine
    token,data=_review(path,scope,backup.parent)
    need(token==scope.get('review') and data['rows'],DRIFT)
    root=Path(data['folder'])
    with tempfile.TemporaryDirectory() as temp:
        work=Path(temp)
        kinds={r['kind'] for r in data['rows'] if r.get('icon')}
        if kinds:_run('icons',path,work)
        icons={k:(work/(k+'.rsrc')).read_bytes() for k in kinds}
        journal=dict(folder=str(root),identity=data['identity'],rows=[])
        total=0
        with _open(root,folder=True,identity=data['identity']) as parent:
            for row in data['rows']:
                folder=row['kind']=='folder'
                with _open(row['name'],parent,folder=folder,identity=row['identity']) as fd:
                    if row.get('icon'):
                        if 'previous' in row:
                            old=_resource(fd,folder)
                            need(old and _hash(old)==row['previous'],DRIFT)
                            file=backup/(row['previous']+'.rsrc')
                            if not os.path.lexists(file):
                                total+=len(old)
                                need(total<=64*1024**2,'恢复图标超过 64 MiB，请分批导入。')
                                with file.open('xb') as f:
                                    f.write(old);f.flush();os.fsync(f.fileno())
                            _backup(backup,row['previous'])
                        else:need(not _has_icon(fd,folder),DRIFT)
                        row['icon']=_hash(icons[row['kind']])
                    if 'tag' in row:need(read(fd,TAGS,1024)==_decode(row['before']),DRIFT)
                    journal['rows'].append(row)
                    need(len(dump(journal))<250*1024,'本批文件的标签过多，请分批导入。')
                    engine.save(backup/JOURNAL,journal)
                    if 'previous' in row:_swap(fd,folder,old,icons[row['kind']])
                    elif 'icon' in row:_apply_icon(fd,folder,icons[row['kind']])
                    if 'tag' in row:
                        before=_decode(row['before'])
                        change(fd,TAGS,before,_after(row))
                    need(_identity(os.stat(row['name'],dir_fd=parent,follow_symlinks=False))==row['identity'],DRIFT)
    _refresh(root)
    return dict(journal=digest(backup/JOURNAL),detail='已更新并核对 '+str(len(data['rows']))+' 项文件外观。')


def record(folder,receipt):
    import uninstall
    data=uninstall._read(folder/JOURNAL)
    need(not receipt or digest(folder/JOURNAL)==receipt.get('journal'),ERROR)
    need(isinstance(data,dict) and set(data)=={'folder','identity','rows'} and isinstance(data['folder'],str)
         and Path(data['folder']).is_absolute() and isinstance(data['rows'],list) and 0<len(data['rows'])<=LIMIT,ERROR)
    seen=set()
    for row in data['rows']:
        need(isinstance(row,dict) and {'name','kind','identity'}<=set(row)<={'name','kind','identity','tag','before','icon','source','previous','baseline','replaces'}
             and _name(row['name']) and row['name'] not in seen and row['kind'] in TYPES
             and row['kind']==_kind(row['name'],row['kind']=='folder'),ERROR)
        seen.add(row['name'])
        for field in ('icon','source','previous'):
            if field in row:need('icon' in row and isinstance(row[field],str) and uninstall.SHA.fullmatch(row[field]),ERROR)
        if 'previous' in row:_backup(folder,row['previous'])
        need(('baseline' in row)==('replaces' in row) and ('baseline' not in row or 'tag' in row),ERROR)
        if 'tag' in row:
            need(isinstance(row['tag'],str) and re.fullmatch(r'[^\x00-\x1F]{1,24}\n[0-7]',row['tag']) and 'before' in row,ERROR)
            before=_decode(row['before'])
            need(len(before or b'')<=1024 and len(_prior(row) or b'')<=1024 and _after(row) not in (before,_prior(row)),ERROR)
            if 'baseline' in row:
                need(isinstance(row['replaces'],str) and re.fullmatch(r'[^\x00-\x1F]{1,24}\n[0-7]',row['replaces']) and
                     _tag_data(_prior(row),row['replaces'])==before,ERROR)
    for identity in [data['identity']]+[r['identity'] for r in data['rows']]:
        need(isinstance(identity,list) and len(identity)==3 and all(type(x) is int for x in identity),ERROR)
    return data


def _restore(data,preview,backup,virtual=None):
    root=_directory(data['folder'])
    need(str(root)==data['folder'],DRIFT)
    failures=0;changed=False
    with _open(root,folder=True,identity=data['identity']) as parent:
        for row in reversed(data['rows']):
            folder=row['kind']=='folder'
            try:
                with _open(row['name'],parent,folder=folder,identity=row['identity']) as fd:
                    key=(str(root),row['name'],tuple(row['identity']))
                    if 'icon' in row:
                        try:
                            if virtual is not None and (key,'icon') in virtual:
                                need(virtual[key,'icon'] in (row['icon'],row.get('previous')),DRIFT)
                            elif 'previous' in row:
                                prior=_backup(backup,row['previous'])
                                raw=_resource(fd,folder)
                                if raw!=prior:
                                    need(raw and _hash(raw)==row['icon'],DRIFT)
                                    if not preview:_swap(fd,folder,raw,prior)
                                    changed=True
                            else:changed=_restore_icon(fd,folder,row['icon'],preview) or changed
                            if virtual is not None:virtual[key,'icon']=row.get('previous')
                        except (OSError,ValueError):failures+=1
                    if 'tag' in row:
                        before=_decode(row['before'])
                        after=_after(row)
                        now=virtual[key,'tag'] if virtual is not None and (key,'tag') in virtual else read(fd,TAGS)
                        if virtual is not None:virtual[key,'tag']=before
                        if now!=before:
                            need(now==after,'标签后来有变化。')
                            if not preview:change(fd,TAGS,after,before)
                            changed=True
            except (OSError,ValueError):failures+=1
    if changed and not preview:_refresh(root)
    need(not failures,'有 '+str(failures)+' 处文件或属性后来被修改、移动或替换，已保留并留存恢复记录。')
    return changed


def undo(receipt,backup):
    if not receipt and not (backup/JOURNAL).exists():return '文件外观未写入。'
    _restore(record(backup,receipt),False,backup)
    return '已还原所选文件的图标和标签。'


def pause(entries,preview):
    import uninstall,engine
    changed=False
    # Previews simulate the reverse order when A and B touched the same file.
    virtual={} if preview else None
    for directory,step in entries:
        data=record(directory/'items',step.get('receipt',{}))
        changed=_restore(data,preview,directory/'items',virtual) or changed
        if not preview:
            txn=uninstall._read_transaction(directory)
            match=next(i for i in txn['steps'] if i['key']=='items')
            need(match==step,'恢复记录已变动。')
            match.update(undone=True,undoNote='已恢复文件外观。')
            if not any(uninstall._active(s) for s in txn['steps']):txn['state']='restored'
            engine.save(directory/'receipt.json',txn)
    return changed
