#!/bin/bash
# Run from any directory. Apple developer command line tools and Python 3.9+.
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
if [[ -z "${BLOCKDESK_ENGINE:-}" ]]; then
    bash build.sh "$temp/build"
    export BLOCKDESK_ENGINE="$temp/build/湖畔工坊.app/Contents/MacOS/Workshop"
fi
xcrun swiftc macos/Dock/EdgeTrigger.swift tests/edge.swift -o "$temp/edge"
"$temp/edge"
python3 tests/mock_dock.py macos/Dock/DockSession.swift
tool=skills/blockdesk-theme/scripts/theme.py
python3 "$tool" new "$temp/test.blockskin" --name "Starlight" --png macos/Resources/Orbit.png --zones examples/zones.json
python3 "$tool" check "$temp/test.blockskin"
python3 "$tool" check examples/ember.blockskin
python3 "$tool" check macos/Resources/Sixth.blockskin
python3 "$tool" preview macos/Resources/Sixth.blockskin "$temp/video"
python3 "$tool" preview "$temp/test.blockskin" "$temp/scene"
test -s "$temp/scene/主题顶栏.png" && test -s "$temp/video/刘海屏顶栏.png"
test -s "$temp/scene/储物柜.png" && test -s "$temp/scene/工坊-1920.png"
"$BLOCKDESK_ENGINE" --verify "$temp/lake"
python3 - "$temp" <<'PY'
from pathlib import Path
import os, json, subprocess, sys
host=os.environ["BLOCKDESK_ENGINE"]
doc=json.loads(Path("examples/orbit.blockskin").read_text())
bad=Path(sys.argv[1])/"bad.blockskin"
for change in [
    {"command":"invalid"}, {"scene":"http"}, {"name":""}, {"palette":{"ink":"oops"}},
    {"hotspots":[{"action":"terminal","rect":[0,0,1,1.1]}]},
    {"hotspots":[{"action":"book","rect":[0,0,1,1]}]*2},
    {"hotspots":[{"action":"exec","rect":[0,0,1,1]}]},
    {"hotspots":[{"action":"folder","rect":[0,0,1,1]}],"scene":"embedded","png":"AAAA"}
]:
    bad.write_text(json.dumps({**doc,**change}))
    for cmd in [[host,"--check-skin"],[sys.executable,"skills/blockdesk-theme/scripts/theme.py","check"]]:
        r=subprocess.run([*cmd,str(bad)],capture_output=True)
        if r.returncode<=0: raise SystemExit(f"Malformed input was accepted or crashed {cmd}")
print("PASS · rejected 8 malformed theme files")
PY
