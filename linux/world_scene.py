"""Trusted, deterministic clock/scene data. A pack is data, never shell code."""
from datetime import datetime
from pathlib import Path
import io
import re
import random
import json
import os
import tempfile

import palette

PHASES = ("dawn", "day", "dusk", "night")
SCHEDULE = (("dawn", 330), ("day", 480), ("dusk", 1020), ("night", 1200))
TIME_RE = re.compile(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]\Z")
MODE = {"dawn":"dark", "day":"light", "dusk":"dark", "night":"dark"}
WORLD = {
    "dawn": ("#172B3B","#284050","#FFD2A6","#A7E2D6","#F5F1E8"),
    "day": ("#E6F1E4","#CEDFD1","#245F48","#754C22","#243529"),
    "dusk": ("#2F223F","#49334E","#FFCB9A","#D2C0FF","#FBF2EC"),
    "night": ("#101B30","#203249","#9DE7DA","#FFC48C","#EDF4FA"),
}
SKY = {
    "dawn": ("#304765","#DCA88E","#EED5A3","#B2D7C4","#5D8A88"),
    "day": ("#639BC2","#C9ECD7","#FFF2B2","#F2F4D7","#8CAEA5"),
    "dusk": ("#3B3A69","#DB8C91","#FFC083","#D6ABA7","#89798C"),
    "night": ("#101C38","#435B79","#DDEAE6","#7990A2","#41546B"),
}
TERRAIN = {
    "dawn": ("#518B73","#376E62","#244E52","#AD9470","#C0A982","#203B44"),
    "day": ("#78AC65","#4C8A57","#365E51","#C3A879","#E0C18B","#254B43"),
    "dusk": ("#71847E","#4D666D","#363F57","#AE927C","#D6AF8D","#342E4C"),
    "night": ("#476E68","#30535D","#243B50","#857E82","#AD9E8E","#182C42"),
}
ROLES = ("base", "surface", "accent", "signal", "ink")

def parse_time(value):
    if not isinstance(value,str) or not TIME_RE.fullmatch(value):
        raise ValueError("time must be HH:MM (00:00–23:59)")
    h,m = map(int,value.split(":"))
    return 60*h+m

def phase_at(minute,schedule=None):
    if not isinstance(minute,int) or not 0 <= minute < 1440:
        raise ValueError("minute outside local day")
    result = "night"
    for phase,start in (schedule or SCHEDULE):
        if minute >= start:
            result=phase
    return result

def snapshot(request=None, now=None,schedule=None):
    """Evaluate current local wall time on every tick, including clock jumps/DST."""
    now = now or datetime.now().astimezone()
    request = request or {"mode":"auto"}
    if request == {"mode":"auto"}:
        minute=now.hour*60+now.minute
        mode="auto"
    elif set(request)=={"mode","time"} and request["mode"]=="preview":
        minute=parse_time(request["time"])
        mode="preview"
    else:
        raise ValueError("invalid clock request")
    return dict(mode=mode, time=f"{minute//60:02d}:{minute%60:02d}", phase=phase_at(minute,schedule))

def atomic_json(path, value):
    fd,name=tempfile.mkstemp(dir=path.parent,prefix=".scene-")
    try:
        with os.fdopen(fd,"w",encoding="utf-8") as f:
            json.dump(value,f,ensure_ascii=False,sort_keys=True)
            f.write("\n"); f.flush(); os.fsync(f.fileno())
        os.replace(name,path)
    finally:
        if os.path.exists(name): os.unlink(name)

def valid_schedule(value):
    if not isinstance(value,dict) or set(value)!=set(PHASES):return False
    times=[value[p] for p in PHASES]
    return all(type(t) is int and 0<=t<1440 for t in times) and times==sorted(set(times))

def schedule_for(doc):
    value=doc["schedule"]
    if not valid_schedule(value):raise ValueError("Invalid scene clock schedule")
    return tuple((p,value[p]) for p in PHASES)

