"""Suspend effects without consuming import history, moving files or deleting profiles."""
import plistlib
from pathlib import Path
from urllib.parse import unquote, urlparse

import engine
import uninstall
from archive import need
from adapters import apps, desktop, aerial, finder, terminal, saver


def _desktop(preview):
    state = desktop.call('--host-state', '--check-location')
    need(state in ('stopped', 'running'), '有其他版本的桌面在运行，请先在那个版本停止桌面。')
    if not preview:
        # Also check DockSession.restorePending after a crash or an external quit.
        need(desktop.call('--quit-and-restore') == 'stopped' and
             desktop.call('--host-state') == 'stopped', '未能确认桌面和系统 Dock 的状态。')
    support = engine.STATE.parent
    if (support / 'FinderFolders.plist').exists():
        need(plistlib.loads(uninstall._regular_plist(support / 'FinderFolders.plist')) == {},
             '曾单独修改文件夹图标，请在桌面菜单里恢复。')
    walls = support / 'MenuBackdrop'
    if walls.exists():
        uninstall._no_links(walls)
        need(not any(p.is_symlink() or (p/'Restore.plist').exists() for p in walls.iterdir()),
             '有显示器未完成恢复，请在桌面菜单里关闭墙纸同步。')
    return state == 'running'


def _login(preview):
    status = desktop.call('--login-state')
    need(status in ('notRegistered','notFound','enabled','requiresApproval'), '无法读取登录项。')
    if status in ('notRegistered','notFound'):
        return False
    if not preview:
        desktop.call('--login-set','off')
        need(desktop.call('--login-state') in ('notRegistered','notFound'), '请在系统设置检查景匣登录项。')
    return True


def _inventory(preview):
    if (desktop.host_version() or ()) < (0,18,0):
        return False
    mode=desktop.call('--inventory-arrival')
    need(mode in ('off','login','unlock','both'),'无法读取图鉴设置。')
    if mode!='off' and not preview:
        need(desktop.call('--inventory-arrival','off')=='off','请在景匣中关闭图鉴自动展开。')
    return mode!='off'


def _gate(preview):
    status = desktop.call('--gate-state')
    need(status in ('on', 'off'), '无法读取解锁开关。')
    if status == 'on' and not preview:
        need(desktop.call('--gate-off') == 'off' and desktop.call('--gate-state') == 'off',
             '请在自动化与锁屏里关闭解锁开门。')
    return status == 'on'


def _finder(preview):
    live = finder._live()
    if not live['running']:
        return False
    finder._managed(live)
    if not preview:
        need(finder._live() == live, '访达背景刚有变化，请重试。')
        finder._stop(finder.ROOT/finder.BINARY)
        need(not finder._live()['running'], '访达背景还在运行。')
    return True


def terminal_records(entries):
    args=[]
    for directory,step in entries:
        folder=directory/'terminal'
        journal=folder/'terminal'/'Restore.plist'
        uninstall._no_links(journal)
        token=step.get('receipt',{}).get('token')
        need(isinstance(token,str) and len(token)==36 and
             plistlib.loads(uninstall._regular_plist(journal)).get('token')==token,
             '终端恢复记录缺失或已修改，保留原状。')
        args.extend((str(folder),token))
    return args


def _terminal(preview, entries):
    args=terminal_records(entries)
    if not args:
        return False
    result=terminal._run('inspect-pause' if preview else 'pause',*args)
    need(result.get('status')=='ok',result.get('detail') or '请检查终端设置。')
    return result.get('changed') is True


def _wall(preview, entries):
    if any(not step.get('adapter') for _,step in entries):
        raise ValueError('旧版共享航拍需要单独撤销并由系统验证。')
    if not aerial.available() or not (aerial.ROOT/'Store/Index.plist').exists():
        need(not any(s.get('adapter')=='aerial' for _,s in entries),'系统墙纸版本或目录已变化，保留原状。')
        return False
    index=aerial.ROOT/'Store/Index.plist'
    data=aerial._index(aerial._read(index))
    if not any(aerial._picked(data[s]) for s in aerial.SCOPES):
        return False
    manifest,_=aerial._paths()
    owned={r['id'] for r in aerial._ours(aerial._catalog(aerial._read(manifest)))}
    selected={aerial._picked(data[s]) for s in aerial.SCOPES}
    if not owned.intersection(selected):
        return False
    need(len(selected)==1, '墙纸的显示器选择不同，请在系统设置检查。')
    aerial.restore_original(engine.HISTORY, preview=preview)
    return True


def _module(group):
    if aerial._slot(group)!='Desktop':
        return None
    choices=group.get('Idle',{}).get('Content',{}).get('Choices',[])
    if len(choices)!=1 or choices[0].get('Provider')!='com.apple.wallpaper.choice.screen-saver':
        return None
    value=plistlib.loads(choices[0]['Configuration'])['module']['relative']
    url=urlparse(value)
    if url.scheme!='file' or url.netloc or url.query or url.fragment:
        return None
    path=Path(unquote(url.path))
    return path if path.parent==saver.OUT and path.suffix=='.saver' else None


