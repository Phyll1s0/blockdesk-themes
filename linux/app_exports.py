"""Deterministic themed assets for app formats with public customization APIs.
Exports are local reviewable files and never install or activate a theme.
"""
import hashlib
import json
import os
from pathlib import Path
import tempfile

import archive
import app_formats as fmt
import app_registry as registry
import palette


def need(test, message):
    if not test:
        raise ValueError(message)


def rgb(color):
    return ",".join(str(i) for i in palette.rgb(color))


def konsole_scheme(c, mode, identity):
    # Konsole uses KConfig INI groups [Background], [Foreground], [Color0..7]
    # and ColorNIntense. Format from the upstream ColorScheme source and
    # shipped palettes, all colors are RGB triples.
    sections = {"General":{"Description":f"ScenePack {mode.title()} {identity}","Opacity":"1",
                           "Wallpaper":""},
                "Background":{"Color":rgb(c["base"])}, "BackgroundIntense":{"Color":rgb(c["surface"])},
                "Foreground":{"Color":rgb(c["ink"])}, "ForegroundIntense":{"Color":rgb(c["ink"])}}
    for i in range(16):
        sections[f"Color{i%8}"+("Intense" if i>=8 else "")]={"Color":rgb(c[f"ansi:{i}"])}
    return ini(sections)


def ini(sections):
    return "".join(f"[{name}]\n"+"".join(f"{key}={value}\n" for key,value in values.items())+"\n"
                   for name,values in sections.items())


def plasma_scheme(c, mode, identity):
    sections = {"General":{"Name":f"ScenePack {mode.title()} {identity}","ColorScheme":f"ScenePack{mode.title()}{identity}"},
                "KDE":{"contrast":"4"}}
    # Explicit roles rather than global config replacement. Selection has
    # inverted text to retain the contrast guarantees of the input palette.
    roles = {"View":("base","surface","ink"),"Window":("surface","base","ink"),
             "Button":("surface","base","ink"),"Selection":("accent","signal","base"),
             "Tooltip":("surface","base","ink"),"Complementary":("base","surface","ink"),
             "Header":("surface","base","ink")}
    for group,(bg,alt,fg) in roles.items():
        # Only use alternate backgrounds whose contrast was checked.
        if group=="Selection":
            link=visited=negative=neutral=positive=c["base"]
            decoration=c["base"]
        else:
            link=c["accent"]; visited=c["signal"]; negative=c["ansi:9"]; neutral=c["ansi:11"]; positive=c["ansi:10"]
            decoration=c["accent"]
        sections["Colors:"+group]={
            "BackgroundNormal":rgb(c[bg]),"BackgroundAlternate":rgb(c[alt]),"ForegroundNormal":rgb(c[fg]),
            "ForegroundInactive":rgb(c[fg]),"ForegroundActive":rgb(link),"ForegroundLink":rgb(link),
            "ForegroundVisited":rgb(visited),"ForegroundNegative":rgb(negative),"ForegroundNeutral":rgb(neutral),
            "ForegroundPositive":rgb(positive),"DecorationFocus":rgb(decoration),"DecorationHover":rgb(decoration)}
    sections["WM"]={"activeBackground":rgb(c["surface"]),"activeForeground":rgb(c["ink"]),
                    "inactiveBackground":rgb(c["base"]),"inactiveForeground":rgb(c["ink"])}
    return ini(sections)


def waybar_css(c):
    return f"""/* ScenePack GTK3 color overlay. Existing modules/layout are untouched.
   Review selectors, use as a separate stylesheet, or import into your own CSS. */
@define-color scenepack_base {c['base']};
@define-color scenepack_surface {c['surface']};
@define-color scenepack_ink {c['ink']};
@define-color scenepack_accent {c['accent']};
@define-color scenepack_signal {c['signal']};
window#waybar {{ background-color: @scenepack_base; color: @scenepack_ink; }}
window#waybar button {{ color: @scenepack_ink; }}
window#waybar button:hover {{ background-color: @scenepack_surface; color: @scenepack_ink; }}
#workspaces button.active, #workspaces button.focused {{ background-color: @scenepack_accent; color: @scenepack_base; }}
#clock, #battery, #network, #pulseaudio, #tray {{ color: @scenepack_ink; }}
#battery.critical {{ color: @scenepack_signal; }}
tooltip {{ background-color: @scenepack_surface; color: @scenepack_ink; }}
tooltip label {{ color: @scenepack_ink; }}
"""


