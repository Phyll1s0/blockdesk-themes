"""Real GTK/Sway Explorer acceptance with ordinary Wayland keyboard input."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from PIL import Image, ImageOps, ImageChops, ImageStat
from layout_native_smoke import wait_for, fingerprint, assert_png, ROOT, CLI, XDG, tree_nodes

PACK=ROOT/"examples/original-worlds/garden/garden-v4.scenepack"
def read(path):return json.loads(path.read_text())

def run(shots,pack,pixel=False):
    shots.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(prefix="scene-explore-native-") as tmp:
        outer=Path(tmp);root=outer/"world";home=outer/"home";home.mkdir()
        env=os.environ.copy();env.update(HOME=str(home),LC_ALL="C.UTF-8")
        for key in XDG:
            p=outer/key.lower();p.mkdir(mode=0o700);env[key]=str(p)
        fixture=Path(env["XDG_CONFIG_HOME"])/"kitty/kitty.conf";fixture.parent.mkdir()
        fixture.write_text("# host fixture\nforeground #123456\n")
        roots=[Path(env[k]) for k in XDG];before=fingerprint(roots)
        def cli(*a):
            return subprocess.check_output([str(CLI),*map(str,a)],env=env,stderr=subprocess.STDOUT,text=True,timeout=45)
        def world(*a):return cli("world",*a)
        def evidence():return read(root/"explore-evidence.json")
        def status():return json.loads(world("status",root))
        def view(mode,**kw):
            return wait_for(evidence,lambda x:x.get("mapped") and x.get("mode")==mode and all(x.get(k)==v for k,v in kw.items()),"Explorer did not enter "+mode)
        def key(*args):
            e=env.copy();s=read(root/"session.json")
            e.update(XDG_RUNTIME_DIR=str(root/"runtime"),WAYLAND_DISPLAY=s["display"],GDK_BACKEND="wayland")
            e.pop("DISPLAY",None);e.pop("WAYLAND_SOCKET",None)
            subprocess.run(["wtype","-s","210",*args,"-s","110"],env=e,check=True,timeout=12)
        def capture(name):
            time.sleep(.8);p=shots/(name+".png");world("screenshot",root,p);assert_png(p);return p
        def artwork(path,phase):
            # Read the *prepared* real scene art and actual compositor window
            # bounds, then compare an open center area from the screenshot.
            win=next(w for w in status()["windows"] if w["app_id"]=="scenepack.explorer")
            r=win["rect"];x,y,w,h=(r[k] for k in ("x","y","width","height"))
            assert (x,y,w,h)==(0,0,1280,720), f"Explorer not immersive fullscreen: {r}"
            with Image.open(root/"assets"/(phase+".png")) as art:
                expected=ImageOps.fit(art.convert("RGB"),(w,h),method=Image.Resampling.BILINEAR)
            with Image.open(path) as shot:
                actual=shot.convert("RGB").crop((x,y,x+w,y+h))
            region=(w//4,h//4,3*w//4,3*h//4)
            difference=ImageStat.Stat(ImageChops.difference(expected.crop(region),actual.crop(region))).mean
            error=sum(difference)/3
            assert error<12, f"{phase} artwork not visible (mean pixel error {error:.1f})"
            return round(error,3)
        def wheel_geometry(x):
            slots=x.get("wheel_slots",[])
            if len(slots)!=8:return False
            pts=[(a[0]+a[2]/2,a[1]+a[3]/2) for a in slots]
            return len(set(pts))==8 and max(p[0] for p in pts)-min(p[0] for p in pts)>=200 and max(p[1] for p in pts)-min(p[1] for p in pts)>=200

        log=outer/"runner.log"
        with log.open("w+") as stream:
            proc=subprocess.Popen([str(CLI),"import",str(pack),"--session",str(root),"--headless","--size","1280x720","--time","11:30"],env=env,stdout=stream,stderr=stream)
            try:
                first=view("scene",phase="day");assert first["window_count"]==0 and first["hotspots"]>=1
                if pixel:assert first["pixel_hotbar"] and first["scene_slots"]==9,first
                pid=read(root/"session.json")["pid"];day_error=artwork(capture("garden-scene-day"),"day")
                key("e" if pixel else "b");app=view("inventory");assert app["visible_count"]>=1 and app["last_launch"] is None
                wait_for(evidence,lambda x: bool(x.get("tile_geometry")) and all(60<=r[3]<=110 for r in x["tile_geometry"]),"Album tiles stretched vertically")
                capture("garden-album")
                key("-k","Escape");view("scene")
                key("-k","Tab");view("wheel");wait_for(evidence,wheel_geometry,"Wheel slots did not form an actual circle");capture("garden-wheel-empty")
                key("-k","Right");view("wheel",slot_selection=1)
                assert evidence()["last_launch"] is None and evidence()["window_count"]==0
                key("-k","Left");view("wheel",slot_selection=0)
                key("-k","Return");view("inventory",pick_slot=0)
                key("foot");wait_for(evidence,lambda x:x["selected"] and "foot" in x["selected"].lower(),"Real installed Foot entry not found")
                assert evidence()["last_launch"] is None
                key("-k","Return");assigned=view("wheel");chosen=assigned["slots"][0]
                assert chosen and "foot" in chosen.lower() and assigned["last_launch"] is None and assigned["window_count"]==0,assigned
                capture("garden-wheel-assigned")
                key("-k","Return")
                actual=wait_for(status,lambda x:any("foot" in (w["app_id"] or "").lower() for w in x["windows"]),"Native Foot application did not actually open")
                wait_for(evidence,lambda x:not x["mapped"] and x["last_launch"]==chosen,"Explorer did not hide after explicit launch")
                key("b","-k","Tab")
                assert not evidence()["mapped"],"Plain keyboard shortcuts intercepted another application"
                capture("garden-native-foot")
                key("-M","logo","q","-m","logo");view("scene")
                assert evidence()["slots"][0]==chosen,"Local wheel pin not preserved on return"
                key("m");view("map");capture("garden-map")
                key("-k","Escape");view("scene")
                key("-k","Escape");view("menu");capture("garden-menu-day")
                world("set",root,"21:00");view("menu",phase="night")
                assert read(root/"session.json")["pid"]==pid,"Phase changed compositor process"
                capture("garden-menu-night")
                key("-k","Escape");view("scene",phase="night");key("h");view("scene",hidden=True)
                night_error=artwork(capture("garden-scene-night"),"night")
                key("h");view("scene",hidden=False)
                if pixel:assert evidence()["pixel_hotbar"] and evidence()["scene_slots"]==9
                assert fingerprint(roots)==before,"Exploration modified outer XDG"
                (shots/"explore-evidence.json").write_text(json.dumps(dict(tests="native keys, pinned app, actual Foot launch, no global plain shortcuts, auto return, map, menu, hide, phase, no host mutation",native=True,local_slot=chosen,phase="night",compositor_pid=pid,headless=True,visual_artwork_error={"day":day_error,"night":night_error},actual_wheel_geometry=True,actual_album_tile_geometry=True,immersive_fullscreen=True,pixel_hotbar=pixel),indent=2))
            except BaseException:
                stream.flush();print(log.read_text());print("shell log:",(root/"hotbar.log").read_text() if (root/"hotbar.log").exists() else "missing")
                raise
            finally:
                if (root/"session.json").exists():
                    try:world("exit",root)
                    except Exception:pass
                try:proc.wait(timeout=15)
                except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=8)
        assert fingerprint(roots)==before

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--shots",type=Path,required=True);p.add_argument("--pack",type=Path,required=True);p.add_argument("--pixel",action="store_true");a=p.parse_args();run(a.shots,a.pack,a.pixel)
