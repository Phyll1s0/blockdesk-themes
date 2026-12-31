#!/usr/bin/env python3
"""Build an original, shareable Paper Garden exploration pack from repository art.
No downloaded art, local user paths, external game assets or audio."""
import argparse
import io
import json
from pathlib import Path
import sys
import tempfile
import zipfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"pack"))
import skinpack_v4 as v4
from PIL import Image,ImageDraw,ImageOps

def chart(path,dark):
    background,water,land,line,accent=("#192D36","#27434D","#374F46","#7D9D87","#E8C283") if dark else ("#EFEBDA","#8DAFAA","#CCD4B4","#627E6D","#97664C")
    img=Image.new("RGB",(600,360),background);d=ImageDraw.Draw(img)
    d.rounded_rectangle((10,10,590,350),radius=12,outline=line,width=3)
    d.rounded_rectangle((20,20,580,340),radius=8,outline=line,width=1)
    # Original cartographic marks; not a copied game map.
    d.polygon([(21,165),(140,150),(210,169),(316,141),(440,151),(579,99),(579,339),(21,339)],fill=water)
    for points in [((24,192),(122,145),(188,160),(202,219),(174,264),(101,276),(24,253)),
                   ((228,153),(300,113),(387,119),(445,170),(453,215),(386,215),(333,269),(268,257)),
                   ((476,205),(579,151),(579,337),(478,335),(449,287))]:
        d.polygon(points,fill=land,outline=line,width=2)
    for i in range(1,8):
        y=30+i*34
        for x in range(45,571,60):d.point((x,y),fill=line)
    d.line([(105,212),(174,239),(271,216),(334,179),(391,175),(485,241)],fill=accent,width=5,joint="curve")
    for x,y in [(105,212),(174,239),(271,216),(334,179),(391,175),(485,241)]:
        d.ellipse((x-6,y-6,x+6,y+6),fill=background,outline=accent,width=3)
    d.ellipse((493,38,552,97),outline=line,width=2)
    d.line((522,43,522,91),fill=line,width=2);d.line((499,67,546,67),fill=line,width=2)
    d.polygon([(522,43),(516,69),(522,65),(528,69)],fill=accent)
    img.save(path,optimize=True)

def build(out):
    src=ROOT/"examples/original-worlds/garden/garden-v4.scenepack"
    with tempfile.TemporaryDirectory(prefix="scene-explorer-art-") as tmp:
        root=Path(tmp);m=v4.read(src,root);m.pop("files")
        # Use a separately named derivative; the three original samples stay unchanged.
        m.update(id="paper-garden-explorer",name="Paper Garden · Explorer",version="1.9.0",setup={"mode":"workspace","start":"scene"})
        for look in ("day","night"):chart(root/"assets"/("garden-chart-"+look+".png"),look=="night")
        for phase in v4.PHASES:
            # A separate close-up derived from our own published original artwork.
            resolved=v4.resolve_component(m,"desktop",phase)
            with Image.open(root/resolved["assets"]["background"]) as art:
                pic=ImageOps.fit(art.convert("RGB"),(1080,800),centering=(.72,.54))
                pic.save(root/"assets"/("garden-menu-"+phase+".png"),optimize=True)
            variant=m["components"]["launcher"].setdefault("variants",{}).setdefault(phase,{})
            variant.setdefault("assets",{}).update(background="assets/garden-menu-"+phase+".png",map="assets/garden-chart-"+("night" if phase in ("dusk","night") else "day")+".png")
        paths={p:(root/p).resolve() for p in v4.inventory(m)}
        v4.build(m,paths,out)
    return v4.validate(out)

if __name__=="__main__":
    parser=argparse.ArgumentParser();parser.add_argument("output",type=Path);a=parser.parse_args()
    print(json.dumps(build(a.output),ensure_ascii=False,indent=2))
