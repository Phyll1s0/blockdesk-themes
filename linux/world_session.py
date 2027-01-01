#!/usr/bin/env python3
"""Opt-in nested-only Sway compositor. No display manager or host config edits."""
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from datetime import datetime

ROOT=Path(__file__).resolve().parents[1]
sys.dont_write_bytecode=True
sys.path.insert(0,str(ROOT/"pack")); sys.path.insert(0,str(ROOT/"linux"))
import world_scene as scene

SAFE_PATH=re.compile(r"/[A-Za-z0-9_./-]+\Z")
TOOLS=("sway","swaymsg","swaybar","swaybg","foot","wofi","grim")
SCRIPT=Path(__file__).resolve()
SIZE_RE=re.compile(r"(?:[6-9][0-9]{2}|1[0-9]{3}|2[0-5][0-9]{2})x(?:[4-9][0-9]{2}|1[0-4][0-9]{2})\Z")

def need(test,message):
    if not test: raise ValueError(message)
def path_ok(path):
    path=Path(path).absolute()
    need(SAFE_PATH.fullmatch(str(path)) and path.resolve()==path,"use an absolute path with safe characters, no symlinks")
    return path

def private_dir(path):
    path=path_ok(path)
    info=path.stat()
    need(stat.S_ISDIR(info.st_mode) and info.st_uid==os.getuid() and not info.st_mode & 0o077,"session directory not private")
    return path

def read_json(path):
    with path.open() as stream:
        return json.load(stream)

def tools():
    missing=[name for name in TOOLS if not shutil.which(name)]
    need(not missing,"install missing native utilities: "+", ".join(missing))

def get_session(path):
    path=private_dir(path)
    data=read_json(path/"session.json")
    sock=Path(data["socket"])
    runtime=path/"runtime"
    need(sock.parent==runtime and sock.name.startswith("sway-ipc.") and stat.S_ISSOCK(sock.lstat().st_mode),
         "no live ScenePack-specific IPC socket")
    wayland=runtime/data["display"]
    need(wayland.parent==runtime and stat.S_ISSOCK(wayland.lstat().st_mode),"no live ScenePack Wayland socket")
    return path,data

def ipc(sock,command=None,kind="command"):
    args=["swaymsg","-s",str(sock),"-r","-t",kind]
    if command is not None: args.append(command)
    p=subprocess.run(args,capture_output=True,text=True,timeout=5)
    if p.returncode: raise RuntimeError((p.stderr+" "+p.stdout).strip()[:1000])
    value=json.loads(p.stdout)
    if kind=="command":
        need(isinstance(value,list) and value and all(v.get("success") for v in value),"Sway rejected command: "+str(value))
    return value

def call_script(*args):
    return shlex.join([sys.executable,"-I","-B",str(SCRIPT),*map(str,args)])

def colors_lines(c):
    # Sway has true server-side window borders and its native workspace bar.
    return [
        f"client.focused {c['accent']} {c['surface']} {c['ink']} {c['signal']} {c['accent']}",
        f"client.focused_inactive {c['surface']} {c['base']} {c['ink']} {c['surface']} {c['surface']}",
        f"client.unfocused {c['surface']} {c['base']} {c['ink']} {c['surface']} {c['surface']}",
        f"client.urgent {c['signal']} {c['surface']} {c['ink']} {c['signal']} {c['signal']}",
    ]

def bar_colors(c):
    return [
        f"background {c['base']}",f"statusline {c['ink']}",f"separator {c['surface']}",
        f"focused_workspace {c['accent']} {c['accent']} {c['base']}",
        f"active_workspace {c['surface']} {c['surface']} {c['ink']}",
        f"inactive_workspace {c['base']} {c['base']} {c['ink']}",
        f"urgent_workspace {c['signal']} {c['signal']} {c['base']}",
    ]

