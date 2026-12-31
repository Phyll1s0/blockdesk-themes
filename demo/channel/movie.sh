#!/bin/bash
# Offline vector render. No window, user profile, browser or network required.
set -euo pipefail
umask 077
if [[ $# -lt 1 || $# -gt 2 || "$1" != *.mov || -e "$1" || -L "$1" ]]; then
    echo "用法：bash demo/channel/movie.sh 新文件.mov [starport|transit]" >&2
    exit 2
fi
kind="${2:-starport}"
[[ "$kind" == starport || "$kind" == transit ]] || exit 2
command -v ffmpeg >/dev/null || { echo "需要 ffmpeg 和 libx264" >&2; exit 2; }
here="$(cd "$(dirname "$0")" && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$here/Station.swift" "$work/main.swift"
swiftc -swift-version 5 -O -DCHANNEL_MOTION "$work/main.swift" "$here/Departure.swift" -o "$work/motion"
# An uncompressed 450-frame export would require over 6 GB. Pipe the frames
# through one high-quality silent intermediate, then use the app's own encoder.
"$work/motion" 2560 "$kind" -1 | ffmpeg -nostdin -loglevel error \
    -f rawvideo -pixel_format bgra -video_size 2560x1440 -framerate 30 -i pipe:0 \
    -an -c:v libx264 -preset veryfast -crf 9 -threads 4 -g 60 \
    -vf 'scale=out_color_matrix=bt709,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    "$work/express.mp4"
swift -suppress-warnings "$here/../../pack/encode.swift" "$work/express.mp4" "$work/layers.mov"
swift -suppress-warnings "$here/../../pack/adapters/lockcheck.swift" "$work/layers.mov"
cp -n "$work/layers.mov" "$1"
cmp "$work/layers.mov" "$1"
echo "已生成 $1"
