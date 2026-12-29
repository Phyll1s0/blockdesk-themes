#!/bin/bash
# From the checked-in artwork to a complete, read-only demo. No apply step.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/.build/tidal-radio}"
mkdir -p "$(dirname "$out")"
mkdir "$out" || { echo 'Choose a new output directory.' >&2; exit 1; }
out="$(cd "$out" && pwd)"
cd "$root"
pack="$out/Tidal-Radio.scenepack"
python3 -B demo/build_preview.py "$out/Tidal-Radio.html"
swift pack/encode.swift demo/art/lock.mp4 "$out/aerial.mov" 1
bash demo/sample.sh "$pack" "$out/aerial.mov"
python3 -B pack/pack.py check "$pack"
python3 -B pack/pack.py plan "$pack"
