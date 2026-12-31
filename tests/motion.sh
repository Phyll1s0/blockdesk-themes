#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -r "$temp"' EXIT
{ echo 'import AppKit'; sed -n '/^func artData(/,/^}/p' macos/main.swift; } > "$temp/Bitmap.swift"
xcrun swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
    macos/*/*.swift "$temp/Bitmap.swift" tests/motion.swift -o "$temp/check"
python3 -B skills/blockdesk-theme/scripts/theme.py new "$temp/dual.blockskin" \
    --name 海湾 --png demo/art/day.png --night-png demo/art/desktop.png --zones examples/zones.json
"$temp/check" macos/Resources/Sixth.blockskin "$temp/dual.blockskin" "$@"
