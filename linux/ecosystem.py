"""One portable ScenePack, scoped desktop activation and explicit app transactions.

All payloads are data validated by archive.py. Trusted renderers, adapters and
launch code are repository code. No pack-provided command or application path.
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import sys
import tempfile
from contextlib import contextmanager

import archive
import app_exports
import app_registry
import app_transactions
import icon_theme
import native_export
import palette
import world_scene

PROFILE="scene.ecosystem-plan/1"
MAX=850*1024**2
PHASES=world_scene.PHASES
LAYERS={
    "desktop":("native-session","Sway background and four-phase clock; optional Plasma export."),
    "bars":("native-session","Sway top panel + native GTK hotbar; shared role tokens and supported dock/slot/icon artwork."),
    "finder":("unsupported","macOS Finder artwork retained in pack; not forced into Linux file managers."),
    "items":("export-only","Original semantic Linux icon theme; Finder tags/file artwork remain Mac-only."),
    "terminal":("native-session","Native Foot uses shared phase colors; background art is retained but not injected."),
    "chrome":("manual","Existing Chrome exporter; explicitly load the theme in Chrome, not browser profile patching."),
    "apps":("select-and-apply","10 app theme exports; explicit known adapters with transactional undo for existing config."),
    "lock":("preview-only","Existing Qt greeter-background lab; no actual lock/login or PAM changes."),
    "entry":("unsupported","Mac entry animation kept unchanged; Linux boot/login video not installed."),
}

def require(ok,msg):
    if not ok: raise ValueError(msg)


def digest_obj(obj):
    return hashlib.sha256(app_transactions.canonical(obj)).hexdigest()


def portable_limit():
    try:
        import skinpack_v4
        return skinpack_v4.LIMIT_ARCHIVE
    except ImportError:return MAX

def snapshot_file(file,out,maximum=None):
    """Bound a private snapshot; pin the source fd, no symlinks or special files."""
    maximum=portable_limit() if maximum is None else maximum
    fd=os.open(file,os.O_RDONLY|os.O_CLOEXEC|os.O_NOFOLLOW|os.O_NONBLOCK)
    try:
        before=os.fstat(fd)
        require(stat.S_ISREG(before.st_mode) and 0<before.st_size<maximum,"Choose a regular portable theme smaller than the supported archive size limit.")
        total=0
        with os.fdopen(os.dup(fd),"rb") as stream,out.open("xb") as dest:
            while True:
                block=stream.read(1024**2)
                if not block: break
                total+=len(block)
                require(total<=before.st_size,"Source changed during import.")
                dest.write(block)
            dest.flush(); os.fsync(dest.fileno())
        after=os.fstat(fd)
        require(total==before.st_size and (before.st_size,before.st_mtime_ns,before.st_ctime_ns)==
                (after.st_size,after.st_mtime_ns,after.st_ctime_ns),"Source changed during import.")
    finally: os.close(fd)
    return archive.digest(out)


@contextmanager
def source(file):
    file=Path(file).absolute()
    require(file.suffix.lower() in (".scenepack",".blockskin"),"Choose .scenepack or .blockskin.")
    with tempfile.TemporaryDirectory(prefix="scene-ecosystem-") as temp:
        root=Path(temp)
        original=root/("source"+file.suffix.lower())
        original_digest=snapshot_file(file,original,16*1024**2+1 if file.suffix.lower()==".blockskin" else portable_limit())
        if file.suffix.lower()==".blockskin":
            skin=archive.skin(original)
            package=root/"wrapped.scenepack"
            manifest=dict(format=archive.FMT,id="legacy-"+original_digest[:12],
                          name=skin["name"],version="1.0.0",components={"desktop":{}})
            archive.build(manifest,{archive.FILES["desktop"]:original},package)
        else:
            package=original
        raw=root/"raw"; raw.mkdir()
        advanced=None
        if file.suffix.lower()==".scenepack":
            try: import skinpack_v4
            except ImportError: skinpack_v4=None
            if skinpack_v4 is not None and skinpack_v4.identify(original) in skinpack_v4.FORMATS:
                extracted=root/"v4";extracted.mkdir()
                advanced=skinpack_v4.read(original,extracted)
                package=extracted/"base.scenepack"
        manifest=archive.read(package,raw)
        if advanced is not None:
            manifest["_v4"]=advanced
            manifest["_v4_assets"]=extracted/"assets"
            manifest["_portable"]=original
        require("desktop" in manifest["components"],
                "This ecosystem route needs a desktop component; ordinary apps-only packs remain supported by existing CLI.")
        yield package,raw,manifest,original_digest


def phase_palettes(package,raw,manifest):
    if "apps" in manifest["components"]:
        return palette.authored_phases(palette.load(raw/archive.FILES["apps"]))
    # Identical to world materialize's derivation, but avoid keeping rendered files.
    with tempfile.TemporaryDirectory(prefix="scene-phase-") as tmp:
        return world_scene.materialize(Path(tmp)/"assets",package)["phases"]


def phase_doc(phases,phase=None):
    light=phases[phase] if phase and world_scene.MODE[phase]=="light" else phases["day"]
    dark=phases[phase] if phase and world_scene.MODE[phase]=="dark" else phases["night"]
    return palette.validate(dict(format=palette.FORMAT,light=light,dark=dark),True)


def plan(package,raw,manifest,source_digest,phase,apps=(),targets=None,descriptors=()):
    phases=phase_palettes(package,raw,manifest)
    colors=phase_doc(phases,phase)
    rows=[]
    for k,(status,detail) in LAYERS.items():
        supplied=k in manifest["components"]
        # Generated semantic colors/controls are available even in legacy packs.
        generated=k in ("bars","terminal","apps","items") and not supplied
        rows.append(dict(component=k,source="pack" if supplied else "derived" if generated else "absent",
                         status=status if supplied or generated else "not-requested",detail=detail))
    rows.extend([
        dict(component="boot",source="absent",status="unsupported",detail="Plymouth/bootloader requires a separate reviewed admin package; no boot edits."),
        dict(component="notifications",source="derived",status="unsupported",detail="No desktop notification daemon or host tray takeover."),
        dict(component="shell",source="derived",status="native-session",detail="Nested Wayland session; not a replacement for primary login or installed host compositor."),
        dict(component="GTK3",source="derived",status="native-session",detail="Private GTK3 stylesheet + icon settings generated for new GTK3 clients. No GTK4 or arbitrary application styling."),
    ])
    app_plan=None
    if apps:
        app_plan,_=app_transactions.plan(app_registry.registry(descriptors),colors,world_scene.MODE[phase],
                                         list(apps),targets)
    report=dict(format=PROFILE,package={k:manifest[k] for k in ("format","id","name","version")},
                source_sha256=source_digest,normalized_sha256=archive.digest(package),
                phase=phase,phase_palette=phases[phase],palette_source="authored apps/palette.json" if "apps" in manifest["components"] else "derived from validated artwork",
                components=rows,apps=app_plan,session_scope="private nested compositor; host appearance/config untouched")
    if advanced:=manifest.get("_v4"):
        import skinpack_v4
        from component_style import resolve_native
        extra,dock,required,wallpapers=resolve_native(advanced,skinpack_v4,phases)
        report["package"]={k:advanced[k] for k in ("format","id","name","version")}
        report["components"].extend(extra)
        report["required_unsupported"]=required
        report["native_dock"]=dock
        report["native_wallpapers"]=wallpapers
        report["schedule"]=skinpack_v4.phase_schedule(advanced)
        if advanced.get("setup"):
            report["setup"]=advanced["setup"]
        if advanced.get("interface"):
            report["interface"]=advanced["interface"]
            report["components"].append(dict(component="v4:interface",source="pack",status="partial-native-session",detail="Validated shared interface; native Linux uses its own accessible controls. Mac channel/transit/broadcast/storage/segments and unlock tuner effects are preserved, not activated."))
        if "play" in advanced:
            report["play"]=advanced["play"]
            report["components"].append(dict(component="v6:play",source="pack",required=advanced["play"]["required"],status="consent-required",detail="Trusted native background game; explicit --play required, no imported code. On the legacy shell the native album and garden run together; v5 retains its own authored layout."))
        if "ui" in advanced:
            import layout_schema
            ui=advanced["ui"]
            required_layout=ui.get("required",True)
            assets=layout_schema.validate(ui)
            dock_required=advanced["components"].get("dock",{}).get("required",False)
            active=sys.platform.startswith("linux") and (required_layout or not dock_required)
            detail=("SceneLayout tree uses one declared edge and window surfaces in a private GTK/Sway session; "
                    "geometry is bounded and reflows/clamps to available space, and the renderer may choose a readable contrast fallback. "
                    "App launches use trusted installed-entry IDs only after explicit user interaction. Native execution still needs a successful runtime probe.")
            if active:
                report["native_layout"]=ui
                report["native_layout_assets"]={name:advanced["files"][name] for name in sorted(assets)}
                for row in report["components"]:
                    if row["component"]=="bars":
                        row["detail"]="Native Sway status panel and SceneLayout authored edge; legacy GTK hotbar is not used."
                    if row["component"]=="v4:dock":
                        row["status"]="unsupported" if dock_required else "superseded"
                        row["detail"]="Legacy dock style/assets not applied: replaced by SceneLayout authored edge. Required legacy dock conflicts with custom layout."
                if dock_required and "dock" not in required:
                    required.append("dock")
            else:
                detail=("Native SceneLayout unavailable on this platform." if not sys.platform.startswith("linux")
                        else "Optional custom layout deferred to the required legacy dock; that dock retains its own capability limits.")
                if required_layout:
                    required.append("layout")
                else:
                    detail+=" Optional layout omitted; legacy renderer used where supported."
            report["components"].append(dict(component="v5:layout",source="pack",required=required_layout,
                    status="native-session" if active else "unsupported",detail=detail))
    if report.get("setup") and not report.get("native_layout") and not manifest.get("_v4",{}).get("components",{}).get("dock",{}).get("required"):
        report["native_explorer"]={"start":report["setup"]["start"],"scope":"private session only",
            "features":["scene","inventory","wheel","map","menu"],"local_app_ids":False}
        # Launcher art/style is partially used by the Explorer, but required
        # exact roles remain fail-closed and non-Explorer fields stay unclaimed.
        for row in report["components"]:
            if row["component"]=="v4:launcher" and not row["required"]:
                row["status"]="partial-native-session"
                row["detail"]="Explorer uses landscape phase menu background, icon, chart, bounded palette/shape/font and local app inventory; portrait menu artwork falls back to the scene, arbitrary layout and other slots are not applied."
    report["digest"]=digest_obj(report)
    return report,phases


def pack_demo(output):
    """Build an ordinary Mac-readable scene.pack/3, no proprietary game assets."""
    from PIL import Image,ImageDraw
    import barart
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        phases={p:world_scene.world_palette(p) for p in PHASES}
        day=world_scene.art("day"); night=world_scene.art("night")
        day_path=root/"day.png"; night_path=root/"night.png"
        for pic,file in ((day,day_path),(night,night_path)): pic.save(file,optimize=True)
        skin=dict(format="blockdesk.skin/1",name="Blockwild · Wayfarer",scene="embedded",
                  palette=phases["night"],png=base64.b64encode(day_path.read_bytes()).decode(),
                  nightPng=base64.b64encode(night_path.read_bytes()).decode(),hotspots=[
                      {"action":"terminal","rect":[.42,.48,.13,.15]},
                      {"action":"light","rect":[.76,.13,.12,.16]}],
                  appearance={"enabled":True,"dockSize":62,
                              "tuning":{"look":"auto","style":"stars","density":1,"speed":1,"ripple":True,"glow":True}})
        scene_file=root/"scene.json"; scene_file.write_bytes(archive.dump(skin))
        colors=root/"palette.json"; colors.write_bytes(archive.dump(dict(format="scene.colors/1",light=phases["day"],dark=phases["night"])))
        bars=root/"bars.json"
        slots=["dock","dock-dark","slot","slot-dark","terminal","terminal-dark","folder","folder-dark","grid","grid-dark","settings","settings-dark"]
        bars.write_bytes(archive.dump(dict(dock="classic",top="minimal",opacity=98,iconScale=95,
                                           indicator="diamond",art=sorted(slots))))
        sources={archive.FILES["desktop"]:scene_file,archive.FILES["apps"]:colors,
                 archive.FILES["bars"]:bars,archive.FILES["terminal"]:night_path,
                 archive.FILES["finder"]:day_path,archive.FINDER_DARK:night_path,
                 archive.FILES["chrome"]:day_path}
        # Original low-res pixel sprites expanded with nearest-neighbor; designed
        # as distinct objects rather than copied game inventories or logos.
        for slot in slots:
            kind=slot.removesuffix("-dark")
            p="night" if slot.endswith("-dark") else "day"; c=phases[p]
            if kind=="dock":
                img=Image.new("RGBA",(300,36),c["base"]); draw=ImageDraw.Draw(img)
                draw.rectangle((0,0,299,35),outline=c["accent"],width=2)
                for x in range(4,296,12): draw.line((x,3,x+5,3),fill=c["surface"])
                draw.rectangle((3,6,296,31),outline=c["surface"])
            else:
                img=Image.new("RGBA",(24,24)); draw=ImageDraw.Draw(img)
                draw.rectangle((1,1,22,22),fill=c["base"],outline=c["accent"])
                draw.rectangle((3,3,20,20),fill=c["surface"])
                if kind=="terminal":
                    draw.rectangle((5,6,18,17),fill=c["base"],outline=c["ink"])
                    draw.line((8,9,11,11,8,13),fill=c["accent"],width=2); draw.line((13,14,16,14),fill=c["ink"])
                elif kind=="folder":
                    draw.rectangle((6,7,11,9),fill=c["signal"]); draw.rectangle((5,9,18,16),fill=c["signal"])
                    draw.rectangle((7,10,16,15),outline=c["base"]); draw.point((15,12),fill=c["ink"])
                elif kind=="grid":
                    for xx in (6,13):
                        for yy in (6,13): draw.rectangle((xx,yy,xx+4,yy+4),fill=c["ink"])
                elif kind=="settings":
                    draw.rectangle((10,5,13,18),fill=c["accent"]); draw.rectangle((5,10,18,13),fill=c["accent"])
                    draw.rectangle((8,8,15,15),outline=c["ink"]); draw.rectangle((10,10,13,13),fill=c["base"])
            img=img.resize((img.width*4,img.height*4),Image.Resampling.NEAREST)
            dest=root/(slot+".png"); img.save(dest,optimize=True)
            sources[barart.rel(slot)]=dest
        items=root/"items.json"; items.write_bytes(archive.dump(dict(format="scene.items/1",style="paper",
            rules={"folder":{"color":phases["day"]["accent"]},"code":{"color":phases["day"]["signal"]},
                   "image":{"color":phases["night"]["accent"]}})))
        sources[archive.FILES["items"]]=items
        manifest=dict(format=archive.FMT3,id="blockwild-wayfarer",name=skin["name"],version="1.0.0",
                      author="ScenePack",license="MIT",
                      components=dict(desktop={},bars={"art":sorted(slots)},apps={},items={},finder={"dark":True},
                         terminal={"fg":phases["night"]["ink"],"bg":phases["night"]["base"],"cursor":phases["night"]["accent"]},
                         chrome={"images":1}))
        return archive.build(manifest,sources,Path(output))


def install_icon_data(path,phases):
    """Original standard icons in the private XDG data tree; no host install."""
    info={}
    data=phase_doc(phases)
    for mode in palette.MODES:
        row=icon_theme.export(data,mode,path/"icon-exports"/mode)
        info[mode]=row["theme"]
    return info


def prepare_into(path,package,raw,manifest,original_digest,phase,full_export=True):
    report,phases=plan(package,raw,manifest,original_digest,phase)
    require(not report.get("required_unsupported"),"Required components unsupported: "+", ".join(report.get("required_unsupported",[])))
    # Called only on an exclusively created private destination.
    dest=path/"source.scenepack"
    snapshot_file(package,dest,MAX)
    source_info=world_scene.materialize(path/"assets",dest)
    require(source_info["phases"]==phases,"Renderer and plan palette disagree.")
    if report.get("native_dock") is not None:
        schedule={p:world_scene.parse_time(t) for p,t in report["schedule"].items()}
        source_info["schedule"]=schedule
        # V4 supplies already validated, hashed static PNGs. Place them at
        # fixed trusted phase paths; no path or command from the theme enters IPC.
        for phase_name,relative in report["native_wallpapers"].items():
            shutil.copyfile(manifest["_v4_assets"]/Path(relative).name,path/"assets"/(phase_name+".png"))
        world_scene.atomic_json(path/"assets"/"world.json",source_info)
        advanced_assets=path/"assets"/"v4-dock";advanced_assets.mkdir()
        for row in report["native_dock"].values():
            for relative in row.get("assets",{}).values():
                name=Path(relative).name
                dest_asset=advanced_assets/name
                if not dest_asset.exists():
                    shutil.copyfile(manifest["_v4_assets"]/name,dest_asset)
        snapshot_file(manifest["_portable"],path/"portable.scenepack")
    if report.get("native_layout") is not None:
        world_scene.atomic_json(path/"assets"/"layout.json",report["native_layout"])
        art_dir=path/"assets"/"layout-art"
        art_dir.mkdir()
        for relative,expected in report["native_layout_assets"].items():
            name=Path(relative).name
            dst=art_dir/name
            shutil.copyfile(manifest["_v4_assets"]/name,dst)
            require(dst.stat().st_size==expected["bytes"] and archive.digest(dst)==expected["sha256"],
                    "Imported layout asset failed verified digest.")
    if report.get("play"):
        import play_schema
        sprite_dir=path/"assets"/"play-art";sprite_dir.mkdir()
        for relative in play_schema.assets(report["play"]):
            name=Path(relative).name;dst=sprite_dir/name
            shutil.copyfile(manifest["_v4_assets"]/name,dst)
            expected=manifest["_v4"]["files"][relative]
            require(dst.stat().st_size==expected["bytes"] and archive.digest(dst)==expected["sha256"],"Imported crop sprite digest mismatch.")
    # The opt-in Explorer consumes the same validated outer role assets and
    # legacy hotspot data; local application discovery is never part of a theme.
    from PIL import Image
    import explore_model
    import skinpack_v4 as v4
    base_skin=archive.skin(raw/archive.FILES["desktop"])
    import io
    day=base64.b64decode(base_skin["png"],validate=True) if "png" in base_skin else (Path(__file__).resolve().parents[1]/"macos/Resources/Orbit.png").read_bytes()
    source_material={"light":day,"dark":base64.b64decode(base_skin["nightPng"],validate=True) if "nightPng" in base_skin else day}
    source_sizes={}
    for name in ("light","dark"):
        with Image.open(io.BytesIO(source_material[name]),formats=["PNG"]) as img:source_sizes[name]=img.size
    explore_art=path/"assets"/"explore-art";explore_art.mkdir()
    phase_data={}
    for phase_name in PHASES:
        authored=phase_name in report.get("native_wallpapers",{})
        with Image.open(path/"assets"/(phase_name+".png"),formats=["PNG"]) as img:phase_size=img.size
        rows=explore_model.staged_hotspots(base_skin.get("hotspots",[]),source_sizes["light" if phase_name in ("day","dawn") else "dark"],phase_size,authored)
        launcher={}
        if manifest.get("_v4") and "launcher" in manifest["_v4"]["components"]:
            role=v4.resolve_component(manifest["_v4"],"launcher",phase_name)
            assets={k:v for k,v in role["assets"].items() if k in ("background","icon","map")}
            launcher=dict(style=role["style"],assets=assets)
            for relative in assets.values():
                out=explore_art/Path(relative).name
                if not out.exists():shutil.copyfile(manifest["_v4_assets"]/Path(relative).name,out)
                record=manifest["_v4"]["files"][relative]
                require(out.stat().st_size==record["bytes"] and archive.digest(out)==record["sha256"],
                        "Explorer launcher asset digest mismatch.")
        phase_data[phase_name]=dict(hotspots=rows,launcher=launcher)
    world_scene.atomic_json(path/"assets"/"explore.json",dict(format="scene.explorer/1",theme_id=report["package"]["id"],interface=report.get("interface",{}),phases=phase_data))
    art=path/"assets"/"bar-art"; art.mkdir()
    import barart
    if "bars" in manifest["components"]:
        _,slots=barart.load(raw/archive.FILES["bars"])
        for name in slots:
            # Shared known semantic slots only; Mac bundle-specific aliases remain in source.
            if name in barart.SLOTS:
                shutil.copyfile(raw/barart.rel(name),art/(name+".png"))
    icons=install_icon_data(path,phases)
    if full_export:
        app_exports.export(phase_doc(phases),path/"app-themes")
        native_export.export(dest,path/"native")
        if "chrome" in manifest["components"]:
            # Reuse trusted exporter, explicitly scoped to this new private path.
            from adapters import chrome
            opts=dict(manifest["components"]["chrome"],palette=phases[phase])
            chrome._render(path/"chrome",raw/archive.FILES["chrome"],opts)
    report["generated"]={"phase_assets":"assets","bar_art":"assets/bar-art",
                        "icon_themes":icons,"app_themes":"app-themes" if full_export else None,
                        "plasma_preview":"native" if full_export else None,
                        "chrome":"chrome" if full_export and "chrome" in manifest["components"] else None}
    if report.get("native_layout") is not None:
        report["generated"].update(layout="assets/layout.json",layout_art="assets/layout-art")
    report["source_pack"]="portable.scenepack" if manifest.get("_v4") else "source.scenepack"
    if manifest.get("_v4"): report["normalized_pack"]="source.scenepack"
    report["generated_files"]={str(x.relative_to(path)):archive.digest(x) for x in path.rglob("*")
                               if x.is_file() and not x.is_symlink()}
    world_scene.atomic_json(path/"ecosystem.json",report)
    return report


def prepare(file,path,phase="day",full_export=True):
    path=Path(path).absolute()
    require(path.resolve()==path and not os.path.lexists(path),"Choose a new non-symlink directory.")
    with source(file) as inputs:
        approval,_=plan(*inputs,phase)
        require(not approval.get("required_unsupported"),"Required components unsupported: "+", ".join(approval.get("required_unsupported",[])))
        path.mkdir(mode=0o700)
        identity=path.stat()
        try: return prepare_into(path,*inputs,phase,full_export)
        except BaseException:
            if path.exists() and not path.is_symlink() and path.stat().st_ino==identity.st_ino and path.stat().st_dev==identity.st_dev:
                shutil.rmtree(path)
            raise


def app_args(p):
    p.add_argument("--phase",choices=PHASES,default="day")
    p.add_argument("--apps",nargs="+",default=[])
    p.add_argument("--target",action="append",default=[])
    p.add_argument("--adapter",type=Path,action="append",default=[])


def main(argv):
    p=argparse.ArgumentParser(prog="scenepack ecosystem",description=__doc__)
    sub=p.add_subparsers(dest="command",required=True)
    demo=sub.add_parser("demo",help="Create a real portable original Blockwild ScenePack")
    demo.add_argument("output",type=Path)
    for name in ("plan","apply-apps"):
        cmd=sub.add_parser(name)
        cmd.add_argument("file",type=Path); app_args(cmd)
        if name=="apply-apps": cmd.add_argument("--expect",required=True)
    cmd=sub.add_parser("prepare",help="Import once, generate a private complete ecosystem and coverage report")
    cmd.add_argument("file",type=Path); cmd.add_argument("output",type=Path); cmd.add_argument("--phase",choices=PHASES,default="day")
    run=sub.add_parser("launch",help="Import and start genuine isolated Wayland desktop, hotbar and catalog")
    run.add_argument("file",type=Path); run.add_argument("session",type=Path)
    run.add_argument("--play",action="store_true",help="Enable audited background gameplay"); run.add_argument("--play-save-dir",type=Path,help="Existing private directory for per-theme local game saves"); run.add_argument("--headless",action="store_true"); run.add_argument("--size",default="1280x720"); run.add_argument("--time"); run.add_argument("--explore",action="store_true",help="Opt in to native scene exploration (v1–v4; v5 layouts use their authored shell)"); run.add_argument("--preferences-dir",type=Path,help="Explicit existing private directory for per-theme local shortcuts")
    args=p.parse_args(argv)
    if args.command=="demo": return {"path":str(args.output),"manifest":pack_demo(args.output)}
    if args.command=="prepare": return prepare(args.file,args.output,args.phase)
    if args.command=="launch":
        import world_session
        args.pack=args.file; args.ecosystem=True
        return world_session.run_session(args)
    from app_cli import _target_args
    targets=_target_args(args.target)
    require(set(targets)<=set(args.apps),"Target overrides must be explicitly selected.")
    with source(args.file) as inputs:
        report,phases=plan(*inputs,args.phase,args.apps,targets,args.adapter)
        if args.command=="plan": return report
        require(not report.get("required_unsupported"),"Unsupported required components.")
        require(args.apps and report["digest"]==args.expect and report["apps"]["ready"],
                "Select apps explicitly and supply exact fresh ecosystem plan digest.")
        return {"source_sha256":report["source_sha256"],"phase":args.phase,
                "transaction":app_transactions.apply(app_registry.registry(args.adapter),phase_doc(phases,args.phase),
                   world_scene.MODE[args.phase],args.apps,report["apps"]["digest"],targets)}
