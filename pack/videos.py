"""Portable, silent media. No credentials, device permissions or local URIs in a manifest."""
from pathlib import Path
import os
import subprocess
import sys
from archive import FILES, LIMITS, VIDEO_KEYS, member, need, parse


def inspection_available():
    if sys.platform == 'win32':
        from windows_video import tool
        return bool(tool('ffprobe'))
    return sys.platform == 'darwin'


def probe(path, *args):
    path = Path(path).absolute()
    if sys.platform=='win32':
        from windows_video import probe as native_probe
        return native_probe(path,*args)
    need(sys.platform == 'darwin', '请在 Mac 上核对或无损截取视频，其他系统可另存完整原片。')
    need(not path.is_symlink() and path.is_file(), '请选择本机视频文件。')
    helper = Path(__file__).resolve().parent / 'adapters/video-helper'
    cmd = ([str(helper)] if not helper.is_symlink() and os.access(helper, os.X_OK) else
           ['/usr/bin/swift', '-suppress-warnings', str(helper.with_name('video.swift'))])
    try:
        result = subprocess.run([*cmd, str(path), *map(str, args)], stdin=subprocess.DEVNULL,
                                capture_output=True, timeout=180)
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError('视频检查未完成，已保留原片。') from exc
    need(not result.returncode, result.stderr.decode('utf8', 'replace').strip()[:200] or '无法核对原片。')
    return parse(result.stdout)


def validate(path, key, options, poster=None):
    if key == 'lock' and not options and sys.platform!='win32':
        from adapters.lock import inspect_asset
        return inspect_asset(path, poster)
    info = probe(path, poster or '--check')
    if key == 'entry':
        need(0.5 <= info['seconds'] <= 6.001 and info['fps'] <= 60.1,
             '解锁片段需要 0.5 到 6 秒，最高 60 帧。请选一段独立的短片。')
        need(path.stat().st_size <= LIMITS[FILES['entry']], '解锁片段不能超过 128 MiB。')
    else:
        need(info['seconds'] >= 1 and info['fps'] >= 12 and info['width'] >= 640 and info['height'] >= 360,
             '锁屏视频至少 1 秒、640 × 360、每秒 12 帧。')
    return "{width} × {height} · {seconds:.2f} 秒 · {codec} {bits} 位".format(**info)


def inspect(m, root, *, details=True):
    rows = {}
    for key in VIDEO_KEYS:
        c = m['components']
        if key not in c:
            continue
        path = member(c, key)
        row = dict(bytes=m['files'][path]['bytes'], events=c[key].get('events', ['lock']))
        if details and inspection_available():
            try:
                row.update(probe(root/path))
            except (OSError, ValueError) as e:
                row['error'] = str(e)
        rows[key] = row
    return dict(videoBytes=sum(row['bytes'] for row in rows.values()), videos=rows)


def arguments(parser, *, editing=False):
    lock = parser.add_mutually_exclusive_group()
    lock.add_argument('--lock', type=Path, help='锁屏使用的分层 HEVC MOV 或无声 MP4')
    entry = parser.add_mutually_exclusive_group()
    entry.add_argument('--entry', type=Path, help='解锁后独立播放的 0.5–6 秒无声 MOV 或 MP4')
    if editing:
        lock.add_argument('--no-lock', action='store_true', help='仅移除锁屏片段')
        entry.add_argument('--no-entry', action='store_true', help='仅移除解锁片段')
    events = parser.add_mutually_exclusive_group()
    events.add_argument('--on-login', dest='on_login', action='store_true', default=None, help='开机登录后复用解锁片段，不更改登录项')
    events.add_argument('--unlock-only', dest='on_login', action='store_false', help='开机登录时不播放')


def update(c, paths, *, lock=None, entry=None, no_lock=False, no_entry=False, on_login=None):
    previous = c.get('entry', {}).get('events', ['unlock'])
    for key, file, remove in [('lock',lock,no_lock), ('entry',entry,no_entry)]:
        if not (file or remove):
            continue
        if key in c:
            paths.pop(member(c,key),None)
            del c[key]
        if not file:
            continue
        ext = file.suffix[1:].lower()
        need(ext in ('mov','mp4') and not file.is_symlink() and file.is_file(), '请选择本机 MOV 或 MP4。')
        if key == 'entry':
            c[key] = dict(container=ext, events=previous)
        else:
            c[key] = {} if ext == 'mov' else dict(container=ext)
            # Retain ordinary MOV sources too. Only a macOS 27 system copy needs conversion.
            if ext == 'mov' and sys.platform == 'darwin':
                from adapters.lock import inspect_asset
                try:
                    inspect_asset(file)
                except ValueError:
                    c[key] = dict(container=ext)
        paths[member(c,key)] = file
    if on_login is not None:
        need('entry' in c, '登录后播放需要一段解锁视频。')
        c['entry']['events'] = ['unlock','login'] if on_login else ['unlock']


def shorten(source, root, seconds):
    need(type(seconds) is int and 2 <= seconds <= 600, '锁屏时长请填写 2 到 600 之间的整数秒数。')
    dest = root/('short'+source.suffix.lower())
    result = probe(source, seconds, dest)
    out = dest if result['trimmed'] else source
    result.update(requestedSeconds=seconds, originalBytes=source.stat().st_size, bytes=out.stat().st_size)
    return out, result
