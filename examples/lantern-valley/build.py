"""Render an editable set of original assets, then use the public ScenePack Skill."""

import argparse
import json
import os
import random
import sys
import tempfile
from pathlib import Path
from subprocess import check_output, run

from bitmap import png

parser = argparse.ArgumentParser()
parser.add_argument(
    "dest", type=Path, help="New directory for editable assets and the completed theme"
)
parser.add_argument(
    "--starter",
    action="store_true",
    help="Render only the small editable Skill example",
)
a = parser.parse_args()
source = Path(__file__).resolve().parent
cli = source.parents[1] / "skills/scene-pack/scripts/scene.py"
dest = a.dest.resolve()
dest.mkdir(mode=0o700)
art = dest if a.starter else dest / "assets"
if not a.starter:
    art.mkdir()
os.chdir(art)


def dump(p, d):
    Path(p).write_text(
        json.dumps(d, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )


phases = ["dawn", "day", "dusk", "night"]
with tempfile.TemporaryDirectory() as temp:

    def compile_scene(w):
        binary = Path(temp) / "valley"
        run(
            [
                "clang++",
                "-std=c++17",
                "-O3",
                "-ffp-contract=off",
                "-DGRID_WIDTH=" + str(w),
                str(source / "valley.cpp"),
                "-o",
                binary,
            ],
            check=True,
        )
        return binary

    w = 360 if a.starter else 2880
    binary = compile_scene(w)
    for i, phase in enumerate(phases):
        png(
            phase + ".png",
            w,
            w * 5 // 8,
            check_output([binary, str(i)]),
            2 if a.starter else 1,
        )
    png("map.png", 128, 128, check_output([binary, "4"]), 3)
    if not a.starter:
        binary = compile_scene(1440)
        for i, phase in enumerate(phases):
            png(
                "near-" + phase + ".png",
                1440,
                900,
                check_output([binary, str(i), "menu"]),
            )


def zone(action, x, y, w, h):
    return dict(
        action=action,
        rect=[round(a / b, 6) for a, b in zip([x, y, w, h], [1440, 900] * 2)],
    )


dump(
    "zones.json",
    [
        zone("light", 510, 370, 75, 107),
        zone("menu", 977, 427, 80, 153),
        zone("folder", 876, 586, 234, 160),
        zone("clock", 592, 73, 90, 164),
        zone("compass", 408, 529, 182, 94),
    ],
)
dump(
    "appearance.json",
    dict(
        enabled=False,
        dockSize=0,
        tuning=dict(
            look="auto",
            style="stars",
            density=0.25,
            speed=0.5,
            ripple=False,
            glow=False,
        ),
    ),
)
dump(
    "bars.json",
    dict(appIcons="system", topCap=120, dockCap=30, topFit="tile", dockFit="stretch"),
)
dump(
    "palette.json",
    {
        "format": "scene.colors/1",
        "dark": dict(
            base="#161A21",
            surface="#292D39",
            accent="#A9DA68",
            signal="#FFBD61",
            ink="#FAF5E7",
        ),
        "light": dict(
            base="#FAF8EF",
            surface="#E9E7DB",
            accent="#446B26",
            signal="#984818",
            ink="#322D27",
        ),
    },
)
R = random.Random(45)


def col(c):
    return bytes.fromhex(c[1:] + ("ff" if len(c) == 7 else ""))


def blank(w=32, h=32):
    global pixels, W, H
    W, H = w, h
    pixels = bytearray(w * h * 4)


def box(x, y, w, h, c):
    for j in range(y, y + h):
        pixels[(j * W + x) * 4 : (j * W + x + w) * 4] = col(c) * w


def bar(name, s=8):
    png("bar-" + name + ".png", W, H, pixels, s, 4)


dark = "#20191B"
white = "#FEF9EB"
gold = "#FFB444"
green = "#A5ED52"


def bevel(x, y, w, h, a, b, c):
    box(x, y, w, h, a)
    box(x + 1, y + 1, w - 1, h - 1, b)
    box(x + 1, y + 1, w - 2, h - 2, c)


for n in ("", "-dark"):
    blank(240, 40)
    box(0, 0, 240, 40, dark)
    bevel(
        1,
        1,
        238,
        38,
        "#F4EEDB" if not n else "#B0B3CA",
        "#433F42",
        "#999792" if not n else "#69687A",
    )
    box(3, 3, 234, 34, dark)
    box(4, 4, 232, 32, "#45413EEB" if not n else "#292836EA")
    for i in (1, 236):
        for j in (1, 36):
            box(i, j, 3, 3, dark)
            box(i + 1, j + 1, 1, 1, gold)
    bar("dock" + n, 6)
    blank(320, 12)
    for i in range(320):
        for j in range(R.randrange(1, 5)):
            box(
                i,
                j,
                1,
                1,
                R.choice(
                    ["#E5FFBD67", "#416A2C50", "#CEE8944F"]
                    if not n
                    else ["#B0C9FF55", "#43549557"]
                ),
            )
    bar("top" + n, 6)
for name in ["slot", "hover", "selected"]:
    blank()
    if name == "slot":
        bevel(0, 0, 32, 32, "#171616", "#D4D1C9", "#726E69")
    else:
        box(0, 0, 32, 32, white if name == "hover" else gold)
        box(2, 2, 28, 28, dark)
        box(3, 3, 26, 26, "#FFFFFF36" if name == "hover" else "#FFB92144")
    bar(name, 6)
for name in ["active", "running"]:
    blank(32, 8)
    box(6, 2, 20, 4, dark)
    box(7, 3, 18, 2, green if name == "active" else white)
    bar(name, 6)
blank(16, 16)
box(6, 0, 4, 4, dark)
box(7, 1, 2, 2, white)
box(3, 3, 10, 12, dark)
box(2, 4, 12, 2, dark)
box(2, 12, 12, 2, dark)
box(4, 4, 8, 1, "#765743")
box(4, 6, 8, 6, gold)
box(6, 7, 4, 5, "#FFF791")
box(7, 8, 2, 4, white)
bar("mark", 12)
png("lamp.png", 16, 16, pixels, 24, 4)
blank()
box(2, 7, 28, 20, dark)
bevel(4, 9, 24, 16, "#FBC163", "#883B1E", "#C97628")
box(3, 14, 26, 2, dark)
box(13, 13, 6, 7, dark)
bevel(14, 14, 4, 5, white, "#7B7371", "#D6D4C5")
bar("folder")
blank()
box(5, 14, 22, 14, dark)
box(7, 15, 18, 11, "#DBA868")
box(13, 18, 6, 9, dark)
for j in range(12):
    box(14 - j, 3 + j, 4 + j * 2, 2, dark)
    box(15 - j, 4 + j, 2 + j * 2, 1, "#A35832")
for x in [8, 20]:
    box(x, 18, 4, 5, dark)
    box(x + 1, 19, 2, 3, "#FFE664")
bar("home")
blank()
for i in range(3):
    for j in range(3):
        x = 3 + 9 * i
        y = 3 + 9 * j
        box(x, y, 8, 8, dark)
        bevel(x + 1, y + 1, 6, 6, white, "#736E64", gold if i == j == 1 else "#C9C5C1")
bar("grid")
for name, d in [("fold", 1), ("unfold", -1)]:
    blank()
    for j in range(10):
        x = 13 + d * (j - 5)
        for y in (6 + j, 25 - j):
            box(x, y - 1, 7, 3, dark)
    for j in range(10):
        x = 13 + d * (j - 5)
        for y in (6 + j, 25 - j):
            box(x + 1, y, 5, 1, gold)
    bar(name)
launch = dict(
    style=dict(
        layout="bottom",
        shape="pixel",
        font="pixel",
        motion="none",
        colors=dict(accent="#FFD170", indicator="#ADE76F", border="#EEEBDD"),
    ),
    assets=dict(icon="assets/lamp.png", map="assets/map.png"),
)
if not a.starter:
    launch["variants"] = {
        p: dict(assets=dict(background="assets/near-" + p + ".png")) for p in phases
    }
# The inner desktop already holds day and night. Do not embed them twice.
desk = dict(
    variants={
        p: dict(assets=dict(background="assets/" + p + ".png"))
        for p in ["dawn", "dusk"]
    }
)
dump(
    "world.json",
    dict(
        format="scene.pack/4",
        setup=dict(mode="workspace", start="scene"),
        phases=dict(zip(phases, ["05:30", "08:00", "17:30", "20:00"])),
        components=dict(desktop=desk, launcher=launch),
    ),
)
if a.starter:
    Path("palette.json").unlink()
else:
    path = dest / "Lantern-Valley.scenepack"

    def scene(*args):
        return json.loads(check_output([sys.executable, "-IB", cli, *args]))

    info = scene(
        "make",
        art,
        path,
        "--id",
        "wheat-lantern",
        "--name",
        "麦灯谷",
        "--version",
        "1.1.0",
        "--author",
        "ScenePack",
        "--license",
        "MIT",
    )
    report = scene("check", path)
    if info["notes"] or any(r["blocked"] for r in report["roles"]):
        sys.exit("Review output: " + str(info))
    print(path, info["bytes"], "bytes")
