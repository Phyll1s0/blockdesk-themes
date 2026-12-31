#!/usr/bin/env python3
"""Build the native Jade Water Valley interactive world and legacy fallback.

Source artwork was created by ImageGen, then encoded as compact, high-quality
JPEG source in this repository. All package resources are validated static PNGs.
"""
import argparse,base64,copy,hashlib,json,sys,tempfile
from pathlib import Path
from PIL import Image,ImageOps
ROOT=Path(__file__).resolve().parents[2]
sys.path[:0]=[str(ROOT/"pack"),str(ROOT/"linux")]
import archive,skinpack_v4 as v4,play_schema

HERE=Path(__file__).resolve().parent
STOCK=HERE/"stock"
NAME="Jadewater Valley"
ID="jadewater-valley"
LIGHT={"base":"#F3EBD7","surface":"#E3E8D7","ink":"#223C39","accent":"#385D46","signal":"#8E4F35"}
DARK={"base":"#102A32","surface":"#1D3C43","ink":"#FAECD2","accent":"#DCC18A","signal":"#C9E2B8"}
STYLE={"shape":"rounded","radius":12,"border":1,"spacing":4,"size":36,"opacity":.94,
       "font":"serif","colors":{"background":"#152B2F","foreground":"#F6E7CB","accent":"#D8BA81","border":"#AB946B","indicator":"#BBD4B1"}}
HOTSPOTS=[{"action":"light","rect":[.683,.20,.09,.095]},
          {"action":"folder","rect":[.042,.37,.11,.15]},
          {"action":"applications","rect":[.215,.15,.10,.15]},
          {"action":"menu","rect":[.83,.34,.12,.11]}]

def definition(sprites=True):
    source=json.loads((HERE/"artwork-source.json").read_text())
    rows=[]
    for row in source["plots"]:
        p=row["polygon"];x,y=min(q[0] for q in p),min(q[1] for q in p)
        rows.append([round(x,5),round(y,5),round(max(q[0] for q in p)-x,5),round(max(q[1] for q in p)-y,5)])
    row=dict(plots=rows,fish=[.85,.52,.12,.25])
    spec=dict(format=play_schema.ANCHORED_FORMAT,module="garden",required=False,plots=6,growth_seconds=12,fishing_seconds=5,
              palette=dict(grass="#5B7956",soil="#72513E",water="#459CA1",crop="#86A95A",highlight="#EBC27B"),
              anchors={p:copy.deepcopy(row) for p in play_schema.PHASES})
    if sprites:spec["sprites"]=[["assets/crop-"+crop+"-"+str(stage)+".png" for stage in (1,2,3)] for crop in ("carrot","strawberry","flower")]
    return play_schema.validate(spec)

def build(dest,legacy=None):
    with tempfile.TemporaryDirectory(prefix="jadewater-") as tmp:
        root=Path(tmp);assets=root/"assets";assets.mkdir()
        hashes=json.loads((STOCK/"source-hashes.json").read_text())
        for phase in ("dawn","day","dusk","night"):
            src=STOCK/(phase+".jpg")
            if hashlib.sha256(src.read_bytes()).hexdigest()!=hashes[phase]["sha256"]:raise ValueError("Artwork digest mismatch")
            with Image.open(src) as image:
                image.convert("RGB").save(assets/(phase+".png"),optimize=True)
        for sprites in definition()["sprites"]:
            for relative in sprites:
                target=root/relative
                with Image.open(STOCK/target.name) as image:image.convert("RGBA").save(target,optimize=True)
        raw=root/"base";raw.mkdir()
        (raw/"desktop").mkdir();(raw/"apps").mkdir()
        day=assets/"day.png";night=assets/"night.png"
        # Base v3 with authored artwork and genuine Mac-compatible hotspots.
        # The static phase art and play schema are independent of the base.
        scene={"format":"blockdesk.skin/1","name":NAME,"scene":"embedded","palette":DARK,"material":"alloy",
               "png":base64.b64encode(day.read_bytes()).decode(),"nightPng":base64.b64encode(night.read_bytes()).decode(),
               "hotspots":HOTSPOTS,"appearance":{"enabled":True,"dockSize":52,"tuning":{"density":.5,"glow":False,"ripple":False,
                  "look":"auto","speed":.5,"style":"mixed"},"bars":{"top":"minimal","dock":"glass","mark":"moon","indicator":"diamond","opacity":80,"appIcons":"system"}}}
        (raw/"desktop/scene.json").write_bytes(archive.dump(scene))
        (raw/"apps/palette.json").write_bytes(archive.dump({"format":"scene.colors/1","light":LIGHT,"dark":DARK}))
        # Actual scenic Finder and terminal assets in the old base format.
        (raw/"finder").mkdir();(raw/"terminal").mkdir()
        for phase,out in (("day",raw/"finder/window.png"),("night",raw/"finder/window-dark.png"),("night",raw/"terminal/background.png")):
            with Image.open(assets/(phase+".png")) as art:
                pic=ImageOps.fit(art.convert("RGB"),(960,540),method=Image.Resampling.LANCZOS)
                if "terminal" in str(out):pic=Image.blend(pic,Image.new("RGB",pic.size,DARK["base"]),.78)
                pic.save(out,optimize=True)
        components={"desktop":{},"apps":{},"finder":{"dark":True},"terminal":{"fg":DARK["ink"],"bg":DARK["base"],"cursor":DARK["accent"]}}
        legacy_meta=dict(format=archive.FMT3,id=ID,name=NAME,version="1.0.0",components=components)
        base=root/"base.scenepack";archive.build(legacy_meta,{key:raw/key for key in archive.inventory(legacy_meta)},base)
        if legacy:
            import shutil
            shutil.copyfile(base,legacy)
        manifest=dict(format=v4.FMT6,id=ID,name=NAME,version="1.0.0",base=v4.BASE,setup={"mode":"workspace","start":"scene"},
                      components={"desktop":{"assets":{"background":"assets/day.png"},"variants":{p:{"assets":{"background":"assets/"+p+".png"}} for p in v4.PHASES if p!="day"}},
                                  "dock":{"style":{**STYLE,"size":28,"font":"system","layout":"bottom"}},
                                  "launcher":{"style":STYLE}},play=definition())
        return v4.build(manifest,{name:(root/name).resolve() for name in v4.inventory(manifest)},Path(dest).resolve())

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("output",type=Path);p.add_argument("--legacy",type=Path);a=p.parse_args()
    print(json.dumps(build(a.output,a.legacy),indent=2))
