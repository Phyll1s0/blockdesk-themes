#!/bin/bash
# From the checked-in artwork to a complete, read-only demo. No apply step.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/.build/tidal-radio}"
mkdir -p "$(dirname "$out")"
mkdir "$out" || { echo 'Choose a new output directory.' >&2; exit 1; }
out="$(cd "$out" && pwd)"
cd "$root"
art="demo/art"
skin="$out/Tidal-Radio.blockskin"
pack="$out/Tidal-Radio.scenepack"
python3 -B demo/build_preview.py "$out/Tidal-Radio.html"
python3 -B skills/blockdesk-theme/scripts/theme.py new "$skin" \
    --name 潮汐电台 --material alloy --colors 091526 15273B 71E9D3 FFB46D E2F4FF \
    --png "$art/day.png" --night-png "$art/desktop.png" --zones demo/harbor/zones.json
swift pack/encode.swift "$art/lock.mp4" "$out/aerial.mov" 1
python3 -B pack/pack.py create "$pack" --name 潮汐电台 --id tidal-radio \
    --version 1.0.0 --author Phyll1s0 --license MIT --desktop "$skin" \
    --finder "$art/finder.png" --terminal "$art/terminal.png" \
    --fg '#E2F4FF' --bg '#091526' --cursor '#71E9D3' \
    --chrome "$art/chrome.png" --lock "$out/aerial.mov"
python3 -B pack/pack.py check "$pack"
python3 -B pack/pack.py plan "$pack"
