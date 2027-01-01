"""Local-only transaction log. Each adapter operates on a single validated role."""
import time, base64, contextlib, datetime, hashlib, json, os, re, secrets, shutil, sys
from pathlib import Path
import worldpack
from archive import VIDEO_KEYS,member,FILES,FINDER_DARK,NAMES,dump,need,skin
from adapters import items,bars,entry,aerial, apps, appfiles, chrome, desktop, finder, lock, saver, terminal
MODULES=dict(items=items,bars=bars,entry=entry,apps=apps,desktop=desktop,finder=finder,terminal=terminal,chrome=chrome,
             lock=saver if saver.available() else lock)
STATE=Path.home()/'Library/Application Support/Blockdesk Workshop/Packs'
HISTORY=STATE/'transactions'
def save(path,data):
    tmp=path.with_name('.'+path.name+'-'+secrets.token_hex(5))
    with tmp.open('xb') as f:
        f.write(dump(data));f.flush();os.fsync(f.fileno())
    os.replace(tmp,path)
def arguments(k,m,root):
    path=root/member(m['components'],k)
    if k=='desktop' and worldpack.WORLD in m:
        recipe=root/worldpack.RECIPE
        if not recipe.exists():worldpack.stage(m,root)
        return (path,recipe)
    return (path,m['components'][k]) if k in ('chrome','terminal','entry') else (path,)
def selected(m,only):
    need(only and set(only)<=set(m['components']) and len(only)==len(set(only)),'选择中有重复项或包内没有的组件')
    return [k for k in NAMES if k in only]
def fingerprint(m):return hashlib.sha256(dump(m)).hexdigest()

# Only the local user can choose this scope. A portable preset cannot
# change login items, grant permissions, or specify application targets.
WORKSPACE=frozenset(('desktop','bars','finder','terminal','apps'))
# This is a local, reviewed selection, never read from a portable manifest.
PACK_SCOPE=WORKSPACE | {'lock','entry'}

def pack_selection(keys,native):
    return 'desktop' in keys and set(keys)<=PACK_SCOPE and native==('lock' in keys)

RESTORABLE=frozenset(('finder','terminal','apps'))

def workspace_options(m):
    available=set(m['components']) & WORKSPACE
    need('desktop' in available,'这套主题没有桌面，请单独选择组件。')
    targets,look=apps.managed() if 'apps' in available else ([],None)
    if not targets:available.discard('apps')
    setup=worldpack.public(m).get('setup')
    return dict(recommended=bool(setup),start=setup['start'] if setup else None,
                selected=selected(m,list(available)),targets=targets,look=look)

def workspace_scope(keys,targets=(),*,preview):
    import lifecycle
    # Clear only matching managed files. The system wallpaper, gate, saver,
    # login and individually selected files are out of scope.
    omitted=(RESTORABLE-set(keys))|{'apps'}
    return lifecycle.suspend(limit=omitted,preview=preview,keep_apps=targets or ())

def workspace_preset(m):
    """List actual pending restores for the import sheet, without writing."""
    preset=workspace_options(m)
    report=workspace_scope(preset['selected'],preset['targets'],preview=True)
    need(report['complete'],' '.join(report['problems']))
    preset['restoring']=[c['key'] for c in report['checks'] if c['state']=='pending']
    return preset

def workspace_plan(m,root,keys,targets,look):
    need('desktop' in keys and set(keys)<=WORKSPACE,'请选择桌面和支持联动的外观。')
    result=plan(m,root,keys,targets=targets or None,look=look,workspace=True)
    restore=workspace_scope(keys,targets,preview=True)
    if not restore['problems'] and all(c['state']=='clear' for c in restore['checks']):
        restore['message']='没有要收起的旧效果。'
    restore['chrome']=False
    result.update(workspace=True,replace=False,selected=keys,targets=targets or [],look=look,restore=restore)
    return result