def read_document(folder):
    doc=json.loads((folder/"world.json").read_text())
    if (not isinstance(doc,dict) or doc.get("format")!="scene.world/1"
        or not isinstance(doc.get("name"),str) or set(doc.get("phases",{}))!=set(PHASES)
        or not valid_schedule(doc.get("schedule"))):
        raise ValueError("invalid prepared world data")
    for colors in doc["phases"].values():
        if (not isinstance(colors,dict) or set(colors)!=set(ROLES)
            or not all(isinstance(c,str) and palette.HEX.fullmatch(c) for c in colors.values())):
            raise ValueError("invalid prepared world palette")
    return doc

def world_palette(phase):
    colors=dict(zip(ROLES,WORLD[phase]))
    mode=MODE[phase]
    bgs=tuple(palette.rgb(colors[x]) for x in ("base","surface"))
    for role in ("ink","accent","signal"):
        colors[role]=palette.hex_rgb(palette.readable(palette.rgb(colors[role]),mode,bgs))
    return colors

def art(phase):
    """Original pixel geometry; no third-party game imagery, shaders or scripts."""
    from PIL import Image, ImageDraw
    rng=random.Random(813)
    W,H=320,180
    img=Image.new("RGB",(W,H))
    d=ImageDraw.Draw(img)
    sky0,sky1,sun,cloud,far=SKY[phase]
    top,side,front,soil,path,shade=TERRAIN[phase]
    def blend(a,b,t): return palette.hex_rgb(palette.mix(palette.rgb(a),palette.rgb(b),t))
    for y in range(130):
        d.line((0,y,W,y),fill=blend(sky0,sky1,y/129))
    # The sun travels across the world, and the moon illuminates the same scene at night.
    cx,cy={"dawn":(65,64),"day":(168,31),"dusk":(265,69),"night":(260,34)}[phase]
    for size in (23,17):
        d.rectangle((cx-size,cy-size,cx+size,cy+size),fill=blend(sun,sky0,.61 if size==23 else .32))
    d.rectangle((cx-11,cy-11,cx+11,cy+11),fill=sun)
    if phase=="night":
        d.rectangle((cx-6,cy-13,cx+7,cy+3),fill=sky0)
        for _ in range(50):
            x,y=rng.randrange(W),rng.randrange(7,95)
            if abs(x-cx)>26: d.rectangle((x,y,x+(rng.random()>.8),y),fill=cloud)
    for x,y,n in [(18,25,31),(90,43,23),(190,38,29),(250,56,27)]:
        if phase=="night": y+=13
        c=blend(cloud,sky0,.38 if phase=="night" else .14)
        d.rectangle((x,y,x+n,y+4),fill=c)
        d.rectangle((x+7,y-4,x+n-7,y),fill=c)
    # Distant stepped mountains and terraced lakes.
    base=106
    for x,y,ww in [(0,77,82),(57,65,90),(126,75,73),(190,56,100),(265,72,75)]:
        points=[(x,base),(x,y+18),(x+10,y+18),(x+10,y+9),(x+22,y+9),(x+22,y),(x+ww//2,y),
                (x+ww//2,y+9),(x+ww-10,y+9),(x+ww-10,y+26),(x+ww,base)]
        d.polygon(points,fill=far)
        d.polygon([(x+22,y),(x+ww//2,y),(x+ww//2,y+9),(x+22,y+9)],fill=blend(cloud,far,.5))
    water=blend(sky1,front,.55)
    d.rectangle((0,106,W,H),fill=water)
    for y in range(111,H,4):
        for x in range(0,W,27):
            offset=rng.randrange(16)
            d.line((x+offset,y,x+offset+rng.randrange(3,15),y),fill=blend(water,cloud,.16))
    # Isometric blocks: 4-pixel grid, visible top and both sides.
    def cube(x,y,w,h,c1=top,c2=side,c3=front):
        q=w//2
        p=[(x,y-q//2),(x+q,y),(x,y+q//2),(x-q,y)]
        d.polygon([p[3],p[2],(p[2][0],p[2][1]+h),(p[3][0],p[3][1]+h)],fill=c3)
        d.polygon([p[2],p[1],(p[1][0],p[1][1]+h),(p[2][0],p[2][1]+h)],fill=c2)
        d.polygon(p,fill=c1)
    # Foreground island has a stepped perimeter, cliff strata, lit trail, and tiny trees.
    rows=[(103,5),(113,7),(123,9),(133,10),(143,9),(153,8),(163,7),(173,6)]
    for y,n in rows:
        for j in range(n):
            x=160+(j-(n-1)/2)*20
            height=9 if y<149 else 14
            c=blend(top,side,rng.randrange(0,4)*.045)
            cube(int(x),y,22,height,c)
    for x,y in [(161,103),(151,113),(140,123),(150,133),(170,143),(180,153),(190,163),(190,173)]:
        cube(x,y,18,2,path,soil,soil)
        d.rectangle((x-1,y-1,x,y),fill=blend(path,top,.25))
    # Watch station: stepped roof, window lamps, dock and lantern posts.
    cube(153,114,35,11,soil,front,shade)
    cube(153,100,30,17,blend(soil,path,.32),soil,shade)
    d.rectangle((148,102,154,107),fill=sun)
    d.rectangle((157,104,160,109),fill=blend(sun,soil,.25))
    cube(153,89,38,5,side,front,shade)
    cube(153,84,28,5,top,side,front)
    d.rectangle((152,69,154,84),fill=soil)
    d.rectangle((150,68,156,71),fill=sun)
    for x,y in [(114,116),(205,124),(78,135),(233,143),(110,150),(218,163),(90,160)]:
        d.rectangle((x-2,y-10,x+2,y+4),fill=soil)
        cube(x,y-13,22,5,top,side,front)
        cube(x,y-18,16,5,blend(top,cloud,.15),side,front)
        cube(x,y-23,10,5,blend(top,cloud,.25),side,front)
    for x,y in [(184,122),(150,139),(186,156)]:
        d.rectangle((x-1,y-9,x+1,y+2),fill=soil)
        d.rectangle((x-3,y-12,x+3,y-7),fill=sun)
    return img.resize((1280,720),Image.Resampling.NEAREST)

def materialize(folder, pack_file=None):
    """Prepare only private data and trusted assets, with coherent role palettes."""
    from PIL import Image, ImageOps
    folder.mkdir(mode=0o700)
    if pack_file:
        source=palette.source(Path(pack_file))
        images={}
        for key in ("light","dark"):
            with Image.open(io.BytesIO(source[key]),formats=["PNG"]) as item:
                images[key]=ImageOps.fit(item.convert("RGB"),(1280,720))
        frame={"dawn":Image.blend(images["dark"],images["light"],.55),
               "day":images["light"],"dusk":Image.blend(images["light"],images["dark"],.72),
               "night":images["dark"]}
        title=source["name"]
    else:
        frame={key:art(key) for key in PHASES}
        title="Blockwild"
    roles={}
    authored=palette.authored_phases(source["authored"]) if pack_file and source.get("authored") else None
    for phase,image in frame.items():
        target=folder/(phase+".png"); image.save(target)
        if authored:
            roles[phase]=authored[phase]
        elif pack_file:
            roles[phase]=palette.role_palette(palette.clusters(target.read_bytes()),MODE[phase])
        else:
            roles[phase]=world_palette(phase)
        colors=roles[phase]
        # Scoped Foot and Wofi configuration. Installed application profiles remain intact.
        ansi=palette.ansi_colors(colors,MODE[phase])
        foot=f"[main]\nfont=monospace:size=13\npad=14x14\n[colors]\nforeground={colors['ink'][1:]}\nbackground={colors['base'][1:]}\n"
        foot+="".join(f"{'regular' if i<8 else 'bright'}{i%8}={c[1:]}\n" for i,c in enumerate(ansi))
        (folder/(phase+".ini")).write_text(foot)
        (folder/(phase+".css")).write_text(f"""window {{ background: {colors['base']}; color: {colors['ink']}; border: 3px solid {colors['accent']}; }}
#input {{ margin: 10px; padding: 10px; color: {colors['ink']}; background: {colors['surface']}; }}
#outer-box {{ padding: 10px; }} #entry {{ padding: 8px; }}
#entry:selected {{ background: {colors['accent']}; color: {colors['base']}; }}
#text:selected {{ color: {colors['base']}; }}
""")
    doc=dict(format="scene.world/1",name=title,phases=roles,schedule=dict(SCHEDULE))
    atomic_json(folder/"world.json",doc)
    return doc
