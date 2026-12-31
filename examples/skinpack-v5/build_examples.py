#!/usr/bin/env python3
"""Build two original, non-executable ScenePack v5 worlds from editable JSON.

The legacy base remains byte-exact for v1–3 compatibility; new phase images and
a small, bounded collection of original UI PNGs are created from this trusted
offline builder. No game resources or external network access.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import random
import sys
import tempfile
import zipfile

from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "pack"))
import skinpack_v4 as pack

PHASES = ("dawn", "day", "dusk", "night")
SOURCES = {
    "wildcamp": ROOT / "examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack",
    "starbridge": ROOT / "examples/original-worlds/orbit/orbit-v4.scenepack",
}

def rgb(hexcolor):
    return tuple(bytes.fromhex(hexcolor.lstrip("#")))

def blend(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))

def shift(c, n):
    return tuple(max(0, min(255, v + n)) for v in c)

def gradient(w, h, top, bottom):
    image = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(image)
    for y in range(h):
        d.line((0, y, w-1, y), fill=blend(top, bottom, y/max(1, h-1)))
    return image

CAMP = {
    "dawn": ("6D8BA7", "FBD4A2", "6C8790", "597C70", "375B58", "93A16D", "577A62", "294D4D", "FFE297"),
    "day": ("69B8D0", "E8EAC3", "88A8AD", "739695", "3F7772", "A4BC6C", "50865F", "29564D", "FFF1BD"),
    "dusk": ("434F85", "EB9C79", "64718D", "4D6876", "334B63", "748F65", "46675A", "263F51", "FFC47C"),
    "night": ("14243F", "496B85", "354D6F", "3B5A72", "233C55", "386B59", "29534F", "182E46", "CFE5F2"),
}

def wildcamp(phase):
    # Draw a scene in a logical pixel-art canvas; scale by a fixed integer with
    # nearest-neighbor, so every block remains crisp on a high-DPI screen.
    w, h = 384, 216
    top, bot, far, mid, near, grass, tree, shadow, sun = map(rgb, CAMP[phase])
    im = gradient(w, h, top, bot)
    d = ImageDraw.Draw(im)
    rng = random.Random(231)
    if phase == "night":
        for _ in range(86):
            x, y = rng.randrange(w), rng.randrange(8, 98)
            d.rectangle((x,y,x+(rng.random()<.1),y), fill=blend(sun,top,rng.uniform(.06,.68)))
    else:
        # Rectilinear clouds are generated from a stable geometry, not sampled art.
        for x,y,span in [(32,26,45),(123,17,36),(255,40,59),(327,23,30)]:
            c = blend(bot,top,.28 if phase=="day" else .42)
            d.rectangle((x,y,x+span,y+3),fill=c)
            d.rectangle((x+9,y-4,x+span-7,y),fill=c)
            d.rectangle((x+span//3,y-7,x+2*span//3,y-3),fill=c)
    cx, cy = (304, 35) if phase in ("day","night") else (68,52)
    for j in range(10):
        # Stepped circular silhouette for sun/moon.
        dx = int(math.sqrt(100-j*j))
        d.rectangle((cx-dx,cy+j,cx+dx,cy+j),fill=sun)
        d.rectangle((cx-dx,cy-j,cx+dx,cy-j),fill=sun)
    # Mountains: regular block-sized step ridgelines with layered highlights.
    def ridge(points, color, size, base):
        for i in range(0,w,size):
            j = next(j for j in range(len(points)-1) if points[j][0]<=i<=points[j+1][0])
            a,b=points[j],points[j+1]
            u=(i-a[0])/max(1,b[0]-a[0])
            y=round((a[1]+(b[1]-a[1])*u)/size)*size
            d.rectangle((i,y,min(w-1,i+size-1),base),fill=color)
            if (i//size)%3==0:
                d.rectangle((i,y,min(w-1,i+size-1),y+size-1),fill=shift(color,9))
    ridge([(0,94),(25,79),(58,80),(99,42),(132,81),(182,58),(215,93),(250,66),(306,84),(347,52),(384,88)],far,4,145)
    ridge([(0,116),(34,98),(71,116),(124,87),(150,106),(204,73),(250,115),(290,92),(333,107),(384,99)],mid,4,168)
    ridge([(0,131),(39,119),(70,136),(110,123),(142,140),(176,119),(218,126),(258,119),(302,132),(350,111),(384,130)],near,4,184)
    # A river inlet and chunky grass platforms create real depth.
    water = blend(mid,top,.34)
    d.polygon([(185,128),(268,132),(312,150),(307,170),(384,189),(384,216),(142,216),(162,191),(217,179),(249,160),(234,146)],fill=water)
    for j in range(23):
        x,y=rng.randrange(153,w-8),rng.randrange(140,h-2)
        if im.getpixel((x,y))==water:
            d.line((x,y,x+rng.randrange(3,15),y),fill=shift(water,14))
    d.polygon([(0,153),(34,140),(90,150),(121,163),(155,162),(191,179),(165,198),(145,216),(0,216)],fill=tree)
    d.polygon([(0,151),(35,139),(89,148),(122,161),(157,160),(191,177),(180,181),(130,183),(0,200)],fill=grass)
    d.polygon([(286,183),(320,171),(359,174),(384,166),(384,216),(259,216)],fill=shadow)
    d.polygon([(281,180),(320,167),(360,171),(384,163),(384,193),(305,202),(261,216)],fill=tree)
    # The foreground path is a single perspective band, with scattered stones.
    path=blend(grass,(184,137,89),.52)
    d.polygon([(79,165),(99,162),(111,172),(123,181),(154,196),(175,216),(117,216),(118,204),(91,187),(82,176)],fill=path)
    for j in range(110):
        x,y=rng.randrange(w),rng.randrange(145,h)
        c=im.getpixel((x,y))
        if c in (grass,tree,path):d.rectangle((x,y,x+2,y),fill=shift(c,rng.choice([-10,8,14])))
    # Wooden expedition cabin with faceted eaves and a glowing lantern.
    bx,by=62,145
    wood=blend(grass,(128,83,54),.83);shade=shift(wood,-25)
    roof=blend(tree,(44,75,68),.7);rooflit=shift(roof,27)
    d.rectangle((bx,by,bx+30,by+17),fill=wood)
    d.polygon([(bx+30,by),(bx+38,by-5),(bx+38,by+11),(bx+30,by+17)],fill=shade)
    d.polygon([(bx-4,by),(bx+15,by-16),(bx+36,by),(bx+32,by+2),(bx+15,by-11),(bx,by+2)],fill=rooflit)
    d.polygon([(bx+15,by-16),(bx+23,by-19),(bx+42,by-5),(bx+36,by)],fill=roof)
    d.rectangle((bx+4,by+5,bx+10,by+11),fill=shadow)
    d.rectangle((bx+5,by+6,bx+9,by+10),fill=sun)
    d.rectangle((bx+14,by+3,bx+22,by+17),fill=shade)
    d.rectangle((bx+15,by+4,bx+20,by+17),fill=shift(wood,9))
    d.point((bx+19,by+11),fill=sun)
    # Block trees have multiple foliage planes and a consistent downward shadow.
    def pine(x,y,size):
        t=max(2,size//7); trunk=blend(tree,(126,83,50),.8)
        d.rectangle((x-t//2,y-size//4,x+t//2,y),fill=trunk)
        for k in range(3):
            yy=y-size+k*size//4
            ww=(k+1)*size//5
            d.polygon([(x,yy-1),(x-ww,yy+size//3),(x+ww,yy+size//3)],fill=shift(tree,-14+k*5))
            d.polygon([(x,yy),(x-ww,yy+size//3),(x,yy+size//3-2)],fill=shift(tree,21-k*4))
    for x,y,s in [(17,153,20),(42,148,13),(130,168,17),(149,177,14),(305,176,17),(344,175,21),(367,181,29),(10,212,39),(39,209,27),(330,218,35),(372,215,45)]:
        pine(x,y,s)
    # Tiny path lamps add warm highlights without baked-in UI or text.
    for x,y in [(111,180),(132,195)]:
        d.rectangle((x,y-6,x+1,y),fill=shadow)
        d.rectangle((x-1,y-7,x+2,y-5),fill=blend(sun,(235,151,71),.35))
    return im.resize((1536,864),Image.Resampling.NEAREST)

ORBIT = {
    "dawn": ("142F4B","68878D","6CB8B0","EBD6B1"),
    "day": ("193851","709CBA","6DCECB","FFE09E"),
    "dusk": ("0D203F","54738E","68BCC0","F5B786"),
    "night": ("071627","304463","56ADBD","FFBF91"),
}

def starbridge(phase):
    w,h=1536,864
    top, low, cyan, amber = map(rgb,ORBIT[phase])
    # Atmospheric blue planet glow. The side of the wallpaper where the
    # console lives stays quiet rather than fighting for attention.
    ww,hh=w//3,h//3
    pix=Image.new("RGB",(ww,hh))
    data=[]
    for y in range(hh):
        for x in range(ww):
            r=math.hypot((x-ww*.30)/(ww*.65),(y-hh*.20)/(hh*.52))
            t=max(0,1-r)*.56 + .14*y/hh
            data.append(blend(top,low,min(1,t)))
    pix.putdata(data)
    im=pix.resize((w,h),Image.Resampling.BICUBIC)
    d=ImageDraw.Draw(im)
    rng=random.Random(86)
    for i in range(365):
        x,y=rng.randrange(w),rng.randrange(h)
        c=blend(cyan,(245,250,247),rng.uniform(.36,.9))
        c=blend(im.getpixel((x,y)),c,rng.uniform(.23,.77))
        r=1 if i%37 else 2
        d.ellipse((x-r,y-r,x+r,y+r),fill=c)
        if i%67==0:
            d.line((x-5,y,x+5,y),fill=blend(c,im.getpixel((x,y)),.5))
            d.line((x,y-5,x,y+5),fill=c)
    # Fine orbital path lines outside the planet, behind its silhouette.
    for i in range(3):
        x0,y0=72+i*33,72+i*40
        d.arc((x0,y0,1050-i*14,665+i*25),15,312,fill=blend(top,cyan,.25-i*.035),width=1)
    # A tilted ring field drawn onto an transparent, anti-aliased tile.
    cx,cy,rad=530,345,220
    rings=Image.new("RGBA",(960,410))
    ringd=ImageDraw.Draw(rings)
    for i in range(12):
        ringd.ellipse((36+i*9,98+i*5,924-i*9,312-i*5),outline=(*blend(cyan,amber,(i%4)*.12),75+i*8),width=2 if i%3 else 3)
    rings=rings.rotate(22,expand=True,resample=Image.Resampling.BICUBIC)
    dest=(cx-rings.width//2,cy-rings.height//2)
    im.paste(rings,dest,rings)
    # Spherical body with physically inspired diffuse light and subtle banding.
    diam=2*rad+1
    planet=Image.new("RGBA",(diam,diam)); vals=[]
    for y in range(diam):
        ny=(y-rad)/rad
        for x in range(diam):
            nx=(x-rad)/rad; q=nx*nx+ny*ny
            if q>1: vals.append((0,0,0,0)); continue
            nz=math.sqrt(1-q)
            light=max(0,-.48*nx-.43*ny+.76*nz)
            bands=.06*math.sin(12*ny + .4*math.sin(7*nx))+.03*math.sin(33*ny)
            c=blend(top,low,min(1,.22+.77*light+bands))
            if q>.95:c=blend(c,cyan,(q-.95)*9*light)
            vals.append((*c,255))
    planet.putdata(vals)
    im.paste(planet,(cx-rad,cy-rad),planet)
    # Front half of the ring in front of the planet's lower hemisphere.
    front=rings.crop((0,rings.height//2,rings.width,rings.height))
    im.paste(front,(dest[0],dest[1]+rings.height//2),front)
    d=ImageDraw.Draw(im)
    # Distant lunar edge, cabin silhouette and solar arrays: graphic detail
    # is restrained and no live telemetry is drawn into the wallpaper.
    horizon=[(0,h),(0,765),(250,688),(510,652),(775,665),(1015,711),(w,830),(w,h)]
    d.polygon(horizon,fill=blend(top,low,.28))
    d.line(horizon[1:-1],fill=blend(low,cyan,.42),width=2)
    for ix in range(8):
        yy=803+ix*11
        d.line((0,yy,w,yy+35),fill=blend(top,low,.38),width=1)
    # Angular orbital observation outpost below the planet, left of launcher.
    dark=blend(top,(7,15,28),.55); plate=blend(top,low,.57); edge=blend(cyan,low,.35)
    pts=[(136,730),(219,648),(427,635),(460,680),(434,732)]
    d.polygon(pts,fill=dark)
    d.line(pts+[pts[0]],fill=edge,width=3)
    d.polygon([(146,725),(219,657),(280,653),(242,723)],fill=plate)
    for i in range(5):
        xx=265+i*31
        d.polygon([(xx,665),(xx+20,664),(xx+17,687),(xx-3,687)],fill=cyan)
        d.line((xx-1,669,xx+18,668),fill=blend(cyan,(236,253,255),.65),width=1)
    d.polygon([(215,646),(233,624),(384,614),(416,636)],fill=plate)
    d.line((233,624,384,614,416,636),fill=edge,width=2)
    # Solar fins and structural supports.
    for sign in (-1,1):
        x=329+sign*54
        off=sign*96
        q=[(x,709),(x+off,693),(x+off,741),(x,750)]
        d.polygon(q,fill=plate);d.line(q+[q[0]],fill=edge,width=2)
        for j in range(4):
            xx=x+off*j/4
            d.line((xx,712-off*j*.16/4,xx,750-off*j*.09/4),fill=blend(edge,dark,.54),width=1)
    d.line((349,617,349,575),fill=cyan,width=2)
    d.ellipse((344,570,354,580),fill=amber)
    d.line((136,730,434,732),fill=amber,width=2)
    return im

def icon(kind, sci):
    """Crisp original icons on a contrasting badge for both day and night."""
    base=Image.new("RGBA",(64,64))
    d=ImageDraw.Draw(base)
    fg=(236,250,243,255); accent=(131,220,214,255) if sci else (247,205,116,255)
    dark=(19,41,57,255) if sci else (33,67,51,255)
    if sci:
        d.rounded_rectangle((3,3,60,60),radius=15,fill=dark,outline=accent,width=2)
        d.rounded_rectangle((7,7,56,56),radius=12,outline=(54,106,118,255),width=1)
    else:
        d.rectangle((4,4,59,59),fill=dark,outline=accent,width=3)
        d.rectangle((8,8,55,55),outline=(92,135,93,255),width=2)
    if kind=="crest":
        if sci:
            for r in (12,19): d.ellipse((32-r,32-r,32+r,32+r),outline=accent,width=2)
            d.line((18,45,46,19),fill=fg,width=3);d.ellipse((26,26,38,38),fill=fg)
            d.ellipse((42,14,50,22),fill=accent)
        else:
            d.polygon([(32,12),(46,20),(46,42),(32,51),(18,42),(18,20)],fill=(88,151,114,255),outline=accent,width=2)
            d.polygon([(31,18),(40,36),(35,35),(35,46),(28,46),(28,35),(22,35)],fill=fg)
    elif kind=="inventory":
        d.rectangle((15,17,49,45),outline=accent,width=3)
        d.rectangle((15,23,49,25),fill=fg);d.rectangle((27,24,36,31),fill=accent)
        d.rectangle((21,36,25,41),fill=fg);d.rectangle((38,36,42,41),fill=fg)
    elif kind=="search":
        d.ellipse((14,13,43,42),outline=fg,width=4);d.line((38,38,49,49),fill=accent,width=5)
    elif kind=="terminal":
        d.rectangle((13,18,50,45),outline=accent,width=2);d.line((19,25,27,31,19,37),fill=fg,width=3);d.line((30,37,43,37),fill=fg,width=3)
    elif kind=="clock":
        d.ellipse((14,14,49,49),outline=accent,width=3);d.line((32,21,32,33,41,38),fill=fg,width=3)
    return base

def sources_for(name, manifest, tmp):
    with zipfile.ZipFile(SOURCES[name]) as z:
        path=tmp/"base.scenepack";path.write_bytes(z.read("base.scenepack"))
    paths={"base.scenepack":path}
    for phase in PHASES:
        path=tmp/(phase+".png")
        image=wildcamp(phase) if name=="wildcamp" else starbridge(phase)
        image.save(path,format="PNG",optimize=True)
        paths["assets/"+name+"-"+phase+".png"]=path
    # Every generated asset must be referenced. Determine icon paths from
    # validated authoring layout data; emit only these known primitive badges.
    def walk(node):
        if node.get("type")=="image":
            yield node["asset"]
        if "icon" in node:
            yield node["icon"]
        for child in node.get("children",[]):
            yield from walk(child)
    for surface in manifest["ui"]["surfaces"].values():
        for relative in walk(surface["root"]):
            if relative in paths: continue
            key=Path(relative).stem
            prefix=name+"-"
            if not key.startswith(prefix) or key[len(prefix):] not in {"crest","inventory","search","terminal","clock"}:
                raise ValueError("unknown example icon: "+relative)
            path=tmp/(key+".png")
            icon(key[len(prefix):],name=="starbridge").save(path,format="PNG",optimize=True)
            paths[relative]=path
    return paths

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("output",type=Path,help="directory for two fresh .scenepack files")
    args=p.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    if any((args.output/(key+".scenepack")).exists() for key in SOURCES):
        p.error("choose an output directory without existing example files")
    # Validate manifests and all resulting resource bytes via the same trusted
    # format builder used for imported themes.
    for key in SOURCES:
        manifest=json.loads((HERE/(key+".json")).read_text())
        with tempfile.TemporaryDirectory(prefix="scene-layout-") as d:
            assets=sources_for(key,manifest,Path(d).resolve())
            complete=pack.build(manifest,assets,args.output/(key+".scenepack"))
            print(complete["name"],len(complete["files"]),"verified resources")

if __name__=="__main__":
    main()
