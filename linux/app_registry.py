"""App capability registry and local adapter contract, version scene.adapter/1.

Built-in adapters are shipped with public API references. An unfamiliar app is
not 'compatible' just because an executable or a desktop entry was discovered.
Local descriptors are deliberately weaker: existing, explicitly mapped color
strings in a single user-owned XDG config file, no code or arbitrary commands.
"""
import configparser
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
from urllib.parse import urlsplit

import archive
import app_formats as fmt
import palette

FORMAT = "scene.adapter/1"
ID = re.compile(r"[a-z][a-z0-9-]{1,47}\Z")
PART = re.compile(r"[A-Za-z0-9][A-Za-z0-9_. -]{0,95}\Z")
SETTING = re.compile(r"[A-Za-z0-9][A-Za-z0-9_. -]{0,95}\Z")
BASE_ROLES = set(palette.ROLES) | {f"ansi:{n}" for n in range(16)}
SAFE_ROLES = BASE_ROLES | {f"{mode}/{key}" for mode in palette.MODES for key in BASE_ROLES}
SENSITIVE = re.compile(r"(?:^|[._\s/-])(?:auth|credential|password|passwd|secret|token|api|keybinding|command|cmd|exec|shell|script|proxy|remote|ssl|certificate|login|session|autostart|plugin|extensions?|service|systemd|environment|env|url|path)(?:$|[._\s/-])")
DENIED_DIR = {"autostart", "systemd", "gnupg", "gpg", "ssh", "credentials", "keyrings",
              "environment.d", "pulse", "dconf", "dbus-1", "polkit-1", "session", "scenepack",
              "password-store", "security", "oauth", "chromium", "google-chrome", "firefox"}
DESKTOP_LIMIT = 1600
DETAIL_LIMIT = 120


def need(condition, message):
    if not condition:
        raise ValueError(message)


def xdg_root(name):
    fallback = {"config": ".config", "data": ".local/share", "state": ".local/state"}[name]
    supplied = os.environ.get("XDG_" + name.upper() + "_HOME")
    path = Path(supplied) if supplied and Path(supplied).is_absolute() else Path.home()/fallback
    # Never normalize traversal or accept the filesystem root as an XDG home.
    need(path.is_absolute() and str(path) != "/" and ".." not in path.parts,
         "XDG home must be a non-root absolute directory without traversal.")
    return path


def validate_relative(value, kind=None, local=False):
    need(isinstance(value, str) and 1 < len(value) <= 300 and "\\" not in value and
         not value.startswith("/") and "\x00" not in value, "Adapter target must be a relative XDG config path.")
    path = PurePosixPath(value)
    parts = path.parts
    need(str(path) == value and 2 <= len(parts) <= 7 and
         all(PART.fullmatch(part) and part not in (".", "..") for part in parts),
         "Adapter target must be a simple app-scoped path, without traversal or hidden entries.")
    if local:
        need(not any(part.lower() in DENIED_DIR for part in parts[:-1]),
             "Security, session, browser profile, and autostart directories cannot be adapted.")
        endings = {"jsonc": (".json", ".jsonc"), "ini": (".ini", ".conf", ".cfg"), "toml": (".toml",)}
        need(kind in endings and path.suffix.lower() in endings[kind], "Local adapter must target a matching text config format.")
        need(not SENSITIVE.search(_words(path.stem)), "Sensitive configuration filename refused.")
    return path


def _words(text):
    return re.sub(r"(?<=[a-z])(?=[A-Z])", " ", text).lower()


def is_color_path(path):
    if (not isinstance(path, list) or not 1 <= len(path) <= 8 or
        not all(isinstance(p, str) and SETTING.fullmatch(p) for p in path)):
        return False
    words = [_words(p) for p in path]
    if any(SENSITIVE.search(w) for w in words):
        return False
    end = words[-1]
    # Existing values only, plus a color-shaped field or explicit color group.
    shaped = re.search(r"(^|[._\s-])(colou?r|bg|fg|background|foreground|accent|text|cursor|border|selection|highlight|fill|link|shadow|outline|surface|ink)(?:$|[._\s-])", end)
    group = any(w in {"colors", "colours", "palette", "color scheme", "colorscheme"} for w in words[:-1])
    return bool(shaped or group)


