"""Local, deterministic palette design. No app settings, scripts or network."""
import base64
import hashlib
import io
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import tempfile

import archive

FORMAT = "scene.palette/1"
MODES = ("light", "dark")
ROLES = tuple(archive.COLORS)
TEXT_ROLES = ("ink", "accent", "signal")
MIN_CONTRAST = 4.5
ROOT = Path(__file__).resolve().parents[1]
HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")


def rgb(value):
    return tuple(int(value[i:i+2], 16) for i in (1, 3, 5))


def hex_rgb(value):
    return "#" + "".join(f"{max(0, min(255, round(v))):02X}" for v in value)


def mix(a, b, fraction):
    return tuple(x + (y-x)*fraction for x, y in zip(a, b))


def _linear(value):
    value /= 255
    return value / 12.92 if value <= .04045 else ((value+.055)/1.055)**2.4


def luminance(color):
    r, g, b = map(_linear, color)
    return .2126*r + .7152*g + .0722*b


def contrast(a, b):
    low, high = sorted((luminance(a), luminance(b)))
    return (high+.05)/(low+.05)


def oklab(color):
    r, g, b = map(_linear, color)
    l = (.4122214708*r+.5363325363*g+.0514459929*b)**(1/3)
    m = (.2119034982*r+.6806995451*g+.1073969566*b)**(1/3)
    s = (.0883024619*r+.2817188376*g+.6299787005*b)**(1/3)
    return (.2104542553*l+.7936177850*m-.0040720468*s,
            1.9779984951*l-2.4285922050*m+.4505937099*s,
            .0259040371*l+.7827717662*m-.8086757660*s)


def distance(a, b):
    return math.sqrt(sum((x-y)**2 for x, y in zip(oklab(a), oklab(b))))


def tone(color, target):
    """Move toward an achromatic endpoint to reach a relative luminance target."""
    endpoint = (255,)*3 if luminance(color) < target else (0,)*3
    lo, hi = 0., 1.
    for _ in range(24):
        mid = (lo+hi)/2
        candidate = mix(color, endpoint, mid)
        if (luminance(candidate) < target) == (endpoint[0] == 255):
            lo = mid
        else:
            hi = mid
    return rgb(hex_rgb(mix(color, endpoint, hi)))


def readable(color, mode, backgrounds):
    endpoint = (255,)*3 if mode == "dark" else (0,)*3
    # Quantize at every check, so output hex codes satisfy the same threshold.
    for step in range(101):
        candidate = rgb(hex_rgb(mix(color, endpoint, step/100)))
        if min(contrast(candidate, bg) for bg in backgrounds) >= MIN_CONTRAST:
            return candidate
    return endpoint


def _split(points):
    """Population-weighted median cut over perceptual coordinates."""
    if len(points) < 2:
        return None
    weight = sum(p[1] for p in points)
    means = [sum(p[1]*p[2][i] for p in points)/weight for i in range(3)]
    variances = [sum(p[1]*(p[2][i]-means[i])**2 for p in points) for i in range(3)]
    axis = max(range(3), key=lambda i: variances[i])
    ordered = sorted(points, key=lambda p: (p[2][axis], p[0]))
    count = 0
    cut = 1
    for i, p in enumerate(ordered[:-1], 1):
        count += p[1]
        cut = i
        if count*2 >= weight:
            break
    return variances[axis], ordered[:cut], ordered[cut:]


