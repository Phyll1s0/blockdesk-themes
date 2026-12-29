"""User-facing application adapter commands for the Linux ScenePack CLI."""
import argparse
import json
import os
from pathlib import Path
import sys
import tempfile

import archive
import app_formats
import app_registry as registry
import app_transactions as tx
import app_exports
import icon_theme
import native_export
import palette


def colors_from(source):
    source=Path(source)
    if source.suffix.lower()==".json":
        return palette.read(source,require_readable=True)
    document,_=palette.extract(palette.source(source))
    return palette.validate(document,require_readable=True)


def _target_args(values):
    out={}
    for value in values or []:
        archive.need("=" in value,"Use --target adapter-id=relative/config.")
        key,value=value.split("=",1)
        archive.need(key not in out,"Duplicate target override.")
        out[key]=value
    return out


def _mapping(value):
    try:
        left,right=value.rsplit("=",1)
        path=json.loads(left)
        if isinstance(path,list) and all(isinstance(p,str) for p in path) and right in registry.SAFE_ROLES:
            return path,right
    except (ValueError,TypeError):
        pass
    raise argparse.ArgumentTypeError('Use --map \'["theme","foreground"]=ink\' (JSON key path = palette role).')


def add_adapters(p):
    p.add_argument("--adapter",type=Path,action="append",default=[],help="Explicitly reviewed local scene.adapter/1 descriptor (repeatable)")


def add_plan(p, expected=False):
    p.add_argument("source",type=Path,help="Palette JSON, ScenePack or PNG")
    p.add_argument("--look",choices=palette.MODES,required=True)
    p.add_argument("--only",nargs="+",required=True,metavar="ADAPTER")
    p.add_argument("--target",action="append",default=[],help="Resolve ambiguous documented config, ID=relative/path")
    add_adapters(p)
    if expected:
        p.add_argument("--expect",required=True,help="Exact digest of the reviewed plan")
        p.add_argument("--dry-run",action="store_true")


def make_parser():
    p=argparse.ArgumentParser(prog="scenepack apps",description="Discover → map → preview → apply → verify → undo. No arbitrary app code or root changes.")
    sub=p.add_subparsers(dest="operation",required=True)
    for cmd in ("discover","registry"):
        q=sub.add_parser(cmd,help="Read-only inventory" if cmd=="discover" else "Describe known adapter contracts")
        add_adapters(q)
    q=sub.add_parser("inspect",help="Read only actual candidate hex color fields in one explicitly chosen config")
    q.add_argument("target",help="Existing path relative to XDG_CONFIG_HOME")
    q.add_argument("--format",dest="parser",choices=("jsonc","toml","ini"),required=True)
    q=sub.add_parser("draft-adapter",help="Generate a restricted reusable mapping for an unfamiliar app")
    q.add_argument("output",type=Path)
    q.add_argument("--id",required=True)
    q.add_argument("--name",required=True)
    q.add_argument("--target",required=True)
    q.add_argument("--format",dest="parser",choices=("jsonc","toml","ini"),required=True)
    q.add_argument("--map",dest="bindings",type=_mapping,action="append",required=True)
    q.add_argument("--docs",action="append",required=True,help="Official documented color setting URL (review yourself)")
    q.add_argument("--binary")
    q.add_argument("--desktop-id")
    q=sub.add_parser("check-adapter",help="Validate a local descriptor against the actual chosen fixture")
    q.add_argument("descriptor",type=Path)
    add_plan(sub.add_parser("plan",help="Validate palette and all target configs without writes"))
    add_plan(sub.add_parser("apply",help="Transactional application of the exact reviewed plan"),True)
    q=sub.add_parser("verify",help="Read back all recorded target hashes")
    q.add_argument("id")
    sub.add_parser("history",help="List private local app transactions")
    q=sub.add_parser("undo",help="Restore the newest app transaction; preserve any later manual edit")
    q.add_argument("id")
    q.add_argument("--dry-run",action="store_true")
    q.add_argument("--preserve-unrelated",action="store_true",help="Revert only managed colors if other keys were edited; refuse conflicting color edits")
    q=sub.add_parser("export",help="Export light/dark themes for 10 formats without configuring apps")
    q.add_argument("source",type=Path)
    q.add_argument("output",type=Path)
    q=sub.add_parser("bundle",help="One scene's palette, studio, native desktop plugin, app theme exports")
    q.add_argument("scene",type=Path)
    q.add_argument("output",type=Path)
    q=sub.add_parser("dashboard",help="Generate an offline read-only visual preview of the actual application plan")
    add_plan(q)
    q.add_argument("--output",required=True,type=Path)
    for command in ("icons-plan", "icons-export"):
        q=sub.add_parser(command,help="Review app-specific icon aliases" if command=="icons-plan" else "Export native Freedesktop icon theme with inherited fallback")
        q.add_argument("source",type=Path)
        if command=="icons-export":
            q.add_argument("output",type=Path)
            q.add_argument("--expect",help="Exact icons-plan digest if selecting application aliases")
        q.add_argument("--look",choices=palette.MODES,required=True)
        q.add_argument("--desktop-id",action="append",default=[],help="Explicit application desktop-entry ID (repeatable)")
        q.add_argument("--inherit",default="hicolor",help="Existing parent icon theme name")
        q.add_argument("--role",action="append",default=[],help="Override inferred role: desktop-id=known-glyph")
    q=sub.add_parser("sddm-lab",help="Run a disposable SDDM Qt6 test-mode background smoke (no authentication)")
    q.add_argument("scene",type=Path)
    q.add_argument("--binary",type=Path,help="Independently verified sddm-greeter-qt6 executable")
    q=sub.add_parser("demo",help="Exercise the full workflow on synthesized, disposable app config fixtures")
    q.add_argument("scene",type=Path)
    q.add_argument("output",type=Path)
    return p


