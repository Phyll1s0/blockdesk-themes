"""Export a fixed Plasma wallpaper and a non-authenticating Qt preview.

Theme packages never contain executable QML. Only trusted repository templates
and literals of validated colors, fixed enum values and bounded geometry enter
the output. The export deliberately does not install or activate anything.
"""
import base64
import hashlib
import io
import os
from pathlib import Path
import shutil
import tempfile

import archive
import palette
import world_scene

TEMPLATE = Path(__file__).resolve().with_name("native")
VERSION = "1.2.0"
LABELS = {"compass", "mail", "folder", "book", "camera", "clock", "gear", "terminal",
          "chest", "desktop", "applications", "menu", "light", "downloads", "arcade", "phone", "radio", "assistant"}


def _image(data):
    archive.png(data)
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("导出原生渲染包需要系统 Python 的 Pillow。") from exc
    with Image.open(io.BytesIO(data), formats=["PNG"]) as source:
        image = source.convert("RGBA")
        image.thumbnail((2560, 1440), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        image.save(buf, "PNG", optimize=True)
        return buf.getvalue()


def _design(file):
    archive.need(file.suffix.lower() == ".scenepack", "原生渲染包需要 .scenepack 输入。")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        m = archive.read(file, root)
        archive.need("desktop" in m["components"], "主题包不含桌面。")
        scene = archive.skin(root / archive.FILES["desktop"])
    day = base64.b64decode(scene["png"], validate=True) if "png" in scene else (palette.ROOT / "macos/Resources/Orbit.png").read_bytes()
    night = base64.b64decode(scene["nightPng"], validate=True) if "nightPng" in scene else day
    original = scene["palette"]
    tuning = scene.get("appearance", {}).get("tuning", {})
    zoning = []
    for zone in scene.get("hotspots", []):
        archive.need(zone["action"] in LABELS, "未知热点动作。")
        # Archive validator has checked normalized coordinates and overlap;
        # cast numeric values explicitly and remove every other property.
        zoning.append(dict(action=zone["action"], rect=[round(float(v), 8) for v in zone["rect"]]))
    image = {"light": _image(day), "dark": _image(night)}
    # Use the same four time phases as world_session; a legacy day/night pack
    # remains valid and twilight frames are generated from its validated art.
    from PIL import Image, ImageOps
    with Image.open(io.BytesIO(image["light"])) as d, Image.open(io.BytesIO(image["dark"])) as n:
        day_rgb=d.convert("RGBA")
        night_rgb=ImageOps.fit(n.convert("RGBA"),day_rgb.size)
        for key, fraction in (("dawn",.45),("dusk",.72)):
            buf=io.BytesIO()
            Image.blend(day_rgb,night_rgb,fraction).save(buf,"PNG",optimize=True)
            image[key]=buf.getvalue()
    look = {"auto": 0, "day": 1, "night": 2}.get(tuning.get("look"), 0)
    data = dict(dayFallback=original["surface"], nightFallback=original["base"],
                accent=original["accent"], motionSpeed=float(tuning.get("speed", 1.0)),
                particleCount=min(8, max(2, round(4*float(tuning.get("density", 1.0))))),
                clockSchedule=dict(world_scene.SCHEDULE), style=tuning.get("style", "stars"), ripple=bool(tuning.get("ripple", False)),
                glow=bool(tuning.get("glow", True)), hotspots=zoning, look=look)
    for key in ("dayFallback", "nightFallback", "accent"):
        archive.need(palette.HEX.fullmatch(data[key]), "配色无效。")
    archive.need(.5 <= data["motionSpeed"] <= 2 and len(zoning) <= 16, "动画参数异常。")
    archive.need(data["style"] in ("stars", "bubbles", "mixed"), "无效动画类型。")
    identity = hashlib.sha256(archive.dump({"manifest": m, "renderer": VERSION})).hexdigest()[:16]
    name = m["name"].translate(str.maketrans({"<":"＜", ">":"＞", "&":"＆"}))
    return dict(name=name, identity=identity, source_id=m["id"], data=data, images=image)


def _literals(data):
    # archive.dump serializes strings and numbers as JSON literals; only
    # enum strings, 5-role hex colors and bounded, finite numeric arrays occur.
    def literal(key):
        return archive.dump(data[key]).decode().strip()
    return ("// ScenePack trusted exporter: declarative, validated literals only.\n"
            "import QtQuick 2.15\nQtObject {\n"
            f"    readonly property color dayFallback: {literal('dayFallback')}\n"
            f"    readonly property color nightFallback: {literal('nightFallback')}\n"
            f"    readonly property color accent: {literal('accent')}\n"
            f"    readonly property real motionSpeed: {literal('motionSpeed')}\n"
            f"    readonly property int particleCount: {literal('particleCount')}\n"
            f"    readonly property string style: {literal('style')}\n"
            f"    readonly property bool ripple: {literal('ripple')}\n"
            f"    readonly property bool glow: {literal('glow')}\n"
            f"    readonly property var clockSchedule: ({literal('clockSchedule')})\n"
            f"    readonly property var hotspots: ({literal('hotspots')})\n"
            "}\n")


def export(file, out):
    out = out.absolute()
    archive.need(not os.path.lexists(out), "请选择新目录，景匣不会覆盖现有插件。")
    scene = _design(file)
    data, identity = scene["data"], scene["identity"]
    plugin_id = "io.scenepack.wallpaper." + identity
    metadata = dict(KPackageStructure="Plasma/Wallpaper", KPlugin=dict(
        Id=plugin_id, Name="ScenePack · "+scene["name"], Description="Local animated scene; optional hotspot preview",
        Icon="preferences-desktop-wallpaper", License="MIT", Version=VERSION),
        **{"X-KDE-ParentApp": "org.kde.plasmashell", "X-Plasma-API-Minimum-Version": "6.0"})
    xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<kcfg xmlns="http://www.kde.org/standards/kcfg/1.0">
  <kcfgfile name=""/>
  <group name="General">
    <entry name="Look" type="Int"><default>{data['look']}</default></entry>
    <entry name="Motion" type="Bool"><default>false</default></entry>
    <entry name="Quality" type="Int"><default>1</default></entry>
    <entry name="Hotspots" type="Bool"><default>false</default></entry>
  </group>
</kcfg>
"""
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        stage = Path(tmp)/"export"
        plasma = stage/"plasma"
        preview = stage/"greeter-background"
        for folder in (plasma/"contents", preview):
            (folder/"ui").mkdir(parents=True)
            (folder/"assets").mkdir()
            for mode, target in (("light", "day.png"), ("dark", "night.png"), ("dawn", "dawn.png"), ("dusk", "dusk.png")):
                (folder/"assets"/target).write_bytes(scene["images"][mode])
            shutil.copyfile(TEMPLATE/"SceneSurface.qml", folder/"ui/SceneSurface.qml")
            (folder/"ui/SceneData.qml").write_text(_literals(data), encoding="utf-8")
            (folder/"scene-data.json").write_bytes(archive.dump(data))
        for file_name in ("main.qml", "config.qml"):
            shutil.copyfile(TEMPLATE/file_name, plasma/"contents/ui"/file_name)
        (plasma/"metadata.json").write_bytes(archive.dump(metadata))
        (plasma/"contents/config").mkdir()
        (plasma/"contents/config/main.xml").write_text(xml, encoding="utf-8")
        for file_name in ("GreeterBackground.qml", "Preview.qml"):
            shutil.copyfile(TEMPLATE/file_name, preview/"ui"/file_name)
        # There is intentionally no SDDM Main.qml/metadata.desktop, authentication
        # UI, or installer: this is a background component and test window only.
        (stage/"README.md").write_text(f"""# ScenePack native preview export

Experimental Plasma 6 wallpaper plugin: {plugin_id}.
The exported data and QML are local; nothing has been installed.

- Plasma 6 VM: review the files, then use kpackagetool6 --type Plasma/Wallpaper --install /absolute/path/to/plasma.
  Choose it in the native Desktop & Wallpaper settings. Select Follow local clock for dawn/day/dusk/night; motion and local hotspot previews are OFF by default.
  Select your previous wallpaper before removing it with kpackagetool6 --type Plasma/Wallpaper --remove {plugin_id}.
  Do not install over an existing plugin; use a disposable VM first.
- Login background laboratory: open greeter-background/ui/Preview.qml using the Qt 6 QML runner, checking its local --help.
  This is a standalone demo, not an SDDM theme. GreeterBackground.qml has no login fields, no actions,
  no auth integration, no SDDM metadata and no installer. Do NOT select it as a production login theme.
  Future SDDM evaluation must use a stock test-mode theme with original authentication controls preserved.
- Native GUI/runtime on Plasma/SDDM has not yet been verified on a logged-in system.
""", encoding="utf-8")
        files = {str(p.relative_to(stage)): archive.digest(p) for p in sorted(stage.rglob("*")) if p.is_file()}
        (stage/"SHA256.json").write_bytes(archive.dump(files))
        out.mkdir(mode=0o700)
        try:
            for p in stage.iterdir():
                p.rename(out/p.name)
        except Exception:
            raise ValueError(f"导出未完成，新目录已保留：{out}")
    return dict(path=str(out), plugin=plugin_id, plasma=str(out/"plasma"),
                greeter_preview=str(out/"greeter-background/ui/Preview.qml"),
                message="已生成固定 QML 墙纸插件和非认证登录背景实验台；未安装或修改系统。")