def plan(m,root,keys,thumbs=None,*,scope=None,native=False,targets=None,look="dark",workspace=False):
    rows=[]
    if thumbs:thumbs.mkdir(mode=0o700,parents=True,exist_ok=True)
    for k in keys:
        path=root/member(m['components'],k)
        try:
            if os.name=='nt':
                import windows_preview
                result=windows_preview.row(k,path,m['components'][k],thumbs,targets,look)
            elif k=='apps':
                result=apps.plan(path,targets,look)
            elif k=='items':
                result=items.plan(path,scope)
            elif k=='bars':
                result=bars.plan(path,desktop_file=root/FILES['desktop'] if 'desktop' in keys else None,workspace=workspace)
            elif k=='entry':
                result=entry.plan(path,m['components'][k],thumbs/'entry.png' if thumbs else None)
            elif k=='lock' and m['components'][k]:
                result=aerial.source_plan(path,thumbs/'lock.png' if thumbs else None,native)
            elif k=='lock' and native:
                result=aerial.plan(path,thumbs/'lock.png' if thumbs else None)
            elif k=='lock' and thumbs and MODULES[k] in (lock,saver):
                result=MODULES[k].plan(path,thumbs/'lock.png')
            else:result=MODULES[k].plan(*arguments(k,m,root))
        except (OSError,ValueError) as e:result=dict(status='blocked',detail=str(e))
        row=dict(key=k,name=NAMES[k],status=result['status'],detail=result['detail'],size=m['files'][member(m['components'],k)]['bytes'])
        if k=='apps':
            row.update({k:result[k] for k in ('colors','targets','codes','contrast','paths') if k in result})
        if k=='items':
            row['size']+=sum(v['bytes'] for rel,v in m['files'].items() if rel.startswith('finder/icon-'))
            try:row.update(items.preview(path,thumbs))
            except (ValueError,OSError) as e:row.update(status='blocked',detail=str(e))
        if k=='bars':
            row.update(bars.preview(path,thumbs))
            row.update({key:result[key] for key in ('activeDesktop','barTarget') if key in result})
            row['size']+=sum(v['bytes'] for rel,v in m['files'].items() if rel.startswith('desktop/bar-'))
            if not workspace and row['barSlots'] and row['status']=='ready':
                row['detail']='这套主题自带 '+str(len(row['barSlots']))+' 张上下栏图案。只应用包内提供的图层，其他图案保留。'
        if k=='entry':
            row.update({name:result[name] for name in ('needsDesktop','onLogin','needsLogin') if name in result})
        if k=='lock' and native and os.name!='nt':
            row.update(nativeLock=True,name='锁屏动画')
        elif k=='lock' and MODULES[k] is saver:
            row.update(userSaver=True,name='动态屏保')
        if 'folder' in result:row['folder']=result['folder']
        if k=='desktop' and result.get('start'):row['start']=True
        if k=='finder' and m['components'][k].get('dark'):
            row['size']+=m['files'][FINDER_DARK]['bytes']
        if k=='chrome':
            row['size']=sum(f['bytes'] for rel,f in m['files'].items() if rel.startswith('chrome/'))
            if thumbs:
                row['gallery']=[]
                for i in range(1,m['components']['chrome'].get('images',1)+1):
                    dest=thumbs/('view%d.png'%i)
                    with dest.open('xb') as f:f.write((path.parent/('%d.png'%i)).read_bytes())
                    row['gallery'].append(str(dest))
        if thumbs and k in VIDEO_KEYS:
            p=thumbs/(k+'.png')
            if not p.is_file():
                try:
                    import videos
                    videos.validate(path,k,m['components'][k],p)
                except (ValueError,OSError):pass
            if p.is_file() and not p.is_symlink():row['image']=str(p)
        if thumbs and k not in (*VIDEO_KEYS,'apps','items','bars'):
            image=None
            if k=='desktop':
                obj=skin(path)
                scene=thumbs/'verified.blockskin'
                with scene.open('xb') as f:f.write(path.read_bytes())
                row['designFile']=str(scene)
                if obj.get('png'):image=base64.b64decode(obj['png'])
            else:image=path.read_bytes()
            if image:
                p=thumbs/(k+'.png')
                with p.open('xb') as f:f.write(image)
                row['image']=str(p)
                if k=='finder' and m['components'][k].get('dark'):
                    night=thumbs/'finder-dark.png'
                    with night.open('xb') as f:f.write((root/FINDER_DARK).read_bytes())
                    row['gallery']=[str(p),str(night)]
                if k=='desktop' and 'nightPng' in obj:
                    night=thumbs/'desktop-night.png'
                    with night.open('xb') as f:f.write(base64.b64decode(obj['nightPng'],validate=True))
                    row['gallery']=[str(p),str(night)]
        if thumbs and k=='desktop' and worldpack.WORLD in m:
            world=m[worldpack.WORLD]
            v4=worldpack.v4
            gallery=[]
            for phase in v4.PHASES:
                scene=v4.resolve_component(world,'desktop',phase) or {}
                ref=scene.get('assets',{}).get('background')
                if ref:
                    dest=thumbs/('scene-'+phase+'.png')
                    with (root/worldpack.OUTER/ref).open('rb') as src,dest.open('xb') as out:
                        shutil.copyfileobj(src,out,1024*1024)
                    gallery.append(str(dest))
                else:
                    duo=row.get('gallery') or []
                    gallery.append(duo[1] if len(duo)==2 and phase in ('dusk','night') else row.get('image'))
            if all(gallery) and len(set(gallery))>1:
                row.update(gallery=gallery,phaseIndex=v4.PHASES.index(v4.phase_at(world,time.strftime('%H:%M'))))
        rows.append(row)
    info=worldpack.public(m)
    plan=dict(format=info.get('format','scene.pack/1'),name=info['name'],version=info['version'],id=info['id'],author=info.get('author',''),license=info.get('license',''),digest=fingerprint(m),rows=rows)
    if workspace and 'bars' not in keys and any('bars' in r['keys'] for r in history()):
        # Two editions can share a desktop ID. A package without bars must
        # not inherit previously imported artwork for that same desktop.
        cleanup=bars.plan(None,desktop_file=root/FILES['desktop'],workspace=True)
        if cleanup['status']=='ready':plan['clearBars']=cleanup['barTarget']
    if worldpack.WORLD in m:
        plan['roles']=worldpack.support(m)
        if thumbs and 'desktop' in keys:
            src=root/worldpack.RECIPE
            if not src.exists():worldpack.stage(m,root)
            with src.open('rb') as f,(thumbs/worldpack.RECIPE).open('xb') as out:shutil.copyfileobj(f,out)
    return plan
