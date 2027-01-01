#!/usr/bin/env python3
"""Build the original Wayfarer v4 example from deterministic geometry."""
from pathlib import Path
import json
import struct
import sys
import tempfile
import zlib

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(ROOT/"pack"))
import skinpack_v4 as v4

def chunk(tag,data):
    return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))

def draw(w,h,sample):
    raw=b"".join(b"\0"+bytes(c for x in range(w) for c in sample(x,y)) for y in range(h))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b"")

def frame(night):
    dark=(19,49,73,255) if night else (37,78,61,255)
    mid=(53,107,132,255) if night else (106,151,104,255)
    lit=(158,226,217,255) if night else (233,220,157,255)
    metal=(237,178,100,255) if night else (127,86,47,255)
    def sample(x,y):
        a,b=min(x,127-x),min(y,63-y)
        if a+b<6:return (0,0,0,0)
        dist=min(a,b)
        if dist<=2:return dark
        if dist==3:return lit if y<32 else mid
        if dist<=5:return mid
        if (a<14 and b<14) and (a==8 or b==8):return metal
        if dist==6:return dark
        return (0,0,0,0)
    return draw(128,64,sample)

def compass():
    def sample(x,y):
        x,y=x-31,y-31
        r=abs(x)+abs(y)
        if r>29:return (0,0,0,0)
        if r>=25:return (29,62,66,255)
        if r>=22:return (243,212,128,255)
        if (abs(x)<=3 or abs(y)<=3) and r>=12:return (241,214,157,255)
        if -14<=y<=0 and abs(x)<=-y//2:return (244,149,81,255)
        if 0<=y<=14 and abs(x)<=y//2:return (122,189,177,255)
        return (52,101,96,255)
    return draw(64,64,sample)

def main(output):
    manifest=json.loads((HERE/"manifest.json").read_text())
    with tempfile.TemporaryDirectory(prefix="wayfarer-v4-") as tmp:
        folder=Path(tmp).resolve()
        assets={"assets/wy-frame-day.png":frame(False),"assets/wy-frame-night.png":frame(True),"assets/wy-compass.png":compass()}
        sources={v4.BASE:ROOT/"tests/fixtures/Blockwild-Wayfarer.scenepack"}
        for path,blob in assets.items():
            f=folder/Path(path).name;f.write_bytes(blob);sources[path]=f
        return v4.build(manifest,sources,Path(output))

if __name__=="__main__":
    if len(sys.argv)!=2:raise SystemExit("usage: build_example.py output.scenepack")
    print(json.dumps(main(sys.argv[1]),indent=2,ensure_ascii=False))

