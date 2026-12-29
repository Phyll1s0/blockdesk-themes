"""Local-only transaction log. Each adapter operates on a single validated role."""
import time, base64, contextlib, datetime, hashlib, json, os, re, secrets, shutil, sys
from pathlib import Path
from archive import FILES,NAMES,dump,need,skin
from adapters import chrome, desktop, finder, lock, terminal
MODULES=dict(desktop=desktop,finder=finder,terminal=terminal,chrome=chrome,lock=lock)
STATE=Path.home()/'Library/Application Support/Blockdesk Workshop/Packs'
HISTORY=STATE/'transactions'
def save(path,data):
    tmp=path.with_name('.'+path.name+'-'+secrets.token_hex(5))
    with tmp.open('xb') as f:
        f.write(dump(data));f.flush();os.fsync(f.fileno())
    os.replace(tmp,path)
def arguments(k,m,root):
    path=root/FILES[k]
    return (path,m['components'][k]) if k in ('chrome','terminal') else (path,)
def selected(m,only):
    need(only and set(only)<=set(m['components']) and len(only)==len(set(only)),'选择中有重复项或包内没有的组件')
    return [k for k in NAMES if k in only]
def fingerprint(m):return hashlib.sha256(dump(m)).hexdigest()
def plan(m,root,keys,thumbs=None):
    rows=[]
    if thumbs:thumbs.mkdir(mode=0o700,parents=True,exist_ok=True)
    for k in keys:
        path=root/FILES[k]
        try:
            if k=='lock' and thumbs and MODULES[k] is lock:
                result=lock.plan(path,thumbs/'lock.png')
            else:result=MODULES[k].plan(*arguments(k,m,root))
        except (OSError,ValueError) as e:result=dict(status='blocked',detail=str(e))
        row=dict(key=k,name=NAMES[k],status=result['status'],detail=result['detail'],size=m['files'][FILES[k]]['bytes'])
        if 'folder' in result:row['folder']=result['folder']
        if k=='chrome':
            row['size']=sum(f['bytes'] for rel,f in m['files'].items() if rel.startswith('chrome/'))
            if thumbs:
                row['gallery']=[]
                for i in range(1,m['components']['chrome'].get('images',1)+1):
                    dest=thumbs/('view%d.png'%i)
                    with dest.open('xb') as f:f.write((path.parent/('%d.png'%i)).read_bytes())
                    row['gallery'].append(str(dest))
        if thumbs and k=='lock' and row['status']!='blocked':
            p=thumbs/'lock.png'
            if p.is_file():row['image']=str(p)
        if thumbs and k!='lock':
            image=None
            if k=='desktop':
                obj=skin(path)
                if obj.get('png'):image=base64.b64decode(obj['png'])
            else:image=path.read_bytes()
            if image:
                p=thumbs/(k+'.png')
                with p.open('xb') as f:f.write(image)
                row['image']=str(p)
                if k=='desktop' and 'nightPng' in obj:
                    night=thumbs/'desktop-night.png'
                    with night.open('xb') as f:f.write(base64.b64decode(obj['nightPng'],validate=True))
                    row['gallery']=[str(p),str(night)]
        rows.append(row)
    return dict(name=m['name'],version=m['version'],id=m['id'],author=m.get('author',''),license=m.get('license',''),digest=fingerprint(m),rows=rows)
@contextlib.contextmanager
def exclusive():
    import fcntl
    need(os.geteuid()!=0,'请以普通账户运行工具，只有锁屏缓存写入会单独申请权限。')
    HISTORY.mkdir(mode=0o700,parents=True,exist_ok=True)
    need(not STATE.is_symlink() and not HISTORY.is_symlink(),'状态目录不能使用链接')
    with (STATE/'.import.lock').open('ab') as f:
        try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:raise ValueError('另一项导入正在运行，请稍后再试。')
        yield
