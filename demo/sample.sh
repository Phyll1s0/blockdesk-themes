#!/bin/bash
# The built-in preview works on Macs without a hardware HEVC encoder.
set -euo pipefail
cd "$(dirname "$0")/.."
art=demo/art
pack="$1"
skin="$(dirname "$pack")/Tidal-Radio.blockskin"
video=()
if [[ -n "${2:-}" ]]; then video=(--lock "$2" --entry "$art/entry.mov"); fi
python3 -B skills/blockdesk-theme/scripts/theme.py new "$skin" \
    --name 潮汐电台 --material alloy --colors 091526 15273B 71E9D3 FFB46D E2F4FF \
    --png "$art/day.png" --night-png "$art/desktop.png" --zones demo/harbor/zones.json \
    --appearance demo/harbor/appearance.json
python3 -B pack/pack.py create "$pack" --name 潮汐电台 --id tidal-radio \
    --bars demo/harbor/bars/bars.json --items demo/harbor/items/items.json \
    --version 1.7.0 --apps demo/harbor/palette.json --author Phyll1s0 --license MIT --desktop "$skin" \
    --finder "$art/finder-day.png" --finder-dark "$art/finder.png" --terminal "$art/terminal.png" \
    --fg '#E2F4FF' --bg '#091526' --cursor '#71E9D3' \
    --chrome "$art/chrome.png" ${video[@]+"${video[@]}"}
