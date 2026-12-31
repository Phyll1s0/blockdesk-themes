#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export HOME="$temp/home" CFFIXED_USER_HOME="$temp/home"
mkdir -p "$HOME/Library/Preferences"
/usr/bin/python3 -IB pack/pack.py codes examples/fontaine/palette.json > "$temp/f.json"
/usr/bin/python3 -IB pack/pack.py codes demo/harbor/palette.json > "$temp/t.json"
swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  macos/Scene/{SceneDesign,Skin,DesktopMotion}.swift pack/StudioCodex.swift tests/connections.swift -o "$temp/check"
"$temp/check" "$temp/f.json" "$temp/t.json"
swiftc pack/ChromeState.swift tests/chrome_status.swift -o "$temp/status"
"$temp/status"
node tests/google_sync.js
