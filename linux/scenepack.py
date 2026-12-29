#!/usr/bin/env python3
"""ScenePack Linux source CLI; independent from the native Mac application."""
import argparse
import base64
import html
import os
from pathlib import Path
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "pack"))
sys.path.insert(0, str(ROOT / "linux"))
import archive
import engine
import pack
import desktop as wallpaper
from adapters import chrome


class Unsupported:
    def __init__(self, detail):
        self.detail = detail

    def plan(self, *args):
        return dict(status="blocked", detail=self.detail)

    def apply(self, *args):
        raise ValueError(self.detail)

    def undo(self, *args):
        raise ValueError(self.detail)


class Chrome:
    @staticmethod
    def plan(path, options):
        row = chrome.plan(path, options)
        if row["status"] in ("ready", "same"):
            row["detail"] = ("已导出本地 Chrome 文件。" if row["status"] == "same" else "将生成本地 Chrome 文件。") + "请在 chrome://extensions 手动加载；不修改浏览器个人资料。"
        return row

    @staticmethod
    def apply(path, options, backup):
        result = chrome.apply(path, options, backup)
        result["detail"] = "已生成 Chrome 组件；请在 chrome://extensions 手动加载。"
        return result

    undo = staticmethod(chrome.undo)


def state_path():
    value = os.environ.get("XDG_STATE_HOME")
    root = Path(value) if value and Path(value).is_absolute() else Path.home() / ".local/state"
    return root / "scenepack"


def configure():
    import stat
    engine.STATE = state_path()
    engine.HISTORY = engine.STATE / "transactions"
    for p in (engine.STATE, engine.HISTORY, engine.STATE / "wallpapers", engine.STATE / "chrome"):
        archive.need(p.resolve() == p, "状态目录不允许使用符号链接。")
        if os.path.lexists(p):
            info = p.lstat()
            archive.need(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid()
                         and not info.st_mode & 0o022, "状态目录位置或权限异常。")
    lock = engine.STATE / ".import.lock"
    if os.path.lexists(lock):
        info = lock.lstat()
        archive.need(stat.S_ISREG(info.st_mode) and info.st_nlink == 1
                     and info.st_uid == os.getuid() and not info.st_mode & 0o022
                     and not info.st_size, "导入锁异常。")
    chrome.LIVE = engine.STATE / "legacy-chrome"
    chrome.OUT = engine.STATE / "chrome"
    engine.NAMES = dict(archive.NAMES, desktop="GNOME 静态墙纸")
    engine.MODULES = dict(desktop=wallpaper, chrome=Chrome(),
                          finder=Unsupported("访达是 macOS 专属应用；Linux 文件管理器背景暂不支持。"),
                          terminal=Unsupported("Apple Terminal 背景暂未移植；不会覆盖 Linux 终端配置。"),
                          lock=Unsupported("macOS 动态锁屏格式暂未移植；不会修改 Linux 锁屏。"))


def demo(out):
    art = ROOT / "demo/art"
    block = dict(format="blockdesk.skin/1", name="潮汐电台", scene="embedded",
                 palette=dict(zip(archive.COLORS, ("#091526", "#15273B", "#71E9D3", "#FFB46D", "#E2F4FF"))),
                 hotspots=archive.parse((ROOT / "demo/harbor/zones.json").read_bytes()),
                 appearance=archive.parse((ROOT / "demo/harbor/appearance.json").read_bytes()))
    for key, file in (("png", "day.png"), ("nightPng", "desktop.png")):
        block[key] = base64.b64encode((art / file).read_bytes()).decode("ascii")
    with tempfile.TemporaryDirectory() as folder:
        scene = Path(folder) / "scene.json"
        scene.write_bytes(archive.dump(block))
        manifest = dict(format=archive.FMT, id="tidal-radio", name="潮汐电台", version="1.3.0",
                        author="Phyll1s0", license="MIT",
                        components=dict(desktop={}, finder={"dark": True}, terminal={"fg": "#E2F4FF", "bg": "#091526", "cursor": "#71E9D3"}, chrome={"images": 1}))
        sources = {archive.FILES["desktop"]: scene, archive.FILES["finder"]: art / "finder-day.png",
                   archive.FINDER_DARK: art / "finder.png", archive.FILES["terminal"]: art / "terminal.png",
                   archive.FILES["chrome"]: art / "chrome.png"}
        archive.build(manifest, sources, out)
    return dict(message="已生成可跨平台的示例包（不含 macOS 专属 HEVC 锁屏）", path=str(out))


LABELS = dict(compass="浏览器", mail="邮件", folder="文件管理器", book="文档", camera="相机", clock="时钟",
              gear="系统设置", terminal="终端", chest="储物柜", desktop="桌面", applications="应用程序",
              light="昼夜", downloads="下载", arcade="游戏", phone="手机", radio="音乐", assistant="助手")


