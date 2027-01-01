"""No-AI import: one portable file, a scoped preview, and one explicit action."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import shutil

import archive
import app_registry as registry
import app_transactions as tx
import ecosystem
import world_scene as scene

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "linux" / "scenepack"

def select_apps(phases,phase,requested=(),descriptors=()):
    """Do not infer support from app name alone; probe only known config contracts."""
    adapters=registry.registry(descriptors)
    discovery=registry.discover(adapters)
    doc=ecosystem.phase_doc(phases,phase)
    candidates=[]; skipped=[]
    chosen=list(requested)
    for row in discovery["adapters"]:
        if not row["detected"] and row["id"] not in chosen:
            continue
        identifier=row["id"]
        if row["status"]=="export-only":
            skipped.append(dict(id=identifier,name=row["name"],status="manual",detail=row["scope"]))
            continue
        if chosen and identifier not in chosen:
            continue
        report,_=tx.plan(adapters,doc,scene.MODE[phase],[identifier])
        result=report["rows"][0]
        if result["status"] in ("ready","same"):
            candidates.append(result)
        else:
            skipped.append(result)
    for identifier in chosen:
        if identifier not in adapters and identifier not in registry.EXPORT_ONLY:
            raise ValueError("Unknown selected adapter: "+identifier)
    # Never choose between two validated candidates touching the same config.
    targets={}
    for candidate in candidates:
        targets.setdefault(candidate["target"],[]).append(candidate)
    selected=[]
    for target,rows in sorted(targets.items()):
        if len(rows)==1:
            selected.append(rows[0]["id"])
        else:
            for row in rows:
                skipped.append(dict(id=row["id"],name=row["name"],status="needs-choice",target=target,
                                    detail="Multiple compatible adapters target the same file. Select one explicitly."))
    selected.sort()
    if len(selected)>tx.MAX_TARGETS:
        raise ValueError("Too many compatible adapters for one transaction; select up to 16.")
    result=None
    if selected:
        result,_=tx.plan(adapters,doc,scene.MODE[phase],selected)
        if not result["ready"]:
            raise ValueError("Auto-selected target became unavailable. Preview again.")
    return dict(selected=selected,transaction=result,skipped=sorted(skipped,key=lambda r:r["id"]),
                unmapped_count=len(discovery["unmapped"]),discovery_limited=discovery["desktop_scan_capped"])


def launch_capabilities(headless=False):
    import world_session
    missing=[p for p in world_session.TOOLS if not shutil.which(p)]
    try:
        import gi
        gi.require_version("Gtk","3.0"); gi.require_version("GtkLayerShell","0.1")
    except (ImportError,ValueError):
        missing.append("GTK3 + GtkLayerShell typelibs")
    try:
        import PIL
    except ImportError:
        missing.append("Python Pillow")
    if not (headless or os.environ.get("WAYLAND_DISPLAY") or os.environ.get("DISPLAY")):
        missing.append("outer graphical session")
    if os.geteuid()==0: missing.append("regular (non-root) desktop user")
    return dict(status="probe-required" if not missing else "blocked",missing=missing,
                detail="A successful runtime—not a binary/desktop detection hint—establishes native behavior.")


def inspect(file,phase="day",requested=(),descriptors=(),headless=False):
    with ecosystem.source(file) as inputs:
        report,phases=ecosystem.plan(*inputs,phase)
        host=select_apps(phases,phase,requested,descriptors)
        return make_preview(report,host,headless),phases

def make_preview(report,host,headless):
    review=dict(format="scene.import-review/1",package=report["package"],source_sha256=report["source_sha256"],
                normalized_sha256=report["normalized_sha256"],phase=report["phase"],
                session=dict(scope="private per-launch XDG environment; not a security sandbox",
                             capabilities=launch_capabilities(headless),components=report["components"],
                             required_unsupported=report.get("required_unsupported",[]),
                             schedule=report.get("schedule",dict(scene.SCHEDULE))),
                host=host,permissions=[
                    dict(group="isolated",scope="Private session; no automatic host config, default apps, or login edits."),
                    dict(group="host-user",scope="One exact reviewed digest covers only the listed user-owned configuration files. No root or OS privilege requests."),
                    dict(group="manual",scope="Chrome extension loading, unsupported app themes, app restart/reload and native toolkit/portal permissions remain explicit."),
                    dict(group="administrator",scope="Boot, display manager, PAM, credential, real lock screen and system-wide changes are not performed."),
                ])
    if "setup" in report:review["session"]["setup"]=report["setup"]
    if "play" in report:review["session"]["play"]=report["play"]
    if "native_explorer" in report:review["session"]["native_explorer"]=report["native_explorer"]
    if "native_layout" in report:
        review["session"]["native_layout"]=report["native_layout"]
        review["session"]["native_layout_assets"]=report["native_layout_assets"]
    # This digest binds exact selected targets, validated config bytes/permissions
    # and adapter identity through transaction.digest. Full package hash is bound.
    # Volatile native availability does not alter consent to host app writes.
    review["digest"]=ecosystem.digest_obj(dict(source_sha256=review["source_sha256"],
                    phase=review["phase"],host=host["transaction"],selected=host["selected"],
                    required_unsupported=review["session"]["required_unsupported"]))
    return review

def apply_host(file,phase,requested,descriptors,expect=None):
    with ecosystem.source(file) as inputs:
        report,phases=ecosystem.plan(*inputs,phase)
        review=make_preview(report,select_apps(phases,phase,requested,descriptors),False)
        host=review["host"]
        if review["session"]["required_unsupported"]:
            raise ValueError("Theme requires unsupported native components; no host changes performed.")
        if review["session"].get("play",{}).get("required"):
            raise ValueError("Required interactive module needs explicit private --play launch; no host changes performed.")
        if not host["selected"]:
            return dict(review=review,transaction=None,message="No safely compatible existing app configuration; no files changed.")
        if expect is None:
            if not sys.stdin.isatty():
                raise ValueError("Host changes require reviewed plan digest (--expect) in noninteractive mode.")
            print(summary(review),file=sys.stderr)
            print("Type APPLY to approve exactly these files and colors (or anything else to cancel): ",file=sys.stderr,end="",flush=True)
            if input().strip()!="APPLY": return dict(cancelled=True,message="No changes made.")
            expect=review["digest"]
        if expect!=review["digest"]:
            raise ValueError("Reviewed package or target set changed; preview again. No files modified.")
        result=tx.apply(registry.registry(descriptors),ecosystem.phase_doc(phases,phase),scene.MODE[phase],
                        host["selected"],host["transaction"]["digest"])
        return dict(review=review,transaction=result,message="One reviewed transaction applied; use import --undo ID to restore. Existing apps may need reload.")

def summary(review):
    p=review["package"]
    lines=[f"{p['name']}  ·  {p['format']}  ·  {review['phase']}",
           "\nISOLATED WORLD (default)", "No host edits. Closing the world returns to your ordinary desktop."]
    if review["session"].get("native_explorer"):lines.append("  Theme suggests the private Explorer: "+review["session"]["native_explorer"]["start"]+". No host appearance changes are authorized.")
    for r in review["session"]["components"]:
        if r["status"]!="not-requested":
            lines.append(f"  {r['component']}: {r['status']} | {r['detail']}")
    if review["session"]["required_unsupported"]:
        lines.append("Cannot launch: unsupported required components.")
    missing=review["session"]["capabilities"]["missing"]
    if missing: lines.append("Dependencies/session needed: "+", ".join(missing))
    lines+=["\nHOST USER APPS (optional; review once)"]
    txreport=review["host"]["transaction"]
    if txreport:
        for r in txreport["rows"]:
            lines.append(f"  {r['id']}: {r['status']}  {r['target']} ({len(r['changes'])} managed fields)")
            lines.append(f"      {r['before_sha256'][:12]} → {r['after_sha256'][:12]}")
    else: lines.append("  No compatible configured apps found.")
    if review["host"]["skipped"]:
        lines.append("\n  Manual or not safe to edit:")
        for row in review["host"]["skipped"]:
            lines.append(f"  {row['id']}: {row['status']} | {row.get('detail','')}")
    lines.append(f"Unmapped desktop apps: {review['host']['unmapped_count']} (left unchanged).")
    lines+=["\nPERMISSION BOUNDARIES"]+[r["scope"] for r in review["permissions"]]
    lines.append("\nReview digest: "+review["digest"])
    return "\n".join(lines)

def launch(args):
    import world_session
    if args.session:
        args.pack=args.file; args.ecosystem=True
        return world_session.run_session(args)
    # A launch uses a fresh temporary parent. Keep a failed explicit session
    # for diagnosis, but remove automatically allocated state when it closes.
    with tempfile.TemporaryDirectory(prefix="scene-import-") as tmp:
        args.session=Path(tmp)/"world"; args.pack=args.file; args.ecosystem=True
        return world_session.run_session(args)

def desktop_entry(out):
    # Desktop-file Exec syntax; quote the checked-in executable path, not an
    # untrusted pack field. Export only; never install file associations.
    path=str(CLI)
    if any(ord(c)<32 or c=="%" for c in path):
        raise ValueError("Checkout path cannot be encoded safely in a desktop entry.")
    esc="".join("\\"+c if c in '\\"$\x60' else c for c in path)
    data=f"""[Desktop Entry]
