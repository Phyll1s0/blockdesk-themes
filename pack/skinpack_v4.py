#!/usr/bin/env python3
"""Portable declarative SkinPack v4/v5 envelopes; v1–v3 remain an exact embedded projection.

No downloaded theme code is executed. Only registered component properties and PNG
asset references can cross the trust boundary. Consumers choose supported operations.
"""
from __future__ import annotations

import argparse
import binascii
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import sys
import tempfile
import zipfile

# Script execution under -I intentionally excludes the script directory.
if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import archive
import layout_schema
import play_schema

FMT = "scene.pack/4"
FMT5 = "scene.pack/5"
FMT6 = "scene.pack/6"
FORMATS = (FMT, FMT5, FMT6)
BASE = "base.scenepack"
META = "manifest.json"
PHASES = ("dawn", "day", "dusk", "night")
DEFAULT_PHASES = dict(zip(PHASES, ("05:30", "08:00", "17:00", "20:00")))
ROLES = frozenset(("base", "surface", "ink", "accent", "signal"))
COLOR_SLOTS = frozenset(("background", "foreground", "border", "accent", "indicator"))
ASSET_SLOTS = frozenset(("background", "frame", "icon", "overlay", "thumbnail"))
COMPONENTS = frozenset((
    "desktop", "panel", "dock", "launcher", "notification", "control-center",
    "window", "file-manager", "terminal", "greeter", "lock", "boot", "entry",
    "app-icons", "toolkit",
))
ENUMS = {
    "shape": frozenset(("rectangle", "rounded", "pixel")),
    "font": frozenset(("system", "mono", "serif", "pixel")),
    "motion": frozenset(("none", "subtle", "full")),
    "layout": frozenset(("top", "bottom", "left", "right", "center", "grid", "stack")),
}
BOUNDS = {"radius": (0, 40), "border": (0, 8), "spacing": (0, 48), "size": (16, 128)}
ASSET_PATH = re.compile(r"assets/[a-z][a-z0-9-]{0,47}\.png\Z")
HEX = re.compile(r"#[0-9A-Fa-f]{6}\Z")
SLUG = re.compile(r"[a-z][a-z0-9-]{0,47}\Z")
VERSION = re.compile(r"(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}\Z")
HASH = re.compile(r"[a-f0-9]{64}\Z")
TIME = re.compile(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]\Z")
MIB = 1024 * 1024
LIMIT_META = 64 * 1024
LIMIT_BASE = 850 * MIB
LIMIT_ASSET = 8 * MIB
LIMIT_ASSETS = 32 * MIB
MAX_ASSETS = 64
LIMIT_ARCHIVE = LIMIT_BASE + LIMIT_ASSETS + MIB

def require(ok, message):
    if not ok:
        raise ValueError(message)

def _dict(value, allowed, message):
    require(isinstance(value, dict) and set(value) <= set(allowed), message)

def _label(value, size):
    return isinstance(value, str) and 0 < len(value.strip()) <= size and len(value) <= size and value.isprintable()

def _style(style):
    _dict(style, set(ENUMS) | set(BOUNDS) | {"opacity", "colors"}, "unsupported style fields")
    for key, values in ENUMS.items():
        if key in style:
            require(isinstance(style[key], str) and style[key] in values, "invalid style." + key)
    for key, (lo, hi) in BOUNDS.items():
        if key in style:
            require(type(style[key]) is int and lo <= style[key] <= hi, "invalid style." + key)
    if "opacity" in style:
        require(type(style["opacity"]) in (int, float) and 0.2 <= style["opacity"] <= 1, "invalid style.opacity")
    if "colors" in style:
        _dict(style["colors"], COLOR_SLOTS, "unsupported style color slots")
        for value in style["colors"].values():
            require(isinstance(value, str) and (value in ROLES or bool(HEX.fullmatch(value))), "invalid color role or literal")

def _assets(assets, launcher):
    _dict(assets, ASSET_SLOTS | {"map"} if launcher else ASSET_SLOTS, "unsupported asset slots")
    paths = set()
    for path in assets.values():
        require(isinstance(path, str) and bool(ASSET_PATH.fullmatch(path)), "invalid asset reference")
        paths.add(path)
    return paths

