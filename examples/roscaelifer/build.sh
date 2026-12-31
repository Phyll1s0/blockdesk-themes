#!/bin/bash
# Build a local theme using your own source illustrations. No Mac settings are changed.
set -euo pipefail
umask 077
if [[ ($# != 2 && $# != 4) || -e "$2" || -L "$2" || "$2" != *.scenepack ]]; then
    echo "用法：bash $0 素材目录或--demo 新的主题.scenepack [--lock 视频.mov]" >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$here/../.." && pwd -P)"
output="$2"
version=1.10.0
if [[ $# == 4 ]]; then
    [[ "$3" == --lock && -f "$4" && ! -L "$4" ]] || { echo "请在 --lock 后提供本机视频文件" >&2; exit 2; }
    version=1.10.3
fi
theme="$root/skills/blockdesk-theme/scripts/theme.py"
pack="$root/pack/pack.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
world="$work/world"
mkdir -p "$world/assets"
if [[ "$1" == --demo ]]; then
    name="七号线 · 星港总站"; id=starport-line-seven; license=MIT
    art="$work/station"
    zones="$root/demo/channel/zones.json"
    swift "$root/demo/channel/Station.swift" "$art"
else
    name="天之算枢 · 罗斯凯利法"; id=roscaelifer-line; license=local-only
    art="$(cd "$1" && pwd -P)"
    zones="$here/zones.json"
fi
if [[ $# == 4 ]]; then
    name="$name · 暮色快车"
    id="$id-express"
    license=local-only
    set -- --lock "$4"
else
    set --
fi
python3 -IB - "$here/manifest.json" "$world/manifest.json" "$name" "$id" "$license" "$version" <<'PY'
import json, sys
from pathlib import Path
source, target, name, identifier, license, version = sys.argv[1:]
manifest = json.loads(Path(source).read_bytes())
manifest.update(name=name, id=identifier, license=license, version=version)
Path(target).write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
PY
for key in day dawn dusk night menu-day menu-dawn menu-dusk menu-night finder finder-dark; do
    if [[ ! -f "$art/$key.png" || -L "$art/$key.png" ]]; then echo "请提供 $key.png" >&2; exit 2; fi
done
cp "$art"/{dawn,dusk,night,menu-day,menu-dawn,menu-dusk,menu-night}.png "$world/assets/"
swift "$here/Art.swift" "$work/bars" "$world/assets"
python3 -IB "$theme" new "$work/Day.blockskin" --name "$name" --material tape \
    --colors 151619 242529 F4F710 52E5FF F9F9F9 --png "$art/day.png" \
    --zones "$zones" --appearance "$here/appearance.json"
run_pack() {
    python3 -IB "$pack" "$@" > "$work/report" || { cat "$work/report" >&2; return 1; }
}
run_pack create "$world/base.scenepack" --id "$id" --name "$name" \
    --version "$version" --license "$license" --bars "$work/bars/bars.json" --desktop "$work/Day.blockskin" \
    --apps "$here/palette.json" --finder "$art/finder.png" --finder-dark "$art/finder-dark.png" \
    --terminal "$art/finder-dark.png" --fg '#F4F7FA' --bg '#101114' --cursor '#F4F710' "$@"
run_pack build "$world" "$output"
run_pack check "$output"
echo "已打包并核对 $output"
