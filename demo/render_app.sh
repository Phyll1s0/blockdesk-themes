#!/bin/bash
# Render the bundled demo or an explicit local scene. No current desktop or history.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:-/Applications/景匣.app}"
out="${2-docs/home.png}"
controls="${3:-}"
hotspots="${4:-}"
colors="${5:-}"
scene="${6:-}"
export_file="${7:-}"
if [[ -n "$export_file" && -z "$scene" ]]; then echo "请提供桌面素材。" >&2;exit 2;fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
contents="$tmp/Demo.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp "$app/Contents/Resources/"{Scene.icns,Harbor.png,Daylight.png,Browser.png,Tidal-Radio.blockskin} "$contents/Resources"
if [[ -n "$export_file" ]];then cp -R "$app/Contents/Resources/Engine" "$contents/Resources/";fi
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
    let args=CommandLine.arguments
    if !args[1].isEmpty {
        try! render(Landing(m:m).frame(width:920,height:600),CGSize(width:920,height:600),args[1])
    }
    guard let sample=DesktopArt.sample else{fatalError("Missing demo resources")}
    let art=args[5].isEmpty ? sample:try! DesktopArt(file:URL(fileURLWithPath:args[5]))
    var design=SceneDesign(skin:art.skin)
    if args[5].isEmpty{
        design.appearance.tuning = .init(look:.night,style:.stars,density:1.5,speed:0.65)
    }else{
        design.appearance.tuning = .init(look:.auto,style:.bubbles,density:1.35,speed:0.85)
        if !args[6].isEmpty {
            do{try SceneExport.create(design,art:art,url:URL(fileURLWithPath:args[6]))}
            catch{fputs((error.localizedDescription+"\n").cString(using:.utf8)!,stderr);exit(1)}
        }
    }
    let snapshot=SceneRevision(id:art.id,revision:"default",design:design)
    for (i,page) in StudioTab.allCases.prefix(3).enumerated() {
        if !CommandLine.arguments[i+2].isEmpty {
            try! render(DesktopInspector(art:art,initial:snapshot,page:page),CGSize(width:876,height:562),CommandLine.arguments[i+2])
        }
    }
}
SWIFT
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "$tmp/main.swift" pack/{CreatorUI,ShareMedia,Landing,AppStudio,extract,ThemeLibrary,Tuning,Movie,Automation,LockGallery,GateEditor}.swift pack/Studio*.swift pack/adapters/MarkArt.swift World*.swift {AppCatalog,DesktopMotion,DesktopLogin,UnlockGate,GateClip,SceneDesign,Skin,DockDrawing,OrbitRail,TapeRail,HeaderArt}.swift pack/Chrome*.swift -o "$contents/MacOS/Scene"
CFFIXED_USER_HOME="$tmp" HOME="$tmp" "$contents/MacOS/Scene" "$out" "$controls" "$hotspots" "$colors" "$scene" "$export_file"
