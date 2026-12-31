"""Creation-time inspection. No live component plans, active app lists or preference writes."""

import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import barart
import archive
from archive import FILES, dump, need, parse
import worldpack

HERE = Path(__file__).resolve().parent
v4 = worldpack.v4


def layout(manifest, phase):
    """Match the public style combinations recognized by the Mac host."""
    launcher = v4.resolve_component(manifest, "launcher", phase) or {}
    icons = v4.resolve_component(manifest, "app-icons", phase) or {}
    style = launcher.get("style", {})
    interface = manifest.get("interface", {})
    if manifest.get("ui"):
        return "layout"
    if interface.get("inventory") == "storage":
        return "storage"
    if (
        not interface
        and style.get("layout") == "bottom"
        and style.get("shape") == "pixel"
        and style.get("font") == "pixel"
    ):
        return "hotbar"
    if (
        style.get("layout") == "grid"
        and style.get("font") == "serif"
        and style.get("shape") != "pixel"
        and icons.get("style", {}).get("shape") != "pixel"
        and "frame" not in launcher.get("assets", {})
        and "frame" not in icons.get("assets", {})
    ):
        return "album"
    return "grid"


def fields(manifest, phase):
    """Separate declared values from the subset used by the selected Mac renderer."""
    resolved = v4.resolve_component(manifest, "launcher", phase) or {}
    kind = layout(manifest, phase)
    result = {}
    for key, value in resolved.get("style", {}).items():
        status, detail, effective = "conditional", "按页面和可用空间绘制，需核对合成图。", None
        if key == "layout":
            status, effective = "mapped", kind
            detail = {
                "hotbar": "本分支显示底部快捷栏，1.10.3 回落到通用图鉴。",
                "storage": "interface.inventory 选择应用仓库。",
                "album": "使用图册布局。",
                "layout": "优先预览 v5 专属布局。",
                "grid": "通用应用网格。此字段不能移动 macOS 系统栏。",
            }[kind]
        elif key == "font":
            effective = (
                "mono"
                if resolved["style"].get("shape") == "pixel" or value == "mono"
                else "serif-title"
                if value == "serif"
                else "system"
            )
            status, detail = "mapped", "使用 Mac 字体。像素样式使用等宽字，中文按系统字库回退。"
            if kind in ("album", "storage", "layout"):
                status, effective, detail = "conditional", None, "部分页面有独立字号和字体。"
        elif key == "shape":
            status, effective = "mapped", ("pixel" if value == "pixel" else "rounded")
            detail = "按像素轮廓或圆角控件绘制。"
            if kind in ("album", "storage", "layout"):
                status, effective, detail = "conditional", None, "专属界面可单独绘制轮廓。"
        elif key == "spacing":
            if kind in ("grid", "album"):
                low, high = (8, 17) if kind == "album" else (7, 19)
                effective = max(low, min(high, value))
                status, detail = "mapped", "应用格间距，超出范围会收窄。"
            elif kind == "hotbar":
                status, detail = "fallback", "物品格紧密排列，间距由宿主固定。"
        elif key == "motion" and value == "none":
            status, effective, detail = (
                "mapped",
                "none",
                "关闭图鉴悬停缩放和场景粒子，桌面动效由底包单独设置。",
            )
        elif key == "radius" and resolved["style"].get("shape") == "pixel":
            status, detail = "fallback", "像素轮廓不使用圆角。"
        elif key == "radius" and kind == "grid":
            status, effective, detail = "mapped", min(value, 24), "通用容器圆角上限 24。"
        elif key == "colors":
            detail = "角色颜色在每个时段解析，文字和强调色会按对比度调整。"
        result[key] = dict(requested=value, state=status, effective=effective, detail=detail)
    return dict(inventory=kind, style=result, assets=sorted(resolved.get("assets", {})))


def dock_buttons(m, root, system_icons):
    """Resolve the two neighboring buttons using the same priority as WorldTheme.paint."""
    layers = set(m["components"].get("bars", {}).get("art", []))
    rows = {}
    for phase in v4.PHASES if worldpack.WORLD in m else ("day", "night"):

        def image(slot):
            dark = slot + "-dark"
            key = dark if phase in ("dusk", "night") and dark in layers else slot
            return barart.rel(key) if key in layers else None

        home, grid = image("home"), image("grid")
        grid_path = root / grid if grid else None
        if worldpack.WORLD in m and not (system_icons and grid):
            part = v4.resolve_component(m[worldpack.WORLD], "launcher", phase) or {}
            icon = part.get("assets", {}).get("icon")
            if icon:
                grid = icon
                grid_path = root / worldpack.OUTER / icon
        same = bool(home and grid and (root / home).read_bytes() == grid_path.read_bytes())
        rows[phase] = dict(home=home, grid=grid, identical=same)
    return rows


def contents(m):
    """Compare verified payload records, including aliases and indirect artwork."""
    base = worldpack.base(m)
    base.pop("aliases", None)
    entries = {}
    for key, options in base["components"].items():
        # The inventory helper also accounts for extra Chrome images, dark
        # Finder art, bar layers, and alternate video containers.
        part = dict(base, format=archive.FMT3, components={key: options})
        entries[key] = (options, {p: base["files"][p] for p in archive.inventory(part)})
    outer = m.get(worldpack.WORLD, {})

    def include_art(value):
        if isinstance(value, dict):
            return {key: include_art(v) for key, v in value.items()}
        if isinstance(value, list):
            return [include_art(v) for v in value]
        if isinstance(value, str) and value.startswith("assets/") and value in outer["files"]:
            return (value, outer["files"][value])
        return value

    components = include_art(outer.get("components", {}))
    config = {k: include_art(outer[k]) for k in ("setup", "interface", "phases", "ui") if k in outer}
    return dict(base=entries, world=components, settings=config)