@contextlib.contextmanager
def exclusive():
    need(os.name!='nt','Windows 请使用景匣桌面版管理主题。Mac 版的导入记录不可用。')
    import fcntl
    need(os.geteuid()!=0,'请以普通账户运行工具，只有锁屏缓存写入会单独申请权限。')
    HISTORY.mkdir(mode=0o700,parents=True,exist_ok=True)
    need(not STATE.is_symlink() and not HISTORY.is_symlink(),'状态目录不能使用链接')
    with (STATE/'.import.lock').open('ab') as f:
        try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:raise ValueError('另一项导入正在运行，请稍后再试。')
        # A full uninstall can retire the lock while another caller opens it.
        # Never proceed on an orphaned inode after acquiring its flock.
        need(os.path.samestat(os.fstat(f.fileno()),(STATE/'.import.lock').lstat()),'导入记录发生变化，请重试。')
        yield
def history():
    items=[]
    if HISTORY.exists():
        for f in sorted(HISTORY.glob('*/receipt.json'),reverse=True):
            if not re.fullmatch(r'\d{8}-\d{6}-[0-9a-f]{10}',f.parent.name):continue
            try:
                r=json.loads(f.read_bytes())
                steps=[i for i in r['steps'] if not i.get('undone') and i.get('changed',True)]
                if not steps:continue
                item=dict(sort=r.get('created_ns',f.parent.stat().st_mtime_ns),id=f.parent.name,
                          name=r['name'],keys=[i['key'] for i in steps],state=r['state'],
                          admin=any(i['key']=='lock' and i.get('adapter') not in ('saver','aerial') for i in steps))
                for step in steps:
                    if step['key']=='lock' and step.get('adapter')=='aerial':
                        item['nativeLock']=True
                    if step['key']=='lock' and step.get('adapter')=='saver':
                        key=(step.get('receipt') or {}).get('asset')
                        if isinstance(key,str) and re.fullmatch('[a-f0-9]{64}',key):item['saverKey']=key
                    if step['key']=='chrome':
                        key=(step.get('receipt') or {}).get('key')
                        if isinstance(key,str) and re.fullmatch('[a-f0-9]{20}',key):item['chromeKey']=key
                items.append(item)
            except (OSError,KeyError,ValueError,TypeError):continue
    items.sort(key=lambda x:x["sort"],reverse=True)
    return items
