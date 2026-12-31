#!/bin/bash
# Offline export. Never inspect an installed personal theme, change preferences,
# invoke a launcher, or take a screen recording. Requires macOS 14+, cwebp and ffmpeg.
set -euo pipefail
umask 022
root="$(cd "$(dirname "$0")/../.." && pwd -P)"
cd "$root"
if [[ $# != 1 || -e "$1" || -L "$1" ]];then
    echo "请指定一个尚未创建的输出目录" >&2
    exit 2
fi
for tool in cwebp ffmpeg ffprobe swiftc; do command -v "$tool" >/dev/null;done
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
mkdir -p "$work/home/Library/Preferences" "$work/native" "$work/screens"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home"
target="$(uname -m)-apple-macosx14.0"
swiftc -j 5 -swift-version 5 -target "$target" World*.swift AppCatalog.swift Skin.swift \
    SceneDesign.swift DesktopMotion.swift DockDrawing.swift OrbitRail.swift TapeRail.swift \
    HeaderArt.swift demo/channel/Capture.swift -o "$work/capture"
bash examples/roscaelifer/build.sh --demo "$work/Starport.scenepack"
function render_theme() {
    local name="$1" pack="$2"
    mkdir -p "$work/$name/profile" "$work/native/$name"
    /usr/bin/python3 -IB pack/pack.py world "$pack" "$work/$name/profile" >"$work/$name/info.json"
    "$work/capture" "$work/$name" "$work/native/$name"
}
render_theme station "$work/Starport.scenepack"
render_theme forest examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack
/usr/bin/python3 -IB demo/channel/frames.py "$work/native" "$work/screens"
bash demo/channel/trailer.sh "$work/native" "$work/screens/preview.mp4"
mv "$work/screens" "$1"
echo "已生成 $1"
