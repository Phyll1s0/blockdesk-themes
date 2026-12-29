"""Freedesktop icon themes with bounded, original vector primitives.

Only explicit desktop-entry IDs are inspected for app icon aliases. No desktop
entry gets rewritten and no arbitrary supplied SVG, icon path, command, or
application logo is read. Unselected and unsupported icons inherit the user's
chosen parent theme (and finally hicolor).
"""
import base64
import configparser
import hashlib
import html
import os
from pathlib import Path
import re
import stat

import archive
import app_registry as registry
import palette

ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,95}\.desktop\Z")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,95}\Z")
THEME_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,63}\Z")
# Fixed vector geometry; never accept externally provided markup.
GLYPHS = {
    "terminal": '<rect x="13" y="17" width="38" height="30" rx="5"/><path d="m21 25 7 7-7 7m12 0h10"/>',
    "editor": '<path d="M20 13h19l9 9v29H20zM39 13v10h9M26 30h15m-15 7h15m-15 7h10"/>',
    "code": '<path d="m24 20-13 12 13 12m16-24 13 12-13 12m-5-28-6 32"/>',
    "folder": '<path d="M11 20h16l5 5h21v23H11zM11 20v-5h15l6 5h19v5"/>',
    "home": '<path d="m11 29 21-16 21 16M17 27v23h30V27M27 50V36h10v14"/>',
    "download": '<path d="M32 13v28M21 30l11 11 11-11M14 44v7h36v-7"/>',
    "picture": '<rect x="11" y="15" width="42" height="34" rx="4"/><circle cx="24" cy="25" r="4"/><path d="m13 44 14-13 9 9 7-7 9 9"/>',
    "music": '<path d="M28 43V17l19-4v26M28 24l19-4"/><ellipse cx="21" cy="44" rx="7" ry="5"/><ellipse cx="40" cy="40" rx="7" ry="5"/>',
    "trash": '<path d="M17 21h30l-3 29H20zM12 21h40M25 18v-5h14v5M28 28v15m8-15v15"/>',
    "drive": '<rect x="11" y="17" width="42" height="30" rx="5"/><path d="M16 37h32M44 42h2m-8 0h2"/>',
    "computer": '<rect x="11" y="15" width="42" height="29" rx="4"/><path d="M11 36h42M32 44v7M22 51h20"/>',
    "globe": '<circle cx="32" cy="32" r="21"/><ellipse cx="32" cy="32" rx="10" ry="21"/><path d="M11 32h42M15 22h34M15 42h34"/>',
    "settings": '<circle cx="32" cy="32" r="12"/><circle cx="32" cy="32" r="4"/><path d="M32 11v7m0 28v7M11 32h7m28 0h7M17 17l5 5m20 20 5 5m0-30-5 5M22 42l-5 5"/>',
    "game": '<path d="M22 22h20c8 0 12 5 13 15 1 9-4 12-10 7l-5-5H24l-5 5c-6 5-11 2-10-7 1-10 5-15 13-15zM20 27v11m-5-6h10m20-3h1m3 5h1"/>',
    "science": '<path d="M27 12h10m-7 0v15L16 47q-1 5 5 5h22q6 0 5-5L34 27V12M24 39h16"/>',
    "book": '<path d="M13 17q11-5 19 3 8-8 19-3v31q-11-5-19 3-8-8-19-3zM32 20v31"/>',
    "grid": '<rect x="13" y="13" width="15" height="15" rx="3"/><rect x="36" y="13" width="15" height="15" rx="3"/><rect x="13" y="36" width="15" height="15" rx="3"/><rect x="36" y="36" width="15" height="15" rx="3"/>',
}
STANDARD = {
    "folder": ("places","folder"), "folder-documents": ("places","editor"),
    "folder-download": ("places","download"), "folder-pictures": ("places","picture"),
    "folder-music": ("places","music"), "user-home": ("places","home"), "user-trash": ("places","trash"),
    "drive-harddisk": ("devices","drive"), "drive-removable-media": ("devices","drive"),
    "computer": ("devices","computer"), "utilities-terminal": ("apps","terminal"),
    "accessories-text-editor": ("apps","editor"), "system-file-manager": ("apps","folder"),
    "preferences-system": ("apps","settings"), "web-browser": ("apps","globe"),
    "multimedia-player": ("apps","music"), "applications-development": ("categories","code"),
    "applications-games": ("categories","game"), "applications-graphics": ("categories","picture"),
    "applications-internet": ("categories","globe"), "applications-office": ("categories","editor"),
    "applications-science": ("categories","science"), "applications-education": ("categories","book"),
    "applications-utilities": ("categories","grid"),
}
CONTEXTS={"places":"Places","devices":"Devices","apps":"Applications","categories":"Categories"}
CATEGORY_ROLES={"TerminalEmulator":"terminal","FileManager":"folder","TextEditor":"editor",
                "Development":"code","Game":"game","Graphics":"picture","AudioVideo":"music",
                "Audio":"music","Video":"picture","Network":"globe","Office":"editor",
                "Science":"science","Education":"book","Settings":"settings","System":"settings",
                "Utility":"grid"}
