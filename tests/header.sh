#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
# Only link the drawing helper, avoiding the main app entry point.
{ echo 'import AppKit'; sed -n '/^func artData(/,/^}/p' main.swift; } > "$temp/Bitmap.swift"
files=()
for src in *.swift; do
    if [[ "$src" != main.swift ]]; then files+=("$src"); fi
done
xcrun swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "${files[@]}" "$temp/Bitmap.swift" tests/header.swift -o "$temp/check"
"$temp/check"
