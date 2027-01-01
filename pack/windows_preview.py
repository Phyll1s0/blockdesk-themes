"""Read-only component plans for the Windows desktop host and authoring CLI."""
from adapters import appfiles, apps
import videos

NOTES={
    'desktop':('ready','可在景匣 Windows 版中打开场景，系统壁纸需单独确认。'),
    'bars':('ready','在景匣上沿和底部快捷栏显示，保留 Windows 任务栏。'),
    'items':('ready','景匣文件柜内的文件图标和标签，原件保持不变。'),
    'finder':('ready','应用到景匣文件柜的深浅色背景。'),
    'terminal':('manual','请在景匣的应用配色中接入 Windows Terminal。'),
    'chrome':('manual','可在景匣中导出浏览器主题，首次需手动加载。'),
    'lock':('manual','可在景匣前台空闲时循环播放。系统锁屏保持不变。'),
    'entry':('manual','可在 Windows 解锁后播放一次，登录后播放需单独启用。')
}

def targets():
    # Never advertise a macOS path or a prior installation on the Windows host.
    return [dict(key=key,name=row[0],role=row[2],mode=row[3],hint=row[4],paths=[])
            for key,row in appfiles.CATALOG.items()]

def row(key,path,options,thumbs,selection,look):
    if key=='apps':
        if selection:appfiles.validate_targets(selection,look)
        result=apps.plan(path,None,look)
        result.update(targets=targets(),paths=[],detail='预览日夜配色，在景匣中单独选择要接入的应用。')
        return result
    status,detail=NOTES[key]
    if key in ('lock','entry'):
        if videos.inspection_available():
            from windows_video import tool
            poster=thumbs/(key+'.png') if thumbs and tool('ffmpeg') else None
            detail+=videos.validate(path,key,options,poster)
        else:detail+='未安装 ffprobe，尚未核对媒体参数。'
    return dict(status=status,detail=detail)
