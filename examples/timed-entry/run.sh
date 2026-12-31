#!/bin/bash
# An offscreen media and timing probe. It never installs a screensaver or theme.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
if [[ $# -eq 0 ]]; then
  # Three short, different excerpts from the original lighthouse demo.
  for offset in 0 3 6; do
    ffmpeg -nostdin -v error -ss "$offset" -i "$here/../../demo/art/lock.mp4" \
      -t 1 -an -c:v libx264 -pix_fmt yuv420p -threads 2 "$work/$offset.mp4"
  done
  set -- "$work/0.mp4" "$work/3.mp4" "$work/6.mp4"
elif [[ $# -ne 3 ]]; then
  echo '用法  bash examples/timed-entry/run.sh [白天.mp4 黄昏.mp4 夜晚.mp4]' >&2
  exit 2
fi
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  "$here/../../macos/Session/"{GateClip,UnlockGate}.swift "$here/Probe.swift" -o "$work/probe"
"$work/probe" "$@"