def gtk_css(c):
    # This is deliberately NOT an automatic ~/.config/gtk-3.0/gtk.css patch.
    # Users may scope the CSS in their own theme; libadwaita is not a target.
    return f"""/* Optional, GTK3-only stylesheet; preview before using in an app theme. */
@define-color scenepack_base {c['base']};
@define-color scenepack_surface {c['surface']};
@define-color scenepack_accent {c['accent']};
@define-color scenepack_ink {c['ink']};
@define-color scenepack_signal {c['signal']};
window {{ background-color: @scenepack_base; color: @scenepack_ink; }}
headerbar {{ background-color: @scenepack_surface; color: @scenepack_ink; }}
button {{ color: @scenepack_ink; }}
button:checked {{ background-color: @scenepack_accent; color: @scenepack_base; }}
entry {{ background-color: @scenepack_surface; color: @scenepack_ink; }}
selection {{ background-color: @scenepack_accent; color: @scenepack_base; }}
"""


def vim_theme(c, mode, identifier):
    # Fixed syntax, only validated colors and generated ID. No executable
    # paths, mappings, imports, shell, remote commands, or startup config.
    lines = ['" ScenePack: trusted fixed color-only Vim/Neovim colorscheme.',
             "hi clear", "if exists('syntax_on')", "  syntax reset", "endif",
             f"set background={mode}", f"let g:colors_name = '{identifier.replace('-', '_')}'"]
    groups = {"Normal":("ink","base"),"NormalFloat":("ink","surface"),"FloatBorder":("accent","surface"),
              "Comment":("signal","NONE"),"String":("ansi:10","NONE"),"Number":("signal","NONE"),
              "Identifier":("accent","NONE"),"Statement":("ansi:13","NONE"),"Function":("ansi:12","NONE"),
              "Type":("ansi:14","NONE"),"Constant":("signal","NONE"),"Visual":("base","accent"),
              "CursorLine":("ink","surface"),"LineNr":("signal","base"),"CursorLineNr":("accent","surface"),
              "StatusLine":("base","accent"),"StatusLineNC":("ink","surface"),"Pmenu":("ink","surface"),
              "PmenuSel":("base","accent"),"Search":("base","signal"),"ErrorMsg":("ansi:9","base")}
    for group,(fg,bg) in groups.items():
        lines.append(f"hi {group} guifg={c[fg]} guibg={c[bg] if bg!='NONE' else 'NONE'} gui=NONE")
    return "\n".join(lines)+"\n"


def alacritty_theme(c):
    return ('[colors.primary]\nbackground = "'+c["base"]+'"\nforeground = "'+c["ink"]+'"\n\n'+
            '[colors.cursor]\ntext = "'+c["base"]+'"\ncursor = "'+c["accent"]+'"\n\n'+
            '[colors.selection]\ntext = "'+c["base"]+'"\nbackground = "'+c["accent"]+'"\n\n'+
            "".join(f"[colors.{mode}]\n"+"".join(f'{key} = "{c[f"ansi:{i+offset}"]}"\n'
                    for i,key in enumerate(registry.ANSI_NAMES))+"\n" for mode,offset in (("normal",0),("bright",8))))


def foot_theme(c,section):
    mapping={"foreground":"ink","background":"base","selection-background":"accent","selection-foreground":"base"}
    return "["+section+"]\n"+"".join(f"{k}={c[v][1:]}\n" for k,v in mapping.items())+"".join(f"{'regular' if i<8 else 'bright'}{i%8}={c[f'ansi:{i}'][1:]}\n" for i in range(16))+"\n"


def ghostty_theme(c):
    mapping={"foreground":"ink","background":"base","cursor-color":"accent","cursor-text":"base",
             "selection-background":"accent","selection-foreground":"base"}
    return "# ScenePack color-only theme\n"+"".join(f"{key} = {c[role]}\n" for key,role in mapping.items())+\
           "".join(f"palette = {i}={c[f'ansi:{i}']}\n" for i in range(16))