def config(path,phase,c,size,explore=False,play=False):
    terminal=call_script("terminal",path)
    menu=call_script("menu",path)
    lines=[
        "# Trusted ScenePack session. No includes or commands from imported themes.",
        "xwayland disable","set $mod Mod4","font pango:DejaVu Sans 10",
        "default_border normal 2","default_floating_border normal 2",
        "gaps inner 14","gaps outer 16","smart_borders off",
        f"output * mode {size}",
        *([] if play else [f"output * bg {path/'assets'/(phase+'.png')} fill"]),
        *colors_lines(c),
        f"bindsym $mod+Return exec {terminal}",f"bindsym $mod+d exec {menu}",
        "bindsym $mod+q kill","bindsym $mod+f fullscreen toggle","bindsym $mod+Shift+space floating toggle",
        "bindsym $mod+Left focus left","bindsym $mod+Right focus right",
        "bindsym $mod+Up focus up","bindsym $mod+Down focus down",
        "bindsym $mod+Shift+Left move left","bindsym $mod+Shift+Right move right",
        "bindsym $mod+Shift+e exit",
    ]
    if explore:
        # Keyboard shortcuts are compositor-scoped only with Super. Ordinary
        # B/Tab/Esc/M/H belong to the focused Explorer client, not other apps.
        lines.extend(['for_window [title="^ScenePack Explorer$"] border none',
                      'for_window [app_id="^scenepack.explorer$"] border none'])
        for name,key in (("scene","e"),("inventory","b"),("wheel","Tab"),("map","m")):
            lines.append(f"bindsym $mod+{key} exec {call_script('explore',path,name)}")
    if (path/"assets/layout.json").is_file():
        # Trusted fixed app id/title prefix, not a regular expression from the pack.
        lines.extend(['for_window [app_id="^scenepack.layout-window$"] floating enable',
                      'for_window [title="^ScenePack layout · "] floating enable'])
    for i in range(1,10):
        lines.extend([f"bindsym $mod+{i} workspace number {i}",f"bindsym $mod+Shift+{i} move container to workspace number {i}"])
    # The anchored game has its own native themed time/workspace controls.
    # Preserve the ordinary Sway bar, but let users reveal it with Super
    # rather than overlaying a duplicate bright strip on the artwork.
    scenic_bar=False
    if play and not (path/"assets/layout.json").is_file():
        scenic_bar=read_json(path/"play-config.json")["spec"]["format"]=="scene.play/2"
    lines.extend(["bar {","    id scene","    position top","    height 30","    font pango:DejaVu Sans 10",
        *(["    mode hide","    hidden_state hide","    modifier Mod4"] if scenic_bar else []),
        "    workspace_buttons yes","    status_padding 6","    workspace_min_width 30",f"    status_command {call_script('bar',path)}",
        "    colors {", *("        "+x for x in bar_colors(c)), "    }","}"])
    return "\n".join(lines)+"\n"

def clock_request(path):
    return read_json(path/"clock.json")

def phase_update(path,sock,doc,snapshot,old):
    phase=snapshot["phase"]
    def commands(name):
        c=doc["phases"][name]
        # Only validated phases and color literals become IPC commands.
        lines=[*([] if (path/"play-config.json").exists() else [f"output * bg {path/'assets'/(name+'.png')} fill"]),*colors_lines(c)]
        lines.extend("bar scene colors "+line for line in bar_colors(c))
        return "; ".join(lines)
    if old!=phase:
        try: ipc(sock,commands(phase))
        except (ValueError,RuntimeError,OSError,subprocess.TimeoutExpired):
            # IPC lists are not inherently transactional. Restore the prior
            # phase on partial rejection and leave published state unchanged.
            try: ipc(sock,commands(old))
            except (ValueError,RuntimeError,OSError,subprocess.TimeoutExpired):
                print("scene rollback incomplete; exit nested session to restore baseline",file=sys.stderr)
            raise
    scene.atomic_json(path/"phase.json",snapshot)
    return phase

