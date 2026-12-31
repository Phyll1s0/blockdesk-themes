#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
    macos/Session/{GateClip,UnlockGate}.swift tests/gate_clip.swift -o "$temp/test"
"$temp/test" "$temp" "${1:-demo/art/lock.mov}"