BLOCKED_ALIAS=re.compile(r"^(dialog-|security-|system-lock|system-shutdown|system-log-out|system-reboot|system-suspend|auth-|password-|network-|battery-|weather-|process-|emblem-|user-)|-symbolic$",re.I)


def need(test,message):
    if not test:
        raise ValueError(message)


def _locations():
    roots=[registry.xdg_root("data")/"applications"]
    roots.extend(Path(p)/"applications" for p in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
                 if p.startswith("/") and ".." not in Path(p).parts)
    return roots[:12]


def desktop_metadata(identifier):
    need(isinstance(identifier,str) and ID.fullmatch(identifier),"Choose an exact safe desktop-entry ID from apps discover.")
    for directory in _locations():
        try:
            fd=registry.open_directory(directory)
        except FileNotFoundError:
            continue
        except OSError:
            continue
        try:
            try:
                info=os.stat(identifier,dir_fd=fd,follow_symlinks=False)
            except FileNotFoundError:
                continue
            need(stat.S_ISREG(info.st_mode) and 0<info.st_size<=65536,"Desktop entry is a symlink, nonregular or oversized.")
            # Pin root and filename; no paths from entry values are followed.
            child=os.open(identifier,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC|os.O_NONBLOCK,dir_fd=fd)
            try:
                before=os.fstat(child);need(stat.S_ISREG(before.st_mode),"Unsafe desktop entry.")
                raw=bytearray()
                while len(raw)<=65536:
                    data=os.read(child,min(65536,65537-len(raw)))
                    if not data:break
                    raw.extend(data)
                after=os.fstat(child)
                need(len(raw)<=65536 and before.st_mtime_ns==after.st_mtime_ns and before.st_ctime_ns==after.st_ctime_ns,
                     "Desktop entry changed while reading.")
            finally:os.close(child)
        finally:os.close(fd)
        parser=configparser.ConfigParser(interpolation=None,strict=False)
        try:
            parser.read_string(raw.decode("utf-8"))
            item=parser["Desktop Entry"]
        except (ValueError,KeyError,UnicodeError,configparser.Error):
            raise ValueError("Desktop entry is not a supported text profile.")
        need(item.get("Type")=="Application" and item.get("Hidden","").lower()!="true" and item.get("NoDisplay","").lower()!="true","Desktop item is not a visible application.")
        icon=item.get("Icon","")
        # Only application-specific, theme-resolved icon names, never universal
        # status names or paths. This also avoids accidental impersonation of
        # system warning/lock/auth UI by a malicious desktop-entry value.
        need(NAME.fullmatch(icon) and not BLOCKED_ALIAS.search(icon) and
             not icon.lower().endswith((".svg",".png",".xpm",".desktop")),"Application uses an absolute, generic or unsafe icon name; keep its original icon.")
        stem=identifier[:-8].lower(); name=icon.lower()
        need(stem==name or stem.endswith("."+name) and "." in name or name.endswith("."+stem) and "." in stem,
             "Icon name is not sufficiently app-specific for automatic aliasing; keep original icon.")
        categories=[c for c in item.get("Categories","").split(";") if c in CATEGORY_ROLES]
        role=next((CATEGORY_ROLES[k] for k in CATEGORY_ROLES if k in categories),"grid")
        return {"desktop_id":identifier,"icon":icon,"role":role,"sha256":hashlib.sha256(raw).hexdigest()}
    raise ValueError("Selected desktop entry was not found in the local XDG applications directories.")


def plan(doc,look,desktop_ids=(),inherit="hicolor",roles=None):
    palette.validate(doc,True)
    need(look in palette.MODES,"Choose light or dark.")
    need(THEME_NAME.fullmatch(inherit),"Parent theme name must be a simple local icon theme identifier.")
    need(len(desktop_ids)<=32 and len(set(desktop_ids))==len(desktop_ids),"Choose up to 32 distinct desktop entries.")
    roles=roles or {}
    need(set(roles)<=set(desktop_ids) and all(v in GLYPHS for v in roles.values()),"Role override must select a known glyph for a selected desktop entry.")
    rows=[]; names=set(STANDARD); ready=True
    for identifier in desktop_ids:
        try:
            info=desktop_metadata(identifier)
            info["role"]=roles.get(identifier,info["role"])
            need(info["icon"] not in names,"Duplicate icon alias or collision with shared desktop icons.")
            names.add(info["icon"]);rows.append(dict(info,status="ready"))
        except (ValueError,OSError) as exc:
            rows.append({"desktop_id":identifier,"status":"blocked","detail":str(exc) if isinstance(exc,ValueError) else "Could not read desktop metadata safely."})
            ready=False
    report={"format":"scene.icon-plan/1","look":look,"palette_sha256":hashlib.sha256(archive.dump(doc)).hexdigest(),
            "inherit":inherit,"standard_icons":len(STANDARD),"aliases":rows,"ready":ready,
            "message":"Read-only plan; selected icons are original category glyphs, not copied app logos. Other icons inherit their native themes."}
    report["digest"]=hashlib.sha256(archive.dump(report)).hexdigest()
    return report


