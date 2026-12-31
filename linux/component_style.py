"""Validated v4 dock contract, limited native CSS renderer (no authored CSS)."""
import re
from pathlib import Path

PHASES=("dawn","day","dusk","night")
ROLE_COLOR={"base","surface","ink","accent","signal"}
CSS_HEX=re.compile(r"#[0-9a-fA-F]{6}\Z")
ASSET=re.compile(r"assets/[a-zA-Z0-9_-]+\.png\Z")
STYLE_KEYS={"shape","radius","border","spacing","size","opacity","colors","layout","font","motion"}
COLOR_KEYS={"background","foreground","border","accent","indicator"}

def accepted(style,assets):
    good={};bound={};ignored=[]
    for k,v in style.items():
        if k=="colors":
            good[k]={}
            for role,color in v.items():
                if role in COLOR_KEYS and (color in ROLE_COLOR or CSS_HEX.fullmatch(color)):
                    good[k][role]=color
                else:ignored.append("style.colors."+role)
        elif k=="shape" and v in ("rectangle","rounded","pixel"): good[k]=v
        elif k=="radius" and type(v) is int and 0<=v<=40:good[k]=v
        elif k=="border" and type(v) is int and 0<=v<=8:good[k]=v
        elif k=="spacing" and type(v) is int and 0<=v<=16:good[k]=v
        elif k=="size" and type(v) is int and 16<=v<=64:good[k]=v
        elif k=="opacity" and type(v) in (int,float) and .2<=v<=1:good[k]=v
        elif k=="layout" and v=="bottom":good[k]=v
        elif k=="font" and v in ("system","mono","serif"):good[k]=v
        elif k=="motion" and v=="none":good[k]=v
        else:ignored.append("style."+k)
    for k,v in assets.items():
        if k in ("background",) and ASSET.fullmatch(v):bound[k]=v
        else:ignored.append("assets."+k)
    return {"style":good,"assets":bound},ignored

def resolve_native(manifest,schema,palettes):
    rows=[];phases={p:{} for p in PHASES};wallpapers={};required_unsupported=[]
    for id in sorted(manifest["components"]):
        ignored=[];required=False;has_supported=False
        for phase in PHASES:
            row=schema.resolve_component(manifest,id,phase)
            required=row["required"]
            if id=="dock":
                supported,unhandled=accepted(row["style"],row["assets"])
                colors=palettes[phase]
                slots=supported["style"].setdefault("colors",{})
                foreground=slots.get("foreground","ink");background=slots.get("background","base")
                fg=colors.get(foreground,foreground);bg=colors.get(background,background)
                import palette
                if palette.contrast(palette.rgb(fg),palette.rgb(bg))<4.5:
                    # Preserve the background if possible; make the text readable.
                    # Required exact component styles are not silently adjusted.
                    replacement=max(("#000000","#FFFFFF"),key=lambda c:palette.contrast(palette.rgb(c),palette.rgb(bg)))
                    slots["foreground"]=replacement
                    unhandled.append("style.colors.foreground (contrast fallback)")
                phases[phase]=supported
                has_supported=True
                ignored.extend(phase+":"+f for f in unhandled)
            elif id=="desktop":
                # The verified PNG itself is the native Sway background.
                # All other v4 desktop styling (including motion) is separate.
                asset=row["assets"].get("background")
                if asset and ASSET.fullmatch(asset):
                    wallpapers[phase]=asset
                    has_supported=True
                ignored.extend(phase+":style."+k for k in sorted(row["style"]))
                ignored.extend(phase+":assets."+k for k in sorted(row["assets"]) if k!="background")
            else:
                ignored.append(phase+":component")
        status="native-session" if has_supported and not ignored else "partial-native-session" if has_supported else "unsupported"
        if required and (ignored or not has_supported):required_unsupported.append(id)
        rows.append(dict(component="v4:"+id,status=status,source="pack",required=required,
                         ignored_fields=ignored,detail=(("Native Sway uses exact authored phase background PNGs; "
                                  if id=="desktop" else "Native dock renderer consumes bounded geometry, role colors and optional background; ")
                                 if has_supported else "This v4 component has no native adapter. ")+
                         (("Ignored: "+", ".join(ignored)) if ignored else "All declared fields applied.")))
    return rows,phases,required_unsupported,wallpapers

def css_for(dock,colors,asset_root):
    style=dock.get("style",{});assets=dock.get("assets",{})
    safe,_=accepted(style,assets);style=safe["style"];assets=safe["assets"]
    radius=style.get("radius",8 if style.get("shape")=="rounded" else 0)
    if style.get("shape") in ("pixel","rectangle"):radius=0
    border=style.get("border",1);spacing=style.get("spacing",4)
    size=style.get("size",40);opacity=style.get("opacity",1)
    mapped={k:colors.get(v,v) for k,v in style.get("colors",{}).items()}
    def color(k,fallback):return mapped.get(k,colors[fallback])
    backdrop=""
    if "background" in assets:
        path=asset_root/Path(assets["background"]).name
        if path.is_file() and not path.is_symlink():backdrop=f'background-image:url("{path.as_uri()}"); background-size:100% 100%;'
    font={"system":"sans-serif","mono":"monospace","serif":"serif"}.get(style.get("font"),"sans-serif")
    import palette
    indicator=color("indicator","accent")
    active_foreground=max(("#000000","#FFFFFF"),key=lambda c:palette.contrast(palette.rgb(c),palette.rgb(indicator)))
    css=f"""
        .hotbar {{background-color:{color("background","base")}; border-top:1px solid alpha({color("border","accent")},.35); opacity:{opacity}; font-family:{font};}}
        .hotbar label {{color:{color("foreground","ink")};}}
        .hotbarstrip {{background-color:{color("background","surface")}; background-image:none; {backdrop} border:{border}px solid alpha({color("border","accent")},.55); padding:{spacing}px; border-radius:{radius}px;}}
        .hotbarstrip .slot {{border:1px solid transparent; border-radius:{radius}px; padding:3px 9px; min-width:{size}px;}}
        .hotbarstrip .slot:hover {{border-color:alpha({color("accent","accent")},.6); background-color:alpha({color("accent","accent")},.15);}}
        .hotbar .active {{background-color:{color("indicator","accent")};}}
        .hotbar .active label {{color:{active_foreground};}}
    """
    return css,dict(radius=radius,border=border,spacing=spacing,size=size,opacity=opacity,colors=mapped,background=assets.get("background"))
