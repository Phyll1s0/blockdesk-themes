#!/bin/bash
# Silent 25-second walkthrough. The entry overlay comes from the shipping Metal
# renderer. Only Starport and Blockwild fixtures are used as desktop backgrounds.
set -euo pipefail
if [[ $# != 2 || ! -d "$1" || -e "$2" || -L "$2" || "$2" != *.mp4 ]]; then
    echo "用法：bash demo/channel/trailer.sh 原生画面目录 新文件.mp4" >&2
    exit 2
fi
dir="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$dir/../.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
frames="$(cd "$1" && pwd -P)"
cp "$dir/Station.swift" "$scratch/main.swift"
swiftc -swift-version 5 -O -DCHANNEL_MOTION "$scratch/main.swift" "$dir/Departure.swift" -o "$scratch/motion"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library "$root/macos/Session/UnlockGate.swift" \
    "$root/macos/Session/GateClip.swift" "$root/demo/GateMovie.swift" -o "$scratch/tuner"

function still() {
    ffmpeg -v error -nostdin -framerate 30 -i "$frames/$1.png" -an -vf \
        "scale=1280:720:flags=lanczos,format=bgra,loop=loop=$(( $2 - 1 )):size=1:start=0,settb=1/30,setpts=N" \
        -fps_mode passthrough -f rawvideo -pix_fmt bgra pipe:1
}
function walkthrough() {
    "$scratch/motion" 1280 starport -1 | ffmpeg -v error -nostdin \
        -f rawvideo -pix_fmt bgra -s 1280x720 -framerate 30 -i pipe:0 \
        -vf "select='between(n,68,232)',settb=1/30,setpts=N" -fps_mode passthrough -f rawvideo -pix_fmt bgra pipe:1
    "$scratch/tuner" --tuner | ffmpeg -v error -nostdin -framerate 60 -loop 1 \
        -i "$frames/station/dusk-scene.png" -f rawvideo -pix_fmt bgra -s 1280x720 -framerate 60 -i pipe:0 \
        -filter_complex '[0:v]scale=1280:720:flags=lanczos,format=bgra[base];[base][1:v]overlay=alpha=premultiplied:format=rgb:shortest=1,fps=30,format=bgra[clip]' \
        -map '[clip]' -an -f rawvideo -pix_fmt bgra pipe:1
    still station/dusk-scene 55
    still station/dusk-menu 60
    still station/dusk-inventory 60
    still station/dusk-wheel 45
    still station/dusk-atlas 45
    still forest/day-scene 45
    still forest/day-menu 45
    still forest/day-inventory 45
    still forest/night-wheel 45
    still forest/night-scene 45
    still station/night-scene 60
}
walkthrough | ffmpeg -v error -nostdin -f rawvideo -pixel_format bgra -video_size 1280x720 -framerate 30 -i pipe:0 \
    -an -c:v libx264 -preset fast -crf 15 -g 45 -threads 4 -vf "scale=out_color_matrix=bt709,format=yuv420p" \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -movflags +faststart "$scratch/show.mp4"
count="$(ffprobe -v error -show_entries stream=nb_frames -of csv=p=0 "$scratch/show.mp4")"
[[ "$count" == 750 ]] || { echo "预期 750 帧，实际 $count" >&2;exit 1; }
cp -n "$scratch/show.mp4" "$2"
cmp "$scratch/show.mp4" "$2"