def phase_schedule(manifest):
    raw = manifest.get("phases", DEFAULT_PHASES)
    require(isinstance(raw, dict) and set(raw) == set(PHASES), "phases must define four named phases")
    require(all(isinstance(raw[k], str) and TIME.fullmatch(raw[k]) for k in PHASES), "invalid phase time")
    values = [raw[k] for k in PHASES]
    require(values == sorted(set(values)), "phase starts must be strictly increasing")
    return {k: raw[k] for k in PHASES}

def _part(record, *, launcher=False, variant=False):
    _dict(record, {"style", "assets"} if variant else {"style", "assets", "required", "variants"},
          "unsupported component fields")
    if "required" in record:
        require(type(record["required"]) is bool, "component.required must be boolean")
    if "style" in record:
        _style(record["style"])
    paths = _assets(record.get("assets", {}), launcher)
    if "variants" in record:
        _dict(record["variants"], PHASES, "unsupported phase variant")
        for child in record["variants"].values():
            paths.update(_part(child, launcher=launcher, variant=True))
    return paths

# Independent, host-rendered controls. No view names, code, settings or OS
# shortcuts are loaded from a pack. Omitting a surface uses the old renderer.
SURFACES = {"scene":"transit", "menu":"broadcast", "inventory":"storage",
            "rail":"rack", "wheel":"segments"}


def interface(value):
    _dict(value, set(SURFACES) | {"channel", "entry"}, "unsupported interface option")
    require(bool(set(value) & (set(SURFACES) | {"entry"})), "empty interface")
    for key, kind in SURFACES.items():
        if key in value:
            require(value[key] == kind, "invalid interface." + key)
    if "channel" in value:
        require(isinstance(value["channel"], str) and re.fullmatch("[0-9]{2}", value["channel"]),
                "expected two digits for interface.channel")
    if "entry" in value:
        effect = value["entry"]
        _dict(effect, {"effect", "events", "durationMs"}, "unsupported entry option")
        events = effect.get("events")
        require(effect.get("effect") == "tuner" and type(effect.get("durationMs")) is int
                and 500 <= effect["durationMs"] <= 1800 and isinstance(events, list)
                and 1 <= len(events) <= 2 and all(e in ("switch", "unlock") for e in events)
                and len(events) == len(set(events)), "invalid interface.entry")


def inventory(manifest, with_files=False):
    mandatory = {"format", "id", "name", "version", "base", "components"}
    require(isinstance(manifest, dict), "manifest must be an object")
    if manifest.get("format") == FMT5:
        mandatory.add("ui")
    if manifest.get("format") == FMT6:
        mandatory.add("play")
    _dict(manifest, mandatory | {"author", "license", "phases", "files", "setup", "interface"} | ({"ui"} if manifest.get("format")==FMT6 else set()), "unsupported manifest field")
    require(mandatory <= set(manifest), "missing manifest fields")
    require(manifest["format"] in FORMATS and manifest["base"] == BASE, "not a native SkinPack v4/v5/v6 envelope")
    require(isinstance(manifest["id"], str) and SLUG.fullmatch(manifest["id"]), "invalid package identifier")
    require(isinstance(manifest["version"], str) and VERSION.fullmatch(manifest["version"]), "invalid package version")
    require(_label(manifest["name"], 36) and all(_label(manifest[k], 96) for k in ("author", "license") if k in manifest),
            "invalid name, author or license")
    phase_schedule(manifest)
    components = manifest["components"]
    _dict(components, COMPONENTS, "unknown component; update the engine before importing it")
    require(bool(components), "at least one component must be defined")
    if "interface" in manifest:
        require({"desktop","launcher"} <= set(components), "interface requires desktop and launcher")
        interface(manifest["interface"])
    if "setup" in manifest:
        # An author can suggest a landing page and the workspace preset.
        # No installation targets, paths, permissions or executable hooks.
        setup = manifest["setup"]
        require("desktop" in components and isinstance(setup, dict)
                and set(setup) == {"mode", "start"} and setup["mode"] == "workspace"
                and setup["start"] in ("scene", "inventory"), "invalid workspace setup")
    paths = set()
    for key, record in components.items():
        paths.update(_part(record, launcher=key == "launcher"))
    if "ui" in manifest:
        paths.update(layout_schema.validate(manifest["ui"]))
    if manifest["format"] == FMT6:
        paths.update(play_schema.assets(manifest["play"]))
        require("desktop" in components, "Play requires a desktop component")
    require(len(paths) <= MAX_ASSETS, "too many referenced assets")
    paths.add(BASE)
    if with_files:
        files = manifest.get("files")
        require(isinstance(files, dict) and set(files) == paths, "resource inventory mismatch")
        for name, meta in files.items():
            require(isinstance(meta, dict) and set(meta) == {"bytes", "sha256"}, "invalid resource record")
            limit = LIMIT_BASE if name == BASE else LIMIT_ASSET
            require(type(meta["bytes"]) is int and 0 < meta["bytes"] <= limit and
                    isinstance(meta["sha256"], str) and HASH.fullmatch(meta["sha256"]), "invalid resource size or digest")
        require(sum(files[name]["bytes"] for name in paths - {BASE}) <= LIMIT_ASSETS, "too many asset bytes")
    return paths

