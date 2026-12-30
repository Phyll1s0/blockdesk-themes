#!/bin/bash
# Render the real SwiftUI views in a private home and exercise the installed
# protocol against a disposable copy of a build. No live apply or login changes.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the built 景匣.app path}"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
scratch="$(cd "$scratch" && pwd -P)"
out="${2:-$scratch/render}"
mkdir "$out" "$scratch/home"
mkdir -p "$scratch/home/Library/Preferences"
copy="$scratch/景匣.app"
ditto "$app" "$copy"
sed '/^MainActor.assumeIsolated {/,$d' pack/Scene.swift >"$scratch/main.swift"
cat tests/app_studio.swift >>"$scratch/main.swift"
swiftc -j 5 -target "$(uname -m)-apple-macosx14.0" -swift-version 5 "$scratch/main.swift" \
    pack/{Landing,AppStudio,extract,ThemeLibrary,Tuning,Movie,Automation,LockGallery,GateEditor}.swift \
    pack/Studio*.swift {DesktopMotion,DesktopLogin,UnlockGate,GateClip,SceneDesign,Skin,DockDrawing,OrbitRail,TapeRail,HeaderArt}.swift \
    pack/Chrome*.swift -o "$copy/Contents/MacOS/Scene"
codesign --force --sign - --timestamp=none "$copy"
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home"
"$copy/Contents/MacOS/Scene" "$out" "$scratch/home"
helper="$copy/Contents/Helpers/SceneDesktop.app/Contents"
# Only versions which declare the new command dispatcher may be probed.
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$helper/Info.plist")" = 0.16.0 ]]; then
    for flag in --future-query --verify --icons; do
        if "$helper/MacOS/Workshop" "$flag" >"$scratch/stdout" 2>"$scratch/stderr"; then
            echo "Unexpected success for $flag" >&2;exit 1
        else
            test "$?" = 2 && test -s "$scratch/stderr" || exit 1
        fi
    done
    echo 'PASS · unknown and incomplete commands never fall through to desktop startup'
fi
