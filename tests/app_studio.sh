#!/bin/bash
# Render the real SwiftUI views in a private home and exercise the installed
# protocol against a disposable copy of a build. No live apply or login changes.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the built 景匣.app path}"
scratch="$(mktemp -d)"
domain="studio.test.scenepack.$(/usr/bin/uuidgen)"
function cleanStudioTest(){
    /usr/bin/defaults delete "$domain" 2>/dev/null || true
    /usr/bin/defaults delete "$domain.desktop" 2>/dev/null || true
    rm -rf "$scratch"
}
trap cleanStudioTest EXIT
scratch="$(cd "$scratch" && pwd -P)"
out="${2:-$scratch/render}"
mkdir "$out" "$scratch/home"
mkdir -p "$scratch/home/Library/Preferences"
copy="$scratch/景匣.app"
ditto "$app" "$copy"
# HOME isolates files, but not necessarily UserDefaults via cfprefsd. Sign
# both disposable applications with their own unique domain and pin the
# copied engine to those IDs so it cannot fall back to /Applications.
helper="$copy/Contents/Helpers/SceneDesktop.app"
plutil -replace CFBundleIdentifier -string "$domain" "$copy/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$domain.desktop" "$helper/Contents/Info.plist"
codesign --force --sign - --timestamp=none --identifier "$domain.desktop" "$helper"
adapter="$copy/Contents/Resources/Engine/adapters/desktop.py"
/usr/bin/python3 -IB - "$adapter" "$domain" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
data=p.read_text()
for old,new in (('studio.scenepack.importer',sys.argv[2]),('studio.blockdesk.workshop',sys.argv[2]+'.desktop')):
    assert old in data
    data=data.replace(old,new)
assert "ENGINE=find_engine(__file__,Path('/Applications'))" in data
p.write_text(data.replace("ENGINE=find_engine(__file__,Path('/Applications'))",
                          "ENGINE=find_engine(__file__,Path(__file__).resolve().parent/'no-applications')"))
PY
sed '/^MainActor.assumeIsolated {/,$d' pack/Scene.swift >"$scratch/main.swift"
cat tests/app_studio.swift >>"$scratch/main.swift"
swiftc -j 5 -target "$(uname -m)-apple-macosx14.0" -swift-version 5 "$scratch/main.swift" \
    pack/{ShareMedia,CreatorUI,Landing,AppStudio,extract,ThemeLibrary,Tuning,Movie,Automation,LockGallery,GateEditor}.swift \
    pack/Studio*.swift pack/adapters/MarkArt.swift World*.swift {AppCatalog,DesktopMotion,DesktopLogin,UnlockGate,GateClip,SceneDesign,Skin,DockDrawing,OrbitRail,TapeRail,HeaderArt}.swift \
    pack/Chrome*.swift -o "$copy/Contents/MacOS/Scene"
codesign --force --sign - --timestamp=none --identifier "$domain" "$copy"
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home" SCENEPACK_STUDIO_DOMAIN="$domain"
"$copy/Contents/MacOS/Scene" "$out" "$scratch/home"
/usr/bin/defaults export "$domain.desktop" - | plutil -p - | grep -q 'SceneDesignV1'
echo 'PASS · desktop settings were written to a disposable test domain'
helper="$copy/Contents/Helpers/SceneDesktop.app/Contents"
# Only versions which declare the new command dispatcher may be probed.
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$helper/Info.plist")" =~ ^0\.(17|18|19)\.[0-9]+$ ]]; then
    for flag in --future-query --verify --icons; do
        if "$helper/MacOS/Workshop" "$flag" >"$scratch/stdout" 2>"$scratch/stderr"; then
            echo "Unexpected success for $flag" >&2;exit 1
        else
            test "$?" = 2 && test -s "$scratch/stderr" || exit 1
        fi
    done
    echo 'PASS · unknown and incomplete commands never fall through to desktop startup'
fi