def undo_conflict(note):
    return str(note).startswith(('已跳过访达','保留已编辑'))
def reverse(directory,record,*,blocked=None,check=None,retiring_desktop=False):
    errors=[];notes=[]
    for step in reversed(record['steps']):
        if step.get('undone') or step.get('changed') is False:continue
        k=step['key']
        if blocked is not None and k in blocked:
            errors.append(NAMES[k]+' · 保留较早的恢复记录。')
            continue
        try:
            if check:check(step,directory/k)
            # A system upgrade must not change how an existing install is undone.
            adapter=MODULES[k]
            if k=='lock':
                if step.get('adapter')=='aerial':adapter=aerial
                elif step.get('adapter')=='saver':adapter=saver
                elif adapter is saver:adapter=lock
            extra={'retiring':True} if retiring_desktop and adapter is desktop else {}
            note=adapter.undo(step.get('receipt',{}),directory/k,**extra)
            # Keep journals (including the Terminal background) for a user-edited
            # item. Do not replay an older undo over a newer conflict.
            if blocked is not None and undo_conflict(note):
                raise ValueError(note)
            step.update(undone=True,undoNote=note);notes.append(note)
        except Exception as exc:
            if blocked is not None:blocked.add(k)
            errors.append(NAMES[k]+' · '+str(exc))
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
        restored=[key for step in r['steps'] if step['key']=='apps'
                  for key in step.get('receipt',{}).get('changes',{})]
        return dict(message=' '.join(notes) or '无需撤销',transaction=token,restoredTargets=restored)