def compare(previous, current):
    with tempfile.TemporaryDirectory() as folder:
        old = worldpack.read(previous, Path(folder))
    before, after = contents(old), contents(current)
    result = dict(
        previous=worldpack.public(old)["name"],
        current=worldpack.public(current)["name"],
        note="仅比较两份包中声明的内容和校验过的文件。新包未含某项不代表本机已清除，实际更改需看启用预览。",
    )
    for group, a in before.items():
        b = after[group]
        common = a.keys() & b.keys()
        result[group] = dict(
            added=sorted(b.keys() - a.keys()),
            missing=sorted(a.keys() - b.keys()),
            same=sorted(k for k in common if a[k] == b[k]),
            changed=sorted(k for k in common if a[k] != b[k]),
        )
    return result


def inspect(m, root, against=None):
    manifest = worldpack.public(m)
    result = dict(
        name=manifest["name"],
        format=manifest["format"],
        version=manifest["version"],
        digest=hashlib.sha256(dump(m)).hexdigest(),
        components=sorted(m["components"]),
        roles=worldpack.support(m),
        source="archive",
        applied=False,
    )
    if against is not None:
        result["comparison"] = compare(against, m)
    if "bars" in m["components"]:
        bars = parse((root / FILES["bars"]).read_bytes())
        result["appIcons"] = bars.get("appIcons", "default")
        result["dockButtons"] = dock_buttons(m, root, result["appIcons"] == "system")
        shared = [phase for phase, row in result["dockButtons"].items() if row["identical"]]
        if shared:
            result["warnings"] = [
                "、".join(shared)
                + " 的主页和图鉴用了同一张图。建议区分 bar-home.png 和 bar-grid.png，保留 appIcons 为 system。"
            ]
    if "desktop" in m["components"]:
        desktop = parse((root / FILES["desktop"]).read_bytes())
        result["hotspots"] = [z["action"] for z in desktop.get("hotspots", [])]
        if worldpack.WORLD in m:
            result["launcher"] = {p: fields(manifest, p) for p in v4.PHASES}
            result["phases"] = v4.phase_schedule(manifest)
            result["suggestedStart"] = manifest.get("setup", {}).get("start")
    return result


def preview(m, root, args):
    need(sys.platform == "darwin", "合成预览需要 macOS 14 和 Xcode 命令行工具。可先用 inspect 读包。")
    need("desktop" in m["components"], "这个包不带桌面。可用 inspect 查看实际组件。")
    dest = args.dir.absolute()
    need(
        dest.parent.is_dir() and not os.path.lexists(dest), "请指定一个尚不存在的预览目录，已有文件会保留。"
    )
    script = HERE / "preview/try.sh"
    if not script.is_file() and HERE.name == "pack":
        script = HERE.parent / "demo/channel/try.sh"
    need(script.is_file(), "缺少本机渲染器，请使用完整的 Skill 或仓库。")
    report = inspect(m, root)
    with tempfile.TemporaryDirectory() as folder:
        temp = Path(folder).resolve()
        home = temp / "home"
        (home / "Library/Preferences").mkdir(parents=True)
        app = temp / "Trial.app"
        output = temp / "proof"
        output.mkdir()
        env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home))

        def run(*command):
            process = subprocess.run(command, cwd=temp, env=env, capture_output=True, text=True, timeout=240)
            if process.returncode:
                raise ValueError(
                    "生成预览失败。请检查 Xcode 命令行工具和输入包。"
                    + (process.stderr or process.stdout)[-400:]
                )

        run("/bin/bash", script, app, args.file.resolve())
        embedded = app / "Contents/Resources/Themes/0001/info.json"
        need(
            json.loads(embedded.read_bytes())["digest"] == report["digest"], "出图时主题已变化，请重新预览。"
        )
        run(app / "Contents/MacOS/Trial", "--render", output)
        views = json.loads((output / "views.json").read_bytes())
        report["images"] = [item["file"] for item in views]
        report["hiddenHotspots"] = [
            dict(view=item["file"], action=c["action"])
            for item in views
            for c in item["controls"]
            if not c["visible"]
        ]
        scenes = [v for v in views if v.get("imageFrame") and v["controls"]]
        if scenes:
            template = (HERE / "zone-editor.html").read_text(encoding="utf-8")
            # Only native geometry, allow-listed actions and fixed filenames enter the editor.
            payload = json.dumps(scenes, ensure_ascii=True, separators=(",", ":")).replace("<", r"\u003c")
            report["editor"] = "zones.html"
            (output / report["editor"]).write_text(
                template.replace("<!--SCENES-->", payload), encoding="utf-8"
            )
        report["message"] = "已用示例应用生成预览。上下栏为示例排布，未启动应用或更改桌面。"
        if args.trial:
            report["trial"] = "ScenePack-Trial.zip"
            run("/usr/bin/ditto", "-c", "-k", "--norsrc", "--keepParent", app, output / report["trial"])
        (output / "report.json").write_bytes(dump(report))
        # Do not replace or merge with an output created by another process.
        dest.mkdir(mode=0o700)
        for file in output.iterdir():
            with file.open("rb") as src, (dest / file.name).open("xb") as dst:
                shutil.copyfileobj(src, dst)
    return report