def resolve_component(manifest, component, phase):
    """Merge style and colors (including individual color keys) + asset slots."""
    require(phase in PHASES, "unknown phase")
    record = manifest["components"].get(component)
    if record is None:
        return None
    style = copy.deepcopy(record.get("style", {}))
    assets = copy.deepcopy(record.get("assets", {}))
    variant = record.get("variants", {}).get(phase, {})
    for key, value in variant.get("style", {}).items():
        if key == "colors":
            style.setdefault("colors", {}).update(value)
        else:
            style[key] = value
    assets.update(variant.get("assets", {}))
    return {"required": record.get("required", False), "style": style, "assets": assets}

def phase_at(manifest, clock):
    """Resolve local HH:MM; the night phase wraps over midnight."""
    require(isinstance(clock, str) and TIME.fullmatch(clock), "invalid local clock")
    schedule = phase_schedule(manifest)
    phase = "night"
    for key in PHASES:
        if clock >= schedule[key]:
            phase = key
    return phase

def _png(path):
    validate_png(path.read_bytes())


def validate_png(data):
    # Decode actual pixels within IHDR bounds, only one frame. Reject executable
    # payloads and compressed textual/profile metadata; static pixels only.
    require(data[:8] == b"\x89PNG\r\n\x1a\n", "invalid PNG signature")
    pos = 8
    parts = []
    palette = 0
    depth = model = None
    ended = closed = False
    seen = set()
    while pos + 12 <= len(data):
        n, tag = struct.unpack_from(">I4s", data, pos)
        end = pos + n + 12
        require(end <= len(data), "truncated PNG")
        payload = data[pos+8:end-4]
        require(binascii.crc32(tag + payload) == struct.unpack_from(">I", data, end-4)[0], "invalid PNG CRC")
        if pos == 8:
            require(tag == b"IHDR" and n == 13, "PNG missing IHDR")
            w, h, depth, model, comp, filt, inter = struct.unpack(">IIBBBBB", payload)
            require(16 <= w <= 4096 and 16 <= h <= 4096 and w*h <= 8_000_000 and depth <= 8 and
                    comp == filt == 0 and inter in (0, 1), "PNG dimensions or format outside limits")
        elif tag == b"PLTE":
            require(tag not in seen and not parts and 0 < n <= 768 and n % 3 == 0, "invalid PNG palette")
            palette = n // 3
        elif tag == b"IDAT":
            require(not closed and n > 0, "invalid PNG pixel blocks")
            parts.append(payload)
        elif tag == b"IEND":
            require(n == 0 and end == len(data), "unexpected PNG trailing bytes")
            ended = True
            break
        else:
            require(tag in (b"tRNS", b"sRGB", b"gAMA", b"cHRM", b"pHYs", b"sBIT", b"bKGD", b"caBX") and tag not in seen,
                    "unsupported PNG ancillary or animation chunks")
            require(not parts, "PNG metadata must precede pixels")
            fixed = {b"sRGB":1,b"gAMA":4,b"cHRM":32,b"pHYs":9}
            if tag in fixed:
                require(n == fixed[tag], "invalid PNG metadata")
            elif tag == b"caBX":
                # Preserve a bounded, pre-IDAT C2PA manifest without parsing,
                # trusting or resolving any of its claims or external links.
                require(33 <= n <= 128 * 1024 and payload[:8] == struct.pack(">I4s", n, b"jumb")
                        and 25 <= int.from_bytes(payload[8:12], "big") <= n - 8
                        and payload[12:32] == b"jumd" + bytes.fromhex("6332706100110010800000aa00389b71"),
                        "invalid PNG content credentials")
            elif tag == b"tRNS":
                require((model == 0 and n == 2) or (model == 2 and n == 6) or
                        (model == 3 and 0 < n <= palette), "invalid PNG transparency")
            elif tag == b"sBIT":
                require(n == {0:1,2:3,3:3,4:2,6:4}.get(model), "invalid PNG sample bits")
            elif tag == b"bKGD":
                require(n == {0:2,2:6,3:1,4:2,6:6}.get(model), "invalid PNG background")
        seen.add(tag)
        pos = end
    require(ended and bool(parts) and b"IHDR" in seen, "incomplete PNG")
    archive._pixels(data, w, h, parts, palette)

