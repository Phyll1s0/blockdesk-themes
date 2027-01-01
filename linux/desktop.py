"""GNOME wallpaper adapter. Never evaluate commands or paths from a theme."""
import base64
import hashlib
import os
from pathlib import Path
import stat
import tempfile

from archive import digest, need, parse, png, skin
import engine

KEYS = ("picture-uri", "picture-uri-dark", "picture-options")
SCHEMA = "org.gnome.desktop.background"
ORBIT = Path(__file__).resolve().parents[1] / "macos/Resources/Orbit.png"
JOURNAL = "wallpaper.json"


def open_settings():
    desktop = os.environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")
    need("gnome" in desktop and os.environ.get("DBUS_SESSION_BUS_ADDRESS"),
         "需要当前用户的 GNOME 桌面会话（不支持通过 SSH 或无桌面的会话设置墙纸）。")
    need(os.environ.get("GSETTINGS_BACKEND", "dconf") == "dconf",
         "当前 GSettings 后端不能保证持久保存；未进行设置。")
    try:
        from gi.repository import Gio
    except ImportError as exc:
        raise ValueError("请安装系统 Python 的 python3-gi，再运行景匣。") from exc
    source = Gio.SettingsSchemaSource.get_default()
    schema = source.lookup(SCHEMA, True) if source else None
    need(schema and set(KEYS) <= set(schema.list_keys()),
         "需要支持浅色与深色墙纸的 GNOME 42+ 及其 GSettings schema。")
    return Gio.Settings.new_full(schema, None, None)


def snapshot(settings):
    result = {}
    for key in KEYS:
        user = settings.get_user_value(key)
        result[key] = {"user": None if user is None else user.unpack(),
                       "effective": settings.get_string(key)}
    return result


def set_values(settings, values):
    from gi.repository import Gio
    need(all(settings.is_writable(key) for key in KEYS), "GNOME 墙纸设置受政策限制，未进行更改。")
    settings.delay()
    try:
        for key in KEYS:
            value = values[key]
            if value is None:
                settings.reset(key)
            else:
                need(settings.set_string(key, value), "GNOME 拒绝了墙纸设置。")
        settings.apply()
        Gio.Settings.sync()
    except BaseException:
        settings.revert()
        raise


def art(path):
    scene = skin(path)
    day = base64.b64decode(scene["png"], validate=True) if scene["scene"] == "embedded" else ORBIT.read_bytes()
    night = base64.b64decode(scene["nightPng"], validate=True) if "nightPng" in scene else day
    png(day); png(night)
    mode = scene.get("appearance", {}).get("tuning", {}).get("look", "auto")
    # Local paths are derived only from validated content, never the pack name.
    out = engine.STATE / "wallpapers" / digest(path)
    files = {out / "day.png": day, out / "night.png": night}
    light = out / ("night.png" if mode == "night" else "day.png")
    dark = out / ("day.png" if mode == "day" else "night.png")
    values = dict(zip(KEYS, (light.as_uri(), dark.as_uri(), "zoom")))
    return files, values


def safe_path(path):
    # Refuse any redirection or shared state directory, including ancestors.
    need(path.resolve() == path, "景匣墙纸目录不允许符号链接。")
    if path.exists():
        info = path.lstat()
        need(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid()
             and not info.st_mode & 0o022, "墙纸缓存目录权限异常。")


def inspect_files(files):
    complete = True
    for path, content in files.items():
        safe_path(path.parent)
        safe_path(path.parent.parent)
        if os.path.lexists(path):
            info = path.lstat()
            need(stat.S_ISREG(info.st_mode) and info.st_nlink == 1
                 and info.st_uid == os.getuid() and not info.st_mode & 0o022
                 and info.st_size == len(content)
                 and digest(path) == hashlib.sha256(content).hexdigest(),
                 "已缓存的墙纸发生改变，已保留现状。")
        else:
            complete = False
    return complete


def cache(files):
    inspect_files(files)
    for path, content in files.items():
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        safe_path(path.parent)
        if not os.path.lexists(path):
            # A complete temp file is linked into place; never replace existing data.
            with tempfile.NamedTemporaryFile(dir=path.parent) as tmp:
                tmp.write(content)
                tmp.flush()
                os.fsync(tmp.fileno())
                os.link(tmp.name, path)
    need(inspect_files(files), "墙纸缓存未完成。")


def target_snapshot(values):
    return {k: {"user": v, "effective": v} for k, v in values.items()}


def plan(path):
    try:
        files, values = art(path)
        complete = inspect_files(files)
        settings = open_settings()
        current = snapshot(settings)
        if complete and all(current[k]["effective"] == v for k, v in values.items()):
            return dict(status="same", detail="GNOME 已使用匹配的静态墙纸。")
        need(all(settings.is_writable(key) for key in KEYS), "GNOME 墙纸设置受政策限制。")
        return dict(status="ready", detail="更换 GNOME 浅/深色墙纸，保存原始设置；不修改系统外观、Dock、热点或动效。")
    except (OSError, ValueError) as exc:
        return dict(status="blocked", detail=str(exc))


def apply(path, backup):
    files, values = art(path)
    settings = open_settings()
    before = snapshot(settings)
    complete = inspect_files(files)
    if complete and all(before[k]["effective"] == v for k, v in values.items()):
        return dict(changed=False, detail="GNOME 已使用匹配的静态墙纸。")
    need(all(settings.is_writable(key) for key in KEYS), "GNOME 墙纸设置受政策限制。")
    cache(files)
    after = target_snapshot(values)
    record = dict(changed=True, before=before, after=after, detail="已应用 GNOME 日夜静态墙纸。")
    # Before touching GSettings, make a durable recovery journal.
    need(snapshot(open_settings()) == before, "墙纸设置同时被修改，未进行覆盖。")
    engine.save(backup / JOURNAL, record)
    set_values(settings, values)
    need(snapshot(open_settings()) == after, "无法确认 GNOME 持久保存新墙纸。")
    return record


def undo(receipt, backup):
    if not receipt:
        marker = backup / JOURNAL
        if not marker.exists():
            return "墙纸设置未写入。"
        need(not marker.is_symlink(), "恢复记录不得为链接。")
        receipt = parse(marker.read_bytes())
    before, after = receipt["before"], receipt["after"]
    for entry in (before, after):
        need(isinstance(entry, dict) and set(entry) == set(KEYS), "墙纸恢复记录无效。")
        for row in entry.values():
            need(isinstance(row, dict) and set(row) == {"user", "effective"}
                 and (row["user"] is None or isinstance(row["user"], str))
                 and isinstance(row["effective"], str), "墙纸恢复记录无效。")
    settings = open_settings()
    now = snapshot(settings)
    if now == before:
        return "墙纸原始设置已恢复。"
    # Permit recovery of a partially applied batch, never a later manual edit.
    need(all(now[k] in (before[k], after[k]) for k in KEYS),
         "墙纸后来被手动更改，已保留现状及恢复记录。")
    set_values(settings, {k: before[k]["user"] for k in KEYS})
    restored = snapshot(open_settings())
    # Unset keys use the system's current defaults, which may have changed.
    need(all(restored[k]["user"] == before[k]["user"] for k in KEYS),
         "部分墙纸设置未恢复，已保留恢复记录。")
    return "已恢复原始 GNOME 墙纸设置。"