def _metadata(spec, local):
    need(isinstance(spec, dict), "Expected a declarative adapter object.")
    required = {"format", "id", "name", "parser", "targets", "bindings", "documentation", "detect", "policy"}
    need(set(spec) == required and spec["format"] == FORMAT, "Adapter schema is not scene.adapter/1.")
    need(isinstance(spec["id"], str) and ID.fullmatch(spec["id"]), "Invalid adapter ID.")
    if local:
        need(spec["id"].startswith("local-"), "Local adapters use a local-* ID.")
    else:
        need(not spec["id"].startswith("local-"), "Reserved local adapter prefix.")
    name = spec["name"]
    need(isinstance(name, str) and 1 <= len(name) <= 80 and all(ord(ch) >= 32 for ch in name), "Invalid adapter name.")
    parser = spec["parser"]
    need(parser in ("jsonc", "ini", "toml", "kitty", "ghostty", "foot-ini"), "Unsupported adapter parser.")
    if local:
        need(parser in ("jsonc", "ini", "toml") and spec["policy"] == "existing-colors",
             "Local adapters can only edit existing structured hexadecimal color fields.")
    else:
        need(spec["policy"] in ("upsert-colors", "managed-block", "existing-colors"), "Invalid built-in policy.")
    urls = spec["documentation"]
    need(isinstance(urls, list) and 1 <= len(urls) <= 4, "At least one HTTPS documentation link is required.")
    for u in urls:
        need(isinstance(u, str) and len(u) <= 400 and "\r" not in u and "\n" not in u, "Invalid documentation URL.")
        p = urlsplit(u)
        need(p.scheme == "https" and p.hostname and not p.username and not p.password, "Documentation must be HTTPS.")
    det = spec["detect"]
    need(isinstance(det, dict) and set(det) == {"binaries", "desktop_ids"}, "Invalid detection hints.")
    for key, values in det.items():
        need(isinstance(values, list) and len(values) <= 12 and
             all(isinstance(v, str) and re.fullmatch(r"[A-Za-z0-9_.-]{1,96}", v) for v in values) and len(set(values)) == len(values),
             "Detection hints must be simple executable names or desktop IDs.")
    targets = spec["targets"]
    need(isinstance(targets, list) and 1 <= len(targets) <= 4 and all(isinstance(t,str) for t in targets) and len(set(targets)) == len(targets),
         "Invalid target candidates.")
    if local:
        need(len(targets) == 1, "Local adapter must bind one explicitly chosen config file.")
    for target in targets:
        validate_relative(target, parser, local)
    bindings = spec["bindings"]
    need(isinstance(bindings, list) and 1 <= len(bindings) <= 96, "Invalid color binding count.")
    seen = set()
    for b in bindings:
        need(isinstance(b, dict) and set(b) == {"path", "role", "encoding"}, "Invalid color mapping.")
        path = b["path"]
        need(isinstance(path, list) and 1 <= len(path) <= 8 and
             all(isinstance(p, str) and 1 <= len(p) <= 96 for p in path) and tuple(path) not in seen,
             "Invalid or duplicate mapping path.")
        need(isinstance(b["role"], str) and b["role"] in SAFE_ROLES and
             b["encoding"] in ("hex", "bare", "rgb", "preserve"), "Invalid palette role or color encoding.")
        if local:
            need(is_color_path(path) and b["encoding"] == "preserve", "Local adapter may only edit recognized existing hex color fields.")
            if parser == "ini":
                need(len(path) == 2 and all(fmt.PLAIN.fullmatch(p) for p in path), "INI mapping needs section and key.")
            if parser == "toml":
                need(len(path) >= 2 and all(fmt.PLAIN.fullmatch(p) for p in path), "TOML mapping needs a simple section and key.")
        seen.add(tuple(path))
    # No overlapping paths such as a and a.b.
    need(not any(len(k) < len(other) and other[:len(k)] == k for k in seen for other in seen),
         "Color paths must not overlap.")
    return spec


def bind(path, role, encoding="hex"):
    return {"path": path if isinstance(path, list) else [path], "role": role, "encoding": encoding}