def apply(m,root,keys,expected=None,*,scope=None,expected_desktop=None,native=False,remember=None,replace=False,snapshot=None,targets=None,look="dark",quick=False,workspace=False,follow=False,allow_restore=True,as_pack=False):
    if as_pack:
        need(expected and remember and not (replace or quick or workspace or follow or scope)
             and pack_selection(keys,native),'随包启用只接受预览中已核对的桌面、外观和当前账户的锁屏或进入片段。')
    if workspace:
        need(not (native or replace or quick or scope) and 'desktop' in keys and set(keys)<=WORKSPACE,
             '联动换装只支持桌面、上下栏、访达、终端和应用配色。')
    if quick:
        need(expected and remember and not replace and 'desktop' in keys and set(keys)<={'desktop','bars'},
             '图鉴只能切换已预览的景匣桌面和主题栏。')
    worldpack.can_apply(m,keys)
    if expected:need(expected==fingerprint(m),'预览后主题包已改变，请重新打开。')
    need(not scope or 'items' in keys,'请同时选择文件外观。')
    if 'apps' in keys:
        targets=appfiles.validate_targets(targets,look)
    else:
        need(not targets,'请同时选择 apps 和要适配的应用。')
    if remember or replace or workspace or targets or set(keys)&{'entry','items','bars'}:
        import library,uninstall
        uninstall._safe_state()
        keys=selected(m,keys)
    need(not replace or 'desktop' in keys,'切换整套主题需要选择桌面。')
    with exclusive():
        if snapshot is not None:
            need(library.card(fingerprint(m))==snapshot,'主题选择有变化，请刷新主题库。')
        if follow:
            options=workspace_options(m)
            need(workspace and keys==options['selected'] and (targets or [])==options['targets']
                 and look==(options['look'] or 'dark'),'本机接入的应用发生了变化，请重新预览。')
        preview=plan(m,root,keys,scope=scope,native=native,targets=targets,look=look,workspace=workspace)
        rows=preview['rows']
        invalid=[x['name']+' · '+x['detail'] for x in rows if x['status'] not in ('ready','same')]
        need(not invalid,' '.join(invalid))
        bar_target=next((r.get('barTarget') for r in rows if r['key']=='bars'),None)
        if expected_desktop is not None:
            need(bar_target and bar_target==expected_desktop,'桌面在预览后发生变化，未应用图案。请重新预览。')
        want=[x['key'] for x in rows if x['status']=='ready']
        if preview.get('clearBars'):
            bar_target=preview['clearBars']
            want.insert(1 if 'desktop' in want else 0,'bars')
        if 'lock' in want and not native and MODULES['lock'] is not saver:
            need(sys.stdin.isatty(),'需要在本机终端确认锁屏缓存授权。')
        if workspace:
            preflight=workspace_scope(keys,targets,preview=True)
            need(preflight['complete'],'暂停切换，原外观未动。'+' '.join(preflight['problems']))
            need(allow_restore or all(c['state']=='clear' for c in preflight['checks']),
                 '需收起的旧效果有变化。请重新预览后确认。')
        if remember:key=library.keep(remember,m,root)
        clips=[(worldpack.public(m)['name'],root/member(m['components'],'lock'))] if native and 'lock' in want else None
        result=(_transaction(m,root,want,clips,scope=scope,bar_target=bar_target,targets=targets,look=look,
                             workspace=workspace,clear_bars=bool(preview.get('clearBars'))) if want else
                dict(message='所选组件已就位，没有写入或申请权限。',changed=[],rows=rows))
        # Never stop the previous theme before the new, complete selection
        # passes preflight and its adapters have committed successfully.
        issues=[]
        if workspace:
            result['workspace']=True
            if any(c['state']=='pending' for c in preflight['checks']):
                report=workspace_scope(keys,targets,preview=False)
                issues.extend(report['problems'])
                result['cleared']=[c['name'] for c in report['checks'] if c['state']=='changed']
        if replace:
            import lifecycle
            omitted={'finder','terminal','lock'}-set(keys)
            if 'entry' not in keys and os.path.lexists(entry._path()):omitted.add('entry')
            if any('apps' in r['keys'] for r in history()):
                omitted.add('apps')
            if omitted:
                report=lifecycle.suspend(limit=omitted,**({'keep_apps':targets} if targets else {}))
                issues.extend(report['problems'])
                result['cleared']=[c['name'] for c in report['checks'] if c['state']=='changed']
        if remember:
            try:
                # A file list never becomes a standing authorization.
                if not issues and set(keys)-{'items'} and not (quick and library.card(key)['selected']):
                    library.remember(key,[k for k in keys if k!='items'],replace,native,targets,look,workspace=workspace,as_pack=as_pack)
                result['saved']=key
            except Exception as e:
                issues.append('选择未记住，请重新预览。'+str(e))
        if 'chrome' in keys:
            folder=next((r.get('folder') for r in rows if r['key']=='chrome'),None)
            folders=result.get('folders') or ([folder] if folder else [])
            if folders and re.fullmatch('[a-f0-9]{20}',Path(folders[0]).name):
                result.update(chromeKey=Path(folders[0]).name,name=worldpack.public(m)['name'])
        if targets:
            result['targets']=targets
        if as_pack:
            result.update(asPack=True,worldID=worldpack.identity(m))
        if replace or remember or workspace:
            result['complete']=not issues
            result['problems']=issues
            result['message']='已应用「'+worldpack.public(m)['name']+'」的'+'、'.join(r['name'] for r in rows)+'。'
            if result.get('cleared'):
                result['message']+='已还原'+'、'.join(result['cleared'])+'。'
            if workspace:
                result['message']+='锁屏、屏保、登录项和个人视频保持原样。'
                if 'desktop' in keys:
                    events=worldpack.public(m).get('interface',{}).get('entry',{}).get('events',[])
                    when='和'.join(label for name,label in [('switch','切入主题时'),('unlock','解锁后')] if name in events)
                    if when:
                        result['message']+='本主题在'+when+'使用电视开机效果。'
            transition=next((r for r in rows if r['key']=='entry'),{})
            if transition.get('needsDesktop') and 'desktop' not in keys:
                result['message']+='解锁动画将在景匣桌面运行时播放。'
            if transition.get('needsLogin'):
                result['message']+='登录后播放还需在「自动化与锁屏」打开登录自启动。'
            if 'chrome' in keys:
                result['message']+='Chrome 需在浏览器中启用。'
            if targets:
                if workspace:
                    direct=[appfiles.CATALOG[t][0] for t in targets if t in appfiles.EDITORS]
                    if direct:result['message']+='已同步'+'、'.join(direct)+'的编辑器配色。'
                if 'codex' in targets:result['message']+='已生成 Codex 日夜配色，需在景匣连接或手动导入。'
                if 'google' in targets:result['message']+='Google 搜索首次使用需在 Chrome 加载同步扩展。'
                if set(targets)-set(appfiles.EDITORS)-{'codex','google','focus'}:
                    result['message']+='其余配色请按应用提示选择。'
            if issues:
                result['message']+=' '.join(issues)
        return result