def vector(role,c):
    # Precise palette colors are validated hexadecimal; primitive geometry is
    # fixed. No external href, external CSS, animation script or embedded data.
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">'
            f'<rect x="2" y="2" width="60" height="60" rx="15" fill="{c["base"]}" stroke="{c["accent"]}" stroke-width="2"/>'
            f'<rect x="6" y="6" width="52" height="52" rx="12" fill="{c["surface"]}"/>'
            f'<g stroke="{c["ink"]}" fill="none" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round">{GLYPHS[role]}</g>'
            f'<circle cx="51" cy="13" r="3" fill="{c["signal"]}"/></svg>\n').encode("utf-8")


def export(doc,look,output,desktop_ids=(),inherit="hicolor",roles=None,expect=None):
    report=plan(doc,look,desktop_ids,inherit,roles)
    need(report["ready"],"Icon plan has blocked aliases.")
    need(not desktop_ids or expect==report["digest"],"Use the exact reviewed icons-plan digest to generate selected app icons.")
    output=Path(output).absolute()
    need(not os.path.lexists(output),"Choose a new icon export directory.")
    c=doc[look]
    name="ScenePack-"+look+"-"+report["digest"][:12]
    files={}
    entries=dict(STANDARD)
    for row in report["aliases"]:
        entries[row["icon"]] = ("apps",row["role"])
    folders=[f"scalable/{category}" for category in CONTEXTS]
    parent=inherit+",hicolor" if inherit!="hicolor" else "hicolor"
    index=(f"[Icon Theme]\nName={name}\nComment=ScenePack original semantic icons; selected aliases only\nInherits={parent}\nDirectories="+",".join(folders)+"\n\n")
    for folder in folders:
        ctx=CONTEXTS[folder.split("/")[-1]]
        index+=f"[{folder}]\nSize=48\nContext={ctx}\nType=Scalable\nMinSize=16\nMaxSize=256\n\n"
    files[f"{name}/index.theme"]=index.encode()
    cards=[]
    for key,(context,role) in sorted(entries.items()):
        data=vector(role,c)
        files[f"{name}/scalable/{context}/{key}.svg"]=data
        cards.append(f'<figure><img alt="" src="data:image/svg+xml;base64,{base64.b64encode(data).decode()}"><figcaption>{html.escape(key)}</figcaption><small>{html.escape(role)}</small></figure>')
    title=html.escape(name)
    files["Icon-Preview.html"]=f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'"><title>{title}</title>
<style>body{{margin:0;background:#0a1521;color:#dcebf5;font:16px/1.55 system-ui,sans-serif;padding:clamp(16px,4vw,48px)}}header{{max-width:1000px;margin:auto}}h1{{font-size:36px;margin:0}}p{{max-width:680px;color:#9fbdce}}main{{max-width:1000px;margin:24px auto;display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:14px}}figure{{background:#152638;margin:0;text-align:center;border:1px solid #30465d;border-radius:16px;padding:16px 8px;overflow-wrap:anywhere}}img{{width:68px;height:68px}}figcaption{{font-size:12px}}small{{font-size:11px;color:#9fbdce}}</style>
<header><h1>景匣 · 原生图标主题</h1><p>{title}。原创统一语义图标；未选中的图标继承 {html.escape(parent)}。这只是离线预览，不改变任何实际应用。</p></header><main>{''.join(cards)}</main></html>""".encode()
    files["README.md"]=(f"""# {name}

Freedesktop-compatible inspectable icon theme. Only exported, not installed.
Open Icon-Preview.html offline. Shapes are original semantic glyphs (not app logos).

To try manually as your normal user, copy only the {name} directory to a new
directory ~/.local/share/icons/{name}. Do not replace an existing icon theme.
In your native desktop's Appearance/Icons settings, select the new theme.
If the desktop does not use Freedesktop icon lookups, or the app specifies an
absolute icon path, it may not change. Other icons inherit {parent}.
To restore, select the previous native icon theme first, then remove only your
new {name} directory. No desktop entries, package binaries, panel layout, or
configuration have been changed by this export.
""").encode()
    files["plan.json"]=archive.dump(report)
    files["SHA256.json"]=archive.dump({k:hashlib.sha256(v).hexdigest() for k,v in sorted(files.items())})
    output.parent.mkdir(parents=True,exist_ok=True)
    output.mkdir(mode=0o700)
    for rel,data in sorted(files.items()):
        target=output/rel
        target.parent.mkdir(parents=True,exist_ok=True)
        with target.open("xb") as file:
            file.write(data)
    return {"path":str(output),"theme":name,"icons":len(entries),"aliases":len(desktop_ids),
            "preview":str(output/"Icon-Preview.html"),"message":"Native icon theme exported; no installation or desktop configuration changed."}
