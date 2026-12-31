"""SceneLayout 1: bounded, data-only structure and host action references.

The validator does not execute, import, or resolve theme-supplied code. It
returns exactly the referenced PNG paths for the surrounding archive inventory.
"""
from __future__ import annotations

import re

FMT = "scene.layout/1"
SLUG = re.compile(r"[a-z][a-z0-9-]{0,47}\Z")
ASSET = re.compile(r"assets/[a-z][a-z0-9-]{0,47}\.png\Z")
HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")
COLORS = {"base", "surface", "ink", "accent", "signal"}
SLOTS = {"background", "foreground", "border", "accent", "indicator"}
PHASES = {"dawn", "day", "dusk", "night"}
BINDINGS = {"world.name", "world.phase", "clock.local", "workspace.active"}
ROLES = {"title", "eyebrow", "body", "muted", "surface", "accent"}
ALIGN = {"start", "center", "end", "fill"}
MAX_NODES = 128
MAX_DEPTH = 12


def need(ok, message):
    if not ok:
        raise ValueError("layout: " + message)


def record(value, required, optional=()):
    need(isinstance(value, dict), "expected object")
    keys = set(value)
    need(set(required) <= keys <= set(required) | set(optional), "missing or unsupported object field")


def enum(value, values, name):
    need(isinstance(value, str) and value in values, "invalid " + name)


def slug(value, name):
    need(isinstance(value, str) and bool(SLUG.fullmatch(value)), "invalid " + name)


def integer(value, lo, hi, name):
    need(type(value) is int and lo <= value <= hi, f"{name} must be an integer {lo}–{hi}")


def label(value, limit=96):
    need(isinstance(value, str) and value.isprintable() and 0 < len(value.strip()) <= len(value) <= limit,
         "invalid text/label")


def _style(style):
    record(style, (), ("shape", "radius", "border", "colors"))
    if "shape" in style:
        enum(style["shape"], {"pixel", "rectangle", "rounded"}, "shape")
    if "radius" in style:
        integer(style["radius"], 0, 40, "radius")
    if "border" in style:
        integer(style["border"], 0, 8, "border")
    if "colors" in style:
        record(style["colors"], (), SLOTS)
        for color in style["colors"].values():
            need(isinstance(color, str) and (color in COLORS or bool(HEX.fullmatch(color))), "invalid color")


def _action(action, surfaces, presentation):
    need(isinstance(action, dict), "action must be an object")
    kind = action.get("id")
    enum(kind, {"open", "close", "terminal", "follow_clock", "preview_phase", "workspace"}, "action id")
    if kind == "open":
        record(action, ("id", "surface"))
        slug(action["surface"], "action target")
        need(action["surface"] in surfaces and surfaces[action["surface"]]["presentation"] == "window",
             "open must reference a window surface")
    elif kind == "preview_phase":
        record(action, ("id", "phase"))
        enum(action["phase"], PHASES, "phase")
    elif kind == "workspace":
        record(action, ("id", "number"))
        integer(action["number"], 1, 3, "workspace")
    else:
        record(action, ("id",))
        need(not (kind == "close" and presentation == "edge"), "close unavailable on persistent edge")


