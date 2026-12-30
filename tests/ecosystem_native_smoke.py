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
        report=json.loads(cli("ecosystem","plan",pack,"--phase","day"))
        with (root/"runner.log").open("w+") as log:
            proc=subprocess.Popen([str(CLI),"ecosystem","launch",str(pack),str(session),"--headless","--time","11:30"],
                                  env=env,stdout=log,stderr=log)
            try:
                first=wait_for(status,lambda s:s["backend"]=="headless" and s["clock"]["phase"]=="day",40)
                state=wait_for(hotbar,lambda s:s["mapped"] and s["phase"]=="day" and s["height"]>40 and s["width"]>1000,40)
                assert state["palette"]==report["phase_palette"]
                import zipfile
                with zipfile.ZipFile(pack) as z:
                    assert state["icon_sha256"]==hashlib.sha256(z.read("desktop/bar-terminal.png")).hexdigest()
                assert state["width"]>1000,state
                time.sleep(1)
                day=args.shots/"Wayfarer-native-day.png"; world("screenshot",session,day)
                with Image.open(day) as im:
                    assert im.size==(1280,720)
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
                with zipfile.ZipFile(pack) as z:
                    assert after["icon_sha256"]==hashlib.sha256(z.read("desktop/bar-terminal-dark.png")).hexdigest()
                assert after["palette"]!=state["palette"]
                assert json.loads((session/"session.json").read_text())["pid"]==before
                time.sleep(1)
                night=args.shots/"Wayfarer-native-night-inventory.png"; world("screenshot",session,night)
                assert day.read_bytes()!=night.read_bytes()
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
