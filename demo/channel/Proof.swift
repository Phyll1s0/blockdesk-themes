import AppKit

/// Offscreen proofs use the trial's actual canvas, controls and isolated preferences.
/// No screenshots of the user's Mac, app launches or requests for permissions.
@MainActor enum TrialProof {
    struct Region:Encodable {
        let action:String
        let visible:Bool
        let bounds:[Int]
        let rect:[CGFloat]
    }
    struct Proof:Encodable {
        let file:String
        let viewport:[Int]
        let controls:[Region]
        let imageFrame:[CGFloat]?
    }
    static func render(_ view:WorldCanvas,window:NSWindow,output:URL)throws {
        guard !window.isVisible else{throw Skin.Invalid("预览必须在后台完成。")}
        var images=[Proof]()
        func capture(_ node:NSView,_ name:String,regions:[Region]=[],frame:NSRect?=nil,scale:Int=1)throws{
            try autoreleasepool {
                node.layoutSubtreeIfNeeded()
                let w=Int(node.bounds.width),h=Int(node.bounds.height)
                guard let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w*scale,pixelsHigh:h*scale,
                    bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
                    colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else{
                    throw Skin.Invalid("无法生成预览画布。")
                }
                rep.size=node.bounds.size
                node.cacheDisplay(in:node.bounds,to:rep)
                let file=name+".png"
                guard let data=rep.representation(using:.png,properties:[:]) else{
                    throw Skin.Invalid("无法导出预览图。")
                }
                try data.write(to:output.appendingPathComponent(file),options:.withoutOverwriting)
                images.append(Proof(file:file,viewport:[w,h],controls:regions,
                                    imageFrame:frame.map{[$0.minX,$0.minY,$0.width,$0.height]}))
            }
        }
        let standard=NSSize(width:1440,height:900)
        func setSize(_ size:NSSize){
            window.setContentSize(size)
            view.frame=NSRect(origin:.zero,size:size)
            view.sync()
        }
        func scene(_ name:String)throws{
            view.enter(.scene)
            let zones=SceneZone.defaultZones(view.theme.skin)
            let controls=view.journey.landmarks.enumerated().map{index,landmark -> Region in
                let region=view.liveControls[.landmark(index)].map{view.rect($0)}
                let box=region ?? .zero
                let zone=zones[index]
                return Region(action:landmark.item.rawValue,visible:region != nil && view.bounds.contains(box),
                    bounds:[box.minX,box.minY,box.width,box.height].map{Int($0.rounded())},
                    rect:[zone.x,zone.y,zone.w,zone.h])
            }
            try capture(view,name,regions:controls,frame:view.rect(view.journey.imageFrame))
        }
        setSize(standard)
        for phase in view.theme.phases {
            view.setLight(phase)
            try scene(phase.rawValue+"-scene")
        }
        view.setLight(.day)
        for surface in [WorldSurface.menu,.inventory,.wheel,.atlas] {
            view.enter(surface)
            try capture(view,"day-"+surface.rawValue)
        }
        if view.theme.recipe?.layout != nil {
            view.enter(.layout)
            try capture(view,"day-layout")
        }
        view.setLight(.night)
        view.enter(.inventory)
        try capture(view,"night-inventory")
        setSize(.init(width:1280,height:720))
        view.setLight(.day)
        try scene("wide-scene")
        setSize(.init(width:960,height:720))
        try scene("compact-scene")
        view.enter(.inventory)
        try capture(view,"compact-inventory")
        setSize(standard)
        for phase in [WorldPhase.day,.night]{
            let bars=ProofBars(frame:view.bounds)
            bars.phase=phase
            bars.theme=view.theme
            bars.apps=view.inventory.apps
            bars.placeStrip(view.inventory.firstFour)
            window.contentView?.addSubview(bars)
            try capture(bars,phase.rawValue+"-bars")
            if phase == .day,let strip=bars.subviews.first as? WorldSideStrip {
                try capture(strip,"day-rail",scale:3)
            }
            bars.removeFromSuperview()
        }
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        try encoder.encode(images).write(to:output.appendingPathComponent("views.json"),options:.withoutOverwriting)
    }
}

/// Sample bar placement only. The art and the side strip are the host renderers.
/// No system status items, menu text, usernames or installed Dock records.
private final class ProofBars:NSView {
    var theme:WorldTheme!
    var phase:WorldPhase = .day
    var apps=[LakeApp]()
    private let icons=NSCache<NSString,NSImage>()
    func placeStrip(_ favorites:[LakeApp]){
        let size=WorldSideStrip.size(apps:favorites.count,folded:false)
        let center=theme.illustrated(at:phase) ? bounds.height*0.618:bounds.midY
        let rail=WorldSideStrip(frame:.init(x:bounds.maxX-size.width-12,y:floor(center-size.height/2),
                                           width:size.width,height:size.height))
        rail.update(theme:theme,phase:phase,apps:favorites,folded:false)
        addSubview(rail)
    }
    override func draw(_ dirtyRect:NSRect) {
        let style=WorldPaint(theme:theme,phase:phase),skin=style.skin
        style.image(theme.picture(phase),bounds,cover:true)
        let inset:CGFloat=32
        HeaderArt.ornament(in:bounds,menuHeight:inset,skin:skin)
        HeaderArt.emblem(in:.init(x:bounds.maxX-54,y:bounds.maxY-25,width:18,height:18),skin:skin)
        let rail=SceneRail(skin)
        let pieces:[DockPiece]=[.home,.all]+apps.prefix(7).map{.program($0)}+[.cabinet,.fold]
        let size:CGFloat=54,count=CGFloat(pieces.count)
        let width=size*(count+0.52)
        let box=NSRect(x:bounds.midX-width/2,y:14,width:width,height:size*1.24)
        rail.bezel(box,cell:size)
        for (index,item) in pieces.enumerated(){
            let cell=NSRect(x:bounds.midX+(CGFloat(index)-count/2)*size,y:box.midY-size/2,width:size,height:size)
            var icon:NSImage?
            if case .program(let app)=item {icon=style.originalIcon(app,icons)}
            rail.bay(cell,phase:0,active:item.active,divider:item == .cabinet)
            rail.art(item,icon:icon,in:cell.insetBy(dx:3,dy:3),phase:0)
            if item.running {rail.indicator(cell,active:item.active)}
        }
    }
}
