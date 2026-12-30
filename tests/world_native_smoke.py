"""Real Sway/wlroots test, never a mock. Nonzero on a broken native runtime.

Exit 77 only when explicitly allowed and the environment forbids socket creation.
Run as a non-root user with sway, swaybar, swaybg, foot, grim, wofi, Pillow.
"""
from pathlib import Path
import argparse
import json
import os
import shutil
import socket
import subprocess
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
CLI=ROOT/"linux/scenepack"

def wait_for(call,predicate,seconds=20):
    end=time.monotonic()+seconds
    last=None
    while time.monotonic()<end:
        try:
            last=call()
            if predicate(last): return last
        except (ValueError,OSError,subprocess.CalledProcessError): pass
        time.sleep(.25)
    raise RuntimeError("native desktop condition not met: "+str(last)[:1200])

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--allow-unavailable",action="store_true")
    p.add_argument("--shots",type=Path)
    args=p.parse_args()
    if os.geteuid()==0: raise RuntimeError("run as a regular user")
    missing=[x for x in ("sway","swaymsg","swaybar","swaybg","foot","grim","wofi") if not shutil.which(x)]
    if missing: raise RuntimeError("missing: "+", ".join(missing))
    try:
        with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM): pass
    except PermissionError:
        print("UNAVAILABLE: environment denies native AF_UNIX socket creation")
        return 77 if args.allow_unavailable else 1
    from PIL import Image
    with tempfile.TemporaryDirectory(prefix="scenepack-world-") as tmp:
        root=Path(tmp); session=root/"world"
        out=(args.shots or root); out.mkdir(parents=True,exist_ok=True)
        env=os.environ.copy()
        env["XDG_CONFIG_HOME"]=str(root/"outer-config")
        env["XDG_CACHE_HOME"]=str(root/"outer-cache")
        env["XDG_STATE_HOME"]=str(root/"outer-state")
        env["XDG_DATA_HOME"]=str(root/"outer-data")
        for key in ("XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_DATA_HOME"):
            Path(env[key]).mkdir()
        def cmd(*arguments):
            return subprocess.check_output([str(CLI),"world",*map(str,arguments)],env=env,text=True,stderr=subprocess.STDOUT,timeout=15)
        def status(): return json.loads(cmd("status",session))
        with (root/"runner.log").open("w+") as log:
            proc=subprocess.Popen([str(CLI),"world","run",str(session),"--headless","--time","08:30"],env=env,stdout=log,stderr=log)
            try:
                first=wait_for(status,lambda s:s["backend"]=="headless" and s["clock"]["phase"]=="day")
                assert any(o["active"] for o in first["outputs"])
                time.sleep(2) # synchronous screenshot after native swaybg/swaybar map.
                day=out/"Blockwild-native-day.png"; cmd("screenshot",session,day)
                with Image.open(day) as image:
                    assert image.size==(1280,720),image.size
                    assert len(image.getcolors(maxcolors=2000000))>30,"native capture is blank"
                state=json.loads((session/"session.json").read_text()); pid=state["pid"]
                # Actual native workspace change and client, not a browser mock.
                cmd("terminal",session)
                opened=wait_for(status,lambda s:any(w.get("app_id")=="scenepack.terminal" for w in s["windows"]))
                assert any(w["rect"]["width"]>100 for w in opened["windows"])
                cmd("workspace",session,2)
                wait_for(status,lambda s:any(w["num"]==2 and w["focused"] for w in s["workspaces"]))
                cmd("terminal",session)
                N=wait_for(status,lambda s:sum(w.get("app_id")=="scenepack.terminal" for w in s["windows"])>=2)
                assert len(N["workspaces"])>=2
                cmd("set",session,"21:00")
                wait_for(status,lambda s:s["clock"]["phase"]=="night" and len(s["windows"])>=2)
                assert json.loads((session/"session.json").read_text())["pid"]==pid
                # Native bar configuration must reflect the new palette.
                bar=json.loads(subprocess.check_output(["swaymsg","-s",state["socket"],"-r","-t","get_bar_config","scene"],text=True))
                assert bar["colors"]["background"].lower().startswith("#101b30"),bar["colors"]
                time.sleep(2)
                night=out/"Blockwild-native-night-window.png"; cmd("screenshot",session,night)
                assert day.read_bytes()!=night.read_bytes()
                cmd("set",session,"auto")
                wait_for(status,lambda s:s["clock"]["mode"]=="auto")
                # Private outer config untouched, non-root real compositor.
                assert all(not list(Path(env[key]).iterdir()) for key in ("XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_DATA_HOME"))
                print("PASS native Sway: real output, workspace switch, 2 Wayland clients, same-process phase switch, native bar color, screenshots")
            except Exception:
                log.flush(); log.seek(0); print(log.read()[-4000:])
                native=session/"sway.log"
                if native.exists(): print(native.read_text()[-4000:])
                raise
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try: proc.wait(timeout=10)
                    except subprocess.TimeoutExpired: proc.kill(); proc.wait()
    return 0
if __name__=="__main__": raise SystemExit(main())