def builtin(identifier, name, parser, targets, bindings, docs, bins=(), desktop=(), policy="upsert-colors"):
    return _metadata(dict(format=FORMAT, id=identifier, name=name, parser=parser, targets=list(targets),
                          bindings=bindings, documentation=list(docs), detect={"binaries": list(bins),
                          "desktop_ids": list(desktop)}, policy=policy), False)


def terminal_bindings(kind):
    if kind == "kitty":
        mapping = {"foreground": "ink", "background": "base", "cursor": "accent", "cursor_text_color": "base",
                   "selection_background": "accent", "selection_foreground": "base", "active_border_color": "accent",
                   "inactive_border_color": "surface", "active_tab_background": "accent", "active_tab_foreground": "base",
                   "inactive_tab_background": "surface", "inactive_tab_foreground": "ink"}
        return [bind(k, v) for k, v in mapping.items()]+[bind(f"color{i}", f"ansi:{i}") for i in range(16)]
    mapping = {"foreground": "ink", "background": "base", "cursor-color": "accent", "cursor-text": "base",
               "selection-background": "accent", "selection-foreground": "base"}
    return [bind(k,v) for k,v in mapping.items()]+[bind(f"palette:{i}", f"ansi:{i}") for i in range(16)]


ANSI_NAMES = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
THEME_MAP = {
    "foreground": "ink", "focusBorder": "accent", "editor.background": "base", "editor.foreground": "ink",
    "editorCursor.foreground": "accent", "editorLineNumber.foreground": "signal",
    "editorLineNumber.activeForeground": "ink", "editor.selectionBackground": "accent",
    "editor.selectionForeground": "base", "editor.lineHighlightBackground": "surface",
    "sideBar.background": "surface", "sideBar.foreground": "ink", "sideBarSectionHeader.background": "base",
    "sideBarSectionHeader.foreground": "ink", "activityBar.background": "surface", "activityBar.foreground": "ink",
    "activityBarBadge.background": "accent", "activityBarBadge.foreground": "base", "statusBar.background": "surface",
    "statusBar.foreground": "ink", "titleBar.activeBackground": "surface", "titleBar.activeForeground": "ink",
    "tab.activeBackground": "base", "tab.activeForeground": "ink", "tab.inactiveBackground": "surface",
    "tab.inactiveForeground": "ink", "panel.background": "base", "panel.border": "accent",
    "terminal.background": "base", "terminal.foreground": "ink", "terminalCursor.foreground": "accent",
    "terminal.selectionBackground": "accent", "terminal.selectionForeground": "base",
    "input.background": "base", "input.foreground": "ink", "button.background": "accent",
    "button.foreground": "base", "list.activeSelectionBackground": "accent", "list.activeSelectionForeground": "base",
    "list.hoverBackground": "surface", "badge.background": "accent", "badge.foreground": "base",
}
VS_DOCS = ("https://code.visualstudio.com/api/references/theme-color", "https://code.visualstudio.com/docs/configure/settings")
def editor_bindings():
    return [bind(["workbench.colorCustomizations", key], role) for key, role in THEME_MAP.items()] + [
        bind(["workbench.colorCustomizations", "terminal.ansi"+name], f"ansi:{i}")
        for i, name in enumerate((*[n.title() for n in ANSI_NAMES], *["Bright"+n.title() for n in ANSI_NAMES]))]


ALACRITTY = [bind(["colors", "primary", "background"],"base"), bind(["colors", "primary", "foreground"],"ink"),
             bind(["colors", "cursor", "cursor"],"accent"), bind(["colors", "cursor", "text"],"base"),
             bind(["colors", "selection", "text"],"base"), bind(["colors", "selection", "background"],"accent")]
ALACRITTY += [bind(["colors", "normal" if i < 8 else "bright", ANSI_NAMES[i%8]], f"ansi:{i}") for i in range(16)]

def foot_bindings(section, prefix=""):
    names={"foreground":"ink","background":"base","selection-background":"accent","selection-foreground":"base"}
    return [bind([section,k],prefix+v,"bare") for k,v in names.items()]+[
        bind([section,("regular" if i<8 else "bright")+str(i%8)],prefix+f"ansi:{i}","bare") for i in range(16)]