def _legacy(path, dest=None):
    require(path.stat().st_size < LIMIT_BASE, "legacy package exceeds limit")
    _preflight(path, allow_comment=True)
    if dest is not None:
        return archive.read(path, dest)
    with tempfile.TemporaryDirectory(prefix="skinpack-base-") as tmp:
        return archive.read(path, Path(tmp))

def _verified(path, name, *, base_dir=None):
    require(path.is_file() and not path.is_symlink(), "missing or linked resource")
    size = path.stat().st_size
    require(0 < size <= (LIMIT_BASE if name == BASE else LIMIT_ASSET), "resource exceeds limit")
    base = _legacy(path, base_dir) if name == BASE else None
    if name != BASE:
        _png(path)
    return {"bytes": size, "sha256": archive.digest(path)}, base

def _preflight(path, *, allow_comment=False):
    # Bound central-directory parsing before handing the file to ZipFile.
    # V4 is single-disk ZIP32 without a comment; an existing legacy pack may
    # include a valid ZIP comment (its reader does not reject them).
    require(path.is_file() and not path.is_symlink(), "choose a regular package, not a symlink")
    size = path.stat().st_size
    require(22 <= size < LIMIT_ARCHIVE, "invalid package size")
    count = min(size, 65557 if allow_comment else 22)
    with path.open("rb") as f:
        f.seek(-count, os.SEEK_END)
        tail = f.read(count)
    pos = tail.rfind(b"PK\x05\x06")
    require(pos >= 0 and len(tail) - pos >= 22, "invalid ZIP directory")
    signature, disk, cd_disk, entries_disk, entries, cd_bytes, offset, comment = struct.unpack("<4s4H2LH", tail[pos:pos+22])
    require(signature == b"PK\x05\x06" and disk == cd_disk == 0 and
            (comment == 0 or allow_comment) and comment == len(tail)-pos-22 and
            entries_disk == entries and 0 < entries <= max(MAX_ASSETS + 2, len(archive.LIMITS) + 24) and
            0 < cd_bytes <= 256 * 1024 and offset + cd_bytes == size - comment - 22,
            "unsupported ZIP directory, comment or entry count")

def _zip_infos(z):
    infos = z.infolist()
    names = {i.filename for i in infos}
    require(len(infos) == len(names) and META in names and BASE in names and len(infos) <= MAX_ASSETS + 2, "duplicate or missing entries")
    require(all(n in (META, BASE) or ASSET_PATH.fullmatch(n) for n in names), "unregistered archive entry")
    assets_total = 0
    for item in infos:
        mode = stat.S_IFMT(item.external_attr >> 16)
        lim = LIMIT_META if item.filename == META else LIMIT_BASE if item.filename == BASE else LIMIT_ASSET
        require(item.orig_filename == item.filename and mode in (0, stat.S_IFREG) and
                item.compress_type == zipfile.ZIP_STORED and item.compress_size == item.file_size and
                not item.flag_bits & 1 and 0 < item.file_size <= lim, "unsupported archive encoding or resource size")
        if item.filename not in (META,BASE):
            assets_total += item.file_size
    require(assets_total <= LIMIT_ASSETS, "too many asset bytes")
    return names