def boot_env(path,headless):
    env=os.environ.copy()
    outer=(env.get("XDG_RUNTIME_DIR"),env.get("WAYLAND_DISPLAY"))
    for key in list(env):
        if key.startswith("WLR_") or key in ("SWAYSOCK","I3SOCK","WAYLAND_SOCKET","WAYLAND_DISPLAY",
             "DBUS_SESSION_BUS_ADDRESS","SESSION_MANAGER","XDG_ACTIVATION_TOKEN","DESKTOP_STARTUP_ID"):
            env.pop(key,None)
    runtime=path/"runtime"
    runtime.mkdir(mode=0o700)
    env.update(XDG_RUNTIME_DIR=str(runtime),XDG_CURRENT_DESKTOP="sway",XDG_SESSION_DESKTOP="sway",
               XDG_SESSION_TYPE="wayland",WLR_LIBINPUT_NO_DEVICES="1")
    # Child apps have their own config/cache/state/data; no app profiles touched.
    for key,folder in (("XDG_CONFIG_HOME","config"),("XDG_CACHE_HOME","cache"),("XDG_STATE_HOME","state"),("XDG_DATA_HOME","data")):
        dest=path/folder; dest.mkdir(mode=0o700); env[key]=str(dest)
    env["GDK_BACKEND"]="wayland"
    if headless:
        env.pop("DISPLAY",None)
        env.update(WLR_BACKENDS="headless",WLR_HEADLESS_OUTPUTS="1",WLR_RENDERER="pixman")
    elif outer[1]:
        outer_path=Path(outer[1])
        if not outer_path.is_absolute():
            need(outer[0],"missing host Wayland runtime")
            outer_path=Path(outer[0])/outer_path
        need(stat.S_ISSOCK(outer_path.stat().st_mode),"host Wayland socket missing")
        env.pop("DISPLAY",None)
        env.update(WLR_BACKENDS="wayland",WAYLAND_DISPLAY=str(outer_path),WLR_WL_OUTPUTS="1")
    elif env.get("DISPLAY"):
        env.update(WLR_BACKENDS="x11",WLR_X11_OUTPUTS="1")
    else: raise ValueError("no outer display; use explicit --headless to test")
    return env

def activate_private_gtk(path,doc,phase,report):
    # Standard GTK3 user stylesheet and icon settings in disposable XDG root;
    # launched apps may read these at startup. Existing apps are not restarted.
    import app_exports
    base=path/"config"/"gtk-3.0"
    base.mkdir(mode=0o700,exist_ok=True)
    files={"gtk.css":app_exports.gtk_css(doc["phases"][phase]),
           "settings.ini":"[Settings]\ngtk-icon-theme-name="+report["generated"]["icon_themes"][scene.MODE[phase]]+"\ngtk-application-prefer-dark-theme="+("true" if scene.MODE[phase]=="dark" else "false")+"\n"}
    for file,text in files.items():
        fd,temp=tempfile.mkstemp(prefix=".gtk-",dir=base)
        try:
            with os.fdopen(fd,"w") as out:out.write(text);out.flush();os.fsync(out.fileno())
            os.replace(temp,base/file)
        finally:
            if os.path.exists(temp):os.unlink(temp)

