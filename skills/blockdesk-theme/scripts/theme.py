#!/usr/bin/env python3
"""Build portable Blockdesk themes and drive the native macOS renderer. Python 3.9+."""
import argparse
import base64
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys

COLORS = ("base", "surface", "accent", "signal", "ink")
DEFAULT = ["071421", "142B41", "52E9FF", "A397FF", "E3FAFF"]
ACTIONS = set("compass mail folder book camera clock gear terminal chest desktop applications menu light downloads arcade phone radio assistant".split())
LIMIT = 16 * 1024 * 1024

def require(ok, message):
    if not ok:
        raise ValueError(message)

def load(p):
    p = Path(p)
    require(p.is_file() and p.stat().st_size <= LIMIT, "Expected a regular file up to 16 MiB")
    return json.loads(p.read_text(encoding="utf-8"))

def validate_image(img):
    require(len(img)>=24 and img[:8]==b"\x89PNG\r\n\x1a\n" and img[12:16]==b"IHDR","Expected a PNG")
    w,h=struct.unpack(">II",img[16:24])
    require(640<=w<=6144 and 360<=h<=4096 and h<=w<=3*h and w*h<=16000000,"Use a landscape PNG within the size limits")
    return w,h

BAR_CHOICES={
    "topFit":("tile","stretch"),
    "dockFit":("tile","stretch"),
    "appIcons":("system","theme"),
    "top":("classic","aurora","constellation","minimal"),
    "dock":("classic","glass","jewels","minimal"),
    "mark":("auto","moon","star","none"),
    "indicator":("auto","dash","dot","diamond"),
}

def validate_bars(data):
    require(isinstance(data,dict) and data and set(data)<=set(BAR_CHOICES)|{"opacity","accent","signal","topCap","dockCap","iconScale"},
            "请检查 bars.json 的图层、颜色和拉伸参数，至少填一项。")
    for key,value in data.items():
        if key in ("topCap","dockCap"):
            require(type(value) is int and 0<=value<=300,key+" 请填 0 到 300 之间的整数，以横幅高度的百分比表示。")
        elif key=="iconScale":
            require(type(value) is int and 55<=value<=100,"原生应用图标比例应为 55 到 100 的整数。")
        elif key=="opacity":
            require(type(value) is int and 40<=value<=100,"Dock 不透明度应为 40 到 100 的整数。")
        elif key in ("accent","signal"):
            require(isinstance(value,str) and re.fullmatch("#[0-9a-fA-F]{6}",value),"桌面上沿和 Dock 的颜色请用 #RRGGBB。")
        else:
            require(value in BAR_CHOICES[key],key+" 可选 "+"、".join(BAR_CHOICES[key])+"。")
    return data

def validate(data):
    require(isinstance(data, dict) and set(data) <= {"format","name","scene","palette","png","nightPng","hotspots","material","appearance"},
            "Unknown theme fields")
    require(data.get("format") == "blockdesk.skin/1", "Unsupported format")
    require(data.get("material","alloy") in ("alloy","tape"),"Expected alloy or tape")
    name = data.get("name")
    require(isinstance(name,str) and name.strip() and len(name)<=36 and name.isprintable(), "Invalid name")
    palette = data.get("palette")
    require(isinstance(palette,dict) and set(palette)==set(COLORS) and
            all(isinstance(v,str) and re.fullmatch("#[0-9A-Fa-f]{6}",v) for v in palette.values()), "Expected five #RRGGBB colors")
    require(data.get("scene") in ("orbit","embedded"), "Unsupported scene")
    if data["scene"] == "embedded":
        require("hotspots" in data and isinstance(data.get("png"),str),"Embedded scenes need PNG and hotspots")
        day=base64.b64decode(data["png"], validate=True)
        size=validate_image(day)
        if "nightPng" in data:
            require(isinstance(data["nightPng"],str),"Expected a base64 night PNG")
            night=base64.b64decode(data["nightPng"], validate=True)
            require(validate_image(night)==size,"Day and night PNGs must have the same pixel dimensions")
            require(night!=day,"Day and night PNGs must be different")
    else:
        require("png" not in data and "nightPng" not in data,"Only embedded scenes include a PNG")
    if "appearance" in data:
        appearance=data["appearance"]
        require(isinstance(appearance,dict) and set(appearance)-{"bars"}=={"enabled","dockSize","tuning"} and
                type(appearance["enabled"]) is bool and type(appearance["dockSize"]) is int and
                appearance["dockSize"] in (0,42,52,62,72),"Invalid desktop appearance")
        if "bars" in appearance:validate_bars(appearance["bars"])
        t=appearance["tuning"]
        require(isinstance(t,dict) and set(t)=={"look","style","density","speed","ripple","glow"}
                and t["look"] in ("auto","day","night") and t["style"] in ("mixed","stars","bubbles")
                and type(t["density"]) in (int,float) and .25<=t["density"]<=2
                and type(t["speed"]) in (int,float) and .5<=t["speed"]<=2
                and type(t["ripple"]) is bool and type(t["glow"]) is bool,"Invalid motion settings")
    if "hotspots" in data:
        zones=data["hotspots"]
        require(isinstance(zones,list) and 1<=len(zones)<=16,"Provide 1 to 16 hotspots")
        rects=[]
        for z in zones:
            require(isinstance(z,dict) and set(z)=={"action","rect"} and isinstance(z["action"],str) and z["action"] in ACTIONS,"Unknown hotspot")
            rect=z["rect"]
            require(isinstance(rect,list) and len(rect)==4 and all(type(n) in (float,int) and 0<=n<=1 for n in rect),"Use [left,top,width,height] in 0..1")
            x,y,w,h=rect
            require(min(w,h)>=.01 and max(x+w,y+h)<=1.000001,"Hotspot size or bounds")
            for a,b,c,d in rects:
                require(x>=a+c or x+w<=a or y>=b+d or y+h<=b,"Overlapping hotspots")
            rects.append(rect)
        if "nightPng" in data:
            require(any(z["action"]=="light" for z in zones),"A night PNG requires a light hotspot")
    return data