def history():
    items=[]
    if HISTORY.exists():
        for f in sorted(HISTORY.glob('*/receipt.json'),reverse=True):
            if not re.fullmatch(r'\d{8}-\d{6}-[0-9a-f]{10}',f.parent.name):continue
            try:
                r=json.loads(f.read_bytes())
                active=[i['key'] for i in r['steps'] if not i.get('undone') and i.get('changed',True)]
                if active:items.append(dict(sort=r.get('created_ns',f.parent.stat().st_mtime_ns),id=f.parent.name,name=r['name'],keys=active,state=r['state']))
            except (OSError,KeyError,ValueError,TypeError):continue
    items.sort(key=lambda x:x["sort"],reverse=True)
    return items
def reverse(directory,record):
    errors=[];notes=[]
    for step in reversed(record['steps']):
        if step.get('undone') or step.get('changed') is False:continue
        k=step['key']
        try:
            note=MODULES[k].undo(step.get('receipt',{}),directory/k)
            step.update(undone=True,undoNote=note);notes.append(note)
        except Exception as exc:errors.append(NAMES[k]+' · '+str(exc))
        save(directory/'receipt.json',record)
    record['state']='partial' if errors else 'restored'
    save(directory/'receipt.json',record)
    if errors:raise ValueError('部分项目已保留。'+' '.join(errors))
    return notes
def undo(token):
    with exclusive():
        recent=history()
        need(recent and recent[0]['id']==token,'请按从新到旧的顺序撤销仍生效的导入。')
        directory=HISTORY/token
        need(directory.resolve()==directory and not (directory/'receipt.json').is_symlink(),'恢复记录所在位置异常')
        r=json.loads((directory/'receipt.json').read_bytes())
        notes=reverse(directory,r)
        return dict(message=' '.join(notes) or '无需撤销',transaction=token)
def apply(m,root,keys,expected=None):
    if expected:need(expected==fingerprint(m),'预览后主题包已改变，请重新打开。')
    with exclusive():
        rows=plan(m,root,keys)['rows']
        invalid=[x['name']+' · '+x['detail'] for x in rows if x['status'] not in ('ready','same')]
        need(not invalid,' '.join(invalid))
        want=[x['key'] for x in rows if x['status']=='ready']
        if not want:return dict(message='所选组件已就位，没有写入或申请权限。',changed=[],rows=rows)
        if 'lock' in want:need(sys.stdin.isatty(),'需要在本机终端确认锁屏缓存授权。')
        token=datetime.datetime.now().strftime('%Y%m%d-%H%M%S-')+secrets.token_hex(5)
        directory=HISTORY/token;directory.mkdir(mode=0o700)
        record=dict(created_ns=time.time_ns(),state='applying',name=m['name'],pack=m['id'],digest=fingerprint(m),steps=[])
        save(directory/'receipt.json',record)
        try:
            for k in want:
                folder=directory/k;folder.mkdir(mode=0o700)
                step={'key':k};record['steps'].append(step);save(directory/'receipt.json',record)
                r=MODULES[k].apply(*arguments(k,m,root),folder)
                step.update(receipt=r,changed=r.get('changed',True))
                save(directory/'receipt.json',record)
            record['state']='installed'
            save(directory/'receipt.json',record)
        except (Exception,KeyboardInterrupt) as exc:
            try:reverse(directory,record)
            except Exception as err:raise ValueError(f'{exc}。恢复记录 {token}。{err}') from exc
            raise ValueError('导入已停止，已撤销本轮已完成的更改。'+str(exc)) from exc
        changed=[s['key'] for s in record['steps'] if s['changed']]
        folders=[s['receipt']['folder'] for s in record['steps'] if s['key']=='chrome' and 'folder' in s['receipt']]
        return dict(message=' '.join(s['receipt'].get('detail',NAMES[s['key']]+'已应用。') for s in record['steps']),changed=changed,transaction=token,folders=folders)