def _saver(preview,entries):
    # Only if a verified, registered ScenePack saver was chosen explicitly.
    # Other screen savers, independent wallpapers, timers and auth are untouched.
    index=aerial.ROOT/'Store/Index.plist'
    if not aerial.available() or not index.exists():
        return False
    raw=aerial._read(index)
    data=aerial._index(raw)
    module=_module(data[aerial.SCOPES[0]])
    if module is None:
        return False
    managed=False
    for _,step in entries:
        if step.get('adapter')!='saver':
            continue
        key=step['receipt']['asset']
        if module==saver._target(key):
            need(saver._snapshot(module)==step['receipt']['files'],'独立屏保有变化，已保留。')
            managed=True
            break
    if not managed:
        # The two early standalone demos predate transactions. Identify the
        # signed bundles by their own id, never by a shared display name.
        info=module/'Contents/Info.plist'
        if not info.is_file() or info.resolve()!=info:
            return False
        identifier=plistlib.loads(uninstall._regular_plist(info)).get('CFBundleIdentifier','')
        if identifier not in ('studio.scenepack.fontaine.sky','studio.scenepack.fontaine.title'):
            return False
        saver._verify(module)
    for scope in aerial.SCOPES:
        group=data[scope]=data[scope].copy()
        need(_module(group)==module and 'Linked' not in group, '屏保设置已变化，请在系统设置选择「自动」。')
        group['Linked']=group.pop('Desktop')
        group.pop('Idle')
        group['Type']='linked'
    if not preview:
        target=aerial._plist(data)
        aerial._replace(index,raw,target)
        aerial._reload()
        aerial._verify_choice(index,target)
    return True


def _journals(exclude=None):
    entries=[]
    if engine.HISTORY.exists():
        for directory in engine.HISTORY.iterdir():
            if directory==exclude or not uninstall.TOKEN.fullmatch(directory.name):
                continue
            data=uninstall._read_transaction(directory)
            steps=[s for s in data['steps'] if s.get('changed',True) and not s.get('undone')]
            if steps:
                need(data['state']=='installed','有未完成的导入，请先检查导入记录。')
                entries.append((data.get('created_ns',0),directory,steps))
    return [(folder,step) for _,folder,steps in sorted(entries,reverse=True) for step in steps]


def suspend(*,preview=False,limit=None,keep_apps=()):
    """Requires the import lock for writes. Continue after a per-component conflict."""
    checks=[]
    try:
        journals=_journals()
        issue=None
    except Exception as exc:
        journals=[]
        issue=str(exc)
    def related(key):
        need(issue is None,issue)
        return [(directory,s) for directory,s in journals if s['key']==key]
    def check(key,name,fn):
        if limit is not None and key not in limit:
            return
        try:
            changed=fn(preview)
            checks.append(dict(key=key,name=name,state=('pending' if preview else 'changed') if changed else 'clear'))
        except Exception as exc:
            checks.append(dict(key=key,name=name,state='attention',detail=str(exc)[:240] or '请重新检查。'))
    check('login','登录自启动',_login)
    check('gate','解锁开门',_gate)
    check('inventory','自动展开应用图鉴',_inventory)
    if limit is not None and 'entry' in limit:
        check('entry','解锁动画',engine.entry.pause)
    check('desktop','桌面与 Dock',_desktop)
    check('finder','访达背景',_finder)
    if any(s['key']=='items' for _,s in journals):
        check('items','文件图标与标签',lambda p:engine.items.pause(related('items'),p))
    check('terminal','终端配置',lambda p:_terminal(p,related('terminal')))
    check('apps','应用配色',lambda p:apps.pause(related('apps'),p,keep_apps))
    check('lock','系统墙纸',lambda p:_wall(p,related('lock')))
    check('saver','独立屏保',lambda p:_saver(p,related('lock')))
    chrome=any(s['key']=='chrome' for _,s in journals)
    issues=[c['name']+' · '+c['detail'] for c in checks if c['state']=='attention']
    changed=[c['name'] for c in checks if c['state'] in ('pending','changed')]
    summary=(('将关闭或还原' if preview else '已关闭或还原')+'、'.join(changed)+'。') if changed else '未改动其他设置。'
    if not (issues or changed):
        summary='Mac 已在使用原生外观。'
    if issues:
        summary+=' '.join(issues)
    if chrome and limit is None:
        summary+=' 如已在 Chrome 启用，请在浏览器内停用扩展并恢复主题。'
    return dict(checks=checks,complete=not issues,dryRun=preview,chrome=chrome,
                message=summary,problems=issues)


def off(preview=False,*,workspace=False):
    uninstall._safe_state()
    limit={'desktop','finder','terminal','apps'} if workspace else None
    if preview:
        report=suspend(preview=True,limit=limit)
    else:
        with engine.exclusive():
            report=suspend(limit=limit)
    if workspace:
        report.update(workspace=True,chrome=False)
        if not report['problems'] and all(c['state']=='clear' for c in report['checks']):
            report['message']='工作区外观已暂停。'
        report['message']+='保留锁屏、屏保、登录项和开门设置。重新启用桌面后，开门动画才会播放。'
    return report