Type=Application
Name=ScenePack Import
Comment=Review and launch portable desktop worlds
Exec="{esc}" import --gui %f
Terminal=false
MimeType=application/x-scenepack;application/x-blockskin;
Categories=Settings;
"""
    out=Path(out)
    if out.suffix!=".desktop": raise ValueError("Use a new .desktop output path.")
    with out.open("x",encoding="utf-8") as f: f.write(data)
    return dict(path=str(out),message="Desktop launcher exported, not installed or registered. Install locally only after reviewing.")
    
def main(argv):
    p=argparse.ArgumentParser(prog="scenepack import",description=__doc__)
    p.add_argument("file",type=Path,nargs="?")
    mode=p.add_mutually_exclusive_group()
    mode.add_argument("--plan",action="store_true",help="Read-only consolidated review")
    mode.add_argument("--apply-host",action="store_true",help="Apply all safely discovered local adapters after one scoped consent")
    mode.add_argument("--gui",action="store_true",help="Native GTK file chooser and review")
    mode.add_argument("--desktop-entry",type=Path,help="Export an optional desktop launcher; no installation")
    mode.add_argument("--status",action="store_true",help="List private host app transactions")
    mode.add_argument("--undo",metavar="ID",help="Restore the latest exact host app transaction")
    p.add_argument("--expect",help="Consolidated review digest (host apply only)")
    p.add_argument("--phase",choices=scene.PHASES,default="day")
    p.add_argument("--apps",nargs="+",default=[],help="Limit auto-selection to these adapter IDs")
    p.add_argument("--adapter",action="append",default=[],type=Path,help="Explicitly reviewed local adapter descriptor")
    p.add_argument("--session",type=Path,help="Optional new private session path")
    p.add_argument("--play",action="store_true",help="Enable trusted background gameplay"); p.add_argument("--play-save-dir",type=Path,help="Existing private local save directory"); p.add_argument("--headless",action="store_true"); p.add_argument("--size",default="1280x720"); p.add_argument("--time"); p.add_argument("--explore",action="store_true",help="Opt in to native scene exploration for a v1–v4 private launch")
    p.add_argument("--preferences-dir",type=Path,help="Explicit existing private directory for per-theme local shortcuts")
    p.add_argument("--preserve-unrelated",action="store_true",help="Undo managed colors only after compatible manual edits")
    a=p.parse_args(argv)
    if (a.explore or a.preferences_dir or a.play or a.play_save_dir) and (a.plan or a.apply_host or a.gui or a.desktop_entry or a.status or a.undo): raise ValueError("--explore is a private launch option, not a host edit or review.")
    if a.expect and not a.apply_host: raise ValueError("--expect requires --apply-host.")
    if a.desktop_entry: return desktop_entry(a.desktop_entry)
    if a.status: return tx.history()
    if a.undo: return tx.undo(a.undo,preserve=a.preserve_unrelated)
    if a.gui:
        import importer_gui
        return importer_gui.run(a.file)
    if not a.file: raise ValueError("Choose a .scenepack or .blockskin file (or use --gui).")
    if a.plan: return inspect(a.file,a.phase,a.apps,a.adapter,a.headless)[0]
    if a.apply_host: return apply_host(a.file,a.phase,a.apps,a.adapter,a.expect)
    if a.apps or a.adapter: raise ValueError("Host app options require --plan or --apply-host; default launch isolates configuration.")
    return launch(a)