def contrast(a,b):
    def luminance(v):
        channels=[int(v[i:i+2],16)/255 for i in (1,3,5)]
        return sum(k*(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4)
                   for k,c in zip((.2126,.7152,.0722),channels))
    x,y=sorted([luminance(a),luminance(b)])
    return (y+.05)/(x+.05)

def check(data):
    validate(data)
    c=data["palette"]
    for a,b,threshold in [("ink","surface",4.5),("accent","base",3),("signal","base",3)]:
        if contrast(c[a],c[b])<threshold:
            print("WARN low contrast",a,b,file=sys.stderr)
    print("OK",data["name"],flush=True)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    embedded = Path("/Applications/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop")
    fallback = "/Applications/湖畔工坊.app/Contents/MacOS/Workshop"
    p.add_argument("--engine", default=os.getenv("BLOCKDESK_ENGINE", str(embedded) if embedded.is_file() else fallback))
    sub=p.add_subparsers(dest="cmd",required=True)
    new=sub.add_parser("new")
    new.add_argument("out",type=Path)
    new.add_argument("--name",required=True)
    new.add_argument("--colors",nargs=5,default=DEFAULT,metavar="HEX")
    new.add_argument("--material",choices=["alloy","tape"],default="alloy")
    new.add_argument("--png",type=Path)
    new.add_argument("--night-png",type=Path,help="Optional second PNG of the same size, toggled by a light hotspot")
    new.add_argument("--zones",type=Path)
    new.add_argument("--appearance",type=Path,help="ScenePack 1.3 motion and Dock defaults (JSON)")
    for cmd in ["check","preview","apply"]:
        a=sub.add_parser(cmd)
        a.add_argument("file",type=Path)
        if cmd=="preview":
            a.add_argument("out",type=Path)
    chrome=sub.add_parser("chrome",help="Export an unpacked theme, new tab and optional Google styles")
    chrome.add_argument("file",type=Path)
    chrome.add_argument("out",type=Path)
    chrome.add_argument("--orbit-png",type=Path)
    chrome.add_argument("--browser-png",type=Path,
                        help="Use one separate landscape PNG for Chrome, without the desktop or bundled artwork")
    chrome.add_argument("--gallery",choices=["auto","studio","single"],default="auto")
    sub.add_parser("switch").add_argument("style",choices=["lake","orbit","tape"])
    sub.add_parser("undo")
    args=p.parse_args()
    if args.cmd=="new":
        data={"format":"blockdesk.skin/1","name":args.name,"scene":"orbit",
              "palette":{k:"#"+v.removeprefix("#").upper() for k,v in zip(COLORS,args.colors)}}
        if args.material=="tape": data["material"]="tape"
        require(not args.night_png or args.png,"--night-png requires --png")
        if args.png:data["scene"]="embedded"
        for key,path in [("png",args.png),("nightPng",args.night_png)]:
            if path:
                require(path.is_file() and path.stat().st_size<12*1024*1024,"Use a PNG under 12 MiB")
                data[key]=base64.b64encode(path.read_bytes()).decode("ascii")
        if args.zones:
            data["hotspots"]=load(args.zones)
        if args.appearance:
            data["appearance"]=load(args.appearance)
        encoded=(json.dumps(data,ensure_ascii=False,indent=2)+"\n").encode()
        require(len(encoded)<=LIMIT,"Theme exceeds 16 MiB")
        check(data)
        with args.out.open("xb") as f:
            f.write(encoded)
        return
    if args.cmd=="chrome":
        from chrome_pack import export_chrome
        skin=load(args.file)
        check(skin)
        browser_image=None
        if args.browser_png:
            require(not args.orbit_png and args.gallery!="studio",
                    "--browser-png cannot be combined with --orbit-png or --gallery studio")
            require(args.browser_png.is_file() and args.browser_png.stat().st_size<12*1024*1024,
                    "Use a browser PNG under 12 MiB")
            browser_image=args.browser_png.read_bytes()
            validate_image(browser_image)
        export_chrome(skin,args.out,args.orbit_png,args.gallery,browser_image)
        return
    if hasattr(args,"file"):
        check(load(args.file))
        if args.cmd=="check" and not Path(args.engine).is_file():
            print("Portable checks only. Native decoder unavailable.")
            return
        opt={"check":"--check-skin","apply":"--apply-skin","preview":"--preview"}[args.cmd]
        cmd=[opt,str(args.file.resolve())]
        if args.cmd=="preview":
            cmd.append(str(args.out.resolve()))
    elif args.cmd=="switch":
        cmd=["--theme",args.style]
    else:
        cmd=["--undo-theme"]
    require(Path(args.engine).is_file(),"Install the macOS host or pass --engine /path/to/Workshop")
    subprocess.run([args.engine,*cmd],check=True)

if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,subprocess.CalledProcessError) as error:
        sys.exit(str(error))