def add_wallpapers(clips,picked=0):
    need(1<=len(clips)<=3 and 0<=picked<len(clips),'请选择一至三段视频。')
    # Local clips are not packs. They share the normal history and undo path.
    with exclusive():
        info=dict(name=aerial._label(clips[picked][0]),id='local-wallpaper')
        return _transaction(info,None,['lock'],clips,picked)

def select_wallpaper(identifier):
    """An existing gallery can be activated again after the user changed wallpaper."""
    with exclusive():
        source=aerial.movie(identifier)
        current=aerial.status()
        if current['active'] is None:
            title=next(item['name'] for item in current['items'] if item['id']==identifier)
            # A new baseline is needed even if the video is already on disk.
            _transaction(dict(name=title,id='local-wallpaper'),None,['lock'],[(title,source)])
        else:
            aerial._switch(identifier)
        return aerial.status()

def _transaction(m,root,want,clips,picked=0,*,scope=None,bar_target=None,targets=None,look="dark",workspace=False,clear_bars=False):
    token=datetime.datetime.now().strftime('%Y%m%d-%H%M%S-')+secrets.token_hex(5)
    directory=HISTORY/token;directory.mkdir(mode=0o700)
    record=dict(created_ns=time.time_ns(),state='applying',name=worldpack.public(m)['name'],pack=worldpack.public(m)['id'],digest=fingerprint(m),steps=[])
    save(directory/'receipt.json',record)
    try:
        for k in want:
            folder=directory/k;folder.mkdir(mode=0o700)
            step={'key':k}
            if k=='lock' and clips:step['adapter']='aerial'
            elif k=='lock' and MODULES[k] is saver:step['adapter']='saver'
            record['steps'].append(step);save(directory/'receipt.json',record)
            if k=='apps':
                r=apps.apply(root/FILES[k],targets,look,folder)
            elif k=='items':
                r=items.apply(root/FILES[k],scope,folder)
            elif k=='desktop' and worldpack.WORLD in m:
                r=MODULES[k].apply(root/FILES[k],folder,world=root/worldpack.RECIPE)
            elif k=='bars':
                r=bars.apply(None if clear_bars else root/FILES[k],folder,target=bar_target,workspace=workspace)
            elif k=='lock' and clips:
                r=aerial.apply(clips,folder,picked)
            else:r=MODULES[k].apply(*arguments(k,m,root),folder)
            step.update(receipt=r,changed=r.get('changed',True))
            if k=='terminal' and MODULES[k] is terminal and step['changed']:
                step['artwork']=m['files'][FILES[k]]['sha256']
            save(directory/'receipt.json',record)
        record['state']='installed'
        save(directory/'receipt.json',record)
    except (Exception,KeyboardInterrupt) as exc:
        try:reverse(directory,record)
        except Exception as err:raise ValueError(f'{exc}。恢复记录 {token}。{err}') from exc
        raise ValueError('导入已停止，已撤销本轮已完成的更改。'+str(exc)) from exc
    changed=[s['key'] for s in record['steps'] if s['changed']]
    folders=[s['receipt']['folder'] for s in record['steps'] if s['key']=='chrome' and 'folder' in s['receipt']]
    result=dict(message=' '.join(s['receipt'].get('detail',NAMES[s['key']]+'已应用。') for s in record['steps']),changed=changed,transaction=token,folders=folders)
    if clips:
        result['selected']=next(s['receipt']['selected'] for s in record['steps'] if s.get('adapter')=='aerial')
    return result
