#!/bin/bash
set -euo pipefail
name="天空岛"
title=0
if [[ "${1:-}" == --title ]]; then
    shift
    title=1
    name="原神 · 点击进入"
    if [[ $# -ne 2 || ! "${2:-}" =~ \.[Pp][Nn][Gg]$|\.[Jj][Pp][Ee]?[Gg]$ ]]; then
        echo "用法：bash $0 --title 新的输出目录 图片.png|图片.jpg" >&2
        exit 2
    fi
fi
if [[ $# -lt 2 || $# -gt 4 ]]; then
    echo "用法：bash $0 新的输出目录 图片.png|白天.mp4 [黄昏.mp4] [夜晚.mp4]" >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd -P)"
out="$1"
shift
umask 077
mkdir -p "$(dirname "$out")"
if [[ -e "$out" || -L "$out" ]]; then
    echo "请选择新的输出目录。" >&2
    exit 2
fi
# File providers can add Finder metadata that prevents strict signing.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
bundle="$tmp/result/$name.saver"
resources="$bundle/Contents/Resources"
mkdir -p "$resources" "$bundle/Contents/MacOS"
info="$bundle/Contents/Info.plist"
cp -X "$here/Info.plist" "$info"
opts=(-fobjc-arc -mmacosx-version-min=14.0 -Wall -O2 -framework ScreenSaver -framework AVFoundation
      -framework AppKit -framework Foundation -framework QuartzCore -framework CoreMedia)
if (( title )); then
    plutil -replace CFBundleName -string "$name" "$info"
    plutil -replace CFBundleIdentifier -string studio.scenepack.fontaine.title "$info"
    plutil -replace NSPrincipalClass -string SPFontaineTitleView "$info"
    opts+=(-DSPFontaineSkyView=SPFontaineTitleView -DSP_TITLE_IMAGE)
fi
plutil -lint "$info"
xcrun swiftc -swift-version 5 -parse-as-library "$here/Prepare.swift" -o "$tmp/prepare"
"$tmp/prepare" "$resources" "$@"
xcrun clang "${opts[@]}" -bundle "$here/Sky.m" -o "$bundle/Contents/MacOS/Sky"
codesign -s - --timestamp=none "$bundle"
codesign --verify --strict --deep "$bundle"
xcrun clang "${opts[@]}" "$here/Smoke.m" -o "$tmp/smoke"
"$tmp/smoke" "$bundle"
ditto -c -k --keepParent --norsrc "$bundle" "$tmp/result/$name.saver.zip"
mv "$tmp/result" "$out"
echo "$out/$name.saver"
