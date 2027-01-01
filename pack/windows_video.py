"""Optional Windows stream-copy adapter. Only local silent videos enter the exporter."""
from fractions import Fraction
from pathlib import Path
import os
import shutil
import subprocess
from archive import parse,need

def tool(name):
    paths=[x for x in os.environ.get('PATH','').split(os.pathsep) if x and Path(x).is_absolute() and
           Path(x).resolve()!=Path.cwd().resolve() and not x.startswith('\\\\')]
    return shutil.which(name+'.exe',path=os.pathsep.join(paths)) if paths else None

def available():return bool(tool('ffprobe') and tool('ffmpeg'))

def run(name,*args):
    binary=tool(name)
    need(binary,'此功能需要已安装的 FFmpeg 和 ffprobe。也可使用完整副本。')
    try:
        result=subprocess.run([binary,'-hide_banner','-loglevel','error',*map(str,args)],
                              stdin=subprocess.DEVNULL,capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW,
                              timeout=150,check=False)
    except (OSError,subprocess.TimeoutExpired) as e:
        raise ValueError('未能完成视频检查，请核对本机 FFmpeg 安装。') from e
    need(result.returncode==0,'无法读取或截取该视频，请用本地无声 MP4 或 MOV。')
    return result.stdout

def inspect(path):
    need(path.is_file() and not path.is_symlink() and path.suffix.lower() in ('.mov','.mp4'),'请使用本机视频。')
    meta=parse(run('ffprobe','-protocol_whitelist','file','-f','mov','-show_entries',
                   'format=duration:stream=codec_name,codec_type,width,height,avg_frame_rate,bits_per_raw_sample,nb_frames',
                   '-of','json',path))
    streams=meta.get('streams',[])
    need(len(streams)==1 and streams[0].get('codec_type')=='video','请选择单视频轨、无音频的 MP4 或 MOV。')
    s=streams[0]
    need(s.get('codec_name') in ('h264','hevc','av1'),'请使用 H.264、HEVC 或 AV1 视频。')
    try:
        rate=float(Fraction(s['avg_frame_rate']))
        duration=float(meta['format']['duration'])
        width=int(s['width']);height=int(s['height'])
    except (KeyError,ValueError,ZeroDivisionError,OverflowError) as exc:
        raise ValueError('无法读取时长或帧率。') from exc
    need(0<duration<=86400 and 0<rate<=240 and 0<height<=width<=8192,'视频时长、帧率或尺寸不合适。')
    return dict(seconds=duration,fps=rate,width=width,height=height,codec=s['codec_name'],bits=int(s.get('bits_per_raw_sample') or 8))

def probe(path,*args):
    path=Path(path).absolute()
    before=inspect(path)
    if not args or args[0]=='--check':return before
    if len(args)==1:
        poster=Path(args[0])
        need(not poster.exists() and poster.suffix.lower()=='.png','请输入新的海报 PNG 路径。')
        run('ffmpeg','-nostdin','-n','-protocol_whitelist','file','-f','mov','-i',path,'-frames:v','1',poster)
        return before
    seconds,dest=args
    need(type(seconds) is int and 2<=seconds<=600 and not dest.exists() and dest.suffix.lower()==path.suffix.lower(),'请指定 2 到 600 秒的长度及新文件。')
    if before['seconds']<=seconds:return dict(before,trimmed=False)
    run('ffmpeg','-nostdin','-n','-protocol_whitelist','file','-f','mov','-i',path,'-t',seconds,
        '-map','0:v:0','-c:v','copy','-movflags','+faststart','-map_metadata','-1','-map_chapters','-1',dest)
    after=inspect(dest)
    need(all(after[k]==before[k] for k in ('width','height','codec','bits')) and
         abs(after['seconds']-seconds)<=max(0.48,4/before['fps']),'截取后参数不一致，未分享此副本。')
    return dict(after,trimmed=True)