def run_session(args):
    ecosystem_mode=getattr(args,"ecosystem",False)
    explore=bool(getattr(args,"explore",False));initial_view="scene"
    preference_dir=getattr(args,"preferences_dir",None)
    play=bool(getattr(args,"play",False)); save_dir=getattr(args,"play_save_dir",None)
    combined=False
    need(not save_dir or play,"--play-save-dir requires --play")
    need(not play or ecosystem_mode,"Play requires ecosystem import")
    need(not explore or ecosystem_mode,"Exploration needs a validated ecosystem package.")
    need(os.geteuid()!=0,"run the nested desktop as a regular user, never root")
    tools()
    if ecosystem_mode:
        try:
            import gi
            gi.require_version("Gtk","3.0"); gi.require_version("GtkLayerShell","0.1")
        except (ImportError,ValueError) as error:
            raise ValueError("Native ecosystem needs python3-gi, gir1.2-gtk-3.0 and gir1.2-gtklayershell-0.1.") from error
    need(SIZE_RE.fullmatch(args.size),"size must be WIDTHxHEIGHT, 600–2599 by 400–1499")
    path=path_ok(args.session)
    need(not os.path.lexists(path),"choose a new session directory; nothing is overwritten")
    need(SAFE_PATH.fullmatch(str(SCRIPT)) and SAFE_PATH.fullmatch(sys.executable),"use a checkout path containing safe characters")
    req={"mode":"preview","time":args.time} if args.time else {"mode":"auto"}
    snap=scene.snapshot(req)
    if ecosystem_mode:
        import ecosystem
        with ecosystem.source(args.pack) as inputs:
            # Untrusted package and required component support are checked before
            # creating the destination. Remove only our own fresh failed directory.
            advanced=inputs[2].get("_v4")
            if advanced:
                import skinpack_v4
                values=skinpack_v4.phase_schedule(advanced)
                schedule=tuple((p,scene.parse_time(values[p])) for p in scene.PHASES)
                snap=scene.snapshot(req,schedule=schedule)
            reviewed,_=ecosystem.plan(*inputs,snap["phase"])
            need(not reviewed.get("required_unsupported"),"Required component unsupported.")
            play_spec=reviewed.get("play")
            need(not play or play_spec,"Pack does not declare playable background")
            need(not play_spec or not play_spec["required"] or play,"Required play module: explicitly launch with --play")
            if play:
                # v5 owns its authored shell. The legacy host hotbar can share
                # one compositor with the garden and native album by default.
                if not reviewed.get("native_layout"):
                    explore=True;combined=True
                try:gi.require_foreign("cairo")
                except ImportError as error:raise ValueError("Play requires python3-gi-cairo") from error
                if save_dir:
                    save_dir=private_dir(save_dir)
                    import play_model
                    play_model.save_path(save_dir,reviewed["package"]["id"])
            if not play and advanced and advanced.get("setup") and not reviewed.get("native_layout") and not advanced["components"].get("dock",{}).get("required"):
                explore=True;initial_view=advanced["setup"]["start"]
            need(not explore or not reviewed.get("native_layout"),
                 "A v5 authored layout owns its native shell; launch it without --explore.")
            need(not explore or combined or not (advanced and advanced["components"].get("dock",{}).get("required")),
                 "This theme requires the dock; use its standard native shell.")
            if explore:
                try:gi.require_foreign("cairo")
                except ImportError as error:raise ValueError("Explorer needs the GTK Cairo bridge (Debian/Ubuntu: python3-gi-cairo).") from error
            if preference_dir:
                need(explore,"Shortcut preferences require Explorer mode, not a v5 or standard shell.")
                import explore_model
                preference_dir=private_dir(preference_dir)
                explore_model.prefs_file(preference_dir,reviewed["package"]["id"])
            path.mkdir(mode=0o700)
            identity=path.stat()
            try:report=ecosystem.prepare_into(path,*inputs,snap["phase"])
            except BaseException:
                if path.exists() and not path.is_symlink() and path.stat().st_ino==identity.st_ino and path.stat().st_dev==identity.st_dev:
                    shutil.rmtree(path)
                raise
        doc=scene.read_document(path/"assets")
    else:
        path.mkdir(mode=0o700)
        doc=scene.materialize(path/"assets",args.pack)
    if play:
        scene.atomic_json(path/"play-config.json",dict(spec=play_spec,theme_id=report["package"]["id"],save_dir=str(save_dir or path/"state")))
    scene.atomic_json(path/"clock.json",req)
    scene.atomic_json(path/"phase.json",snap)
    file=path/"sway.conf"; file.write_text(config(path,snap["phase"],doc["phases"][snap["phase"]],args.size,explore,play))
    if explore:
        scene.atomic_json(path/"explore-request.json",dict(view="scene" if combined else initial_view,id="initial"))
        if combined:scene.atomic_json(path/"combined-world.json",dict(home=1,work=2))
        if preference_dir:scene.atomic_json(path/"explore-preferences.json",dict(directory=str(preference_dir)))
    env=boot_env(path,args.headless)
    if ecosystem_mode:
        icon_dir=path/"data"/"icons"; icon_dir.mkdir()
        for mode,name in report["generated"]["icon_themes"].items():
            shutil.copytree(path/"icon-exports"/mode/name,icon_dir/name)
        activate_private_gtk(path,doc,snap["phase"],report)
    stopping=False
    def stop(*_):
        nonlocal stopping
        stopping=True
    old_handlers=[signal.signal(s,stop) for s in (signal.SIGTERM,signal.SIGINT)]
    with (path/"sway.log").open("w") as log:
        # A nested compositor, never DRM/TTY or a login manager.
        proc=subprocess.Popen(["sway","-c",str(file)],env=env,stdout=log,stderr=log,start_new_session=True)
        shell=None; game=None; album=None
        try:
            sock=None
            deadline=time.monotonic()+15
            while time.monotonic()<deadline and proc.poll() is None and not stopping:
                socks=list((path/"runtime").glob("sway-ipc.*.sock"))
                displays=[p for p in (path/"runtime").glob("wayland-*") if stat.S_ISSOCK(p.lstat().st_mode)]
                if len(socks)==1 and len(displays)==1:
                    try: ipc(socks[0],kind="get_version")
                    except (ValueError,RuntimeError,OSError): pass
                    else:
                        sock=socks[0]; display=displays[0].name; break
                time.sleep(.1)
            need(sock is not None,"nested compositor failed to start; inspect "+str(path/"sway.log"))
            scene.atomic_json(path/"session.json",dict(socket=str(sock),display=display,pid=proc.pid,backend=env["WLR_BACKENDS"]))
            if play:
                with (path/"play.log").open("w") as game_log:
                    game=subprocess.Popen([sys.executable,"-I","-B",str(ROOT/"linux/live_world.py"),str(path)],env=child_env(path,read_json(path/"session.json")),stdout=game_log,stderr=game_log)
                deadline=time.monotonic()+15
                while time.monotonic()<deadline and game.poll() is None and not (path/"play-evidence.json").exists():time.sleep(.1)
                need(game.poll() is None and (path/"play-evidence.json").exists(),"Play background failed to map; inspect play.log")
            if ecosystem_mode:
                data=read_json(path/"session.json")
                native_layout=(path/"assets/layout.json").is_file()
                shell_script="explore_shell.py" if explore and not combined else "layout_shell.py" if native_layout else "native_shell.py"
                shell_mode="edge" if native_layout else "hotbar"
                evidence=path/("explore-evidence.json" if explore and not combined else "layout-edge.json" if native_layout else "hotbar.json")
                shell_log=(path/"hotbar.log").open("w")
                try:
                    shell_args=[sys.executable,"-I","-B",str(ROOT/"linux"/shell_script)] + ([str(path)] if explore and not combined else [shell_mode,str(path)])
                    shell=subprocess.Popen(shell_args,
                                           env=child_env(path,data),stdout=shell_log,stderr=shell_log)
                finally: shell_log.close()
                deadline=time.monotonic()+12
                while time.monotonic()<deadline and shell.poll() is None and not evidence.exists():
                    time.sleep(.1)
                need(shell.poll() is None and evidence.exists(),
                     "Native control surface failed to map; inspect "+str(path/"hotbar.log"))
                if combined:
                    with (path/"explore.log").open("w") as album_log:
                        album=subprocess.Popen([sys.executable,"-I","-B",str(ROOT/"linux/explore_shell.py"),str(path)],env=child_env(path,data),stdout=album_log,stderr=album_log)
                    deadline=time.monotonic()+15
                    while time.monotonic()<deadline and album.poll() is None and not (path/"explore-evidence.json").exists():time.sleep(.1)
                    need(album.poll() is None and (path/"explore-evidence.json").exists(),"Native album failed to start; inspect explore.log")
            print(json.dumps({"session":str(path),"backend":env["WLR_BACKENDS"],"status":"running"}),flush=True)
            old=snap["phase"]; previous=snap
            while proc.poll() is None and not stopping:
                if game is not None and game.poll() is not None:raise RuntimeError("Play background exited; inspect play.log")
                if album is not None and album.poll() is not None:raise RuntimeError("Combined world album exited; inspect explore.log")
                if shell is not None and shell.poll() is not None:
                    raise RuntimeError("Native ecosystem hotbar exited; inspect hotbar.log")
                try:
                    snap=scene.snapshot(clock_request(path),schedule=scene.schedule_for(doc))
                    if snap!=previous: 
                        was=old
                        old=phase_update(path,sock,doc,snap,old)
                        if ecosystem_mode and old!=was:activate_private_gtk(path,doc,old,report)
                        previous=snap
                except (ValueError,RuntimeError,OSError,subprocess.TimeoutExpired) as exc:
                    print("scene update failed:",exc,file=sys.stderr,flush=True)
                    time.sleep(3)
                time.sleep(.5)
            if proc.poll() not in (None,0): raise RuntimeError("nested Sway closed unexpectedly; inspect sway.log")
        finally:
            if album is not None and album.poll() is None:
                album.terminate()
                try:album.wait(timeout=3)
                except subprocess.TimeoutExpired:album.kill();album.wait()
            if game is not None and game.poll() is None:
                game.terminate()
                try:game.wait(timeout=3)
                except subprocess.TimeoutExpired:game.kill(); game.wait()
            if shell is not None and shell.poll() is None:
                shell.terminate()
                try: shell.wait(timeout=3)
                except subprocess.TimeoutExpired: shell.kill(); shell.wait()
            if proc.poll() is None:
                try:
                    os.killpg(proc.pid,signal.SIGTERM); proc.wait(timeout=6)
                except subprocess.TimeoutExpired:
                    os.killpg(proc.pid,signal.SIGKILL); proc.wait()
                except ProcessLookupError: pass
            (path/"session.json").unlink(missing_ok=True)
            for sign,handler in zip((signal.SIGTERM,signal.SIGINT),old_handlers): signal.signal(sign,handler)
    return 0

