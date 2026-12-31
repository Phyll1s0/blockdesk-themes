#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
# Only link the drawing helper, avoiding the main app entry point.
{ echo 'import AppKit'; sed -n '/^func artData(/,/^}/p' macos/main.swift; } > "$temp/Bitmap.swift"
xcrun swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" macos/*/*.swift "$temp/Bitmap.swift" tests/finder.swift -o "$temp/check"
"$temp/check"
