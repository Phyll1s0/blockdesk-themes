#!/bin/bash
# Exercise SwiftUI presentation with the same silent public demo used for imports.
set -euo pipefail
cd "$(dirname "$0")/.."
movie="${1:?pass the local demo aerial.mov}"
test -f "$movie"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import AppKit
import AVFoundation
import SwiftUI
typealias ViewState<Value> = SwiftUI.State<Value>
let accent=Color.green,ink=Color.black
struct Failure:Error{init(_ message:String){}}
func run(_ args:[String]) throws -> Data{
    precondition(args==["saver-preview","demo"] || args==["wallpaper","preview","demo"])
    return try JSONEncoder().encode(["movie":CommandLine.arguments[1]])
}
@MainActor func findPlayer(_ view:NSView)->AVPlayer?{
    if let layer=view.layer as? AVPlayerLayer{return layer.player}
    return view.subviews.lazy.compactMap{findPlayer($0)}.first
}
MainActor.assumeIsolated {
    let app=NSApplication.shared
    app.setActivationPolicy(.prohibited)
    for gallery in [false,true] {
        let host=NSHostingView(rootView:MoviePreview(name:"潮汐电台",key:"demo",aerial:gallery))
        let win=NSWindow(contentRect:NSMakeRect(0,0,760,510),styleMask:.borderless,backing:.buffered,defer:false)
        win.isReleasedWhenClosed=false
        win.contentView=host
        host.layoutSubtreeIfNeeded()
        let end=Date().addingTimeInterval(7)
        // currentTime() may be invalid (NaN) while the first item loads.
        // A negative "< 0.35" check would leave the loop immediately.
        while Date()<end{
            if let t=findPlayer(host)?.currentTime().seconds,t.isFinite,t>=0.35{break}
            RunLoop.current.run(until:Date().addingTimeInterval(0.05))
        }
        guard let player=findPlayer(host),player.isMuted,!player.allowsExternalPlayback,
              player.currentTime().seconds.isFinite,player.currentTime().seconds>=0.35 else {
            let p=findPlayer(host)
            print("FAIL playback, player status",p?.status.rawValue as Any,
                  "time",p?.currentTime().seconds as Any,"item status",p?.currentItem?.status.rawValue as Any)
            exit(1)
        }
        win.contentView=nil
        win.close()
        RunLoop.current.run(until:Date().addingTimeInterval(0.3))
        guard player.rate==0 else{print("FAIL stop");exit(1)}
    }
    print("PASS · screen saver and lock gallery previews play muted and stop when closed")
}
SWIFT
swiftc -swift-version 5 "$tmp/main.swift" pack/Movie.swift -o "$tmp/player"
"$tmp/player" "$movie"