def phase_config(path,extension):
    snap=read_json(path/"phase.json")
    need(snap["phase"] in scene.PHASES,"invalid scene state")
    return path/"assets"/(snap["phase"]+extension)

def child_env(path,data):
    env=os.environ.copy()
    env.update(XDG_RUNTIME_DIR=str(path/"runtime"),WAYLAND_DISPLAY=data["display"],SWAYSOCK=data["socket"],GDK_BACKEND="wayland")
    for k in ("DISPLAY","DBUS_SESSION_BUS_ADDRESS","WAYLAND_SOCKET","I3SOCK"): env.pop(k,None)
    for key,folder in (("XDG_CONFIG_HOME","config"),("XDG_CACHE_HOME","cache"),("XDG_STATE_HOME","state"),("XDG_DATA_HOME","data")):
        env[key]=str(path/folder)
    return env

def open_terminal(path,data):
    # Fixed executable; no arbitrary theme-supplied command. A real shell opens as a client.
    subprocess.Popen(["foot","--app-id=scenepack.terminal","--config",str(phase_config(path,".ini"))],env=child_env(path,data),start_new_session=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)

def open_catalog(path,data,surface=None):
    need((path/"ecosystem.json").is_file(),"Inventory requires ecosystem launch.")
    if (path/"explore-request.json").is_file():
        need(surface is None,"Explorer uses its trusted album rather than named v5 layout surfaces.")
        explore_request(path,"inventory");return
    if (path/"assets/layout.json").is_file():
        import layout_schema
        ui=read_json(path/"assets/layout.json")
        layout_schema.validate(ui)
        surface=surface or ui["entry"]
        need(surface in ui["surfaces"] and ui["surfaces"][surface]["presentation"]=="window",
             "Only an approved declared ordinary window may open.")
        args=[sys.executable,"-I","-B",str(ROOT/"linux/layout_shell.py"),"window",str(path),"--surface",surface]
        # A diagnostic file inside the private session, not host settings or pack code.
        with (path/"layout-window.log").open("a") as log:
            subprocess.Popen(args,env=child_env(path,data),start_new_session=False,stdout=log,stderr=log)
        return
    need(surface is None,"Legacy catalog has no named surfaces.")
    subprocess.Popen([sys.executable,"-I","-B",str(ROOT/"linux/native_shell.py"),"catalog",str(path)],
        env=child_env(path,data),start_new_session=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)