def identify(path):
    """Bounded format identification only; always follow by validate/read."""
    path = Path(path)
    require(path.is_file() and not path.is_symlink(), "choose a regular package, not a symlink")
    if path.suffix == ".blockskin":
        return "legacy.blockskin"
    _preflight(path, allow_comment=True)
    with zipfile.ZipFile(path) as z:
        entries = [i for i in z.infolist() if i.filename == META]
        require(len(entries) == 1 and 0 < entries[0].file_size <= LIMIT_META, "invalid manifest")
        data = archive.parse(z.read(entries[0]))
        require(isinstance(data, dict) and data.get("format") in (archive.FMT, archive.FMT2, archive.FMT3, *FORMATS), "unknown package version")
        return data["format"]

def read(path, root):
    """Strict v4/v5 read, staged before committing into an empty local directory."""
    return _read(path, root, project_base=False)[0]


def _read(path, root, *, project_base):
    """Optionally retain the already validated base in the private stage."""
    path, root = Path(path), Path(root)
    base = None
    _preflight(path)
    require(root.is_dir() and not root.is_symlink() and not any(root.iterdir()), "need a new empty directory without symlinks")
    root = root.resolve()
    with tempfile.TemporaryDirectory(dir=root.parent, prefix="skinpack-stage-") as tmp:
        stage = Path(tmp)
        with zipfile.ZipFile(path) as z:
            names = _zip_infos(z)
            raw = z.read(META)
            manifest = archive.parse(raw)
            paths = inventory(manifest, with_files=True)
            require(names == paths | {META}, "resource inventory mismatch")
            for name in sorted(paths):
                target = stage / name
                target.parent.mkdir(exist_ok=True)
                item = manifest["files"][name]
                require(z.getinfo(name).file_size == item["bytes"], "resource size mismatch: " + name)
                with z.open(name) as src, target.open("xb") as dst:
                    shutil.copyfileobj(src, dst, MIB)
                inner = stage / ".base" if name == BASE and project_base else None
                if inner is not None:
                    inner.mkdir()
                record, legacy = _verified(target, name, base_dir=inner)
                if name == BASE:
                    base = legacy
                    require(not ({"setup","play"} & set(manifest)) or "desktop" in base["components"],
                            "workspace setup requires a desktop in base.scenepack")
                require(record == item, "resource digest mismatch: " + name)
            (stage / META).write_bytes(raw)
        require(not any(root.iterdir()), "output changed during validation")
        # All files have been checked. On failure no invalid partial package is exposed.
        for child in stage.iterdir():
            child.rename(root / child.name)
    return manifest, base

def validate(path):
    with tempfile.TemporaryDirectory(prefix="skinpack-check-") as tmp:
        return read(path, Path(tmp))

def build(manifest, sources, dest):
    """Deterministic stored ZIP; source names exactly match inventory; no overwrite."""
    dest = Path(dest)
    require(dest.suffix == ".scenepack" and not dest.exists(), "use an unused .scenepack output path")
    original = copy.deepcopy(manifest)
    require("files" not in original, "build recomputes files; omit the files field")
    paths = inventory(original)
    require(isinstance(sources, dict) and set(sources) == paths, "source inventory mismatch")
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix="skinpack-build-") as tmp:
        stage = Path(tmp)
        data = {}
        for name in sorted(paths):
            source = Path(sources[name])
            require(source.is_file() and not source.is_symlink() and source.resolve() == source.absolute(),
                    "missing or linked source: " + name)
            limit = LIMIT_BASE if name == BASE else LIMIT_ASSET
            require(0 < source.stat().st_size <= limit, "resource exceeds size limit: " + name)
            target = stage / name
            target.parent.mkdir(exist_ok=True)
            with source.open("rb") as src, target.open("xb") as dst:
                remaining = limit + 1
                while remaining:
                    block = src.read(min(MIB, remaining))
                    if not block:
                        break
                    dst.write(block)
                    remaining -= len(block)
            data[name], _ = _verified(target, name)
        complete = dict(original, files=data)
        inventory(complete, with_files=True)
        payload = archive.dump(complete)
        require(len(payload) <= LIMIT_META, "manifest exceeds limit")
        draft = stage / "package"
        with zipfile.ZipFile(draft, "w", compression=zipfile.ZIP_STORED) as z:
            z.writestr(archive.zip_entry(META), payload)
            for name in sorted(paths):
                with (stage/name).open("rb") as src, z.open(archive.zip_entry(name), "w") as dst:
                    shutil.copyfileobj(src, dst, MIB)
        validate(draft)
        os.link(draft, dest)
    return complete

