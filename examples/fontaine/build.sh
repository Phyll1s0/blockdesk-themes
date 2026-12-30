#!/bin/bash
# From the repository, build a new local-only pack without applying any settings.
set -euo pipefail
umask 077
if [[ $# != 2 && ( $# != 4 || "${3:-}" != --entry ) ]]; then
    echo "用法：bash $0 素材目录 新的输出目录 [--entry 解锁短片]" >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
art="$1/art"
out="$2"
entry=""
if [[ $# == 4 ]]; then
    entry="$4"
    if [[ ! -f "$entry" ]]; then echo "找不到解锁短片。" >&2; exit 2; fi
elif [[ -f "$1/entry.mp4" && -f "$1/entry.mov" ]]; then
    echo "请只放一段解锁短片，或用 --entry 指定其中一段。" >&2
    exit 2
else
    for clip in "$1/entry.mp4" "$1/entry.mov" "$1/解锁开门预览.mp4"; do
        if [[ -f "$clip" ]]; then entry="$clip"; break; fi
    done
fi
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
# The archive keeps only one physical PNG when both images are identical.
dark="$art/finder-dark.png"
if [[ ! -f "$dark" ]]; then dark="$art/terminal.png"; fi
if [[ -f "$1/login/sky.mov" ]]; then lock+=(--lock "$1/login/sky.mov"); fi
if [[ -n "$entry" ]]; then lock+=(--entry "$entry" --unlock-only); fi
python3 -B "$pack" create "$archive" --name '原神 · 枫丹幕间' --id genshin-fontaine --version 1.7.0 --license local-only \
    --bars "$here/bars/bars.json" --items "$here/items/items.json" \
    --desktop "$skin" --apps "$here/palette.json" --finder "$art/finder.png" --finder-dark "$dark" --terminal "$art/terminal.png" \
    --fg '#E0EFFF' --bg '#061329' --cursor '#82E5FA' --chrome "$art/chrome.png" ${lock[@]+"${lock[@]}"}
python3 -B "$pack" check "$archive"
python3 -B "$pack" share "$archive" "$out/Fontaine-Colors.scenepack" --mode colors
if [[ -f "$1/login/sky.mov" ]]; then
    python3 -B "$pack" share "$archive" "$out/Fontaine-Short.scenepack"
fi
if [[ -f "$1/login/sky.mov" || -n "$entry" ]]; then
    python3 -B "$pack" share "$archive" "$out/Fontaine-Lite.scenepack" --mode lite
fi
if [[ "$(uname)" == Darwin ]]; then python3 -B "$pack" plan "$archive"; fi