def bundle(scene, output):
    archive.need(scene.suffix.lower()==".scenepack","Bundle needs a ScenePack file.")
    output=Path(output).absolute()
    archive.need(not os.path.lexists(output),"Choose a new bundle directory.")
    doc=colors_from(scene)
    output.parent.mkdir(parents=True,exist_ok=True)
    output.mkdir(mode=0o700)
    try:
        palette.write_new(output/"palette.json",archive.dump(doc))
        palette.studio(scene,output/"Studio.html",output/"palette.json",True)
        native_export.export(scene,output/"native")
        app_exports.export(doc,output/"apps")
        for mode in palette.MODES:
            icon_theme.export(doc,mode,output/"icons"/mode)
        (output/"README.md").write_text("""# ScenePack · Linux scene bundle

Open Studio.html without a server or account. The native/ folder contains
the fixed Plasma wallpaper and separate non-authenticating login background
lab; see its README. The apps/ folder contains the same light/dark palette
as native-format exports (review and opt in manually). icons/ contains new
Freedesktop icon themes with standard semantic glyphs and inherited fallback. Palette changes never
replace the original scene or its assets.

This command did not install anything. To make actual app config edits, run
scenepack apps discover, then apps plan palette.json --look dark --only ...
and review the digest. Use apps apply with that exact digest. Restore using
apps undo in newest-first order. GNOME wallpaper and Chrome retain the
existing ScenePack plan/apply/history/undo interface. They are distinct
transactions, not silently bundled into app configuration edits.
""",encoding="utf-8")
    except BaseException as exc:
        raise ValueError(f"Bundle incomplete; inspect newly allocated directory {output}.") from exc
    return {"path":str(output),"outputs":["Studio.html","palette.json","native/","apps/","icons/","README.md"],
            "message":"Unified scene bundle generated; no configuration, system setting, or login was modified."}


def run(argv):
    args=make_parser().parse_args(argv)
    cmd=args.operation
    if cmd=="discover":
        return registry.discover(registry.registry(args.adapter))
    if cmd=="registry":
        adapters=registry.registry(args.adapter)
        return {"format":registry.FORMAT,"managed":[spec for _,spec in sorted(adapters.items())],
                "export_only":registry.EXPORT_ONLY,
                "message":"Explicit local descriptors are restricted to existing hexadecimal colors."}
    if cmd=="inspect":
        return registry.inspect_local(args.target,args.parser)
    if cmd=="draft-adapter":
        spec=registry.create_local(args.id,args.name,args.target,args.parser,args.bindings,args.docs,args.binary,args.desktop_id)
        archive.need(args.output.suffix.lower()==".json","Write the local descriptor to a new .json file.")
        palette.write_new(args.output,archive.dump(spec))
        return {"path":str(args.output),"adapter":spec,"status":"fixture-validated",
                "message":"Review and keep this local descriptor. Pass --adapter explicitly on plan/apply; never install arbitrary scripts."}
    if cmd=="check-adapter":
        return registry.check_local(registry.parse_descriptor(args.descriptor))
    if cmd in ("plan","apply","dashboard"):
        adapters=registry.registry(args.adapter)
        doc=colors_from(args.source)
        targets=_target_args(args.target)
        if cmd=="plan" or cmd=="apply" and args.dry_run:
            result,_=tx.plan(adapters,doc,args.look,args.only,targets)
            return result
        if cmd=="apply":
            return tx.apply(adapters,doc,args.look,args.only,args.expect,targets)
        import app_dashboard
        return app_dashboard.actual(args.source,doc,args.output,adapters,args.look,args.only,targets,args.adapter)
    if cmd=="verify":
        return tx.verify(args.id)
    if cmd=="history":
        return tx.history()
    if cmd=="undo":
        return tx.undo(args.id,args.dry_run,args.preserve_unrelated)
    if cmd=="export":
        return app_exports.export(colors_from(args.source),args.output)
    if cmd=="bundle":
        return bundle(args.scene,args.output)
    if cmd in ("icons-plan","icons-export"):
        doc=colors_from(args.source)
        roles=_target_args(args.role)
        if cmd=="icons-plan":
            return icon_theme.plan(doc,args.look,args.desktop_id,args.inherit,roles)
        return icon_theme.export(doc,args.look,args.output,args.desktop_id,args.inherit,roles,args.expect)
    if cmd=="sddm-lab":
        import sddm_lab
        return sddm_lab.smoke(args.scene,args.binary)
    if cmd=="demo":
        import app_dashboard
        return app_dashboard.demo(args.scene,args.output)
    raise ValueError("Unknown apps operation.")