def explore_request(path,view):
    import secrets
    from explore_model import VIEWS
    need((path/"explore-request.json").is_file() and view in VIEWS,"No native Explorer is running.")
    scene.atomic_json(path/"explore-request.json",dict(view=view,id=secrets.token_hex(12)))

def clock_set(path,when):
    req={"mode":"auto"} if when=="auto" else {"mode":"preview","time":when}
    scene.snapshot(req); scene.atomic_json(path/"clock.json",req)

def menu(path,data):
    if (path/"explore-request.json").is_file():return explore_request(path,"menu")
    if (path/"assets/layout.json").is_file():return open_catalog(path,data)
    choices=["Terminal","Follow local time","Preview dawn","Preview day","Preview dusk","Preview night",
             "Workspace 1","Workspace 2","Workspace 3"]
    result=subprocess.run(["wofi","--dmenu","--prompt","ScenePack","--style",str(phase_config(path,".css")),
            "--width","380","--height","340"],input="\n".join(choices)+"\n",text=True,capture_output=True,env=child_env(path,data))
    if result.returncode: return
    choice=result.stdout.strip()
    if choice=="Terminal": open_terminal(path,data)
    elif choice=="Follow local time": clock_set(path,"auto")
    elif choice.startswith("Preview ") and choice[8:] in scene.PHASES:
        t=scene.read_document(path/"assets")["schedule"][choice[8:]]; clock_set(path,f"{t//60:02d}:{t%60:02d}")
    elif choice in choices[-3:]: ipc(data["socket"],"workspace number "+choice[-1])

