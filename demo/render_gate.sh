#!/bin/bash
# bash demo/render_gate.sh OUTPUT.mp4 [--selected | --tuner]
# Only --selected reads the local user's currently selected ScenePack poster.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$1"
poster="$root/demo/art/day.png"
if [[ "$#" == 2 && ( "$2" == --selected || "$2" == --tuner ) ]];then poster="$2"
elif [[ "$#" != 1 ]];then exit 2;fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library "$root/macos/Session/UnlockGate.swift" "$root/macos/Session/GateClip.swift" "$root/demo/GateMovie.swift" -o "$tmp/frames"
"$tmp/frames" "$poster" | ffmpeg -loglevel error -nostdin -n \
  -framerate 60 -loop 1 -i "$root/demo/art/desktop.png" \
  -f rawvideo -pix_fmt bgra -s 1280x720 -framerate 60 -i pipe:0 \
  -filter_complex '[0:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=bgra[base];[base][1:v]overlay=alpha=premultiplied:format=rgb:shortest=1,tpad=start_mode=clone:start_duration=0.7:stop_mode=clone:stop_duration=0.8,format=yuv420p[clip]' \
  -map '[clip]' -an -c:v libx264 -crf 15 -preset fast -movflags +faststart "$out"
