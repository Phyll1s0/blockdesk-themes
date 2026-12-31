#!/bin/bash
# Build a one-shot, UI-free native app to prove the launch path without
# opening a user's app. Use disposable preferences, assets and receipts.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the built 景匣.app path}"
app="$(cd "$app" && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
profiles="$scratch/profiles"
exports="${2:-$scratch/export}"
mkdir -p "$exports" "$profiles" "$scratch/home/Library/Preferences"
resource="$app/Contents/Resources"
/usr/bin/python3 -IB tests/layout_fixture.py "$scratch"
for src in "$resource"/Worlds/*.scenepack "$resource/Tidal-Radio.scenepack" "$scratch"/*.scenepack;do
    key="$(basename "$src" .scenepack)"
    mkdir "$profiles/$key"
    /usr/bin/python3 -IB "$resource/Engine/pack.py" world "$src" "$profiles/$key" >/dev/null
done
target="$(uname -m)-apple-macosx14.0"
probe="$scratch/SceneAppTest.app"
mkdir -p "$probe/Contents/MacOS"
cat > "$probe/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.test.scenepack.launch.$(uuidgen)</string>
<key>CFBundleName</key><string>SceneAppTest</string>
<key>CFBundleExecutable</key><string>SceneAppTest</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
cat > "$scratch/main.swift" <<'CODE'
import Foundation
let output=Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("opened")
try Data("ok".utf8).write(to:output,options:.withoutOverwriting)
CODE
swiftc -swift-version 5 -target "$target" "$scratch/main.swift" -o "$probe/Contents/MacOS/SceneAppTest"
codesign -fs - --timestamp=none "$probe"
swiftc -j 5 -swift-version 5 -target "$target" World*.swift AppCatalog.swift Skin.swift SceneDesign.swift DesktopMotion.swift DockDrawing.swift OrbitRail.swift TapeRail.swift HeaderArt.swift tests/world_render.swift -o "$scratch/check"
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home"
export SCENEPACK_WORLD_ENGINE="$resource" SCENEPACK_OPEN_PROBE="$probe"
ulimit -c 0
"$scratch/check" "$profiles" "$exports"