def battery_label(root=Path("/sys/class/power_supply")):
    # read-only, optional status; never calls UPower, login or power actions.
    for directory in sorted(root.glob("*")):
        try:
            if (directory/"type").read_text().strip()!="Battery": continue
            capacity=int((directory/"capacity").read_text().strip())
            if 0<=capacity<=100:
                status=(directory/"status").read_text().strip()
                return "BAT "+str(capacity)+"%"+(" +" if status=="Charging" else "")
        except (ValueError,OSError):
            continue
    return None

def bar(path):
    # i3bar protocol over stdout; native swaybar handles workspace clicks and output reservation.
    print('{"version":1}',flush=True); print('[',flush=True)
    first=True
    while True:
        try:
            snap=read_json(path/"phase.json")
            phase=snap["phase"]
            rows=[dict(full_text=phase.title()+" · "+snap["time"]+(" (preview)" if snap["mode"]=="preview" else ""),separator=True),
                  dict(full_text=datetime.now().strftime("%a %d %b  %H:%M"),separator=False)]
            battery=battery_label()
            if battery: rows.insert(-1,dict(full_text=battery,separator=True))
            print(("" if first else ",")+json.dumps(rows),flush=True); first=False
        except (OSError,ValueError,KeyError):
            return
        time.sleep(1)

