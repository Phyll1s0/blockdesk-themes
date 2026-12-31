"""Export three independent Chrome components from a validated Blockdesk skin."""
import base64
import hashlib
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory

SKILL = Path(__file__).resolve().parents[1]
VERSION = "0.10.0"

def rgb(value):
    return [int(value[i:i+2],16) for i in (1,3,5)]

ICONS = {str(n): f"mark-{n}.png" for n in (16, 32, 48, 128)}

def manifest(folder, data, icons=True):
    if icons:
        data["icons"] = ICONS
        for name in ICONS.values():
            shutil.copyfile(SKILL/"chrome"/"icons"/name, folder/name)
    (folder / "manifest.json").write_text(
        json.dumps(data,ensure_ascii=False,indent=2)+"\n",encoding="utf-8"
    )

def export_chrome(skin, output, orbit_png=None, gallery="auto", browser_image=None, *, icons=True):
    if output.exists() or output.is_symlink():
        raise ValueError("Choose a new directory for the Chrome pack")
    if browser_image is not None:
        png = browser_image
        gallery = "single"
    elif skin["scene"] == "embedded":
        png = base64.b64decode(skin["png"],validate=True)
    else:
        built_in = SKILL.parents[1] / "macos/Resources/Orbit.png"
        if not built_in.is_file():
            built_in = SKILL.parents[1] / "Orbit.png"  # Older checkouts
        installed = Path("/Applications/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/Resources/Orbit.png")
        if not installed.is_file():
            installed = Path("/Applications/湖畔工坊.app/Contents/Resources/Orbit.png")
        src = orbit_png or (built_in if built_in.is_file() else installed)
        if not src.is_file() or src.stat().st_size > 12*1024*1024:
            raise ValueError("For orbit skins, supply --orbit-png /path/to/Orbit.png")
        png = src.read_bytes()
    if not png.startswith(b"\x89PNG\r\n\x1a\n") or png[-8:] != b"IEND\xaeB`\x82":
        raise ValueError("Expected a complete PNG")
    # A custom skin never inherits the bundled artwork just for having the same name.
    collection = gallery == "studio" or (gallery == "auto" and
        hashlib.sha256(png).hexdigest() == "2b4c9c641e69e85d7d89d8c96d1cc70baefa87c62131abcccb3bd669786ba62a")
    art = SKILL/"chrome"/"art"
    name = skin["name"]
    material = skin.get("material","alloy")
    palette = skin["palette"]
    css = ":root {\n"+"".join("  --"+k+": "+v+";\n" for k,v in palette.items())+"}\n"
    c = {k:rgb(v) for k,v in palette.items()}
    colors = {
        "frame":c["base"], "frame_inactive":c["surface"], "toolbar":c["surface"],
        "tab_text":c["accent"], "tab_background_text":c["ink"], "bookmark_text":c["ink"],
        "toolbar_button_icon":c["accent"], "omnibox_background":c["base"], "omnibox_text":c["ink"],
        "ntp_background":c["base"], "ntp_text":c["ink"], "ntp_link":c["accent"]
    }
    output.parent.mkdir(parents=True,exist_ok=True)
    with TemporaryDirectory(dir=output.parent) as temp:
        package = Path(temp)/"bundle"
        theme = package/"theme"
        theme.mkdir(parents=True)
        manifest(theme,{
            "manifest_version":3, "version":VERSION, "name":"Blockdesk · "+name,
            "theme":{"colors":colors, "images":{"theme_ntp_background":"scene.png"},
                     "properties":{"ntp_background_alignment":"center","ntp_background_repeat":"no-repeat"}}
        },icons)
        (theme/"scene.png").write_bytes((art/"teahouse.png").read_bytes() if collection else png)
        for component,label,files in [
            ("newtab","新标签页",["index.html","style.css","tab.js"]),
            ("google-site","Google 搜索外观",["site.css","home.css","results.css"])
        ]:
            template = SKILL/"chrome"/component
            dest = package/component
            dest.mkdir()
            config = json.loads((template/"manifest.json").read_text(encoding="utf-8"))
            config.update(name="Blockdesk · "+name+" · "+label,version=VERSION)
            manifest(dest,config,icons)
            for file in files:
                if file == "index.html":
                    markup = (template/file).read_text(encoding="utf-8")
                    markup = markup.replace("@@MATERIAL@@",material).replace("@@GALLERY@@","on" if collection else "off")
                    if icons:
                        # Chrome uses its generated name tile when a page omits the favicon.
                        tag = '<link rel="icon" type="image/png" sizes="32x32" href="quiet.png">'
                        markup = markup.replace("</title>", "</title>\n  "+tag, 1)
                        shutil.copyfile(SKILL/"chrome/icons/quiet.png",dest/"quiet.png")
                    (dest/file).write_text(markup,encoding="utf-8")
                elif file=="style.css" and not collection:
                    common = (template/file).read_text(encoding="utf-8").split("/* Gallery scenes */")[0]
                    (dest/file).write_text(common,encoding="utf-8")
                else:
                    shutil.copyfile(template/file,dest/file)
            (dest/"palette.css").write_text(css,encoding="utf-8")
            if collection and component=="newtab":
                for src,dst in [("teahouse","scene"),("eclipse","eclipse")]:
                    shutil.copyfile(art/(src+".png"),dest/(dst+".png"))
            elif collection:
                shutil.copyfile(art/"eclipse.png",dest/"scene.png")
            else:
                (dest/"scene.png").write_bytes(png)
        shutil.copyfile(SKILL/"chrome"/"README.md",package/"README.md")
        if output.exists() or output.is_symlink():
            raise ValueError("Destination already exists")
        package.rename(output)
    print("Chrome pack",output)
