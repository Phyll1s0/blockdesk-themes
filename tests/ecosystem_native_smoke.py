"""Real headless compositor, native GTK layer-shell and imported skins."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import time
import argparse
from world_native_smoke import wait_for

ROOT=Path(__file__).resolve().parents[1]; CLI=ROOT/"linux/scenepack"

def main():
    p=argparse.ArgumentParser(); p.add_argument("--shots",type=Path,required=True)
    p.add_argument("--entry",choices=["ecosystem","import"],default="ecosystem")
    p.add_argument("--v4",action="store_true")
    p.add_argument("--generated",action="store_true",help="test the shipped original Orbit v4 world")
    p.add_argument("--generated-style",choices=["orbit","garden","atelier"],default="orbit")
    args=p.parse_args()
    args.shots.mkdir(parents=True,exist_ok=True)
    from PIL import Image
    assert os.geteuid()!=0
    with tempfile.TemporaryDirectory(prefix="scene-ecosystem-native-") as tmp:
        root=Path(tmp); session=root/"world"; pack=root/"wayfarer.scenepack"
        env=os.environ.copy()
        for key in ("XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_DATA_HOME"):
            path=root/key.lower();path.mkdir();env[key]=str(path)
        def cli(*args):
            return subprocess.check_output([str(CLI),*map(str,args)],env=env,text=True,stderr=subprocess.STDOUT,timeout=40)
        def world(*args):return cli("world",*args)
        def status():return json.loads(world("status",session))
        def hotbar():return json.loads((session/"hotbar.json").read_text())
        cli("ecosystem","demo",pack)
        if args.generated:
            pack=ROOT/"examples/original-worlds"/args.generated_style/(args.generated_style+"-v4.scenepack")
        if args.v4:
            import sys
            sys.path.insert(0,str(ROOT/"pack"))
            import skinpack_v4
            wrapped=root/"test-four.scenepack"
            m=dict(format="scene.pack/4",id="native-four",name="Native four",version="1.0.0",base="base.scenepack",
                   components={"dock":{"required":True,"style":{"shape":"rounded","radius":10,"size":32,"spacing":5,
                               "colors":{"background":"surface","indicator":"signal"}},
                               "variants":{"night":{"style":{"size":48,"radius":12,"colors":{"background":"base"}}}}}},
                   phases={"dawn":"06:00","day":"09:00","dusk":"18:00","night":"22:00"})
            from PIL import ImageDraw
            sources={"base.scenepack":pack}
            targets={}
            marks={"day":"#285EA8","night":"#CB8E41"}
            for phase,col in marks.items():
                # Original artwork with an exact top-left marker in visible
                # empty desktop area, so screenshots verify actual source pixels.
                with __import__("zipfile").ZipFile(pack) as z:
                    import json as _json, base64, io
                    scene_data=_json.loads(z.read("desktop/scene.json"))
                    key="png" if phase=="day" else "nightPng"
                    with Image.open(io.BytesIO(base64.b64decode(scene_data[key]))) as source:
                        frame=source.convert("RGB").resize((1280,720))
                ImageDraw.Draw(frame).rectangle((0,34,80,130),fill=col)
                asset=root/(phase+".png");frame.save(asset)
                relative="assets/"+phase+".png";sources[relative]=asset
                targets[phase]={"assets":{"background":relative}}
            m["components"]["desktop"]={"required":True,"variants":targets}
            skinpack_v4.build(m,sources,wrapped);pack=wrapped
        report=json.loads(cli("ecosystem","plan",pack,"--phase","day"))
        launch_args=["import",str(pack),"--session",str(session)] if args.entry=="import" else ["ecosystem","launch",str(pack),str(session)]
        with (root/"runner.log").open("w+") as log:
            proc=subprocess.Popen([str(CLI),*launch_args,"--headless","--time","11:30"],
                                  env=env,stdout=log,stderr=log)
            try:
                first=wait_for(status,lambda s:s["backend"]=="headless" and s["clock"]["phase"]=="day",40)
                state=wait_for(hotbar,lambda s:s["mapped"] and s["phase"]=="day" and s["height"]>40 and s["width"]>1000,40)
                assert state["palette"]==report["phase_palette"]
                if args.generated:
                    import zipfile
                    with zipfile.ZipFile(pack) as z:
                        for phase in ("dawn","day","dusk","night"):
                            assert (session/"assets"/(phase+".png")).read_bytes()==z.read("assets/world-"+phase+".png")
                    time.sleep(1)
                    day=args.shots/(args.generated_style.title()+"-native-day.png");world("screenshot",session,day)
                    world("set",session,"23:11")
                    wait_for(hotbar,lambda s:s["phase"]=="night")
                    time.sleep(1)
                    night=args.shots/(args.generated_style.title()+"-native-night.png");world("screenshot",session,night)
                    assert day.read_bytes()!=night.read_bytes()
                    assert state["v4_dock"]["radius"]=={"orbit":14,"garden":23,"atelier":0}[args.generated_style]
                    world("catalog",session)
                    wait_for(status,lambda s:any("ScenePack · Inventory" in str(w["name"]) for w in s["windows"]))
                    time.sleep(.8)
                    world("screenshot",session,args.shots/(args.generated_style.title()+"-native-inventory.png"))
                    assert all(not list(Path(env[key]).iterdir()) for key in ("XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_DATA_HOME"))
                    print("PASS: shipped original world imported; all four PNGs match source, real phase switch and compositor screenshots.")
                    return

                import zipfile
                with zipfile.ZipFile(session/"source.scenepack") as z:
                    assert state["icon_sha256"]==hashlib.sha256(z.read("desktop/bar-terminal.png")).hexdigest()
                assert state["width"]>1000,state
                if args.v4:
                    assert state["v4_dock"]["size"]==32 and state["v4_dock"]["radius"]==10
                    assert state["v4_dock"]["colors"]["background"]==state["palette"]["surface"]
                    wait_for(hotbar,lambda s:s["actual_background"]==s["palette"]["surface"].upper())
                # Probe a real separate GTK client launched with the private XDG
                # environment; global CSS and icon preference have real effect.
                def gtk_probe(phase):
                    data=json.loads((session/"session.json").read_text())
                    e=env.copy();e.update(XDG_RUNTIME_DIR=str(session/"runtime"),WAYLAND_DISPLAY=data["display"],GDK_BACKEND="wayland")
                    for key,folder in (("XDG_CONFIG_HOME","config"),("XDG_DATA_HOME","data"),("XDG_CACHE_HOME","cache"),("XDG_STATE_HOME","state")):e[key]=str(session/folder)
                    e.pop("DISPLAY",None);e.pop("DBUS_SESSION_BUS_ADDRESS",None)
                    source='''import gi,json
gi.require_version("Gtk","3.0")
from gi.repository import Gtk,GLib
window=Gtk.Window(title="Independent GTK3 fixture")
window.add(Gtk.Button(label="A real GTK button"));window.show_all()
def sample():
    c=window.get_style_context().get_background_color(Gtk.StateFlags.NORMAL)
    s=Gtk.Settings.get_default()
    print(json.dumps(dict(color="#%02X%02X%02X"%(round(c.red*255),round(c.green*255),round(c.blue*255)),icon=s.get_property("gtk-icon-theme-name"),dark=s.get_property("gtk-application-prefer-dark-theme"))),flush=True)
    window.destroy();Gtk.main_quit();return False
GLib.timeout_add(400,sample);Gtk.main()
'''
                    out=subprocess.check_output(["/usr/bin/python3","-c",source],env=e,text=True,timeout=20)
                    result=json.loads(out)
                    profile=json.loads((session/"ecosystem.json").read_text())
                    phase_palette=json.loads((session/"assets/world.json").read_text())["phases"][phase]
                    assert result["color"]==phase_palette["base"].upper(),result
                    mode="light" if phase=="day" else "dark"
                    assert result["icon"]==profile["generated"]["icon_themes"][mode],result
                    assert result["dark"]==(mode=="dark"),result
                gtk_probe("day")
                time.sleep(1)
                day=args.shots/"Wayfarer-native-day.png"; world("screenshot",session,day)
                with Image.open(day) as im:
                    assert im.size==(1280,720)
                    if args.v4:
                        assert (session/"assets/day.png").read_bytes()==sources["assets/day.png"].read_bytes()
                        assert im.convert("RGB").getpixel((20,70))==(40,94,168)
                    # The hotbar is a real layer surface at screen bottom, not a screenshot of a mock.
                    pixels=im.convert("RGB").crop((0,720-state["height"],1280,720))
                    assert len(pixels.getcolors(2000000))>25
                world("terminal",session)
                terminal=wait_for(status,lambda s:any(w["app_id"]=="scenepack.terminal" for w in s["windows"]))
                rect=next(w["rect"] for w in terminal["windows"] if w["app_id"]=="scenepack.terminal")
                assert rect["y"]+rect["height"]<=720-state["height"],rect
                world("workspace",session,2)
                wait_for(hotbar,lambda s:s["workspace"]==2)
                world("catalog",session)
                wait_for(status,lambda s:any("ScenePack · Inventory" in str(w["name"]) for w in s["windows"]))
                before=json.loads((session/"session.json").read_text())["pid"]
                world("set",session,"23:11")
                after=wait_for(hotbar,lambda s:s["phase"]=="night")
                with zipfile.ZipFile(session/"source.scenepack") as z:
                    assert after["icon_sha256"]==hashlib.sha256(z.read("desktop/bar-terminal-dark.png")).hexdigest()
                assert after["palette"]!=state["palette"]
                if args.v4:
                    assert after["v4_dock"]["size"]==48 and after["v4_dock"]["radius"]==12
                    assert after["v4_dock"]["colors"]["background"]==after["palette"]["base"]
                    wait_for(hotbar,lambda s:s["actual_background"]==s["palette"]["base"].upper() and s["phase"]=="night")
                gtk_probe("night")
                assert json.loads((session/"session.json").read_text())["pid"]==before
                time.sleep(1)
                night=args.shots/"Wayfarer-native-night-inventory.png"; world("screenshot",session,night)
                assert day.read_bytes()!=night.read_bytes()
                if args.v4:
                    assert (session/"assets/night.png").read_bytes()==sources["assets/night.png"].read_bytes()
                    world("workspace",session,3)
                    wait_for(hotbar,lambda q:q["workspace"]==3)
                    time.sleep(.6)
                    empty_night=args.shots/"Wayfarer-native-night-desktop.png"
                    world("screenshot",session,empty_night)
                    with Image.open(empty_night) as im:
                        assert im.convert("RGB").getpixel((20,70))==(203,142,65)
                    world("workspace",session,2)
                if args.entry=="import":
                    # Run the same native review window and actual Apply button
                    # in the nested compositor with a disposable in-session config.
                    data=json.loads((session/"session.json").read_text())
                    e=env.copy();e.update(XDG_RUNTIME_DIR=str(session/"runtime"),WAYLAND_DISPLAY=data["display"],GDK_BACKEND="wayland")
                    for key,folder in (("XDG_CONFIG_HOME","config"),("XDG_DATA_HOME","data"),("XDG_CACHE_HOME","cache"),("XDG_STATE_HOME","state")):e[key]=str(session/folder)
                    e.pop("DISPLAY",None);e.pop("DBUS_SESSION_BUS_ADDRESS",None)
                    result_path=root/"gui-result.json";approved=root/"click-apply"
                    gui=subprocess.Popen(["/usr/bin/python3","-B",str(ROOT/"tests/importer_gui_smoke.py"),str(pack),str(result_path),str(approved)],
                                         env=e,stdout=log,stderr=log)
                    try:
                        view=wait_for(lambda:json.loads(result_path.read_text()),lambda r:r.get("state")=="reviewed",40)
                        assert view["selected"]==["kitty"],view
                        world("screenshot",session,args.shots/"ScenePack-import-review.png")
                        approved.write_text("apply")
                        done=wait_for(lambda:json.loads(result_path.read_text()),lambda r:r.get("state")=="restored",40)
                        assert done["byte_exact"],done
                        assert gui.wait(timeout=10)==0
                    finally:
                        if gui.poll() is None:gui.terminate();gui.wait(timeout=10)
                assert (session/"chrome/theme/manifest.json").is_file()
                assert (session/"app-themes/kitty/dark.conf").is_file()
                assert all(not list(Path(env[key]).iterdir()) for key in ("XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_DATA_HOME"))
                print("PASS: imported portable pack drives native hotbar, source artwork checksum, reserved workarea, true terminal and native inventory windows, workspace state and phase update; outer XDG data untouched.")
            except BaseException:
                log.flush(); log.seek(0); print(log.read()[-6000:])
                for f in ("sway.log","hotbar.log"):
                    if (session/f).exists(): print(f,(session/f).read_text()[-6000:])
                raise
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try: proc.wait(timeout=12)
                    except subprocess.TimeoutExpired: proc.kill(); proc.wait()

if __name__=="__main__": main()
