"""Trusted presentation tokens for native World UIs.

Theme colors drive the material. Darkened scenic surfaces remain readable over
arbitrary authored pixels; no imported selectors, CSS, scripts or web content.
"""
import palette

def blend(a,b,t):
    return palette.hex_rgb(palette.mix(palette.rgb(a),palette.rgb(b),t))

def readable(color,bg,min_ratio=4.5):
    if palette.contrast(palette.rgb(color),palette.rgb(bg))>=min_ratio:
        return color
    return palette.hex_rgb(palette.readable(palette.rgb(color),"dark",[palette.rgb(bg)]))

def tokens(colors,style=None):
    style=style or {}
    slots=style.get("colors",{})
    def col(key,fallback):
        value=slots.get(key,fallback)
        return colors.get(value,value)
    # An ink-tinted foundation, rather than arbitrary light backgrounds that
    # overwhelm the scenery. Hue and highlights remain theme-authored.
    bg=col("background","base")
    panel=blend(bg,"#101B20",.84 if palette.luminance(palette.rgb(bg))>.20 else .34)
    surface=blend(panel,colors["surface"],.12)
    ink=readable(col("foreground","ink"),surface)
    accent=readable(col("accent","accent"),surface)
    line=blend(accent,panel,.57)
    signal=readable(col("indicator","signal"),surface)
    muted=readable(blend(ink,panel,.35),surface)
    onaccent=max(("#000000","#FFFFFF"),key=lambda v:palette.contrast(palette.rgb(v),palette.rgb(accent)))
    radius=style.get("radius",14) if style.get("shape","rounded")=="rounded" else 0
    return dict(panel=panel,surface=surface,ink=ink,accent=accent,line=line,muted=muted,
                signal=signal,onaccent=onaccent,radius=min(16,radius),
                font={"mono":"monospace","pixel":"monospace","serif":"serif"}.get(style.get("font"),"sans-serif"))
