#!/bin/bash
# From the repository, build a new local-only pack without applying any settings.
set -euo pipefail
umask 077
if [[ $# != 2 ]]; then
    echo "用法：bash $0 素材目录 新的输出目录" >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
art="$1/art"
out="$2"
theme="$root/skills/blockdesk-theme/scripts/theme.py"
pack="$root/pack/pack.py"
if [[ -n "${SCENE_PACK_SKILL:-}" ]]; then
    skill="$SCENE_PACK_SKILL"
    theme="$skill/scripts/compat/scripts/theme.py"
    pack="$skill/scripts/scene.py"
fi
mkdir "$out"
skin="$out/Fontaine.blockskin"
archive="$out/Fontaine.scenepack"
python3 -B "$theme" new "$skin" --name '原神 · 枫丹幕间' --material alloy \
    --colors 08162E 172F55 7DDEFA F4C684 F2F6FF \
    --png "$art/day.png" --night-png "$art/night.png" --zones "$here/zones.json" \
    --appearance "$here/appearance.json"
python3 -B "$theme" check "$skin"
if [[ -x /Applications/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop || -x /Applications/湖畔工坊.app/Contents/MacOS/Workshop ]]; then
    python3 -B "$theme" preview "$skin" "$out/preview"
fi
lock=()
# Reuse the dark, quiet terminal artwork on this design if no separate night image was supplied.
# v2 keeps only one physical PNG when both images are identical.
dark="$art/finder-dark.png"
if [[ ! -f "$dark" ]]; then dark="$art/terminal.png"; fi
if [[ -f "$1/login/sky.mov" ]]; then lock+=(--lock "$1/login/sky.mov"); fi
python3 -B "$pack" create "$archive" --name '原神 · 枫丹幕间' --id genshin-fontaine --version 1.6.0 --license local-only \
    --desktop "$skin" --apps "$here/palette.json" --finder "$art/finder.png" --finder-dark "$dark" --terminal "$art/terminal.png" \
    --fg '#E0EFFF' --bg '#061329' --cursor '#82E5FA' --chrome "$art/chrome.png" ${lock[@]+"${lock[@]}"}
python3 -B "$pack" check "$archive"
python3 -B "$pack" share "$archive" "$out/Fontaine-Colors.scenepack" --mode colors
if [[ -f "$1/login/sky.mov" ]]; then
    python3 -B "$pack" share "$archive" "$out/Fontaine-Lite.scenepack"
fi
if [[ "$(uname)" == Darwin ]]; then python3 -B "$pack" plan "$archive"; fi