def validate(ui):
    """Validate strict tree grammar and return the exact referenced asset set."""
    record(ui, ("format", "entry", "surfaces"), ("required",))
    need(ui["format"] == FMT, "unsupported layout format")
    if "required" in ui:
        need(type(ui["required"]) is bool, "required must be boolean")
    slug(ui["entry"], "entry")
    surfaces = ui["surfaces"]
    need(isinstance(surfaces, dict) and 2 <= len(surfaces) <= 4, "need one edge and one to three windows")
    edges = 0
    for key, surface in surfaces.items():
        slug(key, "surface id")
        record(surface, ("presentation", "width", "height", "title", "root"), ("edge", "style"))
        label(surface["title"], 64)
        p = surface["presentation"]
        enum(p, {"edge", "window"}, "presentation")
        if p == "edge":
            edges += 1
            enum(surface.get("edge"), {"top", "bottom", "left", "right"}, "edge")
            horizontal = surface["edge"] in ("top", "bottom")
            integer(surface["width"], 160 if horizontal else 36, 1920 if horizontal else 240, "edge width")
            integer(surface["height"], 36 if horizontal else 160, 240 if horizontal else 1920, "edge height")
        else:
            need("edge" not in surface, "window cannot declare edge")
            integer(surface["width"], 240, 1440, "window width")
            integer(surface["height"], 180, 960, "window height")
        if "style" in surface:
            _style(surface["style"])
    need(edges == 1, "need exactly one persistent edge")
    need(ui["entry"] in surfaces and surfaces[ui["entry"]]["presentation"] == "window",
         "entry must reference a window")

    assets = set()
    node_count = 0
    for surface in surfaces.values():
        ids = set()
        search_count = 0
        collection_count = 0
        presentation = surface["presentation"]

        def walk(node, depth):
            nonlocal node_count, search_count, collection_count
            node_count += 1
            need(node_count <= MAX_NODES and depth <= MAX_DEPTH, "tree resource limit exceeded")
            need(isinstance(node, dict), "node must be an object")
            kind = node.get("type")
            enum(kind, {"row", "column", "label", "button", "collection", "search", "spacer", "image"}, "node type")
            generic = {"id", "expand", "align", "role"}
            mandatory = {"type"}
            optional = set(generic)
            if kind in ("row", "column"):
                mandatory.add("children")
                optional.update(("gap", "padding"))
            elif kind == "label":
                optional.update(("text", "bind"))
            elif kind == "button":
                mandatory.update(("label", "action"))
                optional.update(("icon", "icon_size"))
            elif kind == "collection":
                mandatory.update(("source", "arrangement", "label"))
                optional.add("columns")
            elif kind == "search":
                mandatory.add("label")
            elif kind == "image":
                mandatory.update(("asset", "width", "height"))
            record(node, mandatory, optional)
            if "id" in node:
                slug(node["id"], "node id")
                need(node["id"] not in ids, "duplicate node id within surface")
                ids.add(node["id"])
            if "expand" in node:
                need(type(node["expand"]) is bool, "expand must be boolean")
            if "align" in node:
                enum(node["align"], ALIGN, "align")
            if "role" in node:
                enum(node["role"], ROLES, "role")
            if kind in ("row", "column"):
                for key in ("gap", "padding"):
                    if key in node:
                        integer(node[key], 0, 24, key)
                children = node["children"]
                need(isinstance(children, list) and 1 <= len(children) <= MAX_NODES, "invalid child list")
                for child in children:
                    walk(child, depth + 1)
            elif kind == "label":
                need(("text" in node) != ("bind" in node), "label requires exactly one text or bind")
                if "text" in node:
                    label(node["text"], 120)
                else:
                    enum(node["bind"], BINDINGS, "binding")
            elif kind == "button":
                label(node["label"])
                _action(node["action"], surfaces, presentation)
                if "icon" in node:
                    asset = node["icon"]
                    need(isinstance(asset, str) and bool(ASSET.fullmatch(asset)), "invalid button icon reference")
                    assets.add(asset)
                if "icon_size" in node:
                    need("icon" in node, "icon_size requires icon")
                    integer(node["icon_size"], 16, 64, "icon size")
            elif kind == "collection":
                need(presentation == "window", "collection unavailable on persistent edge")
                collection_count += 1
                need(collection_count <= 1, "one collection per window")
                enum(node["source"], {"apps.installed"}, "collection source")
                enum(node["arrangement"], {"grid", "list"}, "collection arrangement")
                label(node["label"])
                if "columns" in node:
                    need(node["arrangement"] == "grid", "columns only valid for grid")
                    integer(node["columns"], 2, 6, "grid columns")
            elif kind == "search":
                need(presentation == "window", "search unavailable on persistent edge")
                search_count += 1
                need(search_count <= 1, "one search per window")
                label(node["label"])
            elif kind == "image":
                asset = node["asset"]
                need(isinstance(asset, str) and bool(ASSET.fullmatch(asset)), "invalid image asset reference")
                integer(node["width"], 16, 256, "image width")
                integer(node["height"], 16, 256, "image height")
                assets.add(asset)

        walk(surface["root"], 1)
        need(not search_count or collection_count, "search requires a collection on the same window")
    return assets