def preview(file, out):
    archive.need(out.suffix.lower() == ".html", "请指定新的 .html 文件。")
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        manifest = archive.read(file, root)
        archive.need("desktop" in manifest["components"], "主题包不含桌面场景。")
        scene = archive.skin(root / archive.FILES["desktop"])
        day = scene.get("png") or base64.b64encode(wallpaper.ORBIT.read_bytes()).decode("ascii")
        night = scene.get("nightPng", day)
        # Only validated image bytes, geometry and fixed labels enter markup.
        # The title is escaped; scripts and CSS are trusted constant templates.
        title = html.escape(manifest["name"])
        zones = []
        for zone in scene.get("hotspots", []):
            x, y, w, h = zone["rect"]
            action = zone["action"]
            label = LABELS[action]
            zones.append(f'<button class="zone" type="button" data-action="{action}" aria-label="{label}" '
                         f'style="left:{x*100:.6f}%;top:{y*100:.6f}%;width:{w*100:.6f}%;height:{h*100:.6f}%">{label}</button>')
        body = f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>{title} · ScenePack</title>
<style>body{{font:16px system-ui,sans-serif;background:#101827;color:#eef2ff;margin:1rem}}main{{max-width:1200px;margin:auto}}.scene{{position:relative}}img{{display:block;width:100%;height:auto}}.zone{{position:absolute;color:transparent;background:transparent;border:1px solid #ffffff66;border-radius:.3rem}}.zone:hover,.zone:focus{{color:#fff;background:#111827b0;border:2px solid #fff}}button{{cursor:pointer}}p{{line-height:1.5}}</style>
<main><h1>{title}</h1><p>离线热点预览，只展示动作，不启动应用，不修改系统。</p>
<button id="look" type="button">切换昼夜</button><span id="status" aria-live="polite"></span>
<div class="scene"><img id="art" alt="桌面预览" src="data:image/png;base64,{day}" data-day="data:image/png;base64,{day}" data-night="data:image/png;base64,{night}">
{''.join(zones)}</div></main>
<script>const art=document.getElementById('art'),status=document.getElementById('status');let dark=false;
function toggle(){{dark=!dark;art.src=dark?art.dataset.night:art.dataset.day;status.textContent=dark?' 夜晚':' 白天'}}
document.getElementById('look').addEventListener('click',toggle);
document.querySelectorAll('.zone').forEach(b=>b.addEventListener('click',()=>{{if(b.dataset.action==='light')toggle();else status.textContent=' 动作预览：'+b.textContent;}}));</script></html>"""
        with out.open("x", encoding="utf-8") as stream:
            stream.write(body)
    return dict(message="已生成离线预览，不修改系统。", path=str(out))


def restore(argv):
    parser = argparse.ArgumentParser(prog="scenepack restore")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--yes", action="store_true")
    args = parser.parse_args(argv)
    if args.dry_run:
        return dict(items=engine.history(), message="按从新到旧撤销已导入的主题；保留代码、素材缓存和恢复记录。")
    restored = []
    # Undo only the records present when this request began. A concurrent
    # import causes engine.undo to refuse the stale latest token.
    for item in engine.history():
        restored.append(engine.undo(item["id"]))
    return dict(message="已撤销所有受管主题。请手动移除 Chrome 中加载过的扩展。", restored=restored)


HELP = """景匣 · ScenePack Linux 预览版（GNOME 42+）
  scenepack demo 文件.scenepack              生成潮汐电台示例包
  scenepack preview 文件.scenepack 预览.html   生成离线热点与昼夜预览
  scenepack plan 文件.scenepack              查看支持情况（不写系统）
  scenepack apply 文件.scenepack --only desktop chrome
  scenepack history                         查看可撤销的导入
  scenepack undo 记录编号                    撤销最近一次
  scenepack restore --dry-run / --yes        预览/撤销全部受管主题
  scenepack create --help                    打包（也支持 check / unpack / build）
  scenepack chrome-verify 导出标识            检查 Chrome 本地导出
不支持原生 Dock、Linux 文件管理器背景、终端背景、桌面热点/动效或锁屏。
"""


def main():
    os.umask(0o077)
    argv = sys.argv[1:]
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(HELP)
        return 0
    try:
        command = argv[0]
        if command == "demo":
            parser = argparse.ArgumentParser(prog="scenepack demo")
            parser.add_argument("out", type=Path)
            result = demo(parser.parse_args(argv[1:]).out)
        elif command == "preview":
            parser = argparse.ArgumentParser(prog="scenepack preview")
            parser.add_argument("file", type=Path); parser.add_argument("out", type=Path)
            args = parser.parse_args(argv[1:])
            result = preview(args.file, args.out)
        elif command in ("plan", "apply", "history", "undo", "restore", "chrome-verify"):
            configure()
            if command == "restore":
                result = restore(argv[1:])
            else:
                result = pack.run(pack.args())
        else:
            archive.need(command in ("create", "check", "unpack", "build"), "未知命令。请运行 scenepack --help。")
            result = pack.run(pack.args())
    except (Exception, KeyboardInterrupt) as exc:
        result = dict(error=str(exc)[:650] or "操作已取消。")
    sys.stdout.buffer.write(archive.dump(result))
    return int("error" in result)


if __name__ == "__main__":
    sys.exit(main())
