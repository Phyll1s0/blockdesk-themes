"""Portable, bounded game-module data; never accepts executable content."""
import re
import math
FORMAT = "scene.play/1"
ANCHORED_FORMAT = "scene.play/2"
PHASES = ("dawn","day","dusk","night")
COLOR = re.compile(r"#[0-9a-fA-F]{6}\Z")

def validate(value):
    fields = {"format","module","required","plots","growth_seconds","fishing_seconds","palette"}
    if isinstance(value,dict) and value.get("format")==ANCHORED_FORMAT:
        fields.add("anchors")
        if "sprites" in value:fields.add("sprites")
    if not isinstance(value,dict) or set(value)!=fields or value["format"] not in (FORMAT,ANCHORED_FORMAT) or value["module"]!="garden":
        raise ValueError("Invalid or unknown play module")
    if type(value["required"]) is not bool:
        raise ValueError("play.required must be boolean")
    for k,lo,hi in (("plots",1,6),("growth_seconds",3,3600),("fishing_seconds",2,300)):
        if type(value[k]) is not int or not lo<=value[k]<=hi:
            raise ValueError("Invalid play parameter: "+k)
    p=value["palette"]
    if not isinstance(p,dict) or set(p)!={"grass","soil","water","crop","highlight"} or any(not isinstance(c,str) or not COLOR.fullmatch(c) for c in p.values()):
        raise ValueError("Invalid play palette")
    if value["format"]==ANCHORED_FORMAT:
        phases=value["anchors"]
        if not isinstance(phases,dict) or set(phases)!=set(PHASES):raise ValueError("Anchors must define all four phases")
        for phase in PHASES:
            row=phases[phase]
            if not isinstance(row,dict) or set(row)!={"plots","fish"} or not isinstance(row["plots"],list) or len(row["plots"])!=value["plots"]:
                raise ValueError("Invalid phase anchor layout")
            rects=row["plots"]+[row["fish"]]
            for r in rects:
                if not isinstance(r,list) or len(r)!=4 or not all(type(n) in (int,float) and math.isfinite(n) for n in r):
                    raise ValueError("Invalid normalized anchor")
                x,y,w,h=r
                if x<0 or y<0 or min(w,h)<.025 or max(w,h)>.4 or x+w>1 or y+h>1:
                    raise ValueError("Anchor outside artwork or invalid size")
            for i,a in enumerate(rects):
                for b in rects[i+1:]:
                    if max(a[0],b[0])<min(a[0]+a[2],b[0]+b[2]) and max(a[1],b[1])<min(a[1]+a[3],b[1]+b[3]):
                        raise ValueError("Overlapping play anchors")
        if "sprites" in value:
            sprites=value["sprites"]
            if not isinstance(sprites,list) or not 1<=len(sprites)<=6 or any(not isinstance(row,list) or len(row)!=3 for row in sprites):
                raise ValueError("Invalid crop sprite stages")
            files=[path for row in sprites for path in row]
            if any(not isinstance(path,str) or not re.fullmatch(r"assets/[a-z][a-z0-9-]{0,47}\.png",path) for path in files):
                raise ValueError("Invalid crop sprite PNG path")
    return value

def assets(value):
    validate(value)
    return {asset for row in value.get("sprites",[]) for asset in row}

