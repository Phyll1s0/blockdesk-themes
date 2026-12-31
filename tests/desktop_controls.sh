#!/bin/bash
# Run locally on an unlocked Mac. No system preference writes. App launches
# and Quit requests are restricted to freshly signed, windowless fixtures.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
target="$(uname -m)-apple-macosx14.0"
swiftc -parse-as-library -swift-version 5 -target "$target" tests/dock_probe.swift -o "$scratch/probe"
for kind in Running Pinned Delayed Cancel;do
    app="$scratch/$kind.app"
    mkdir -p "$app/Contents/MacOS"
    cp "$scratch/probe" "$app/Contents/MacOS/Probe"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.scenepack.test.dock.$(uuidgen)</string>
<key>CFBundleName</key><string>$kind</string>
<key>CFBundleExecutable</key><string>Probe</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
    codesign -fs - --timestamp=none "$app"
done
files=()
for file in *.swift; do if [[ "$file" != main.swift ]];then files+=("$file");fi;done
swiftc -j 5 -swift-version 5 -target "$target" "${files[@]}" tests/desktop_controls.swift -o "$scratch/test"
ulimit -c 0
NSUnbufferedIO=YES "$scratch/test" "$scratch"
