#!/bin/bash
# Exercise AppKit appearance notifications in an offscreen panel. No Finder process, login item or system preference.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
from pathlib import Path
import platform
import subprocess
import tempfile

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "main.swift"
    executable = Path(tmp) / "check"
    views = Path("pack/adapters/finder.swift").read_text().split("let directory=URL(")[0]
    source.write_text(views + """
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let light=readPaper(URL(fileURLWithPath:"demo/art/day.png"))!.0
let dark=readPaper(URL(fileURLWithPath:"demo/art/desktop.png"))!.0
for paired in [false,true] {
    let view=Paper(light,darkImage:paired ? dark:nil)!
    let panel=ClearPanel(view)
    panel.appearance=NSAppearance(named:.aqua)
    panel.contentView?.layoutSubtreeIfNeeded()
    precondition(!view.dark && view.bitmap === view.day)
    let opacity=view.picture.opacity
    panel.appearance=NSAppearance(named:.darkAqua)
    panel.contentView?.layoutSubtreeIfNeeded()
    precondition(view.dark && view.bitmap === view.night)
    precondition(view.picture.opacity<opacity && view.picture.opacity>0)
    view.strong=true
    precondition(view.picture.opacity<=0.28)
    panel.appearance=NSAppearance(named:.aqua)
    panel.contentView?.layoutSubtreeIfNeeded()
    precondition(!view.dark && view.bitmap === view.day && view.picture.opacity<=0.41)
    precondition(panel.ignoresMouseEvents && view.hitTest(.zero)==nil)
    panel.close()
}
print("PASS · light → dark → light, single and paired Finder images, bounded opacity, click-through")
""")
    subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-target",
                    platform.machine()+"-apple-macosx14.0", "-O", str(source), "-o", str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
PY
