#!/bin/bash
# Build a local theme using your own source illustrations. No Mac settings are changed.
set -euo pipefail
umask 077
if [[ $# != 2 || -e "$2" || -L "$2" || "$2" != *.scenepack ]]; then
    echo "用法：bash $0 素材目录 新的主题.scenepack" >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$here/../.." && pwd -P)"
art="$(cd "$1" && pwd -P)"
output="$2"
theme="$root/skills/blockdesk-theme/scripts/theme.py"
pack="$root/pack/pack.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
world="$work/world"
mkdir -p "$world/assets"
for key in day dawn dusk night menu-day menu-dawn menu-dusk menu-night traveler finder finder-dark; do
    if [[ ! -f "$art/$key.png" || -L "$art/$key.png" ]]; then echo "请提供 $key.png" >&2; exit 2; fi
done
cp "$art"/{dawn,dusk,night,menu-day,menu-dawn,menu-dusk,menu-night,traveler}.png "$world/assets/"
cp "$here/manifest.json" "$world/"
swift "$root/examples/BarArtwork.swift" liyue "$work/bars"
swift "$here/Chart.swift" "$world/assets"
python3 -IB "$theme" new "$work/Day.blockskin" --name '璃月 · 千帆归港' --material alloy \
    --colors 162226 263639 F4C174 83DBBB FFF4D9 --png "$art/day.png" \
    --zones "$here/zones.json" --appearance "$here/appearance.json"
run_pack() {
    python3 -IB "$pack" "$@" > "$work/report" || { cat "$work/report" >&2; return 1; }
}
run_pack create "$world/base.scenepack" --id liyue-harbor --name '璃月 · 千帆归港' \
    --version 1.9.0 --license local-only --bars "$work/bars/bars.json" --desktop "$work/Day.blockskin" \
    --apps "$here/palette.json" --finder "$art/finder.png" --finder-dark "$art/finder-dark.png" \
    --terminal "$art/finder-dark.png" --fg '#FAEDD3' --bg '#081315' --cursor '#F2B55F'
run_pack build "$world" "$output"
run_pack check "$output"
echo "已打包并核对 $output"