def clusters(data, limit=10):
    """Sample at most 128×128 pixels, ignore transparent pixels, then cluster."""
    archive.need(len(data) <= archive.LIMITS["finder/window.png"], "PNG 不得超过 12 MiB。")
    archive.png(data)
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("色板工作室需要系统 Python 的 Pillow（Debian/Ubuntu: python3-pil）。") from exc
    with Image.open(io.BytesIO(data), formats=["PNG"]) as source:
        image = source.convert("RGBA")
        image.thumbnail((128, 128), Image.Resampling.LANCZOS)
        bins = {}
        for r, g, b, alpha in image.getdata():
            if alpha < 32:
                continue
            key = (r//8, g//8, b//8)
            row = bins.setdefault(key, [0, 0, 0, 0])
            row[0] += alpha
            row[1] += r*alpha
            row[2] += g*alpha
            row[3] += b*alpha
    archive.need(bool(bins), "图片没有足够的不透明像素，无法提取色板。")
    points = []
    for key, values in sorted(bins.items()):
        weight = values[0]
        color = tuple(round(v/weight) for v in values[1:])
        points.append((color, weight, oklab(color)))
    groups = [points]
    while len(groups) < limit:
        candidates = [(i, _split(group)) for i, group in enumerate(groups)]
        candidates = [(i, split) for i, split in candidates if split is not None]
        if not candidates:
            break
        index, (_, left, right) = max(candidates, key=lambda pair: pair[1][0])
        groups[index:index+1] = [left, right]
    rows = []
    total = sum(p[1] for p in points)
    for group in groups:
        weight = sum(p[1] for p in group)
        color = tuple(round(sum(p[0][i]*p[1] for p in group)/weight) for i in range(3))
        rows.append((color, weight/total))
    return sorted(rows, key=lambda row: (-row[1], row[0]))


def role_palette(rows, mode):
    # Anchors retain a little wallpaper hue; derived tones support readable text.
    dominant = rows[0][0]
    neutral = mix(dominant, (128,)*3, .52)
    dark = mode == "dark"
    base = tone(neutral, .018 if dark else .966)
    surface = tone(neutral, .046 if dark else .873)
    ink = readable(tone(neutral, .88 if dark else .055), mode, (base, surface))
    def score(row):
        color, weight = row
        _, a, b = oklab(color)
        return math.hypot(a, b) * (.35 + math.sqrt(weight))
    accent_candidate = max(rows, key=lambda row: (score(row), row[1]))[0]
    accent = readable(accent_candidate, mode, (base, surface))
    signal_candidate = max(rows, key=lambda row: (
        .55*distance(accent_candidate, row[0]) + score(row), row[1]))[0]
    signal = readable(signal_candidate, mode, (base, surface))
    if distance(signal, accent) < .035:
        # Preserve a monochrome source; choose a visibly different readable tone.
        neutral_signal = tone(signal, .84 if dark else .035)
        candidate = readable(neutral_signal, mode, (base, surface))
        if distance(candidate, accent) < .035:
            candidate = readable(tone(signal, .30 if dark else .14), mode, (base, surface))
        signal = candidate
    return dict(zip(ROLES, map(hex_rgb, (base, surface, accent, signal, ink))))


def portable_colors():
    """Load scene.colors/1 explicitly; archive imports palette by name on both OSes."""
    spec=importlib.util.spec_from_file_location("scene_portable_colors", ROOT/"pack"/"palette.py")
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load(path):
    # archive.asset() must validate the *portable* apps/palette.json schema.
    # Keep Linux scene.palette/1 drafts separate.
    return portable_colors().load(path)


def authored_phases(data):
    """Preserve authored day/night tokens if readable; derive twilight locally."""
    values=portable_colors().validate(data)
    result={}
    for phase,mode,weight in (("day","light",0),("night","dark",0),
                             ("dawn","dark",.30),("dusk","dark",.13)):
        c=dict(values[mode])
        if weight:
            for role in ("accent","signal"):
                c[role]=hex_rgb(mix(rgb(c[role]),rgb(values["light"][role]),weight))
        # A portable Mac accent can pass its 3:1 UI requirement but fail Linux
        # as an interactive foreground. Adjust generated copies, not authored data.
        bgs=tuple(rgb(c[role]) for role in ("base","surface"))
        for role in TEXT_ROLES:
            c[role]=hex_rgb(readable(rgb(c[role]),mode,bgs))
        result[phase]=c
    return result


def source(path):
    if path.suffix.lower() == ".scenepack":
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            manifest = archive.read(path, root)
            archive.need("desktop" in manifest["components"], "主题包不含桌面；请用 PNG 提取色板。")
            scene = archive.skin(root / archive.FILES["desktop"])
            day = base64.b64decode(scene["png"], validate=True) if "png" in scene else (ROOT / "macos/Resources/Orbit.png").read_bytes()
            night = base64.b64decode(scene["nightPng"], validate=True) if "nightPng" in scene else day
            return dict(name=manifest["name"], light=day, dark=night,
                        hotspots=scene.get("hotspots", []), original=scene["palette"],
                        authored=load(root / archive.FILES["apps"]) if "apps" in manifest["components"] else None)
    archive.need(path.suffix.lower() == ".png" and path.is_file()
                 and 0 < path.stat().st_size <= 12*1024*1024, "请选择 .scenepack 或不超过 12 MiB 的 PNG。")
    data = path.read_bytes()
    archive.png(data)
    return dict(name=path.stem, light=data, dark=data, hotspots=[])


def extract(material):
    light = clusters(material["light"])
    dark = light if material["dark"] == material["light"] else clusters(material["dark"])
    if material.get("authored"):
        phases=authored_phases(material["authored"])
        draft=dict(format=FORMAT,light=phases["day"],dark=phases["night"])
    else:
        draft = dict(format=FORMAT, light=role_palette(light, "light"), dark=role_palette(dark, "dark"))
    validate(draft, require_readable=True)
    swatches = {mode: [dict(color=hex_rgb(color), share=round(weight, 4))
                       for color, weight in rows] for mode, rows in (("light", light), ("dark", dark))}
    return draft, swatches


def validate(document, require_readable=False):
    archive.need(isinstance(document, dict) and set(document) == {"format", *MODES}
                 and document["format"] == FORMAT, "需要 scene.palette/1 明暗双配色 JSON。")
    out = {"format": FORMAT}
    for mode in MODES:
        roles = document[mode]
        archive.need(isinstance(roles, dict) and set(roles) == set(ROLES)
                     and all(isinstance(v, str) and HEX.fullmatch(v) for v in roles.values()),
                     "每套配色都必须包含五种 #RRGGBB 颜色。")
        out[mode] = {role: roles[role].upper() for role in ROLES}
        if require_readable:
            for role in TEXT_ROLES:
                for bg in ("base", "surface"):
                    ratio = contrast(rgb(roles[role]), rgb(roles[bg]))
                    archive.need(ratio >= MIN_CONTRAST,
                        f"{mode} {role}/{bg} 对比度 {ratio:.2f}:1，低于 4.5:1。请在工作室调整。")
    return out


def read(path, require_readable=False):
    archive.need(path.is_file() and 0 < path.stat().st_size <= 32768, "色板 JSON 缺失或过大。")
    return validate(archive.parse(path.read_bytes()), require_readable=require_readable)


def write_new(path, content):
    with path.open("xb") as stream:
        stream.write(content)


def recolor(file, out, color_file, mode, identifier=None, name=None):
    colors = read(color_file, require_readable=True)[mode]
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        manifest = archive.read(file, root)
        components = manifest["components"]
        archive.need(any(key in components for key in ("desktop", "terminal", "chrome")),
                     "此主题包没有可使用配色的桌面、终端或 Chrome 组件。")
        if "desktop" in components:
            path = root / archive.FILES["desktop"]
            scene = archive.skin(path)
            scene["palette"] = colors
            path.write_bytes(archive.dump(scene))
        if "terminal" in components:
            components["terminal"].update(fg=colors["ink"], bg=colors["base"], cursor=colors["accent"])
        if "chrome" in components:
            components["chrome"]["palette"] = colors
        if identifier is not None:
            manifest["id"] = identifier
        if name is not None:
            manifest["name"] = name
        manifest.pop("files")
        return archive.build(manifest, {key: root/key for key in archive.inventory(manifest)}, out)


def ansi_colors(palette, mode):
    base, surface, accent = (rgb(palette[k]) for k in ("base", "surface", "accent"))
    # Keep the semantic red/green/yellow/blue families. A small accent tint
    # makes them fit, while the contrast check keeps normal-size text legible.
    seeds = ["#60656D", "#B84048", "#35834A", "#BA872B", "#3F70D6", "#AA56B0", "#298D91", "#D0D6DE",
             "#9298A0", "#ED6975", "#63B878", "#F5BD60", "#7F9FFF", "#D98DE0", "#63D2D5", "#F4F5F8"]
    return [hex_rgb(readable(mix(rgb(seed), accent, .09), mode, (base, surface))) for seed in seeds]


def kitty_theme(colors, mode):
    b, s, a, sig, ink = (colors[role] for role in ROLES)
    rules = dict(foreground=ink, background=b, cursor=a, cursor_text_color=b,
                 selection_foreground=b, selection_background=a,
                 active_border_color=a, inactive_border_color=s,
                 active_tab_background=a, active_tab_foreground=b,
                 inactive_tab_background=s, inactive_tab_foreground=ink)
    rules.update({f"color{i}": c for i, c in enumerate(ansi_colors(colors, mode))})
    return "# ScenePack color-only export. No commands, shell, font or key bindings.\n" + "".join(
        f"{key} {value}\n" for key, value in rules.items())


def vscode_theme(colors, mode):
    b, s, a, sig, ink = (colors[role] for role in ROLES)
    keys = {
        "foreground": ink, "focusBorder": a, "editor.background": b, "editor.foreground": ink,
        "editorCursor.foreground": a, "editorLineNumber.foreground": sig,
        "editorLineNumber.activeForeground": ink, "editor.selectionBackground": a,
        "editor.selectionForeground": b, "editor.lineHighlightBackground": s,
        "sideBar.background": s, "sideBar.foreground": ink, "sideBarSectionHeader.background": b,
        "sideBarSectionHeader.foreground": ink, "activityBar.background": s,
        "activityBar.foreground": ink, "activityBarBadge.background": a, "activityBarBadge.foreground": b,
        "statusBar.background": s, "statusBar.foreground": ink, "titleBar.activeBackground": s,
        "titleBar.activeForeground": ink, "tab.activeBackground": b, "tab.activeForeground": ink,
        "tab.inactiveBackground": s, "tab.inactiveForeground": ink, "panel.background": b,
        "panel.border": a, "terminal.background": b, "terminal.foreground": ink,
        "terminalCursor.foreground": a, "terminal.selectionBackground": a,
        "terminal.selectionForeground": b, "input.background": b, "input.foreground": ink,
        "input.border": a, "button.background": a, "button.foreground": b,
        "list.activeSelectionBackground": a, "list.activeSelectionForeground": b,
        "list.hoverBackground": b, "list.hoverForeground": ink, "textLink.foreground": a,
    }
    ansi_names = "Black Red Green Yellow Blue Magenta Cyan White".split()
    names = ansi_names + ["Bright"+name for name in ansi_names]
    keys.update({"terminal.ansi"+name: color for name, color in zip(names, ansi_colors(colors, mode))})
    tokens = [
        dict(scope=["keyword", "storage.type", "storage.modifier"], settings={"foreground": a}),
        dict(scope=["string", "constant.numeric", "entity.name.function"], settings={"foreground": sig}),
        dict(scope=["comment"], settings={"foreground": ink, "fontStyle": "italic"}),
    ]
    return dict(name=f"ScenePack {mode.title()}", type=mode, colors=keys, tokenColors=tokens,
                semanticHighlighting=False)


def export_apps(color_file, out):
    doc = read(color_file, require_readable=True)
    out = out.absolute()
    archive.need(not os.path.lexists(out), "请选择新的输出目录；不会覆盖现有应用配置。")
    out.parent.mkdir(parents=True, exist_ok=True)
    # No path originates from the draft. Build a sibling temp directory then rename.
    # A destination created concurrently is refused by exclusive mkdir below.
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        stage = Path(tmp)/"export"
        (stage/"kitty").mkdir(parents=True)
        (stage/"vscode/themes").mkdir(parents=True)
        fingerprint = hashlib.sha256(archive.dump(doc)).hexdigest()[:12]
        entries = []
        for mode in MODES:
            config = stage/"kitty"/(mode+".conf")
            config.write_text(kitty_theme(doc[mode], mode), encoding="utf-8")
            rel = f"themes/{mode}-color-theme.json"
            (stage/"vscode"/rel).write_bytes(archive.dump(vscode_theme(doc[mode], mode)))
            entries.append(dict(label=f"ScenePack {mode.title()} {fingerprint}",
                                uiTheme="vs" if mode == "light" else "vs-dark", path="./"+rel))
        manifest = dict(name="scenepack-colors-"+fingerprint, displayName="ScenePack Colors",
                        publisher="scenepack-local", version="1.0.0", engines={"vscode": "^1.74.0"},
                        categories=["Themes"], contributes={"themes": entries})
        (stage/"vscode/package.json").write_bytes(archive.dump(manifest))
        (stage/"palette.json").write_bytes(archive.dump(doc))
        (stage/"README.md").write_text(
            "# ScenePack local app themes\n\nThese files contain colors only. No app settings were changed.\n\n"
            "- Kitty: choose light.conf or dark.conf under kitty/. Review and include it yourself in your kitty.conf; remove the include to revert.\n"
            "- VS Code: use an Extension Development Host to test the vscode/ directory (code --extensionDevelopmentPath=/absolute/path/to/vscode). "
            "Select a ScenePack color theme in that window, or package it with VS Code's normal theme development workflow if desired. "
            "There is no extension code, no automatic installation, and no VSIX packaging. Select your previous theme to revert.\n",
            encoding="utf-8")
        # Claim the destination first. A previously existing path is never replaced.
        out.mkdir(mode=0o700)
        try:
            for item in stage.iterdir():
                item.rename(out/item.name)
        except Exception:
            # Report partial output; never remove or replace another user's data.
            raise ValueError(f"导出未完成，已保留新目录供检查：{out}")
    return dict(path=str(out), outputs=["kitty/light.conf", "kitty/dark.conf", "vscode/package.json",
                                        "vscode/themes/light-color-theme.json", "vscode/themes/dark-color-theme.json"],
                message="已导出本地配色文件；未安装扩展或修改任何应用设置。")


def image_uri(data, compact=False):
    if not compact:
        return "data:image/png;base64," + base64.b64encode(data).decode("ascii")
    from PIL import Image, features
    with Image.open(io.BytesIO(data), formats=["PNG"]) as source:
        image = source.convert("RGBA")
        image.thumbnail((1280, 720), Image.Resampling.LANCZOS)
        output = io.BytesIO()
        if features.check("webp"):
            image.save(output, "WEBP", quality=88, method=6)
            kind = "webp"
        else:
            image.save(output, "PNG", optimize=True)
            kind = "png"
    return f"data:image/{kind};base64," + base64.b64encode(output.getvalue()).decode("ascii")


def studio(file, out, draft_file=None, compact=False):
    archive.need(out.suffix.lower() == ".html", "请指定新的 .html 文件。")
    material = source(file)
    generated, swatches = extract(material)
    draft = read(draft_file) if draft_file else generated
    payload = dict(name=material["name"], draft=draft, generated=generated, swatches=swatches,
                   images={mode: image_uri(material[mode], compact)
                           for mode in MODES}, hotspots=material["hotspots"])
    # Embedding JSON in a script data block must not allow an HTML closing tag.
    js = json.dumps(payload, ensure_ascii=True, allow_nan=False).replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026")
    template = (Path(__file__).resolve().with_name("studio.html")).read_text(encoding="utf-8")
    archive.need(template.count("@@DATA@@") == 1, "工作室模板异常。")
    write_new(out, template.replace("@@DATA@@", js).encode("utf-8"))
    return dict(path=str(out), message="已生成可编辑的离线色板工作室，未修改系统。")
