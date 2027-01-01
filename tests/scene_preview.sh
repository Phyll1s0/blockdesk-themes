#!/bin/bash
# Exercise a distributed Skill on its own. Requires a macOS GUI session.
# SCENEPACK_EDITOR_TEST=1 also runs the optional offline Playwright checks.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home"
mkdir -p "$HOME/Library/Preferences"
if [[ $# -eq 0 ]]; then
    (cd "$work" && bash "$root/pack/build.sh" --skill-only ./build)
    archive="$work/build/scene-pack.zip"
else
    archive="$1"
fi
ditto -x -k "$archive" "$work"
cd "$work"
function scenePackTrial() { /usr/bin/python3 -IB scene-pack/scripts/scene.py "$@"; }
scenePackTrial init cottage --world > init.json
scenePackTrial make cottage A.scenepack > make.json
scenePackTrial check A.scenepack > checked.json
scenePackTrial inspect A.scenepack > inspected.json
scenePackTrial preview A.scenepack proof --trial > preview.json
if scenePackTrial preview A.scenepack proof > conflict.json; then
    echo "preview overwrote its output" >&2; exit 1
fi
ditto -x -k proof/ScenePack-Trial.zip "$work/trial"
codesign --verify --strict --deep trial/Trial.app
trial/Trial.app/Contents/MacOS/Trial --check
/usr/bin/python3 -IB - <<'PY'
import json
import os
from pathlib import Path
import struct

def load(file):
    return json.loads(Path(file).read_bytes())

p=Path("proof")
report=load(p/"report.json")
assert not report["applied"] and report==load("preview.json")
assert not report["hiddenHotspots"] and not report.get("warnings")
assert not any(r["blocked"] for r in report["roles"])
assert load("inspected.json")["digest"]==report["digest"]
assert "error" in load("conflict.json")
assert all(row["inventory"]=="hotbar" for row in report["launcher"].values())
assert set(report["images"])=={image.name for image in p.glob("*.png")}
assert {"day-rail.png","day-inventory.png","day-menu.png","night-bars.png","compact-scene.png",
        "wide-scene.png","day-atlas.png","day-wheel.png","dawn-scene.png","dusk-scene.png"}<=set(report["images"])
for file in [p/"report.json",p/"views.json",p/"zones.html"]:
    assert str(Path.cwd()).encode() not in file.read_bytes()
assert "<!--SCENES-->" not in (p/"zones.html").read_text(encoding="utf-8")
zones=load("cottage/zones.json")
total=0
for view in load(p/"views.json"):
    data=(p/view["file"]).read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    w,h=struct.unpack(">II",data[16:24])
    multiplier=3 if view["file"]=="day-rail.png" else 1
    assert (w,h)==tuple(n*multiplier for n in view["viewport"])
    if not view["file"].endswith("-scene.png"):
        continue
    assert len(view["controls"])==len(zones)
    fx,fy,fw,fh=view["imageFrame"]
    for button,z in zip(view["controls"],zones):
        assert button["visible"] and z["action"]==button["action"]
        assert all(abs(a-b)<1e-6 for a,b in zip(z["rect"],button["rect"]))
        x,y,b,c=button["bounds"]
        u,v=(x+b/2-fx)/fw,(y+c/2-fy)/fh
        l,t,width,height=z["rect"]
        assert l<=u<=l+width and t<=v<=t+height,(view["file"],z["action"],u,v)
        total+=1
assert total==30
assert not (Path(os.environ["HOME"])/"Library/Application Support/Blockdesk Workshop/Packs").exists()
print("PASS · isolated archive, native rendering, 30 hotspot positions, no pack activation")
PY
if [[ "${SCENEPACK_EDITOR_TEST:-0}" == 1 ]];then
    node "$root/tests/zone_editor.cjs" "$work/proof" "$work/edited.json"
    mv "$work/edited.json" cottage/zones.json
    scenePackTrial make cottage B.scenepack > remade.json
    scenePackTrial inspect B.scenepack --against A.scenepack > diff.json
    scenePackTrial preview B.scenepack second > refreshed.json
    /usr/bin/python3 -IB - <<'PY'
import json
from pathlib import Path
report=json.loads(Path("diff.json").read_bytes())
assert report["comparison"]["base"]["changed"]==["desktop"]
def lantern(folder):
    views=json.loads((Path(folder)/"views.json").read_bytes())
    view=next(v for v in views if v["file"]=="day-scene.png")
    return next(z for z in view["controls"] if z["action"]=="light")
prior,new=lantern("proof"),lantern("second")
assert abs(new["rect"][0]-prior["rect"][0]-.001)<1e-6
assert 1<=new["bounds"][0]-prior["bounds"][0]<=2
print("PASS · export, repackage, inspect and native hit target moved")
PY
fi