BUILTINS = {
    row["id"]: row for row in (
        builtin("kitty", "Kitty", "kitty", ("kitty/kitty.conf",), terminal_bindings("kitty"),
                ("https://sw.kovidgoyal.net/kitty/conf/", "https://sw.kovidgoyal.net/kitty/conf/#color-scheme"),
                ("kitty",), ("kitty.desktop",), "managed-block"),
        builtin("ghostty", "Ghostty", "ghostty", ("ghostty/config.ghostty", "ghostty/config"), terminal_bindings("ghostty"),
                ("https://ghostty.org/docs/config/reference", "https://ghostty.org/docs/features/theme"),
                ("ghostty",), ("com.mitchellh.ghostty.desktop",), "managed-block"),
        builtin("alacritty", "Alacritty", "toml", ("alacritty/alacritty.toml",), ALACRITTY,
                ("https://github.com/alacritty/alacritty/blob/master/extra/man/alacritty.5.scd",),
                ("alacritty",), ("Alacritty.desktop", "alacritty.desktop")),
        builtin("rio", "Rio Terminal (inline colors)", "toml", ("rio/config.toml",),
                [bind(["colors", "background"],"base"),bind(["colors", "foreground"],"ink"),
                 bind(["colors", "cursor"],"accent")],
                ("https://rioterm.com/docs/config","https://rioterm.com/docs/default-colors"),
                ("rio",), ("rio.desktop","com.raphaelamorim.rio.desktop")),
        builtin("foot", "Foot (legacy [colors])", "foot-ini", ("foot/foot.ini",), foot_bindings("colors"),
                ("https://manpages.debian.org/trixie/foot/foot.ini.5.en.html",),
                ("foot",), ("foot.desktop", "foot-server.desktop")),
        builtin("foot-dual", "Foot (dual light/dark config)", "foot-ini", ("foot/foot.ini",),
                foot_bindings("colors-dark","dark/")+foot_bindings("colors-light","light/"),
                ("https://manpages.debian.org/testing/foot/foot.ini.5.en.html",),
                ("foot",), ("foot.desktop", "foot-server.desktop")),
        builtin("vscode", "Visual Studio Code", "jsonc", ("Code/User/settings.json",), editor_bindings(), VS_DOCS,
                ("code",), ("code.desktop", "code-url-handler.desktop")),
        builtin("vscodium", "VSCodium", "jsonc", ("VSCodium/User/settings.json",), editor_bindings(), VS_DOCS,
                ("codium",), ("codium.desktop", "vscodium.desktop")),
        builtin("cursor", "Cursor", "jsonc", ("Cursor/User/settings.json",), editor_bindings(),
                (*VS_DOCS, "https://cursor.com/changelog/page/17"), ("cursor",), ("cursor.desktop",)),
    )
}
# These adapters intentionally export named data, not apply settings silently.
EXPORT_ONLY = {
    "konsole": {"name": "Konsole", "desktop_ids": ["org.kde.konsole.desktop"], "binaries": ["konsole"],
                "documentation": ["https://docs.kde.org/stable_kf6/en/konsole/konsole/profiles.html"],
                "scope": "color-scheme file; choose profile appearance manually"},
    "plasma": {"name": "KDE Plasma", "desktop_ids": [], "binaries": ["plasmashell", "plasma-apply-colorscheme"],
               "documentation": ["https://develop.kde.org/docs/plasma/theme/theme-details/"],
               "scope": "KDE color scheme; import and choose in System Settings"},
    "waybar": {"name": "Waybar", "desktop_ids": [], "binaries": ["waybar"],
               "documentation": ["https://github.com/Alexays/Waybar/blob/master/man/waybar-styles.5.scd.in"],
               "scope": "GTK CSS overlay; inspect and select/import manually"},
    "neovim": {"name": "Neovim / Vim", "desktop_ids": ["nvim.desktop", "vim.desktop"], "binaries": ["nvim", "vim"],
               "documentation": ["https://neovim.io/doc/user/syntax.html#%3Acolorscheme"],
               "scope": "trusted colorscheme file; opt-in manual :colorscheme"},
    "gtk3": {"name": "GTK3 applications", "desktop_ids": [], "binaries": [],
             "documentation": ["https://docs.gtk.org/gtk3/css-overview.html"],
             "scope": "scoped color stylesheet; manual use, not GTK4/libadwaita override"},
}


