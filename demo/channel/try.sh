#!/bin/bash
# Bundle checked, static Mac views. The resulting window never installs a pack.
set -euo pipefail
umask 077
if [[ $# -lt 1 || "$1" != *.app || -e "$1" || -L "$1" ]];then
  echo "用法  bash demo/channel/try.sh ./景匣试用.app [主题.scenepack ...]" >&2
  exit 2
fi
out="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
shift
source_dir="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$source_dir/../.." && pwd -P)"
engine="$root/pack"
mac="$root/macos"
icon="$engine/Icon.swift"
if [[ -f "$source_dir/World/WorldCanvas.swift" ]];then
    engine="$(cd "$source_dir/.." && pwd -P)"
    mac="$source_dir"
    icon="$source_dir/Icon.swift"
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
app="$work/景匣试用.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$bin" "$res/Themes" "$work/Trial.iconset" "$work/home/Library/Preferences"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home"
if [[ $# -eq 0 ]];then
    if [[ "$mac" == "$source_dir" ]];then echo "请提供主题包" >&2; exit 2; fi
    bash "$root/examples/roscaelifer/build.sh" --demo "$work/Starport.scenepack"
    set -- "$root/examples/lantern-valley/Lantern-Valley.scenepack" "$work/Starport.scenepack" "$root/examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack"
fi
n=0
for input in "$@";do
    n=$((n+1))
    folder="$res/Themes/$(printf %04d "$n")"
    mkdir -p "$folder/profile"
    /usr/bin/python3 -IB "$engine/pack.py" world "$input" "$folder/profile" > "$folder/info.json"
done
cd "$work"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>景匣试用</string>
<key>CFBundleDisplayName</key><string>景匣试用</string>
<key>CFBundleExecutable</key><string>Trial</string>
<key>CFBundleIconFile</key><string>Trial.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIdentifier</key><string>studio.scenepack.workbenchtrial</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swift "$icon" "$work/Trial.iconset"
iconutil -c icns "$work/Trial.iconset" -o "$res/Trial.icns"
swiftc -j 5 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "$mac"/{World,Scene}/*.swift "$source_dir"/{Applications,Trial,Proof}.swift -o "$bin/Trial"
codesign -fs - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
"$bin/Trial" --check
mv -n "$app" "$out"
test ! -e "$app"
echo "已生成 $out"
