#!/bin/bash
# Data, renderer, geometry and scoped settings, all in an isolated test suite.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/Library/Preferences"
export CFFIXED_USER_HOME="$tmp/home" HOME="$tmp/home"
bash demo/sample.sh "$tmp/bay.scenepack" > /dev/null
swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  Scene{Design,Profiles}.swift Skin.swift DesktopMotion.swift DesktopLogin.swift UnlockGate.swift GateClip.swift Dock{Scale,Drawing}.swift OrbitRail.swift TapeRail.swift HeaderArt.swift \
  pack/Studio{Bars,Canvas,Project}.swift pack/{Tuning,Movie,Automation,LockGallery,GateEditor}.swift tests/gate.swift tests/studio.swift -o "$tmp/tests"
"$tmp/tests" "$tmp" "$tmp/Tidal-Radio.blockskin" Sixth.blockskin "$@"
python3 -B pack/pack.py check "$tmp/export.scenepack" >/dev/null
python3 -B - "$tmp/export.scenepack" <<'PY'
import json,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    assert set(z.namelist()) == {'manifest.json','desktop/scene.json'}
    data=z.read('desktop/scene.json')
    scene=json.loads(data)
    assert scene['appearance']['tuning']['style']=='bubbles'
    assert scene['appearance']['dockSize']==62
    assert scene['palette']['accent']=='#00D1FF'
    assert scene['material']=='tape'
    assert not set(scene)&{'localLight','revision','id'}
    assert b'/Users/' not in data
    print("PASS · desktop-only export, portable colors, hotspots, motion and size")
PY
# Exercise the installed protocol with a private mock home. This optional
# check runs no desktop, changes no system preference and starts no app.
if [[ -n "${BLOCKDESK_ENGINE:-}" ]]; then
    python3 -I -B tests/studio_bridge.py "$BLOCKDESK_ENGINE" "$tmp" "${1:-Sixth.blockskin}"
fi