def _read_small_regular(path, maximum=65536):
    fd = os.open(path, os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC)
    try:
        info = os.fstat(fd)
        need(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= maximum,
             "Expected a bounded non-symlink regular file.")
        data = bytearray()
        while len(data) <= maximum:
            chunk = os.read(fd, min(65536, maximum + 1 - len(data)))
            if not chunk:
                break
            data.extend(chunk)
        after = os.fstat(fd)
        need(len(data) <= maximum and (info.st_size, info.st_ctime_ns, info.st_mtime_ns) ==
             (after.st_size, after.st_ctime_ns, after.st_mtime_ns), "File changed while being read.")
        return bytes(data)
    finally:
        os.close(fd)


def parse_descriptor(path):
    try:
        return _metadata(fmt.Jsonc(_read_small_regular(path).decode("utf-8")).root.value, True)
    except (OSError, UnicodeError) as exc:
        raise ValueError("Local adapter file cannot be read safely.") from exc


def registry(paths=()):
    result = dict(BUILTINS)
    for path in paths:
        item = parse_descriptor(Path(path))
        need(item["id"] not in result and item["id"] not in EXPORT_ONLY, "Duplicate or reserved adapter ID.")
        result[item["id"]] = item
    return result


def color_map(doc, mode):
    values = dict(doc[mode])
    values.update({f"ansi:{i}": color for i, color in enumerate(palette.ansi_colors(values, mode))})
    for alternative in palette.MODES:
        mapped=dict(doc[alternative])
        mapped.update({f"ansi:{i}": c for i,c in enumerate(palette.ansi_colors(mapped,alternative))})
        values.update({alternative+"/"+k:v for k,v in mapped.items()})
    return values


def edit(spec, data, colors):
    if spec["id"]=="rio":
        text,_=fmt.decode(data)
        tree=fmt.parse("toml",text)
        need(not os.environ.get("RIO_CONFIG_HOME"),"Rio custom RIO_CONFIG_HOME is set; automatic config selection refused.")
        need("theme" not in tree and "adaptive-theme" not in tree and "platform" not in tree and
             "platforms" not in tree,"Rio theme/adaptive/platform override detected; retain existing appearance or select manually.")
    if spec["parser"]=="foot-ini":
        text,_=fmt.decode(data)
        tree=fmt.parse("foot-ini",text)
        need(not re.search(r"(?m)^\s*include\s*=",text),"Foot include may override the profile; review the included theme manually.")
        legacy="colors" in tree
        dual=bool({"colors-light","colors-dark"}&set(tree))
        need((legacy and not dual and spec["id"]=="foot") or (dual and not legacy and spec["id"]=="foot-dual"),
             "Foot color-section variant not established. Choose the adapter matching an existing [colors] or [colors-dark/light] section.")
    if spec["policy"] == "managed-block":
        return fmt.managed(data, spec["parser"], spec["id"], spec["bindings"], colors)
    return fmt.structured(data, spec["parser"], spec["bindings"], colors,
                          existing_only=spec["policy"] == "existing-colors")


def _owned(info, kind, want_uid):
    return kind(info.st_mode) and info.st_uid == want_uid and not info.st_mode & 0o022


def open_directory(path, *, owner_from=None):
    """Open a pinned descriptor along a no-symlink absolute path.
    Directories under owner_from must be private to the current user. Parents
    such as /tmp or /home may be system-owned; never follow a symlink.
    """
    path = Path(path)
    need(path.is_absolute() and ".." not in path.parts, "Unsafe absolute directory.")
    fd = os.open("/", os.O_RDONLY|os.O_DIRECTORY|os.O_CLOEXEC)
    traversed = Path("/")
    try:
        for part in path.parts[1:]:
            child = os.open(part, os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC, dir_fd=fd)
            os.close(fd)
            fd = child
            traversed /= part
            if owner_from is not None and (traversed == owner_from or owner_from in traversed.parents):
                need(_owned(os.fstat(fd), stat.S_ISDIR, os.getuid()), "Config directory ownership or permissions are unsafe.")
        return fd
    except BaseException:
        os.close(fd)
        raise