def status(path,data):
    tree=ipc(data["socket"],kind="get_tree")
    workspaces=ipc(data["socket"],kind="get_workspaces")
    numbers={w["name"]:w["num"] for w in workspaces}
    def windows(node,workspace=None):
        out=[]
        if node.get("type")=="workspace":workspace=numbers.get(node.get("name"),node.get("num"))
        if node.get("app_id") or node.get("window"):
            out.append(dict({k:node.get(k) for k in ("id","name","app_id","focused","rect")},workspace=workspace))
        for child in node.get("nodes",[])+node.get("floating_nodes",[]): out.extend(windows(child,workspace))
        return out
    return dict(clock=read_json(path/"phase.json"),backend=data["backend"],
                windows=windows(tree),workspaces=workspaces,
                outputs=ipc(data["socket"],kind="get_outputs"))

def main(argv=None):
    parser=argparse.ArgumentParser(prog="scenepack world",description=__doc__)
    sub=parser.add_subparsers(dest="command",required=True)
    render=sub.add_parser("prepare",help="export four native scene phases (no system changes)")
    render.add_argument("out",type=Path); render.add_argument("--pack",type=Path)
    preview=sub.add_parser("preview",help="native Qt scene preview (optional PySide6, not a compositor)")
    preview.add_argument("assets",type=Path); preview.add_argument("--time",default="auto")
    run=sub.add_parser("run",help="start an opt-in nested Sway session; foreground process")
    run.add_argument("session",type=Path); run.add_argument("--pack",type=Path); run.add_argument("--headless",action="store_true")
    run.add_argument("--size",default="1280x720"); run.add_argument("--time")
    for mode in ("status","terminal","catalog","menu","exit","bar","set","workspace","screenshot","explore"):
        p=sub.add_parser(mode); p.add_argument("session",type=Path)
        if mode=="set": p.add_argument("time",help="HH:MM preview or auto")
        if mode=="explore":p.add_argument("view",choices=["scene","inventory","wheel","map","menu"])
        if mode=="workspace": p.add_argument("number",type=int,choices=range(1,10))
        if mode=="screenshot": p.add_argument("out",type=Path)
    args=parser.parse_args(argv)
    if args.command=="prepare":
        path=path_ok(args.out)
        need(not os.path.lexists(path),"choose a new output directory")
        print(json.dumps(scene.materialize(path,args.pack),ensure_ascii=False,indent=2)); return 0
    if args.command=="run": return run_session(args)
    if args.command=="preview":
        try: import world_preview
        except ImportError as exc: raise ValueError("native preview requires PySide6 with Qt Widgets") from exc
        return world_preview.run(path_ok(args.assets),args.time)
    if args.command=="bar": return bar(private_dir(args.session))
    path,data=get_session(args.session)
    if args.command=="status": print(json.dumps(status(path,data),ensure_ascii=False,indent=2))
    elif args.command=="set": clock_set(path,args.time)
    elif args.command=="terminal": open_terminal(path,data)
    elif args.command=="catalog": open_catalog(path,data)
    elif args.command=="explore":explore_request(path,args.view)
    elif args.command=="menu": menu(path,data)
    elif args.command=="exit":
        # Sway may close its IPC connection before replying to its exit request.
        # Success in that case requires proof that the exact private socket is gone.
        try: ipc(data["socket"],"exit")
        except (RuntimeError,ValueError,OSError,subprocess.SubprocessError):
            end=time.monotonic()+5
            while os.path.lexists(data["socket"]) and time.monotonic()<end:time.sleep(.05)
            if os.path.lexists(data["socket"]):raise
    elif args.command=="workspace": ipc(data["socket"],f"workspace number {args.number}")
    elif args.command=="screenshot":
        out=args.out.absolute(); need(out.suffix.lower()==".png","PNG output required")
        # Exclusive-create; never overwrite. Remove incomplete capture after failure.
        fd=os.open(out,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
        try:
            with os.fdopen(fd,"wb") as stream:
                subprocess.run(["grim","-"],env=child_env(path,data),stdout=stream,check=True,timeout=10)
        except Exception:
            out.unlink(missing_ok=True); raise
    return 0

if __name__=="__main__":
    try: sys.exit(main())
    except (ValueError,OSError,RuntimeError,subprocess.SubprocessError) as exc:
        print("ScenePack:",exc,file=sys.stderr); sys.exit(1)