def project(path, dest):
    """Extract exact legacy package after full v4 validation, reporting what is lost."""
    dest = Path(dest)
    require(dest.suffix == ".scenepack" and not dest.exists(), "use an unused .scenepack output path")
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix="skinpack-project-") as tmp:
        root = Path(tmp)
        manifest = read(path, root)
        base = _legacy(root / BASE)
        report = {
            "format": manifest["format"], "projected_format": base["format"],
            "projected_id": base["id"], "output": str(dest),
            "lost_components": sorted(manifest["components"]),
            "lost_assets": sorted(set(manifest["files"]) - {BASE}),
            "lost_phase_schedule": "phases" in manifest,
            "required_components_lost": sorted(k for k, v in manifest["components"].items() if v.get("required")),
            "lossy": True,
        }
        if "play" in manifest:
            report["lost_play"] = True
            report["required_play_lost"] = manifest["play"]["required"]
        if "ui" in manifest:
            report["lost_layout"] = True
            report["required_layout_lost"] = manifest["ui"].get("required", True)
        os.link(root / BASE, dest)
    return report

def project_v4(path, dest):
    """Rebuild a loss-explicit v4 projection, preserving the exact legacy base."""
    dest = Path(dest)
    require(dest.suffix == ".scenepack" and not dest.exists(), "use an unused .scenepack output path")
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix="skinpack-project4-") as tmp:
        root = Path(tmp).resolve()
        manifest = read(path, root)
        require(manifest["format"] in (FMT5,FMT6), "project-v4 expects scene.pack/5 or /6")
        projected = copy.deepcopy(manifest)
        ui = projected.pop("ui",None)
        play = projected.pop("play",None)
        projected.pop("files")
        projected["format"] = FMT
        paths = inventory(projected)
        build(projected, {name: root/name for name in paths}, dest)
        return {"format": manifest["format"], "projected_format": FMT, "output": str(dest),
                "lost_layout": ui is not None, "required_layout_lost": bool(ui and ui.get("required", True)),
                "lost_play": play is not None, "required_play_lost": bool(play and play["required"]),
                "lost_assets": sorted(set(manifest["files"]) - paths), "lossy": True}

def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="action", required=True)
    for name in ("validate", "inspect", "identify"):
        t = sub.add_parser(name)
        t.add_argument("package", type=Path)
    b = sub.add_parser("build")
    b.add_argument("manifest", type=Path); b.add_argument("source_dir", type=Path); b.add_argument("output", type=Path)
    for name in ("project", "project-v4"):
        pr = sub.add_parser(name)
        pr.add_argument("package", type=Path); pr.add_argument("output", type=Path)
    args = p.parse_args()
    try:
        if args.action == "build":
            require(args.manifest.stat().st_size <= LIMIT_META, "manifest too large")
            m = archive.parse(args.manifest.read_bytes())
            paths = inventory(m)
            source_dir = args.source_dir.resolve()
            result = build(m, {k: source_dir/k for k in paths}, args.output)
        elif args.action == "project":
            result = project(args.package,args.output)
        elif args.action == "project-v4":
            result = project_v4(args.package,args.output)
        elif args.action == "identify":
            result = {"format": identify(args.package)}
        else:
            result = validate(args.package)
        print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True, allow_nan=False))
    except (ValueError, OSError, zipfile.BadZipFile, RuntimeError, RecursionError, KeyError, TypeError) as exc:
        p.exit(2, f"SkinPack: {exc}\n")

if __name__ == "__main__":
    main()