def export(doc, output):
    doc=palette.validate(doc,require_readable=True)
    output=Path(output).absolute()
    need(not os.path.lexists(output),"Choose a new export directory; existing files are never overwritten.")
    identity=hashlib.sha256(archive.dump(doc)).hexdigest()[:12]
    files={"palette.json":archive.dump(doc)}
    for name in palette.MODES:
        c=registry.color_map(doc,name)
        suffix=f"{name}-{identity}"
        files[f"kitty/{name}.conf"]=palette.kitty_theme(doc[name],name).encode()
        files[f"ghostty/{name}.conf"]=ghostty_theme(c).encode()
        files[f"foot/{name}.ini"]=foot_theme(c,"colors").encode()
        files[f"alacritty/{name}.toml"]=alacritty_theme(c).encode()
        files[f"konsole/ScenePack-{suffix}.colorscheme"]=konsole_scheme(c,name,identity).encode()
        files[f"plasma/ScenePack-{suffix}.colors"]=plasma_scheme(c,name,identity).encode()
        files[f"waybar/style-{name}.css"]=waybar_css(c).encode()
        files[f"gtk3/style-{name}.css"]=gtk_css(c).encode()
        files[f"neovim/colors/scenepack_{name}_{identity}.vim"]=vim_theme(c,name,f"scenepack_{name}_{identity}").encode()
        files[f"vscode/themes/{name}-color-theme.json"]=archive.dump(palette.vscode_theme(doc[name],name))
    files["foot/dual.ini"]="".join(foot_theme(registry.color_map(doc,mode),"colors-"+mode) for mode in palette.MODES).encode()
    entries=[{"label":f"ScenePack {name.title()} {identity}","uiTheme":"vs" if name=="light" else "vs-dark",
              "path":f"./themes/{name}-color-theme.json"} for name in palette.MODES]
    files["vscode/package.json"]=archive.dump({"name":"scenepack-colors-"+identity,"displayName":"ScenePack Colors",
          "publisher":"scenepack-local","version":"1.0.0","engines":{"vscode":"^1.74.0"},"categories":["Themes"],
          "contributes":{"themes":entries}})
    files["README.md"]=(f"""# ScenePack · cross-app theme bundle ({identity})

The same light/dark palette produces 10 native color formats. No configuration,
extension, theme or login setting was installed. These files do not contain
credentials, personal config, arbitrary commands from the pack, or remote URLs.

| Output | How to use after review |
|---|---|
| kitty | Copy the desired color-only file / include using Kitty's normal config, or use apps plan/apply. |
| ghostty | Use as a named theme through Ghostty's documented theme directory; direct config color keys may override it. |
| foot | Select legacy single-mode or modern dual-section style matching your installed version. |\n| alacritty | Review/merge colors or use apps plan; later explicit colors override imported themes. |
| vscode | Load the pure-data theme extension with Extension Development Host; choose the named theme. VS Code-derived editors may differ. |
| konsole | Import/install the .colorscheme using the profile Appearance UI, then select it. |
| plasma | Import the .colors via KDE System Settings > Colors. Choose the previous scheme to revert. |
| waybar | Review as an optional GTK3 stylesheet/overlay. Do not overwrite your existing bar stylesheet or layout. |
| gtk3 | Optional CSS, scoped by user in a GTK3 theme. Not a universal GTK4/libadwaita recoloring mechanism. |
| neovim | Review the fixed color-only .vim file, place it in your own colors/ directory, choose colorscheme manually. No init.vim/init.lua edits. |

Do not run as root. Actual UI activation depends on app version/profile/theme
precedence, and has not been proven by generating the files alone. Apps plan
changes only explicitly selected existing configurations; apps undo restores
those files. This bundle is intentionally separate from that transaction.
""").encode()
    files["SHA256.json"]=archive.dump({name:hashlib.sha256(data).hexdigest() for name,data in sorted(files.items())})
    # Claim destination exclusively. A failed export leaves only the explicitly
    # chosen new directory; never remove or overwrite unrelated files.
    output.parent.mkdir(parents=True,exist_ok=True)
    output.mkdir(mode=0o700)
    try:
        for rel,data in files.items():
            path=output/rel
            path.parent.mkdir(parents=True,exist_ok=True)
            with path.open("xb") as f:
                f.write(data)
    except BaseException as exc:
        raise ValueError(f"Export not complete; inspect the newly allocated directory {output}.") from exc
    return {"path":str(output),"identity":identity,"outputs":sorted(files),
            "message":"Exported cross-app themes; no configuration or application settings modified."}
