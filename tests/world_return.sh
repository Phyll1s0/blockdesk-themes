#!/bin/bash
# Explicit live AppKit test. Opens small disposable windows for ~15 seconds
# on an unlocked desktop. Run directly, never as part of unattended CI.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$#" != 1 ]];then echo 'Usage: bash tests/world_return.sh <path-to-scenepack>' >&2;exit 1;fi
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
target="$(uname -m)-apple-macosx14.0"
mkdir -p "$scratch/profile"
/usr/bin/python3 -IB pack/pack.py world "$1" "$scratch/profile" >/dev/null
swiftc -parse-as-library -swift-version 5 -target "$target" tests/world_return_app.swift -o "$scratch/probe"
for kind in Close Minimize Quit Quick Switch Other;do
    app="$scratch/$kind.app"
    mkdir -p "$app/Contents/MacOS"
    cp "$scratch/probe" "$app/Contents/MacOS/Probe"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.scenepack.test.return.$(uuidgen)</string>
<key>CFBundleName</key><string>$kind</string>
<key>CFBundleExecutable</key><string>Probe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
    codesign -fs - --timestamp=none "$app"
done
swiftc -j 4 -swift-version 5 -target "$target" World*.swift AppCatalog.swift Skin.swift SceneDesign.swift DesktopMotion.swift DockDrawing.swift OrbitRail.swift TapeRail.swift HeaderArt.swift tests/world_return.swift -o "$scratch/test"
ulimit -c 0
NSUnbufferedIO=YES "$scratch/test" "$scratch"
