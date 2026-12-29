#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-.build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
app="$out/景匣.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
code="$res/Engine"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
if [[ -e "$app" || -e "$out/scene-pack" ]];then echo '请指定新的构建目录';exit 1;fi
mkdir -p "$bin" "$res" "$tmp/Scene.iconset"
cp Info.plist "$app/Contents/"
plutil -lint Info.plist
function copyEngine(){
    local dir="$1" old=../skills/blockdesk-theme
    mkdir -p "$dir/adapters" "$dir/compat/scripts" "$dir/compat/chrome"
    cp *.py encode.swift "$dir/"
    cp adapters/*.{py,swift} "$dir/adapters/"
    cp "$old/scripts/theme.py" "$old/scripts/chrome_pack.py" "$dir/compat/scripts/"
    cp ../LICENSE "$dir/compat/LICENSE"
    cp -R "$old/chrome/"{newtab,google-site,README.md} "$dir/compat/chrome/"
    find "$dir" -name .DS_Store -delete
}
copyEngine "$code"
cp -R ../skills/scene-pack "$out/scene-pack"
copyEngine "$out/scene-pack/scripts"
swift Icon.swift "$tmp/Scene.iconset"
iconutil -c icns "$tmp/Scene.iconset" -o "$res/Scene.icns"
target="$(uname -m)-apple-macosx14.0"
swiftc -target "$target" -swift-version 5 Scene.swift -o "$bin/Scene" & sp=$!
swiftc -target "$target" -O -swift-version 5 adapters/finder.swift -o "$code/adapters/finder-host" & fp=$!
swiftc -target "$target" -O -swift-version 5 adapters/terminal.swift -o "$code/adapters/terminal-helper" & tp=$!
swiftc -target "$target" -O -swift-version 5 adapters/lockcheck.swift -o "$code/adapters/lock-helper" & lp=$!
wait "$sp";wait "$fp";wait "$tp";wait "$lp"
for h in "$code"/adapters/{finder-host,terminal-helper,lock-helper};do codesign -fs - --timestamp=none "$h";done
codesign -fs - --timestamp=none "$app"
codesign --verify --strict --deep "$app"
cd "$out"
ditto -c -k --norsrc --keepParent scene-pack scene-pack.zip
echo "$app"
