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
cp -X Info.plist "$app/Contents/"
plutil -lint Info.plist
function copyEngine(){
    local dir="$1" old=../skills/blockdesk-theme
    mkdir -p "$dir/adapters" "$dir/compat/scripts" "$dir/compat/chrome"
    cp -R google "$dir/"
    cp *.py encode.swift extract.swift swatch_cli.swift "$dir/"
    cp adapters/*.{py,swift,m} "$dir/adapters/"
    cp "$old/scripts/theme.py" "$old/scripts/chrome_pack.py" "$dir/compat/scripts/"
    cp ../LICENSE "$dir/compat/LICENSE"
    cp -R "$old/chrome/"{newtab,google-site,icons,README.md} "$dir/compat/chrome/"
    find "$dir" -name .DS_Store -delete
}
copyEngine "$code"
cp ../skills/scene-pack/references/{guide,worlds,artwork}.md "$code/"
bash ../demo/sample.sh "$tmp/Tidal-Radio.scenepack" "$PWD/../demo/art/lock.mov"
cp "$tmp/Tidal-Radio.scenepack" "$tmp/Tidal-Radio.blockskin" "$res/"
mkdir -p "$res/Worlds"
bash ../examples/roscaelifer/build.sh --demo "$res/Worlds/Starport.scenepack"
chmod 644 "$res/Worlds/Starport.scenepack"
cp -X ../examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack ../examples/original-worlds/{atelier/atelier,garden/garden,orbit/orbit}-v4.scenepack "$res/Worlds/"
cp -X ../Orbit.png ../Workshop.png "$res/"
cp -X ../demo/art/desktop.png "$res/Harbor.png"
cp -X ../demo/art/finder-day.png "$res/Daylight.png"
cp -X ../demo/art/chrome.png "$res/Browser.png"
cp -R ../skills/scene-pack "$out/scene-pack"
copyEngine "$out/scene-pack/scripts"
# Keep the desktop service private to the only app the user installs.
bash ../build.sh "$tmp/desktop" & hp=$!
swift Icon.swift "$tmp/Scene.iconset"
iconutil -c icns "$tmp/Scene.iconset" -o "$res/Scene.icns"
target="$(uname -m)-apple-macosx14.0"
cp Scene.swift "$tmp/main.swift"
swiftc -target "$target" -swift-version 5 "$tmp/main.swift" ShareMedia.swift CreatorUI.swift Landing.swift ThemeLibrary.swift AppStudio.swift extract.swift Tuning.swift Studio*.swift adapters/MarkArt.swift Movie.swift Automation.swift LockGallery.swift GateEditor.swift ../World*.swift ../{AppCatalog,DesktopMotion,DesktopLogin,UnlockGate,GateClip,SceneDesign,Skin,DockDrawing,OrbitRail,TapeRail,HeaderArt}.swift Chrome*.swift -o "$bin/Scene" & sp=$!
swiftc -target "$target" -O -swift-version 5 adapters/finder.swift -o "$code/adapters/finder-host" & fp=$!
swiftc -target "$target" -O -swift-version 5 adapters/terminal.swift -o "$code/adapters/terminal-helper" & tp=$!
swiftc -target "$target" -O -swift-version 5 -suppress-warnings encode.swift -o "$code/encode" & ep=$!
cat adapters/MarkArt.swift adapters/marks.swift > "$tmp/marks.swift"
swiftc -target "$target" -O -swift-version 5 "$tmp/marks.swift" -o "$code/adapters/marks-helper" & mp=$!
swiftc -target "$target" -O -swift-version 5 adapters/video.swift -o "$code/adapters/video-helper" & vp=$!
swiftc -target "$target" -O -swift-version 5 adapters/lockcheck.swift -o "$code/adapters/lock-helper" & lp=$!
swiftc -target "$target" -O -swift-version 5 extract.swift swatch_cli.swift -o "$code/extract" & cpick=$!
wait "$mp";wait "$vp";wait "$cpick";wait "$sp";wait "$fp";wait "$tp";wait "$lp";wait "$ep";wait "$hp"
mkdir -p "$app/Contents/Helpers"
mv "$tmp/desktop/湖畔工坊.app" "$app/Contents/Helpers/SceneDesktop.app"
desktop="$app/Contents/Helpers/SceneDesktop.app"
cp "$res/Scene.icns" "$desktop/Contents/Resources/Chest.icns"
codesign -fs - --timestamp=none "$desktop"
for h in "$code/extract" "$code/encode" "$code"/adapters/{finder-host,terminal-helper,lock-helper,video-helper,marks-helper};do codesign -fs - --timestamp=none "$h";done
codesign -fs - --timestamp=none "$app"
codesign --verify --strict --deep "$app"
cd "$out"
ditto -c -k --norsrc --keepParent scene-pack scene-pack.zip
echo "$app"
