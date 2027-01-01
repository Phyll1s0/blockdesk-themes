"""Real unprivileged Wayland input, layer ordering, pause, and restart acceptance."""
from pathlib import Path
import tempfile, subprocess, os, json, time, hashlib, argparse, shlex
from layout_native_smoke import wait_for, tree_nodes, assert_png, fingerprint
from PIL import Image,ImageChops,ImageStat,ImageOps
ROOT=Path(__file__).resolve().parents[1]
CLI=ROOT/"linux/scenepack"
def read(p):return json.loads(p.read_text())
def test(pack,shots,pointer,theme="living-garden",anchored=False):
    with tempfile.TemporaryDirectory(prefix="living-native-") as tmp:
        root=Path(tmp);env=os.environ.copy()
        home=root/"home";home.mkdir();env.update(HOME=str(home),LC_ALL="C.UTF-8")
        for k in ("CONFIG","CACHE","STATE","DATA"):
            d=root/k;d.mkdir(mode=0o700);env["XDG_"+k+"_HOME"]=str(d)
        outer=[root/k for k in ("CONFIG","CACHE","STATE","DATA")]
        base=fingerprint(outer)
        saves=root/"saves";saves.mkdir(mode=0o700)
        def cli(*a):return subprocess.check_output([str(CLI),*map(str,a)],env=env,text=True,stderr=subprocess.STDOUT,timeout=40)
        review=json.loads(cli("import",pack,"--plan","--headless"))
        assert review["session"]["play"]["module"]=="garden"
        def launch(path):
            log=(root/(path.name+".log")).open("w")
            proc=subprocess.Popen([str(CLI),"import",str(pack),"--session",str(path),"--headless","--time","11:30","--size","1280x720","--play","--play-save-dir",str(saves)],env=env,stdout=log,stderr=log)
            log.close();return proc
        def terminate(proc):
            if proc.poll() is None:
                proc.terminate();proc.wait(timeout=15)
        path=root/"world"
        proc=launch(path)
        def evidence():return read(path/"play-evidence.json")
        def sway(cmd=None,kind="command"):
            args=["swaymsg","-s",read(path/"session.json")["socket"],"-r","-t",kind]
            if cmd:args.append(cmd)
            value=json.loads(subprocess.check_output(args,text=True,timeout=8))
            if cmd:assert all(x["success"] for x in value),value
            return value
        def click(target):
            point(*evidence()["targets"][str(target)])
        def point(x,y):
            data=read(path/"session.json")
            e=env.copy();e.update(XDG_RUNTIME_DIR=str(path/"runtime"),WAYLAND_DISPLAY=data["display"])
            for k in ("WAYLAND_SOCKET","DISPLAY"):e.pop(k,None)
            subprocess.run([str(pointer),str(x),str(y)],env=e,check=True,timeout=8)
        def cap(name):
            out=shots/(name+".png");cli("world","screenshot",path,out);assert_png(out);return out
        try:
            first=wait_for(evidence,lambda e: len(e["targets"])==7,"background did not map")
            assert first["layer"]=="background" and first["keyboard"]=="none"
            wait_for(lambda:cli("world","status",path),bool,"nested session unavailable")
            def album():return read(path/"explore-evidence.json")
            wait_for(album,lambda e:e["combined"] and not e["mapped"],"Unified album did not start hidden")
            assert not any(n.get("app_id") or n.get("name")=="ScenePack Living Garden" for n in tree_nodes(sway(kind="get_tree"))),"garden was an ordinary application window"
            time.sleep(.5);empty=cap("garden-empty")
            if anchored:
                bar=json.loads(subprocess.check_output(["swaymsg","-s",read(path/"session.json")["socket"],"-r","-t","get_bar_config","scene"],text=True))
                assert bar["mode"]=="hide" and bar["hidden_state"]=="hide","Duplicate Sway top bar not hidden"
                # The default state is genuinely edge-to-edge painted art, not
                # just a config flag. Avoid the HUD which begins below y=38.
                image=Image.open(path/"assets/day.png")
                expected=ImageOps.fit(image.convert("RGB"),(1280,720),method=Image.Resampling.BILINEAR)
                with Image.open(empty) as actual:
                    area=(450,0,950,26)
                    delta=sum(ImageStat.Stat(ImageChops.difference(expected.crop(area),actual.convert("RGB").crop(area))).mean)/3
                    assert delta<12,"Default top bar obscured the actual artwork"
                image.close()
            click(0)
            planted=wait_for(evidence,lambda e:e["state"]["plants"][0]>0,"real background press not delivered")
            assert planted["state"]["actions"]==1
            growing=cap("garden-growing")
            if anchored:
                # Verify actual screenshot pixels change at the painted soil,
                # not merely the evidence/state JSON. Unrelated lake is intact.
                with Image.open(empty) as a,Image.open(growing) as b:
                    x,y=first["targets"]["0"]
                    region=(x-50,y-28,x+50,y+27)
                    difference=ImageChops.difference(a.convert("RGB").crop(region),b.convert("RGB").crop(region))
                    assert sum(ImageStat.Stat(difference).sum)>800,"No visible crop-stage pixel changes at artwork anchor"
                    assert .22<x/a.width<.35 and .54<y/a.height<.65,"Crop target not on painted soil"
                for target in first["targets"].values():assert 10<=target[0]<=1270 and 26<=target[1]<=640
            cli("world","terminal",path)
            foot=wait_for(lambda:[n for n in tree_nodes(sway(kind="get_tree")) if n.get("app_id")=="scenepack.terminal"],bool,"real foreground Foot unavailable")[0]
            sway(f"[con_id={foot['id']}] fullscreen enable")
            wait_for(evidence,lambda e:e["paused"],"foreground did not pause periodic redraw")
            data=read(path/"session.json")
            keyenv=env.copy();keyenv.update(XDG_RUNTIME_DIR=str(path/"runtime"),WAYLAND_DISPLAY=data["display"])
            for k in ("WAYLAND_SOCKET","DISPLAY"):keyenv.pop(k,None)
            marker=path/"foreground-input.txt"
            subprocess.run(["wtype","-s","200","printf foreground-ok > "+shlex.quote(str(marker)),"-k","Return"],env=keyenv,check=True,timeout=10)
            wait_for(lambda:marker.read_text(),lambda v:v=="foreground-ok","actual foreground keyboard input did not reach Foot")
            frozen=evidence()["draw_count"]
            time.sleep(2.5)
            assert evidence()["draw_count"]<=frozen+1,"covered background was continuously drawing"
            # Actual pointer on coordinates now covered by the foreground client.
            click(1);time.sleep(1)
            assert evidence()["state"]["actions"]==1,"foreground click leaked to background"
            cap("garden-covered")
            sway(f"[con_id={foot['id']}] kill")
            wait_for(evidence,lambda e:not e["paused"],"background did not resume")
            if anchored:
                # One real session: visible layer-shell app affordance, native
                # album, real application, explicit return with app still alive,
                # then closing it from another workspace without focus theft.
                before_scene=evidence()["state"]
                native_pid=read(path/"session.json")["pid"]
                bar_data=wait_for(lambda:read(path/"hotbar.json"),lambda e: e.get("action_targets",{}).get("Apps",[-1,-1])[1]>600,"Native Apps control not allocated")
                point(*bar_data["action_targets"]["Apps"])
                wait_for(album,lambda e:e["mapped"] and e["mode"]=="inventory","Visible hotbar did not open native album")
                cap("world-album")
                def launch_foot():
                    subprocess.run(["wtype","-s","210","foot","-s","110"],env=keyenv,check=True,timeout=10)
                    chosen=wait_for(album,lambda e:e.get("selected") and "foot" in e["selected"].lower() and len(e.get("launch_target",[]))==2,"Installed Foot is not discoverable")
                    point(*chosen["launch_target"])
                    return chosen
                chosen=launch_foot()
                def windows():return json.loads(cli("world","status",path))["windows"]
                actual=wait_for(windows,lambda rows:any("foot" in (w.get("app_id") or "").lower() and w.get("workspace")==2 for w in rows),"Album did not launch real Foot on working workspace")
                focus=next(w for w in actual if "foot" in (w.get("app_id") or "").lower())
                wait_for(album,lambda e:not e["mapped"] and e["last_launch"]==chosen["selected"],"Native album did not yield focus")
                cap("world-working")
                subprocess.run(["wtype","-M","logo","-k","e","-m","logo"],env=keyenv,check=True,timeout=10)
                wait_for(lambda:json.loads(cli("world","status",path)),lambda e:any(w["focused"] and w["num"]==1 for w in e["workspaces"]) and any(w["id"]==focus["id"] for w in e["windows"]),"Super+E did not return while preserving the working app")
                wait_for(evidence,lambda e:not e["paused"] and e["state"]==before_scene,"Return lost playable state")
                cap("world-returned")
                # Return to the living workspace from an actual app once more.
                sway("workspace number 2")
                sway(f"[con_id={focus['id']}] kill")
                time.sleep(.5)
                assert not album()["mapped"] and read(path/"session.json")["pid"]==native_pid
                sway("workspace number 1")
                wait_for(evidence,lambda e:not e["paused"],"Garden not visible after the workspace round-trip")
                # Exercise a fresh launch + automatic return while staying on
                # its workspace. Earlier explicit return canceled pending state.
                point(*bar_data["action_targets"]["Apps"])
                wait_for(album,lambda e:e["mapped"] and e["mode"]=="inventory","Second album did not open")
                launch_foot()
                actual=wait_for(windows,lambda rows:any("foot" in (w.get("app_id") or "").lower() and w.get("workspace")==2 for w in rows),"Second real launch not observed")
                focus=next(w for w in actual if "foot" in (w.get("app_id") or "").lower())
                wait_for(album,lambda e:not e["mapped"] and e["pending_return"],"Return tracker unavailable")
                time.sleep(.5)
                sway(f"[con_id={focus['id']}] kill")
                wait_for(lambda:json.loads(cli("world","status",path)),lambda e:any(w["focused"] and w["num"]==1 for w in e["workspaces"]),"Closing tracked app did not return to the garden")
                wait_for(evidence,lambda e:not e["paused"] and e["state"]==before_scene,"Automatic return lost crop state")
                assert read(path/"session.json")["pid"]==native_pid and not album()["mapped"]
                point(*bar_data["action_targets"]["Apps"])
                wait_for(album,lambda e:e["mapped"] and e["mode"]=="inventory","Third album did not open")
                launch_foot()
                actual=wait_for(windows,lambda rows:any("foot" in (w.get("app_id") or "").lower() and w.get("workspace")==2 for w in rows),"Third real launch not observed")
                focus=next(w for w in actual if "foot" in (w.get("app_id") or "").lower())
                sway("workspace number 3")
                wait_for(album,lambda e:not e["mapped"] and not e["pending_return"],"Deliberate workspace switch did not cancel automatic return")
                sway(f"[con_id={focus['id']}] kill");time.sleep(.6)
                assert any(w["num"]==3 and w["focused"] for w in sway(kind="get_workspaces")),"Closing an app on another workspace stole focus"
                sway("workspace number 1")
            time.sleep(max(0,planted["state"]["plants"][0]+12-time.time())+1)
            click(0)
            wait_for(evidence,lambda e:e["state"]["harvest"]==1,"crop not harvested")
            click("fish")
            cast=wait_for(evidence,lambda e:e["state"]["fish_at"]>0,"fishing cast not delivered")
            time.sleep(max(0,cast["state"]["fish_at"]+5-time.time())+1)
            click("fish")
            final=wait_for(evidence,lambda e:e["state"]["fish"]==1,"fish not caught")
            click(2)
            final=wait_for(evidence,lambda e:e["state"]["plants"][2]>0,"second planting failed")
            cap("garden-harvest")
            if anchored:
                for i in (0,1,3,4,5):
                    click(i);wait_for(evidence,lambda e,i=i:e["state"]["plants"][i]>0,"Additional planted crop missing")
                all_plants=evidence()["state"]["plants"]
                time.sleep(max(0,max(all_plants)+12-time.time())+1)
                cap("garden-ripe")
                final=evidence()
            state=final["state"]
            assert read(saves/("play-"+theme+".json"))==state
        except BaseException:
            for p in (root/"world.log",path/"play.log",path/"explore.log",path/"hotbar.log",path/"sway.log",path/"explore-evidence.json",path/"hotbar.json",path/"session.json"):
                if p.exists(): print(p.name,p.read_text(errors="replace")[-6000:])
            raise
        finally:terminate(proc)
        path=root/"restart";proc=launch(path)
        try:
            last=wait_for(evidence,lambda e:e["state"]==state,"save did not persist across real relaunch")
            day=cap("garden-restored")
            if anchored:
                for phase,when in (("night","21:00"),("dawn","06:30"),("dusk","18:30")):
                    cli("world","set",path,when)
                    ev=wait_for(evidence,lambda e:e["phase"]==phase,"Anchored phase did not update")
                    assert ev["state"]==state and len(ev["targets"])==7
                    shot=cap("garden-"+phase)
                    with Image.open(day) as a,Image.open(shot) as b:
                        region=(400,110,1000,350)
                        error=sum(ImageStat.Stat(ImageChops.difference(a.convert("RGB").crop(region),b.convert("RGB").crop(region))).mean)/3
                        assert error>15,"Phase art did not visibly change"
            assert fingerprint(outer)==base,"outer XDG changed"
        finally:terminate(proc)
        return {"format":"scene.play-native-evidence/1","input":"real Wayland zwlr_virtual_pointer_v1","outcomes":dict(covered_click_ignored=True,ordinary_app_mapped=True,foreground_keyboard_input=True,no_ordinary_garden_window=True,visibility_pause=True,covered_draw_paused=True,harvest=True,fishing=True,persistence=True,host_xdg_unchanged=True,combined_album_and_garden=anchored,actual_visible_launcher=anchored,explicit_return_keeps_app=anchored,automatic_garden_return=anchored,deliberate_workspace_focus_respected=anchored),"state":state,"captures":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in shots.glob("*.png")}}
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--pack",type=Path,required=True);p.add_argument("--shots",type=Path,required=True);p.add_argument("--pointer",type=Path,required=True);p.add_argument("--theme",default="living-garden");p.add_argument("--anchored",action="store_true");a=p.parse_args()
    result=test(a.pack,a.shots,a.pointer,a.theme,a.anchored)
    (a.shots/"native-evidence.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
