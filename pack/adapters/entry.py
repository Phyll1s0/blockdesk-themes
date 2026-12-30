"""Explicit opt-in to a single post-authentication clip. Never register a login item here."""
import os
from pathlib import Path

from archive import digest, need
from . import desktop, lock
import videos

JOURNAL='selection.json'
ACTIVE='Entry.json'
CHANGED='解锁片段或它的导入记录已变动，已保留现状。'


def _path():
    import engine
    return engine.STATE/ACTIVE


def _file(info):
    import engine, uninstall
    need(isinstance(info,dict) and set(info)=={'record','sha256','events','container'}
         and isinstance(info['record'],str) and uninstall.TOKEN.fullmatch(info['record'])
         and isinstance(info['sha256'],str) and uninstall.SHA.fullmatch(info['sha256'])
         and info['events'] in (['unlock'],['unlock','login']) and info['container'] in ('mov','mp4'),CHANGED)
    return engine.HISTORY/info['record']/'entry'/('clip.'+info['container'])


def _verify(info):
    import uninstall
    file=_file(info)
    uninstall._no_links(file)
    meta=uninstall._regular(file)
    need(meta.st_uid==os.getuid() and not meta.st_mode & 0o022
         and 16<=meta.st_size<=128*1024*1024 and digest(file)==info['sha256'],CHANGED)


def current():
    import uninstall
    uninstall._safe_state()
    if not os.path.lexists(_path()):return None
    info=uninstall._read(_path())
    _verify(info)
    return info


def _enabled():
    need((desktop.host_version() or ()) >= (0,17,0),'请安装景匣 1.7 或更新版本，再应用解锁动画。')
    state=desktop.call('--gate-state')
    need(state in ('off','on'),'未能确认解锁动画开关。')
    return state=='on'


def _set(on):
    expected='on' if on else 'off'
    need(desktop.call('--gate-'+expected)==expected and _enabled()==on,'未能更新解锁动画开关。')


def plan(path,options,poster=None):
    detail=videos.validate(path,'entry',options,poster)
    before=current()
    enabled=_enabled()
    same=enabled and before and before['events']==options['events'] and before['sha256']==digest(path)
    host=desktop.call('--host-state','--check-location')
    need(host in ('stopped','running'),'请先停止旧版景匣桌面，再试一次。')
    login='login' in options['events']
    registered=login and desktop.call('--login-state')=='enabled'
    hint='验证通过后播放一次，随景匣桌面运行。'
    if login:hint+=('登录后也播放。' if registered else '登录后也想看这段，请开启「登录后自动启动」。')
    return dict(status='same' if same else 'ready',detail=hint+detail,
                needsDesktop=host!='running',needsLogin=login and not registered,onLogin=login)


def apply(path,options,folder):
    import engine
    row=plan(path,options)
    if row['status']=='same':return dict(changed=False,detail='解锁动画已就位。')
    before=current()
    was_enabled=_enabled()
    after=dict(record=folder.parent.name,sha256=digest(path),**options)
    dest=_file(after)
    need(dest.parent==folder,CHANGED)
    receipt=dict(before=before,after=after,enabled=was_enabled,detail='已启用解锁动画。')
    engine.save(folder/JOURNAL,receipt)
    lock._copy(path,dest,after['sha256'])
    _verify(after)
    need(before==current() and was_enabled==_enabled(),CHANGED)
    engine.save(_path(),after)
    if not was_enabled:_set(True)
    return receipt


def record(folder,receipt):
    import uninstall
    data=uninstall._read(folder/JOURNAL)
    need(isinstance(data,dict) and set(data)=={'before','after','enabled','detail'}
         and type(data['enabled']) is bool and (not receipt or receipt==data)
         and _file(data['after']).parent==folder,CHANGED)
    if data['before'] is not None:
        need(_file(data['before']).parent!=folder,CHANGED)
    return data


def undo(receipt,folder):
    import engine
    if receipt.get('changed') is False:return '解锁动画未变。'
    if not receipt and not os.path.lexists(folder/JOURNAL):return '解锁动画尚未写入。'
    data=record(folder,receipt)
    now=current()
    if now==data['before']:return '解锁动画已在原状态。'
    need(now==data['after'],CHANGED)
    if data['before'] is not None:_verify(data['before'])
    # Respect a later manual pause. Never turn playback back on during undo.
    if not data['enabled'] and _enabled():_set(False)
    need(current()==now,CHANGED)
    if data['before'] is None:_path().unlink()
    else:engine.save(_path(),data['before'])
    return '已恢复先前的解锁动画。'


def pause(preview):
    if current() is None or not _enabled():return False
    if not preview:_set(False)
    return True
