#!/bin/bash
# Load a real saved clip into the editor in a private test home. No login,
# screen locks, prompts, wallpaper writes or live user preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
export CFFIXED_USER_HOME="$tmp/home" HOME="$tmp/home"
mkdir -p "$HOME/Library/Preferences"
cat > "$tmp/main.swift" <<'SWIFT'
import Cocoa
import SwiftUI
import AVFoundation
typealias ViewState<Value> = SwiftUI.State<Value>
let ink=Color(red:0.053,green:0.072,blue:0.103)
let accent=Color(red:0.38,green:0.91,blue:0.78)
struct Failure:Error{init(_ reason:String){}}
func run(_ args:[String])throws->Data{fatalError("no engine call allowed")}

@MainActor func findMovie(_ view:NSView)->AVPlayer? {
    if let layer=view.layer as? AVPlayerLayer{return layer.player}
    return view.subviews.lazy.compactMap{findMovie($0)}.first
}
MainActor.assumeIsolated {
    let app=NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let home=ProcessInfo.processInfo.environment["HOME"]!
    let root=URL(fileURLWithPath:home).appendingPathComponent("UnlockClips")
    let store=GateClipStore(root:root)
    let key=UUID().uuidString
    let data=try! Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
    let dir=root.appendingPathComponent(key)
    try! FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    let movie=dir.appendingPathComponent(GateClipStore.digest(data)+".mov")
    try! data.write(to:movie)
    let clip=LockGallery.Clip(id:key,name:"潮汐电台",thumbnail:"")
    let view=GateEditor(wallpaper:clip,existing:movie,changed:{fatalError("unexpected save")},store:store)
    let host=NSHostingView(rootView:view)
    let win=NSWindow(contentRect:NSMakeRect(0,0,586,566),styleMask:.borderless,backing:.buffered,defer:false)
    win.isReleasedWhenClosed=false
    win.contentView=host
    host.layoutSubtreeIfNeeded()
    let end=Date().addingTimeInterval(8)
    while Date()<end{
        if findMovie(host)?.status == .readyToPlay{break}
        RunLoop.main.run(until:Date().addingTimeInterval(0.04))
    }
    guard let player=findMovie(host),player.status == .readyToPlay,
        player.isMuted,!player.allowsExternalPlayback,player.rate==0,
        host.fittingSize.height < 680,host.fittingSize.width < 660 else{
        fatalError("silent trim preview did not initialize")
    }
    let unchanged=try! Data(contentsOf:movie)
    precondition(unchanged==data)
    print("PASS · saved video loads silently in editor, ready to scrub, no autoplay or writes",host.fittingSize)
    win.contentView=nil
    win.close()
}
SWIFT
swiftc -j 4 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "$tmp/main.swift" \
  macos/Session/{GateClip,UnlockGate}.swift pack/{Movie,LockGallery,GateEditor}.swift -o "$tmp/test"
"$tmp/test" "${1:-demo/art/lock.mov}"
