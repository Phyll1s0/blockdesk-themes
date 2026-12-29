#!/bin/bash
# Render only the bundled demo state. No active theme, history or real app window.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:-/Applications/景匣.app}"
out="${2:-docs/home.png}"
controls="${3:-}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
contents="$tmp/Demo.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp "$app/Contents/Resources/"{Scene.icns,Harbor.png,Daylight.png,Browser.png} "$contents/Resources"
cp pack/Info.plist "$contents/Info.plist"
sed '/^MainActor.assumeIsolated {/,$d' pack/Scene.swift > "$tmp/main.swift"
cat >> "$tmp/main.swift" <<'SWIFT'
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    app.applicationIconImage = NSImage(named:"Scene")
    let m = Model()
    func render<V: View>(_ view:V,_ size:CGSize,_ path:String) throws {
        let host = NSHostingView(rootView:view.environment(\.colorScheme,.dark).tint(accent))
        host.appearance = NSAppearance(named:.darkAqua)
        host.frame = NSRect(origin:.zero,size:size)
        host.layoutSubtreeIfNeeded()
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width)*2,pixelsHigh:Int(size.height)*2,
                                 bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
                                 colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        rep.size=size
        host.cacheDisplay(in:host.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    try! render(Landing(m:m).frame(width:920,height:600),CGSize(width:920,height:600),CommandLine.arguments[1])
    if !CommandLine.arguments[2].isEmpty {
        let status=DesktopStatus(running:true,enabled:true,state:"播放中",
                                 tuning:.init(look:.night,style:.stars,density:1.5,speed:0.65))
        try! render(DesktopInspector(art:.sample,status:status),CGSize(width:744,height:439),CommandLine.arguments[2])
    }
}
SWIFT
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "$tmp/main.swift" pack/Landing.swift pack/Tuning.swift DesktopMotion.swift pack/Chrome*.swift -o "$contents/MacOS/Scene"
HOME="$tmp" "$contents/MacOS/Scene" "$out" "$controls"