def open_parent(root, relative):
    path = validate_relative(relative)
    absolute_parent = root.joinpath(*path.parts[:-1])
    return open_directory(absolute_parent, owner_from=root), path.name


def read_config(root, relative):
    """Return bytes and file metadata; never return config text in public reports."""
    fd, name = open_parent(root, relative)
    try:
        filefd = os.open(name, os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC, dir_fd=fd)
        try:
            info = os.fstat(filefd)
            need(_owned(info, stat.S_ISREG, os.getuid()) and info.st_nlink == 1 and info.st_size <= fmt.MAX_FILE,
                 "Config must be a user-owned, non-shared regular file below 512 KiB.")
            buf = bytearray()
            while len(buf) <= fmt.MAX_FILE:
                chunk = os.read(filefd, min(65536, fmt.MAX_FILE+1-len(buf)))
                if not chunk:
                    break
                buf.extend(chunk)
            after = os.fstat(filefd)
            need(len(buf) <= fmt.MAX_FILE and
                 (info.st_ino, info.st_dev, info.st_size, info.st_mtime_ns, info.st_ctime_ns) ==
                 (after.st_ino, after.st_dev, after.st_size, after.st_mtime_ns, after.st_ctime_ns),
                 "Config changed while being read.")
            return bytes(buf), {"mode": stat.S_IMODE(info.st_mode), "sha256": hashlib.sha256(buf).hexdigest(),
                                "size": len(buf), "device": info.st_dev, "inode": info.st_ino}
        finally:
            os.close(filefd)
    finally:
        os.close(fd)


def detect_config(root, relative):
    # Read no bytes. This is only an existence/ownership hint, not validation.
    try:
        fd, name = open_parent(root, relative)
        try:
            info = os.stat(name, dir_fd=fd, follow_symlinks=False)
            return "present" if (_owned(info, stat.S_ISREG, os.getuid()) and info.st_nlink==1 and
                                 info.st_size<=fmt.MAX_FILE) else "unsafe"
        finally:
            os.close(fd)
    except FileNotFoundError:
        return "missing"
    except (OSError, ValueError):
        return "unsafe"


def select_target(spec, root, target=None):
    states = {p: detect_config(root, p) for p in spec["targets"]}
    if target is not None:
        need(target in states, "Selected target is not a documented candidate for this adapter.")
        need(states[target] == "present", "Selected config is absent or unsafe.")
        return target
    ready = [p for p, st in states.items() if st == "present"]
    need(len(ready) == 1 and all(st != "unsafe" for st in states.values()),
         "Config missing, unsafe, or ambiguous; choose an existing documented target with --target.")
    return ready[0]


def desktop_entries():
    # Freedesktop desktop entries are data; no Exec, TryExec, DBusActivatable,
    # user command or URL is evaluated. No recursive scan of personal files.
    roots = [xdg_root("data")/"applications"]
    system = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    roots += [Path(p)/"applications" for p in system.split(":") if p.startswith("/") and ".." not in Path(p).parts]
    found = {}
    count = 0
    for root in roots[:12]:
        try:
            if root.is_symlink() or not root.is_dir():
                continue
            # Exported flatpak desktop files frequently link elsewhere. Do not
            # follow these by default; report the limited discovery coverage.
            for path in sorted(root.glob("*.desktop")):
                count += 1
                if count > DESKTOP_LIMIT:
                    return found, True
                if path.name in found or not re.fullmatch(r"[A-Za-z0-9_.-]{1,96}\.desktop", path.name):
                    continue
                try:
                    info = path.lstat()
                    if not stat.S_ISREG(info.st_mode) or info.st_size > 65536:
                        continue
                    parser = configparser.ConfigParser(interpolation=None, strict=False)
                    parser.read_string(_read_small_regular(path).decode("utf-8", errors="replace"))
                    entry = parser["Desktop Entry"]
                    if entry.get("Type") != "Application" or entry.get("Hidden","").lower()=="true":
                        found[path.name] = None
                        continue
                    name = "".join(ch for ch in entry.get("Name",path.stem) if ch.isprintable())[:120]
                    found[path.name] = name
                except (OSError, ValueError, KeyError, configparser.Error):
                    continue
        except OSError:
            continue
    return found, False


def discover(adapters, root=None, which=None):
    root = root or xdg_root("config")
    which = which or shutil.which
    entries, limited = desktop_entries()
    rows = []
    mapped = set()
    for identifier, spec in sorted(adapters.items()):
        hints = spec["detect"]
        ids = [d for d in hints["desktop_ids"] if entries.get(d)]
        mapped.update(ids)
        bins = [b for b in hints["binaries"] if which(b)]
        configs = [{"path": p, "status": detect_config(root, p)} for p in spec["targets"]]
        ready = sum(c["status"]=="present" for c in configs)
        status = "config-hint" if ready == 1 and not any(c["status"]=="unsafe" for c in configs) else (
            "needs-target" if ready or any(c["status"]=="unsafe" for c in configs) else "not-configured")
        rows.append({"id": identifier, "name": spec["name"], "detected": bool(ids or bins or ready),
                     "desktop_ids": ids, "binaries": bins, "configs": configs, "status": status,
                     "scope": "local-profile" if identifier.startswith("local-") else "color-config",
                     "documentation": spec["documentation"], "parser": spec["parser"],
                     "note": "Detection is only a hint; plan validates the selected config and color schema."})
    for identifier, spec in sorted(EXPORT_ONLY.items()):
        ids = [d for d in spec["desktop_ids"] if entries.get(d)]
        mapped.update(ids)
        bins = [b for b in spec["binaries"] if which(b)]
        rows.append({"id": identifier, "name": spec["name"], "detected": bool(ids or bins),
                     "desktop_ids": ids, "binaries": bins, "configs": [], "status": "export-only",
                     "scope": spec["scope"], "documentation": spec["documentation"],
                     "note": "No automatic activation or configuration writes."})
    unknown = [{"desktop_id": d, "name": n, "status": "unmapped",
                "note": "No tested adapter. Choose its documented color config explicitly and create a local profile."}
               for d, n in sorted(entries.items()) if n and d not in mapped]
    return {"format": "scene.discovery/1", "config_root": str(root), "adapters": rows,
            "unmapped": unknown, "desktop_scan_capped": limited,
            "message": "Read-only detection. No app launched; no configuration file contents read."}


def inspect_local(target, parser, root=None):
    validate_relative(target, parser, local=True)
    data, meta = read_config(root or xdg_root("config"), target)
    candidates = fmt.color_candidates(data, parser, is_color_path)
    return {"target": target, "parser": parser, "sha256": meta["sha256"],
            "candidates": candidates, "message": "Only recognized hex color fields are reported. No changes made."}


def create_local(identifier, name, target, parser, bindings, docs, binary=None, desktop_id=None, root=None):
    spec = _metadata({"format": FORMAT, "id": identifier, "name": name, "parser": parser, "targets": [target],
                      "bindings": [bind(p, v, "preserve") for p,v in bindings],
                      "documentation": docs, "detect": {"binaries": [binary] if binary else [],
                      "desktop_ids": [desktop_id] if desktop_id else []}, "policy": "existing-colors"}, True)
    read = inspect_local(target, parser, root)
    found = {tuple(candidate["path"]) for candidate in read["candidates"]}
    need(all(tuple(b["path"]) in found for b in spec["bindings"]),
         "Each mapping must match an existing hexadecimal color candidate in the selected fixture.")
    return spec


def check_local(spec, root=None):
    inspection = inspect_local(spec["targets"][0], spec["parser"], root)
    present = {tuple(x["path"]) for x in inspection["candidates"]}
    need(all(tuple(b["path"]) in present for b in spec["bindings"]), "Target color schema no longer matches the local profile.")
    return {"id": spec["id"], "target": spec["targets"][0], "mappings": len(spec["bindings"]),
            "status": "fixture-validated", "documentation": spec["documentation"],
            "message": "The local file matches this restricted mapping. This does not establish runtime app compatibility."}
