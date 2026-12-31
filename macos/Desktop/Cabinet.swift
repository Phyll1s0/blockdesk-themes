import AppKit

// One set of real destinations for Finder menus and the optional browser.
// Previews can supply a sample desktop without touching any user directory.
enum FinderPlaces {
    static let desktop=FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
    static let downloads=FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0]
    static let applications=URL(fileURLWithPath:"/Applications",isDirectory:true)
    static func locations(desktopURL:URL=desktop)->[(String,String,URL)] {
        [("桌面","desktopcomputer",desktopURL),
         ("下载","arrow.down.to.line",downloads),
         ("文稿","doc.text.fill",FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]),
         ("应用程序","square.grid.2x2.fill",applications),
         ("个人目录","house.fill",FileManager.default.homeDirectoryForCurrentUser)]
    }
}

// The cabinet never mutates the user's directories. It lists the real file system,
// asks NSWorkspace to open documents, and leaves file operations to Finder.
private typealias CRect = NSRect
private typealias CColor = NSColor
private func ink(_ rgb: Int, _ alpha: CGFloat = 1) -> CColor {
    CColor(srgbRed: CGFloat(rgb >> 16 & 255)/255, green: CGFloat(rgb >> 8 & 255)/255,
           blue: CGFloat(rgb & 255)/255, alpha: alpha)
}
private func cr(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat) -> CRect {
    CRect(x:x,y:y,width:w,height:h)
}
private func clipBox(_ r: CRect, _ bevel: CGFloat = 0) -> NSBezierPath {
    let b = max(0,min(bevel,r.width*0.5,r.height*0.5))
    let l = r.minX, t = r.minY, x = r.maxX, y = r.maxY
    return polygon([(l+b,t),(x-b,t),(x,t+b),(x,y-b),(x-b,y),(l+b,y),(l,y-b),(l,t+b)])
}
private func polygon(_ vertices: [(CGFloat,CGFloat)], close: Bool = true) -> NSBezierPath {
    let p = NSBezierPath()
    for (i,pt) in vertices.enumerated() {
        let point = NSPoint(x:pt.0, y:pt.1)
        if i==0 { p.move(to:point) } else { p.line(to:point) }
    }
    if close { p.close() }
    return p
}
private func shade(_ path: NSBezierPath,_ colors: [Int],_ angle: CGFloat = 90) {
    NSGradient(colors: colors.map { ink($0) })?.draw(in:path,angle:angle)
}
private func fillIn(_ path:NSBezierPath,_ col:CColor){ col.setFill(); path.fill() }
private func rim(_ path:NSBezierPath,_ col:CColor,_ w:CGFloat = 1) {
    col.setStroke(); path.lineWidth = w; path.stroke()
}
private func stroke(_ points:[(CGFloat,CGFloat)],_ col:CColor,_ w:CGFloat = 1) {
    rim(polygon(points,close:false),col,w)
}
private func withGState(_ f:()->Void) {
    NSGraphicsContext.saveGraphicsState(); f(); NSGraphicsContext.restoreGraphicsState()
}
private func iconArt(_ key:String,_ r:CRect,_ phase:CGFloat=0) {
    withGState {
        let m = NSAffineTransform()
        m.translateX(by:r.minX,yBy:r.maxY)
        m.scaleX(by:1,yBy:-1)
        m.concat()
        drawArtifact(key,in:cr(0,0,r.width,r.height),phase:phase,time:Date())
    }
}

/// Finder uses the Dock's folder artwork for the video shop. Its AppKit
/// destination is unflipped, unlike the optional browser's grid.
func drawFinderFolder(name:String, in rect:NSRect) {
    guard !rect.isEmpty, let cg=NSGraphicsContext.current?.cgContext else {return}
    if Skin.current.tape {
        TapeRail().finderFolder(name:name,in:rect)
        return
    }
    withGState {
        cg.clip(to:rect)
        let scale=min(rect.width,rect.height)/84
        cg.translateBy(x:rect.midX,y:rect.midY)
        cg.scaleBy(x:scale,y:-scale)
        // SF Symbols use the AppKit flipped flag in addition to the CTM.
        NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
        cabinetFolder(name,in:cr(-42,-42,84,84),phase:0)
    }
}

private func cabinetFolder(_ name:String,in box:CRect,phase v:CGFloat) {
    let aliases=["Downloads":"下载","Desktop":"桌面","Documents":"文稿",
                 "Applications":"应用程序","Music":"音乐","Pictures":"图片","Movies":"影像"]
    let kind=aliases[name] ?? name
    if Skin.current.tape { TapePrint.cassette(box,name:kind,phase:v); return }
    if Skin.current.modern { OrbitArt.folder(box,name:kind,phase:v); return }
    iconArt("folder",box,v)
    let marks:[String:(String,Int)] = [
        "项目":("chevron.left.forwardslash.chevron.right",0x1d6b66),
        "影像":("camera.fill",0x8f472e),"笔记":("book.closed.fill",0x395e7f),
        "声音":("music.note",0x674963),
        "下载":("arrow.down.to.line",0x20675f),"桌面":("desktopcomputer",0x455977),
        "文稿":("doc.text.fill",0x395e7f),"应用程序":("square.grid.2x2.fill",0x8f472e),
        "图片":("photo.fill",0x8f472e),"音乐":("music.note",0x674963)
    ]
    guard let (sf,c)=marks[kind] else{return}
    let leaf=cr(box.midX-12+5*v,box.midY-5+6*v,25,23)
    fillIn(clipBox(leaf.offsetBy(dx:0,dy:1.1),5),ink(0x562e04,0.7))
    fillIn(clipBox(leaf,5),ink(c));rim(clipBox(leaf,5),ink(0xffda83),1.5)
    symbol(sf,leaf.insetBy(dx:4,dy:5),ink(0xffefbe),weight:.bold)
}
private func finderLabelSize() -> CGFloat {
    guard let settings=CFPreferencesCopyAppValue("StandardViewSettings" as CFString,"com.apple.finder" as CFString) as? [String:Any],
          let icons=settings["IconViewSettings"] as? [String:Any],
          let size=icons["textSize"] as? NSNumber, (10...24).contains(size.doubleValue) else {return 12}
    return CGFloat(size.doubleValue)
}
private let cabinetControlSize=NSFont.systemFontSize
private func lineWidth(_ text:String,_ size:CGFloat,_ weight:NSFont.Weight = .regular) -> CGFloat {
    ceil((text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:weight),.kern:0]).width)
}
private func typeLine(_ s:String,_ r:CRect,_ pt:CGFloat,_ col:CColor,_ weight:NSFont.Weight = .regular,
                      _ alignment:NSTextAlignment = .left,_ tracking:CGFloat=0, _ truncate:NSLineBreakMode = .byTruncatingTail) {
    let para = NSMutableParagraphStyle()
    para.alignment = alignment
    para.lineBreakMode = truncate
    let text = NSAttributedString(string:s,attributes:[
        .font:NSFont.systemFont(ofSize:pt,weight:weight),.foregroundColor:col,
        .paragraphStyle:para,.kern:tracking
    ])
    let th = ceil(text.size().height)
    text.draw(in:cr(r.minX,round(r.midY-th/2),r.width,th+1))
}
private func symbol(_ name:String,_ r:CRect,_ tint:CColor,weight:NSFont.Weight = .medium) {
    let symbol = NSImage(systemSymbolName:name,accessibilityDescription:nil)
    let cfg = NSImage.SymbolConfiguration(pointSize:r.height,weight:weight)
        .applying(NSImage.SymbolConfiguration(paletteColors:[tint]))
    guard let image = symbol?.withSymbolConfiguration(cfg) else {return}
    let ratio = min(r.width/image.size.width,r.height/image.size.height)
    let width = image.size.width*ratio, height = image.size.height*ratio
    image.draw(in:cr(r.midX-width/2,r.midY-height/2,width,height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
}
private func board(_ rect:CRect, dark:Bool) {
    withGState {
        let p = NSBezierPath(rect:rect)
        p.addClip()
        shade(p,dark ? [0x4d2a18,0x412516,0x331e14] : [0x93542c,0x754021,0x60311a,0x542911])
        // Long, fine ribbons and knots keep the drawer framing quiet at 1x and 2x.
        var seed = UInt64(397)
        func noise()->CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat((seed >> 12) & 0xffff)/65535
        }
        for _ in 0..<Int(rect.width*rect.height/510) {
            let x = rect.minX-60+noise()*(rect.width+45), y = rect.minY+noise()*rect.height
            let len = 11+noise()*150
            let offset = noise()*3-1.5
            let gp = NSBezierPath()
            gp.move(to:NSPoint(x:x,y:y))
            gp.curve(to:NSPoint(x:x+len,y:y+offset/2),controlPoint1:NSPoint(x:x+len*0.6,y:y+offset),controlPoint2:NSPoint(x:x+len*0.74,y:y-offset))
            rim(gp,noise()<0.58 ? ink(0x1b0a02,0.12) : ink(0xffc476,0.07),0.5+noise()*0.9)
        }
    }
}
// The lake and mountains are drawn in muted inks directly into the sheet of paper.
private func landscape(_ area:CRect) {
    withGState {
        NSBezierPath(rect:area).addClip()
        let x = area.minX, y = area.maxY-43, w = area.width
        func trees(_ t:CGFloat,_ bottom:CGFloat,_ h:CGFloat,_ col:CColor){
            let levels:[(CGFloat,CGFloat)] = [(0,0),(0.16,0.42),(0.092,0.42),(0.24,0.66),(0.15,0.66),(0.31,0.92),(0.055,0.92),(0.055,1),(-0.055,1),(-0.055,0.92),(-0.31,0.92),(-0.15,0.66),(-0.24,0.66),(-0.092,0.42),(-0.16,0.42)]
            fillIn(polygon(levels.map{(x+w*t+$0.0*h,bottom-h+$0.1*h)}),col)
        }
        func ridge(_ points:[(CGFloat,CGFloat)],_ color:CColor) {
            fillIn(polygon(points.map{(x+w*$0.0,y+$0.1)}),color)
        }
        fillIn(NSBezierPath(ovalIn:cr(x+w*0.71-15,y-61,30,30)),ink(0xd69b44,0.15))
        ridge([(0,0),(0,-13),(0.095,-25),(0.124,-22),(0.161,-30),(0.24,-17),(0.28,-22),(0.33,-18),(0.38,-26),(0.42,-21),(0.56,-52),(0.58,-48),(0.63,-67),(0.695,-31),(0.735,-39),(0.762,-35),(0.86,-58),(1,-32),(1,0)],ink(0x827040,0.085))
        ridge([(0,0),(0,-25),(0.067,-34),(0.13,-16),(0.189,-26),(0.28,-4),(0.44,-24),(0.495,-16),(0.59,-32),(0.654,-16),(0.761,-35),(0.78,-31),(0.91,-61),(1,-40),(1,0)],ink(0x456f57,0.105))
        for i in 0..<38 {
            let t=CGFloat(i)/37.0
            let end=abs(t-0.5)*2
            if end>0.44 { trees(t,y-2,10+end*CGFloat((i*13)%29),ink(0x46644c,0.105)) }
        }
        ridge([(0,6),(0,-22),(0.03,-26),(0.09,-18),(0.12,-21),(0.16,-12),(0.23,-8),(0.28,-1),(0.33,1),(0.25,6)],ink(0x385a3b,0.16))
        ridge([(0.59,5),(0.62,1),(0.68,-2),(0.71,-10),(0.79,-10),(0.84,-21),(0.89,-17),(1,-41),(1,16)],ink(0x385a3b,0.16))
        for (t,h) in [(0.014,48),(0.056,55),(0.077,40),(0.122,32),(0.19,23),(0.65,18),(0.682,21),(0.814,53),(0.848,42),(0.902,70),(0.964,92),(0.997,74)] {
            trees(t,y-4,CGFloat(h),ink(0x355742,0.18))
        }
        let tx=x+w*0.748
        fillIn(polygon([(tx-26,y-11),(tx-26,y-25),(tx-11,y-38),(tx+22,y-38),(tx+29,y-24),(tx+24,y-24),(tx+24,y-11)]),ink(0x62421d,0.23))
        stroke([(tx-30,y-23),(tx-13,y-39),(tx+5,y-23),(tx+29,y-23)],ink(0x634117,0.3),2)
        ink(0xffedbb,0.96).setFill()
        for j in [-17,-10,4,14] { cr(tx+CGFloat(j),y-22,4,6).fill() }
        ink(0x6d5b39,0.3).setFill();cr(tx+15,y-46,4,8).fill()
        for i in 0..<55 {
            let t=CGFloat((i*37)%61)/61, h=CGFloat((i*7)%36)
            let l=CGFloat((i*13)%27+7)
            let col = i%5==0 ? ink(0xffffef,0.36) : ink(0x3b766f,0.11)
            stroke([(x+w*t,y+h+2),(x+w*t+l,y+h+2)],col,i%4==0 ? 1.5:0.8)
        }
        for (a,b,c) in [(0.38,58,6),(0.433,70,4),(0.465,62,3)] {
            let xx=x+w*a, yy=y-CGFloat(b), d=CGFloat(c)
            stroke([(xx-d,yy),(xx,yy+d*0.5),(xx+d,yy-1)],ink(0x604521,0.35),1.2)
        }
    }
}
private func rivet(_ x:CGFloat,_ y:CGFloat) {
    fillIn(NSBezierPath(ovalIn:cr(x-4,y-4,8,8)),ink(0x411c0f))
    shade(NSBezierPath(ovalIn:cr(x-3,y-3,6,6)),[0xffe4a0,0xcb8a39,0x965220],68)
    stroke([(x-1.5,y+1),(x+1.5,y-1)],ink(0x6a3916),1)
}
private func brassFrame(_ r:CRect) {
    shade(clipBox(r.insetBy(dx:0.8,dy:0.8),17),[0xb37736,0xfbe0a5,0xbf8043,0x89521e,0xe7b574],82)
    rim(clipBox(r.insetBy(dx:1,dy:1),17),ink(0x341705),2)
    let interior=clipBox(r.insetBy(dx:4,dy:4),15)
    fillIn(interior,ink(0x5e2d16))
    rim(interior,ink(0x512208),1.5)
    rim(clipBox(r.insetBy(dx:6,dy:6),14),ink(0xc38a51),1)
    rim(clipBox(r.insetBy(dx:9,dy:9),12),ink(0x2c1608),2)
}
private enum CabinAction {
    case exit,back,forward,up,finder,refresh,place(Int),path,cancelSearch
}
private class CabinButton:NSButton {
    let effect:CabinAction
    var hot = false
    var picked = false {didSet{needsDisplay=true}}
    var caption:String
    let mark:String
    var tracked:NSTrackingArea?
    var handler:((CabinAction)->Void)?
    init(frame:CRect,effect:CabinAction,caption:String,mark:String) {
        self.effect=effect; self.caption=caption; self.mark=mark
        super.init(frame:frame)
        setButtonType(.momentaryChange);title=""; isBordered=false; focusRingType = .none
        target=self;action = #selector(tap);toolTip=caption
        setAccessibilityLabel(caption)
    }
    required init?(coder:NSCoder){fatalError()}
    @objc func tap(){handler?(effect)}
    override var isFlipped:Bool { true }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let a=tracked {removeTrackingArea(a)}
        let a=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeAlways,.mouseEnteredAndExited],owner:self)
        tracked=a;addTrackingArea(a)
    }
    override func mouseEntered(with event:NSEvent){hot=true;needsDisplay=true}
    override func mouseExited(with event:NSEvent){hot=false;needsDisplay=true}
    private func pathLabel(_ text:CColor,_ arrow:CColor) {
        let width=min(bounds.width-31,lineWidth(caption,cabinetControlSize,.semibold)+1)
        typeLine(caption,cr(6,0,width,bounds.height),cabinetControlSize,text,.semibold,.left,0,.byTruncatingMiddle)
        symbol(mark,cr(width+12,bounds.midY-5,11,10),arrow,weight:.semibold)
    }
    override func draw(_ dirtyRect:NSRect) {
        let r=bounds.insetBy(dx:1,dy:1), mid=r.midY
        let active=isEnabled && (isHighlighted || hot)
        if Skin.current.tape { tapeButton(r,active:active); return }
        if Skin.current.modern { orbitButton(r, active:active); return }
        switch effect {
        case .place:
            if picked || active {
                let p=clipBox(r,7)
                if picked {
                    shade(p,isHighlighted ? [0x0a4a49,0x176b60] : [0x237b72,0x13524f])
                    rim(p,ink(0xe7be73),1)
                    rim(clipBox(r.insetBy(dx:2,dy:2),6),ink(0xffedc6,0.26))
                } else {
                    fillIn(p,ink(0xffcd75,0.12))
                }
            }
            let c=ink(picked ? 0xffe6a6:0xe7bb79)
            symbol(mark,cr(14,mid-9,19,18),c)
            typeLine(caption,cr(44,0,r.width-52,bounds.height),cabinetControlSize,ink(picked || active ? 0xfff4da:0xf7dfbb),picked ? .semibold : .regular)
            if picked {fillIn(clipBox(cr(r.maxX-15,mid-3,6,6),3),ink(0xf9d88f))}
        case .exit:
            let p=clipBox(r,7)
            shade(p,active ? [0xba5c35,0x863214] : [0x683518,0x48220f])
            rim(p,ink(0xdba960),1.3)
            rim(clipBox(r.insetBy(dx:1.6,dy:1.6),6),ink(0x391807))
            symbol(mark,cr(r.midX-7,mid-7,14,14),ink(0xffe5a7),weight:.bold)
        case .cancelSearch:
            symbol(mark,cr(r.midX-7,mid-7,14,14),ink(active ? 0xffffff:0xe4bf8f))
        case .path:
            if active {fillIn(clipBox(r,5),ink(0x9d642b,0.09))}
            pathLabel(ink(0x503018),ink(0x89633b))
        case .finder:
            let p=clipBox(r,6)
            if active {
                fillIn(p,ink(0x1a665d,0.12))
                rim(p,ink(0x1a665d,0.35))
            }
            symbol(mark,cr(r.midX-9,mid-9,18,18),ink(0x20645d))
        default:
            if active {fillIn(clipBox(r,5),ink(0x976031,isHighlighted ? 0.24:0.12))}
            let size:CGFloat
            switch effect {case .refresh:size=16;case .up:size=15;default:size=14}
            symbol(mark,cr(r.midX-size/2,mid-size/2,size,size),ink(0x644020,isEnabled ? 1:0.52),weight:.semibold)
        }
    }
}

private final class CabinetShell:NSView {
    let rail:CGFloat=185
    let top:CGFloat=72
    let footer:CGFloat=56
    var floor:CGFloat {bounds.height-footer}
    var footLeft=""
    var footRight=""
    var drawMap=true
    override var isFlipped:Bool {true}
    override func mouseDown(with event:NSEvent) {
        if convert(event.locationInWindow,from:nil).y<top { window?.performDrag(with:event) }
    }
    override func draw(_ dirtyRect:NSRect){
        if Skin.current.tape { tapeShell(); return }
        if Skin.current.modern { orbitShell(); return }
        let r=bounds, w=r.width,h=r.height, left=rail
        brassFrame(r)
        withGState {
            let inner=clipBox(bounds.insetBy(dx:10,dy:10),11)
            inner.addClip()
            board(cr(10,top,left-10,h-top-10),dark:true)
            let sheet=cr(left,top,w-left-10,h-top-10)
            shade(NSBezierPath(rect:sheet),[0xffefd0,0xfff4dc,0xfaeac9,0xf7e4bb],67)
            if drawMap { landscape(cr(left,top,sheet.width,floor-top)) }
            // Inset shadows separate the paper from the timber edge.
            let dark=ink(0x5d300a,0.27)
            NSGradient(starting:dark,ending:ink(0x5d300a,0))?.draw(in:cr(left,top,9,h-top-10),angle:0)
            NSGradient(starting:dark,ending:ink(0x5d300a,0))?.draw(in:cr(left,top,w-left-10,6),angle:90)
            NSGradient(starting:dark,ending:ink(0x5d300a,0))?.draw(in:cr(w-15,top,5,h-top-10),angle:180)
            ink(0x2f170a).setFill();cr(left-4,top,4,h-top).fill()
            ink(0xc28a44).setFill();cr(left-3,top,2,h-top).fill()
            board(cr(10,10,w-20,top-10),dark:false)
            ink(0x311609).setFill();cr(10,top-4,w-20,4).fill()
            ink(0xe0a863).setFill();cr(10,top-3,w-20,1).fill()
            ink(0xf2c181,0.4).setFill();cr(14,10,w-28,1.5).fill()
            iconArt("chest",cr(31,17,45,45))
            let end=w-303
            let cx=(92+end)/2
            stroke([(92,39.5),(cx-11,39.5)],ink(0xe4ab69,0.46))
            stroke([(cx+11,39.5),(end,39.5)],ink(0xe4ab69,0.46))
            let diamond=clipBox(cr(cx-5,34.5,10,10),5)
            rim(diamond,ink(0xeec47d),1.3)
            fillIn(clipBox(cr(cx-2,37.5,4,4),2),ink(0xeec47d))
            let search=clipBox(cr(w-279,23,206,33),7)
            fillIn(search,ink(0x391d0f,0.87));rim(search,ink(0xc18b52),1.1)
            symbol("magnifyingglass",cr(w-268,32,15,15),ink(0xf6d199))
            if h>508 {drawCrest(cr(52,h-113,88,75))}
            stroke([(left+21,top+59.5),(w-29,top+59.5)],ink(0x8a5f2e,0.25))
            stroke([(left+21,top+60.5),(w-29,top+60.5)],ink(0xfffce8,0.75))
            stroke([(left+122,top+19),(left+122,top+41)],ink(0x835627,0.28))
            fillIn(NSBezierPath(rect:cr(left+1,floor,w-left-11,footer-10)),ink(0x945927,0.065))
            stroke([(left,floor+0.5),(w-10,floor+0.5)],ink(0x835627,0.3))
            stroke([(left,floor+1.5),(w-10,floor+1.5)],ink(0xfffbe1,0.84))
            let fWidth=(w-left-51)
            symbol("square.grid.2x2.fill",cr(left+23,floor+17,14,14),ink(0x956538))
            typeLine(footLeft,cr(left+45,floor+2,fWidth*0.43-21,43),12,ink(0x6f4922),.medium,.left,0,.byTruncatingMiddle)
            typeLine(footRight,cr(left+45+fWidth*0.43-16,floor+2,fWidth*0.57-4,43),12,ink(0x7b552e),.medium,.right)
        }
        for x in [CGFloat(21),w-21] {for y in [CGFloat(20),h-20] {rivet(x,y)}}
    }
    private func drawCrest(_ r:CRect){
        withGState{
            let m=NSAffineTransform()
            m.translateX(by:r.minX,yBy:r.minY);m.concat()
            let dim=ink(0xedbf77,0.45), bright=ink(0xe9ba77,0.68)
            rim(NSBezierPath(ovalIn:cr(19,7,50,50)),dim,1.2)
            rim(NSBezierPath(ovalIn:cr(36,17,8,8)),bright,1.2)
            stroke([(13,43),(28,27),(45,43)],bright,1.5)
            stroke([(37,35),(49,23),(69,43)],bright,1.5)
            stroke([(22,33),(27,34),(29,32),(34,33)],dim,1)
            stroke([(43,29),(48,30),(50,28),(55,29)],dim,1)
            for i in 0..<3 {
                let d=CGFloat(i)*5
                stroke([(12+d*2,43+d),(71-d*2,43+d)],dim,1.2)
            }
            for i in [-1,1] {let x=CGFloat(i)*36+44;fillIn(clipBox(cr(x-3.5,28,7,7),3.5),bright)}
        }
    }
}

private struct ShelfEntry {
    let url:URL, name:String, folder:Bool
}
private final class ShelfAction:NSAccessibilityElement {
    var invoke:(()->Bool)?
    var location:(()->NSRect)?
    override func accessibilityPerformPress()->Bool {invoke?() ?? false}
    override func accessibilityFrame()->NSRect {location?() ?? .zero}
}
private final class Shelf:NSView {
    var items=[ShelfEntry]()
    var blank=""
    var selected:Int? {didSet{needsDisplay=true;focusChanged?()}}
    var hover:Int? {didSet{if oldValue != hover {animate()}}}
    var choose:((Int)->Void)?
    var goBack:(()->Void)?
    var focusChanged:(()->Void)?
    private var marks=[Int:CGFloat]()
    private var animator:Timer?
    private var tracked:NSTrackingArea?
    private var icons=NSCache<NSURL, NSImage>()
    var nameSize=finderLabelSize()
    var columns:Int {max(1,Int(bounds.width/max(132,11*nameSize)))}
    private var labelHeight:CGFloat {max(24,ceil(nameSize*1.5))}
    private var line:CGFloat {115+labelHeight}
    override var isFlipped:Bool { true }
    override var acceptsFirstResponder:Bool { true }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    var current:ShelfEntry? {
        guard let i=selected,items.indices.contains(i) else{return nil}
        return items[i]
    }
    private var accessibilityRows=[Int:ShelfAction]()
    override func accessibilityChildren()->[Any]? {
        let low=max(0,Int(visibleRect.minY/line)*columns)
        let high=min(items.count,Int(ceil(visibleRect.maxY/line))*columns)
        guard high>low else{return []}
        return (low..<high).map { i -> ShelfAction in
            if let found=accessibilityRows[i] {return found}
            let entry=items[i], button=ShelfAction()
            button.setAccessibilityLabel((entry.folder ? "文件夹，":"")+entry.name)
            button.setAccessibilityParent(self)
            button.setAccessibilityRole(.button)
            button.setAccessibilityEnabled(true)
            button.invoke={ [weak self] in
                guard let self=self,self.window?.isVisible==true,self.items.indices.contains(i),self.items[i].url==entry.url else{return false}
                self.choose?(i);return true
            }
            button.location={ [weak self] in
                guard let self=self,let win=self.window else{return .zero}
                return win.convertToScreen(self.convert(self.cell(i),to:nil))
            }
            accessibilityRows[i]=button
            return button
        }
    }
    override func resetCursorRects(){
        let low=max(0,Int(visibleRect.minY/line)*columns)
        let high=min(items.count,Int(ceil(visibleRect.maxY/line))*columns)
        if high>low {
            for i in low..<high where items[i].folder {addCursorRect(cell(i).intersection(visibleRect),cursor:.pointingHand)}
        }
    }
    func renew(_ entries:[ShelfEntry],in scroll:NSScrollView,message:String,keep:Bool) {
        let prev=keep ? current?.url:nil
        let origin=keep ? scroll.contentView.bounds.origin:NSPoint.zero
        animator?.invalidate();animator=nil;marks.removeAll()
        items=entries;blank=message
        accessibilityRows.removeAll()
        setAccessibilityRole(.group);setAccessibilityElement(true)
        setAccessibilityLabel(entries.isEmpty ? message : "文件列表")
        let width=scroll.contentSize.width
        frame.size.width=width
        frame.size.height=max(scroll.contentSize.height,CGFloat((items.count+columns-1)/columns)*line)
        hover=nil;selected=prev.flatMap{url in entries.firstIndex(where:{$0.url == url})}
        scroll.contentView.scroll(to:origin)
        scroll.reflectScrolledClipView(scroll.contentView)
        window?.invalidateCursorRects(for:self)
        needsDisplay=true
    }
    private func cell(_ i:Int)->CRect {
        let width=bounds.width/CGFloat(columns)
        return cr(width*CGFloat(i%columns)+3,line*CGFloat(i/columns)+2,width-6,line-4)
    }
    private func index(at p:NSPoint)->Int? {
        guard bounds.contains(p),visibleRect.contains(p) else{return nil}
        let i=columns*Int(p.y/line)+Int(CGFloat(columns)*p.x/bounds.width)
        return items.indices.contains(i) && cell(i).contains(p) ? i:nil
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a=tracked {removeTrackingArea(a)}
        let a=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeAlways,.mouseMoved,.mouseEnteredAndExited],owner:self)
        tracked=a;addTrackingArea(a)
    }
    override func mouseMoved(with event:NSEvent) {hover=index(at:convert(event.locationInWindow,from:nil))}
    override func mouseEntered(with event:NSEvent){mouseMoved(with:event)}
    override func mouseExited(with event:NSEvent){hover=nil}
    override func scrollWheel(with event:NSEvent){hover=nil;super.scrollWheel(with:event)}
    private func animate(){
        guard animator==nil else{return}
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {needsDisplay=true;return}
        let t=Timer(timeInterval:1.0/60,repeats:true){[weak self] timer in
            guard let self=self else{timer.invalidate();return}
            var active=false
            if let i=self.hover,self.marks[i]==nil{self.marks[i]=0}
            for (key,v) in self.marks {
                let next:CGFloat = key==self.hover ? min(v+0.115,1):max(v-0.15,0)
                if (0..<1).contains(next) && next>0 {active=true}
                self.marks[key]=next>0 ? next:nil
                self.setNeedsDisplay(self.cell(key))
            }
            if !active {timer.invalidate();self.animator=nil}
        }
        animator=t;RunLoop.main.add(t,forMode:.common)
    }
    override func mouseDown(with event:NSEvent) {
        window?.makeFirstResponder(self)
        guard event.clickCount<=2 else{return}
        let p=convert(event.locationInWindow,from:nil)
        let idx=index(at:p)
        if event.clickCount==2 {
            if let i=idx,i==selected,!items[i].folder {choose?(i)}
        } else { selected=idx }
    }
    override func mouseUp(with event:NSEvent) {
        if event.clickCount==1, let i=selected, i==index(at:convert(event.locationInWindow,from:nil)), items[i].folder {choose?(i)}
    }
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 51:goBack?()
        case 36,76: if let i=selected{choose?(i)}
        case 123,124,125,126:
            guard !items.isEmpty else{return}
            let step = [123:-1,124:1,125:columns,126:-columns][Int(event.keyCode)]!
            let i=min(items.count-1,max(0,(selected ?? -step)+step))
            hover=nil;selected=i;scrollToVisible(cell(i))
        default:super.keyDown(with:event)
        }
    }
    override func draw(_ dirtyRect:NSRect){
        let skin=Skin.current
        if items.isEmpty {
            let cx=bounds.midX, cy=max(46,bounds.midY-38)
            if skin.tape {
                TapePrint.cassette(cr(cx-42,cy-55,84,84),name:"",phase:0.55)
            } else if skin.modern {
                OrbitArt.folder(cr(cx-42,cy-55,84,84),name:"",phase:0.8)
            } else {
                iconArt("chest",cr(cx-38,cy-46,76,76),0.78)
            }
            typeLine(blank,cr(10,cy+32,bounds.width-20,28),cabinetControlSize,ink(skin.modern ? skin.ink:0x78542f),.regular,.center)
            return
        }
        let start=max(0,Int(dirtyRect.minY/line)*columns)
        let end=min(items.count,Int(ceil(dirtyRect.maxY/line))*columns)
        guard end>start else{return}
        for i in start..<end {
            let r=cell(i);guard r.intersects(dirtyRect) else{continue}
            let chosen=i==selected, isHot=i==hover
            let t=marks[i] ?? 0
            let v=t*t*(3-2*t)
            let entry=items[i]
            let box=cr(round(r.midX-42),r.minY+13-4*v,84,84)
            if skin.tape {
                tapeEntry(entry,cell:r,box:box,chosen:chosen,hot:isHot,phase:v)
                continue
            }
            if skin.modern {
                orbitEntry(entry,cell:r,box:box,chosen:chosen,hot:isHot,phase:v)
                continue
            }
            if chosen || isHot || v>0 {
                let p=clipBox(r.insetBy(dx:2,dy:1),9)
                fillIn(p,chosen ? ink(0x207666,0.14):ink(0xefbc5d,0.12+0.1*v))
                rim(p,chosen ? ink(0x287364,0.7):ink(0xb87521,0.26+0.22*v),1.3)
            }
            if entry.folder {
                cabinetFolder(entry.name,in:box,phase:v)
            }else{
                drawNativeIcon(entry.url,in:box)
            }
            typeLine(entry.name,cr(r.minX+6,r.minY+99,r.width-12,labelHeight),nameSize,ink(chosen ? 0x145b51:0x503119),.regular,.center,0,.byTruncatingMiddle)
        }
    }
    private func drawNativeIcon(_ url:URL,in box:CRect) {
        let key=url as NSURL
        let img=icons.object(forKey:key) ?? NSWorkspace.shared.icon(forFile:url.path)
        icons.countLimit=180;icons.setObject(img,forKey:key)
        img.draw(in:box,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
    }
}
private final class CabinetWindow:NSWindow {
    var command:((NSEvent)->Bool)?
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
    override func sendEvent(_ event:NSEvent) {
        if event.type == .keyDown, command?(event)==true {return}
        super.sendEvent(event)
    }
}
final class LakeCabinet:NSObject,NSWindowDelegate,NSTextFieldDelegate {
    let window:NSWindow
    private let root:URL, shell:CabinetShell, onClosed:()->Void
    private let grid=Shelf(frame:.zero), scroll=NSScrollView(), field=NSTextField()
    private var places=[(String,String,URL)](), entries=[ShelfEntry](), history=[URL]()
    private var position = -1
    private var current:URL {position>=0 ? history[position]:root}
    private var message=""
    private var ticket=0
    private var buttons=[CabinButton]()
    private var directoryMonitor:DispatchSourceFileSystemObject?
    private var refreshJob:DispatchWorkItem?
    private var open=false
    private static let io=DispatchQueue(label:"studio.blockdesk.cabinet.files",qos:.userInitiated,attributes:.concurrent)
    init(root:URL, onClosed:@escaping ()->Void) {
        self.root=root.standardizedFileURL;self.onClosed=onClosed
        let frame=NSScreen.screens.first?.visibleFrame ?? cr(0,0,1440,900)
        let width=min(872,max(644,frame.width-58))
        let height=min(564,max(414,frame.height-135))
        let rect=cr(0,0,width,height)
        shell=CabinetShell(frame:rect)
        let win=CabinetWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window=win
        super.init()
        let skin=Skin.current
        win.title="桌面"
        win.contentView=shell;win.isReleasedWhenClosed=false;win.hasShadow=true
        win.isOpaque=false;win.backgroundColor = .clear;win.acceptsMouseMovedEvents=true
        win.appearance=NSAppearance(named:skin.modern ? .darkAqua:.aqua);win.delegate=self
        win.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary]
        win.command={ [weak self] e in self?.command(e) ?? false }
        placeWindow()
        places=FinderPlaces.locations(desktopURL:root)
        func button(_ rect:CRect,_ action:CabinAction,_ label:String,_ sf:String) {
            let b=CabinButton(frame:rect,effect:action,caption:label,mark:sf)
            b.handler={ [weak self] in self?.handle($0) }
            shell.addSubview(b);buttons.append(b)
        }
        let x=shell.rail+18, y=shell.top+13
        button(cr(width-59,22,35,35),.exit,"关闭窗口（Esc）","xmark")
        button(cr(x,y,31,34),.back,"返回（⌘[）","chevron.left")
        button(cr(x+32,y,31,34),.forward,"前进（⌘]）","chevron.right")
        button(cr(x+65,y,31,34),.up,"上一级（⌘↑）","arrow.up")
        button(cr(x+112,y,width-x-220,34),.path,"桌面","chevron.down")
        button(cr(width-94,y,32,34),.refresh,"刷新（⌘R）","arrow.clockwise")
        button(cr(width-58,y,36,34),.finder,"在访达中显示","arrow.up.forward.square")
        button(cr(width-101,27,24,25),.cancelSearch,"清空搜索","xmark.circle")
        for (i,p) in places.enumerated() {
            let step=min(44,(height-105)/6)
            button(cr(22,85+CGFloat(i)*step,148,step-4),.place(i),p.0,p.1)
        }
        field.frame=cr(width-244,29,143,22)
        field.font=NSFont.systemFont(ofSize:cabinetControlSize)
        field.isBezeled=false;field.isBordered=false;field.drawsBackground=false;field.focusRingType = .none
        field.textColor=ink(skin.modern ? skin.ink:0xfff1d3)
        let placeholder=skin.modern ? ink(skin.ink,0.7):ink(0xeac99b)
        field.placeholderAttributedString=NSAttributedString(string:"搜索",attributes:[.foregroundColor:placeholder,.font:NSFont.systemFont(ofSize:cabinetControlSize)])
        field.toolTip="搜索当前文件夹"
        field.appearance=NSAppearance(named:.darkAqua)
        field.delegate=self;field.maximumNumberOfLines=1;field.lineBreakMode = .byTruncatingHead
        field.setAccessibilityLabel("搜索当前文件夹")
        shell.addSubview(field)
        scroll.frame=cr(shell.rail+17,shell.top+69,width-shell.rail-39,shell.floor-shell.top-75)
        scroll.drawsBackground=false;scroll.hasVerticalScroller=true;scroll.hasHorizontalScroller=false
        scroll.autohidesScrollers=true;scroll.scrollerStyle = .overlay;scroll.borderType = .noBorder
        scroll.documentView=grid;scroll.verticalScrollElasticity = .none
        grid.choose={ [weak self] i in self?.choose(i) }
        grid.goBack={ [weak self] in self?.move(-1) }
        grid.focusChanged={ [weak self] in self?.updateStatus() }
        shell.addSubview(scroll)
    }
    private func placeWindow(on screen:NSScreen?=nil) {
        guard let f=(screen ?? NSScreen.screens.first)?.visibleFrame else{return}
        window.setFrameOrigin(NSPoint(x:round(f.midX-window.frame.width/2),y:round(f.midY-window.frame.height/2+17)))
    }
    func show(_ directory:URL,on screen:NSScreen?=nil){
        grid.nameSize=finderLabelSize()
        if !window.isVisible || window.screen==nil || (screen != nil && screen != window.screen){placeWindow(on:screen)}
        open=true
        navigate(directory)
        NSApp.activate(ignoringOtherApps:true)
        let animate = !window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.alphaValue=animate ? 0:1
        window.makeKeyAndOrderFront(nil);window.makeFirstResponder(grid)
        if animate {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration=0.16
                self.window.animator().alphaValue=1
            }
        }
    }
    func close(){
        guard open else{return}
        open=false;ticket+=1;stopMonitoring()
        window.orderOut(nil)
        onClosed()
    }
    func windowShouldClose(_ sender:NSWindow)->Bool {close();return false}
    func windowDidResignKey(_ notification: Notification){ grid.hover=nil }
    func windowDidBecomeKey(_ notification:Notification){if open && !monitoring {reload(keep:true)}}
    private var monitoring:Bool {directoryMonitor != nil || isReading}
    private var isReading=false
    private func stopMonitoring() {
        refreshJob?.cancel();refreshJob=nil
        directoryMonitor?.cancel();directoryMonitor=nil
    }
    private func watch(_ directory:URL) {
        stopMonitoring()
        let fd=Darwin.open(directory.path,O_EVTONLY)
        guard fd>=0 else{return}
        let source=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete],queue:.main)
        source.setCancelHandler{Darwin.close(fd)}
        source.setEventHandler{ [weak self] in
            guard let self=self,self.open,self.current==directory else{return}
            self.refreshJob?.cancel()
            let job=DispatchWorkItem{[weak self] in
                if let self=self,self.open,self.current==directory {self.reload(keep:true)}
            }
            self.refreshJob=job
            DispatchQueue.main.asyncAfter(deadline:.now()+0.18,execute:job)
        }
        directoryMonitor=source
        source.resume()
    }
    private func label(_ url:URL)->String {
        places.first{$0.2.path==url.path}?.0 ?? (url.path=="/" ? "根目录":url.lastPathComponent)
    }
    private func navigate(_ url:URL) {
        let dir=url.standardizedFileURL
        if position<0 || current.path != dir.path {
            history=Array(history.prefix(position+1))
            history.append(dir)
            if history.count>64 {history.removeFirst()}
            position=history.count-1
        }
        field.stringValue="";window.makeFirstResponder(grid);reload(keep:false)
    }
    private func move(_ delta:Int) {
        guard history.indices.contains(position+delta) else{return}
        position+=delta
        field.stringValue="";window.makeFirstResponder(grid);reload(keep:false)
    }
    private static func list(_ url:URL) throws ->[ShelfEntry] {
        let keys:Set<URLResourceKey>=[.isDirectoryKey,.isPackageKey,.localizedNameKey]
        let paths=try FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles])
        return paths.compactMap { u -> ShelfEntry? in
            if u.lastPathComponent=="Icon\r" {return nil}
            let attrs=try? u.resourceValues(forKeys:keys)
            return ShelfEntry(url:u,name:attrs?.localizedName ?? u.lastPathComponent,folder:attrs?.isDirectory==true && attrs?.isPackage != true)
        }.sorted { a,b in
            a.folder==b.folder ? a.name.localizedStandardCompare(b.name) == .orderedAscending : a.folder
        }
    }
    private func reload(keep:Bool) {
        stopMonitoring()
        ticket+=1
        let request=ticket, url=current
        isReading=true
        if !keep {entries=[];message="正在打开…";display(false)}
        LakeCabinet.io.async{[weak self] in
            let result=Result{try LakeCabinet.list(url)}
            DispatchQueue.main.async { [weak self] in
                guard let self=self,self.open,self.ticket==request else{return}
                self.isReading=false
                switch result {
                case .success(let files):
                    self.entries=files;self.message="这个文件夹是空的";self.watch(url)
                case .failure(let error):
                    self.entries=[]
                    let code=(error as NSError).code
                    self.message=(code==NSFileReadNoSuchFileError || code==NSFileNoSuchFileError) ? "找不到文件夹，请选择其他位置":"无法读取，请检查访问权限或用访达查看"
                }
                self.display(keep)
            }
        }
    }
    func controlTextDidChange(_ obj:Notification){display(false)}
    private func display(_ keep:Bool) {
        let term=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        let shown=term.isEmpty ? entries:entries.filter{$0.name.localizedStandardContains(term)}
        grid.renew(shown,in:scroll,message:term.isEmpty ? message:"没有匹配的项目",keep:keep)
        shell.drawMap=shown.count<=grid.columns && scroll.frame.height>266
        for b in buttons {
            switch b.effect {
            case .path:b.caption=label(current);b.toolTip=current.path;b.setAccessibilityLabel(b.caption)
            case .back:b.isEnabled=position>0
            case .forward:b.isEnabled=position+1<history.count
            case .up:b.isEnabled=current.path != "/"
            case .place(let i): b.picked=places[i].2.path==current.path
            case .cancelSearch:b.isHidden=field.stringValue.isEmpty
            default:break
            }
            b.needsDisplay=true
        }
        updateStatus();shell.needsDisplay=true
    }
    private func updateStatus() {
        shell.footLeft=grid.current?.name ?? "\(grid.items.count) 个项目"
        shell.footRight=""
        shell.setNeedsDisplay(cr(shell.rail,shell.floor,shell.bounds.width-shell.rail,shell.footer))
    }
    private func choose(_ i:Int) {
        guard grid.items.indices.contains(i) else{return}
        let item=grid.items[i]
        if item.folder {navigate(item.url)}
        else if !NSWorkspace.shared.open(item.url) {
            shell.footRight="无法打开此项目，请用访达查看";shell.needsDisplay=true
        }
    }
    @objc private func enterParent(_ sender:NSMenuItem){
        if let url=sender.representedObject as? URL {navigate(url)}
    }
    private func handle(_ action:CabinAction) {
        switch action {
        case .exit:close()
        case .place(let i):navigate(places[i].2)
        case .up:if current.path != "/" {navigate(current.deletingLastPathComponent())}
        case .back:move(-1)
        case .forward:move(1)
        case .refresh:reload(keep:true)
        case .cancelSearch:
            field.stringValue="";window.makeFirstResponder(grid);display(false)
        case .finder:
            let ws=NSWorkspace.shared
            if let item=grid.current {ws.activateFileViewerSelecting([item.url])}
            else {_=ws.open(current)}
        case .path:
            let menu=NSMenu()
            var u=current
            while true {
                let item=NSMenuItem(title:label(u),action:#selector(enterParent(_:)),keyEquivalent:"")
                item.target=self;item.representedObject=u
                if u==current {item.state = .on}
                menu.addItem(item)
                guard u.path != "/" else{break}
                u=u.deletingLastPathComponent()
            }
            menu.popUp(positioning:nil,at:NSPoint(x:shell.rail+125,y:shell.top+48),in:shell)
        }
    }
    private func command(_ event:NSEvent)->Bool {
        let typing=field.currentEditor() != nil
        if event.keyCode==53 {
            if typing || !field.stringValue.isEmpty {handle(.cancelSearch)} else {close()}
            return true
        }
        if event.modifierFlags.contains(.command) {
            switch event.keyCode {
            case 126:handle(.up);return true
            case 125:if let i=grid.selected {choose(i)};return true
            default:break
            }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "q":NSApp.terminate(nil)
            case "w":close()
            case "f":window.makeFirstResponder(field);field.selectText(nil)
            case "[":handle(.back)
            case "]":handle(.forward)
            case "r":handle(.refresh)
            case "a" where typing:field.selectText(nil)
            case "c" where typing:(field.currentEditor() as? NSTextView)?.copy(nil)
            case "v" where typing:(field.currentEditor() as? NSTextView)?.pasteAsPlainText(nil)
            case "x" where typing:(field.currentEditor() as? NSTextView)?.cut(nil)
            default:return false
            }
            return true
        }
        if typing && [36,76,125].contains(event.keyCode) && (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            window.makeFirstResponder(grid)
            if !grid.items.isEmpty {grid.selected=0}
            return true
        }
        return false
    }
    // Captures our own view only, with no screen capture or window ordering.
    func renderPreview(_ directory:URL,to output:URL) throws {
        guard !open else{throw CocoaError(.fileWriteUnknown)}
        history=[directory];position=0
        entries=try Self.list(directory);message="这个文件夹是空的"
        display(false);shell.layoutSubtreeIfNeeded()
        guard let bmp=shell.bitmapImageRepForCachingDisplay(in:shell.bounds) else{throw CocoaError(.fileWriteUnknown)}
        shell.cacheDisplay(in:shell.bounds,to:bmp)
        try bmp.representation(using:.png,properties:[:])?.write(to:output)
    }
}

// MARK: - Orbital archive
// The same controls, history, grid and accessibility tree drive both presentations.
private extension CabinButton {
    func orbitButton(_ r: CRect, active: Bool) {
        let s=Skin.current
        let accent=ink(s.accent), text=ink(s.ink,isEnabled ? 1:0.32)
        let color=active || picked ? accent:text
        let mid=r.midY
        let shape=clipBox(r,6)
        if active || picked {
            fillIn(shape,ink(s.accent,isHighlighted ? 0.23:(picked ? 0.14:0.08)))
            rim(shape,ink(s.accent,picked ? 0.46:0.25))
        }
        switch effect {
        case .place:
            if picked {stroke([(1.5,mid-7),(1.5,mid+7)],accent,2.5)}
            symbol(mark,cr(14,mid-9,19,18),picked ? accent:ink(s.ink,0.76))
            typeLine(caption,cr(44,0,r.width-48,bounds.height),cabinetControlSize,color,picked ? .semibold:.regular)
        case .path:
            pathLabel(color,accent)
        case .finder:
            symbol(mark,cr(r.midX-9,mid-9,18,18),accent)
        default:
            let size:CGFloat
            switch effect {
            case .refresh: size=16
            case .up: size=15
            case .exit:
                size=14
                rim(shape,ink(s.ink,0.2))
            default: size=14
            }
            symbol(mark,cr(r.midX-size/2,mid-size/2,size,size),color,weight:.semibold)
        }
    }
}

private extension CabinetShell {
    func orbitShell() {
        let s=Skin.current, w=bounds.width, h=bounds.height
        let accent=ink(s.accent), rule=ink(s.ink,0.13)
        let frame=clipBox(bounds.insetBy(dx:1,dy:1),19)
        fillIn(frame,ink(s.base))
        withGState {
            frame.addClip()
            shade(NSBezierPath(rect:cr(0,0,w,top)),[s.surface,s.base],12)
            let sheet=cr(rail,top,w-rail,floor-top)
            shade(NSBezierPath(rect:sheet),[s.surface,s.base],76)
            if drawMap { OrbitArt.horizon(sheet) }
            fillIn(NSBezierPath(rect:cr(rail,floor,w-rail,footer)),ink(s.surface,0.46))
            stroke([(0,top+0.5),(w,top+0.5)],rule)
            stroke([(rail+0.5,top),(rail+0.5,h)],rule)
            stroke([(rail+21,top+59.5),(w-29,top+59.5)],rule)
            stroke([(rail+122,top+19),(rail+122,top+41)],rule)
            stroke([(rail,floor+0.5),(w,floor+0.5)],rule)
            // Orbit mark and an inset search field on the title bar.
            OrbitArt.orbits(at:NSPoint(x:49,y:39),radius:19)
            stroke([(84,39.5),(w-304,39.5)],rule)
            let search=clipBox(cr(w-279,23,206,33),7)
            fillIn(search,ink(s.base,0.82));rim(search,ink(s.ink,0.21))
            symbol("magnifyingglass",cr(w-268,32,15,15),ink(s.ink,0.8))
            if h>508 {
                let center=NSPoint(x:rail/2,y:h-88)
                for ring:CGFloat in [39,53] {
                    rim(NSBezierPath(ovalIn:cr(center.x-ring,center.y-ring,ring*2,ring*2)),ink(s.accent,0.15))
                }
                for i in 0..<48 {
                    let a=CGFloat(i)*CGFloat.pi/24, b:CGFloat=i%4==0 ? 50:46
                    stroke([(center.x+44*cos(a),center.y+44*sin(a)),(center.x+b*cos(a),center.y+b*sin(a))],ink(s.accent,i%4==0 ? 0.62:0.3))
                }
                OrbitArt.orbits(at:center,radius:29)
            }
            let width=w-rail-51
            symbol("square.grid.2x2",cr(rail+23,floor+17,14,14),accent)
            typeLine(footLeft,cr(rail+45,floor+2,width*0.43-21,43),12,ink(s.ink,0.9),.medium,.left,0,.byTruncatingMiddle)
            typeLine(footRight,cr(rail+29+width*0.43,floor+2,width*0.57-4,43),12,ink(s.ink,0.72),.medium,.right)
        }
        rim(frame,ink(s.ink,0.33))
        stroke([(22,1.5),(164,1.5),(170,6),(221,6)],ink(s.accent,0.86),2)
        for i in 0..<4 {
            let x=w-45-CGFloat(i)*8
            stroke([(x,1.5),(x-4,7)],ink(s.signal,0.9-CGFloat(i)*0.16),3)
        }
    }
}

private enum OrbitArt {
    static func glow(_ rect:CRect, _ rgb:Int, _ alpha:CGFloat) {
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:rect.midX,yBy:rect.midY)
            t.scaleX(by:rect.width/2,yBy:rect.height/2)
            t.concat()
            NSGradient(starting:ink(rgb,alpha),ending:ink(rgb,0))?.draw(
                fromCenter:.zero,radius:0,toCenter:.zero,radius:1,options:[])
        }
    }

    static func orbits(at center:NSPoint, radius:CGFloat) {
        let s=Skin.current, r=radius
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:center.x,yBy:center.y);t.rotate(byDegrees:-28);t.concat()
            glow(cr(-r,-r,2*r,2*r),s.accent,0.4)
            let track=NSBezierPath(ovalIn:cr(-r,-r*0.35,r*2,r*0.7))
            rim(track,ink(s.accent,0.65),1.4)
            let body=NSBezierPath(ovalIn:cr(-0.64*r,-0.64*r,1.28*r,1.28*r))
            shade(body,[s.ink,s.accent,s.signal,s.surface],50)
            withGState {
                NSBezierPath(rect:cr(-r,0,r*2,r)).addClip()
                rim(track,ink(s.ink),1.6)
            }
            fillIn(NSBezierPath(ovalIn:cr(r*0.72,-r*0.31,4,4)),ink(s.ink))
        }
    }

    // On sparse pages leave the lower viewport clear for a backlit planet.
    static func horizon(_ sheet:CRect) {
        let s=Skin.current
        withGState {
            NSBezierPath(rect:sheet).addClip()
            let width=sheet.width
            let x=sheet.minX+width*0.75, y=sheet.maxY-58
            glow(cr(x-230,y-114,460,230),s.signal,0.33)
            for i in 0..<92 {
                let sx=sheet.minX+width*CGFloat(i*49%103)/103
                let sy=sheet.maxY-CGFloat(i*i*13%173)
                let size:CGFloat=i%13==0 ? 1.8:0.95
                fillIn(NSBezierPath(ovalIn:cr(sx,sy,size,size)),ink(s.ink,CGFloat(i%5+1)*0.12))
            }
            let diameter=width*2.8
            let planet=cr(x-diameter/2,y,diameter,diameter)
            for j:CGFloat in [52,26,8] {
                let arc=NSBezierPath(ovalIn:planet.insetBy(dx:-j,dy:-j))
                rim(arc,ink(s.accent,0.16),0.8)
            }
            let earth=NSBezierPath(ovalIn:planet)
            rim(earth,ink(s.accent,0.07),22)
            rim(earth,ink(s.accent,0.16),7)
            withGState {
                earth.addClip()
                NSGradient(colors:[ink(s.accent,0.55),ink(s.surface),ink(s.base)])?.draw(in:cr(sheet.minX,y,width,60),angle:90)
                for d:CGFloat in [4,8,14,23,35,51] {
                    rim(NSBezierPath(ovalIn:planet.offsetBy(dx:0,dy:d)),ink(s.accent,0.13),0.75)
                }
                for i in -16...6 {
                    let px=x+CGFloat(i)*36
                    stroke([(px,y),(px+CGFloat(i)*10,y+58)],ink(s.accent,0.1),0.75)
                }
            }
            rim(earth,ink(s.accent,0.77),1.25)
            glow(cr(x-74,y-21,148,42),s.ink,0.7)
            stroke([(x-18,y),(x+18,y)],ink(s.ink,0.93),1)
            let moon=NSBezierPath(ovalIn:cr(sheet.minX+115,y-18,32,32))
            shade(moon,[s.signal,s.surface,s.base],38)
            rim(moon,ink(s.signal,0.46),0.7)
        }
    }

    // The lid slides forward while the two translucent sheets lift on hover.
    static func folder(_ box:CRect, name:String, phase:CGFloat) {
        let s=Skin.current
        let marks=["项目":"chevron.left.forwardslash.chevron.right","影像":"camera","笔记":"book","声音":"waveform",
                   "应用程序":"square.grid.2x2","下载":"arrow.down.to.line",
                   "桌面":"desktopcomputer","文稿":"doc.text","图片":"photo","音乐":"music.note"]
        let mark=marks[name] ?? "square.stack.3d.up"
        let tint=["声音","影像","应用程序","文稿","音乐"].contains(name) ? s.signal:s.accent
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:box.minX,yBy:box.minY);t.concat()
            glow(cr(0,48,84,37),tint,0.21+phase*0.26)
            let back=polygon([(6,67),(6,17),(11,12),(32,12),(39,19),(70,19),(75,24),(75,68),(71,72),(11,72)])
            shade(back,[s.surface,s.base],88)
            rim(back,ink(tint,0.92),1.4)
            stroke([(13,16),(30,16)],ink(tint,0.76),1.7)
            for i in 0..<2 {
                let d=CGFloat(i)
                let sheet=clipBox(cr(12+d*2,23+5*d-phase*(12-4*d),57,39),4)
                shade(sheet,[i==0 ? tint:s.ink,s.surface])
                rim(sheet,ink(s.ink,0.56),0.85)
            }
            let top=31+8*phase
            let lid=polygon([(6,66),(9+phase*2,top+4),(14+phase*2,top),(45,top),(50,top-5),(75,top-5),(80,top),(76,66),(71,72),(12,72)])
            shade(lid,[tint,s.surface,s.base],67)
            withGState {
                lid.addClip()
                fillIn(polygon([(2,top),(81,top),(81,top+9),(3,69)]),ink(s.ink,0.11))
                fillIn(polygon([(6,top+9),(76,top+9),(76,75),(6,75)]),ink(tint,0.08))
            }
            rim(lid,ink(tint,0.81),1.4)
            stroke([(13,top+1),(45,top+1),(50,top-4),(74,top-4)],ink(s.ink,0.77),1)
            symbol(mark,cr(32+phase,top+9-phase*4,22,20),ink(s.ink),weight:.semibold)
            for j in 0...2 {
                let x=61+4*CGFloat(j)
                stroke([(x,67),(x+1,64)],ink(tint,0.92),1.8)
            }
        }
    }

    static func document(_ box:CRect, ext:String, phase:CGFloat) {
        let s=Skin.current
        let glyph:String
        switch ext {
        case "png","jpg","jpeg","gif","heic","webp","tif","svg": glyph="photo"
        case "wav","m4a","aac","mp3","flac","aiff": glyph="waveform"
        case "mov","mp4","mkv","m4v": glyph="play.rectangle"
        case "swift","js","jsx","ts","tsx","py","html","json","css","rs","c","go","java","sh": glyph="chevron.left.forwardslash.chevron.right"
        case "zip","7z","dmg","rar","gz","tar": glyph="archivebox"
        case "xlsx","csv","xls","numbers": glyph="tablecells"
        default: glyph="text.alignleft"
        }
        let tint=glyph=="text.alignleft" || glyph=="tablecells" ? s.accent:s.signal
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:box.minX,yBy:box.minY);t.concat()
            glow(cr(3,61,78,23),tint,0.15+phase*0.16)
            let page=polygon([(16,69),(16,13),(21,8),(52,8),(68,24),(68,69),(63,74),(21,74)])
            shade(page,[s.surface,s.base],65)
            fillIn(page,ink(tint,0.12))
            rim(page,ink(tint,0.75),1.3)
            fillIn(polygon([(52,8),(52,24),(68,24)]),ink(tint,0.65))
            symbol(glyph,cr(27,30,30,26),ink(s.ink))
            stroke([(26,64),(58,64)],ink(tint,0.7),1.5)
        }
    }
}

private extension Shelf {
    func orbitEntry(_ entry:ShelfEntry, cell r:CRect, box:CRect, chosen:Bool, hot:Bool, phase:CGFloat) {
        let s=Skin.current
        if chosen || hot || phase>0 {
            let p=clipBox(r.insetBy(dx:2,dy:1),9)
            fillIn(p,ink(s.accent,chosen ? 0.14:0.055+0.035*phase))
            rim(p,ink(s.accent,chosen ? 0.84:0.28+0.16*phase))
        }
        let ext=entry.url.pathExtension.lowercased()
        if entry.folder {
            cabinetFolder(entry.name,in:box,phase:phase)
        } else if ext=="app" {
            OrbitArt.glow(box,s.accent,0.14+phase*0.2)
            drawNativeIcon(entry.url,in:box.insetBy(dx:3,dy:3))
        } else {
            OrbitArt.document(box,ext:ext,phase:phase)
        }
        typeLine(entry.name,cr(r.minX+6,r.minY+99,r.width-12,labelHeight),nameSize,ink(chosen ? s.accent:s.ink),.regular,.center,0,.byTruncatingMiddle)
    }
}

// MARK: - Video store
// Screen-printed shapes for the cassettes, controls and the shop in the background.
private enum TapePrint {
    static var black:CColor {ink(Skin.current.base)}
    static var paper:CColor {ink(Skin.current.ink)}
    static var lime:CColor {ink(Skin.current.accent)}
    static var orange:CColor {ink(Skin.current.signal)}
    static var gray:CColor {ink(Skin.current.surface)}
    static func label(_ box:CRect, _ color:CColor, slant:CGFloat=5) {
        let x=box.minX,y=box.minY,r=box.maxX,b=box.maxY
        fillIn(polygon([(x+slant,y),(r,y),(r-slant,b),(x,b)]),color)
    }
    static func marks(_ x:CGFloat,_ y:CGFloat,count:Int,color:CColor,height:CGFloat=13) {
        for i in 0..<count {label(cr(x+CGFloat(i)*8,y,10,height),color,slant:height*0.45)}
    }
    static func halftone(_ rect:CRect, color:CColor, pitch:CGFloat=6, reverse:Bool=false) {
        // Batch each dot field into a single fill.
        let dots=NSBezierPath()
        let rows=Int(rect.height/pitch)
        for row in 0...rows {
            let fraction=CGFloat(row)/CGFloat(max(1,rows))
            let d=pitch*(0.11+0.55*(reverse ? 1-fraction:fraction))
            let y=rect.minY+CGFloat(row)*pitch
            var x=rect.minX+(row%2==0 ? 0:pitch/2)
            while x<rect.maxX {
                dots.appendOval(in:cr(x-d/2,y-d/2,d,d))
                x+=pitch
            }
        }
        fillIn(dots,color)
    }
    static func fastForward(_ x:CGFloat,_ y:CGFloat,_ scale:CGFloat,_ color:CColor) {
        for i in 0...1 {
            let l=x+CGFloat(i)*scale*0.71
            fillIn(polygon([(l+scale*0.16,y),(l+scale*0.96,y+scale/2),(l,y+scale)]),color)
        }
    }

    // A miniature independent video shop under the rail tracks. Only visible
    // when the directory has enough negative space beneath the first row.
    static func street(_ rect:CRect) {
        let s=Skin.current
        withGState {
            NSBezierPath(rect:rect).addClip()
            let t=NSAffineTransform()
            t.translateX(by:rect.maxX-235,yBy:rect.maxY-115);t.concat()
            let dusk=ink(s.signal,0.72)
            let sun=NSBezierPath(ovalIn:cr(-92,7,141,141))
            withGState {
                sun.addClip()
                fillIn(sun,ink(s.signal,0.32))
                halftone(cr(-92,7,142,136),color:dusk,pitch:4,reverse:true)
                for i in 0...5 {
                    fillIn(NSBezierPath(rect:cr(-100,49+CGFloat(i)*9,152,CGFloat(i+1))),gray)
                }
            }
            for i in 0..<29 {
                let x=235-CGFloat(i)*27, y=110-CGFloat((i*17+11)%66)
                fillIn(NSBezierPath(rect:cr(x,y,32,94)),black)
                if i%3==0 {fillIn(NSBezierPath(rect:cr(x+8,y-8,13,8)),black)}
                for j in 0..<3 where (i+j)%4 != 1 {
                    fillIn(NSBezierPath(rect:cr(x+4+7*CGFloat(j),y+7,4,4)),ink(s.ink,0.22))
                }
            }
            // Crossbars and two sagging cables.
            for x:CGFloat in [-254,-119,186] {
                stroke([(x,115),(x+4,9)],black,4)
                for y:CGFloat in [15,23] {stroke([(x-13,y),(x+19,y)],black,3)}
            }
            for y:CGFloat in [15,23] {
                let cable=NSBezierPath()
                cable.move(to:NSPoint(x:-500,y:y+10))
                for (x,d):(CGFloat,CGFloat) in [(-250,250),(-115,135),(190,305),(330,140)] {
                    cable.curve(to:NSPoint(x:x,y:y),controlPoint1:NSPoint(x:x-d*2/3,y:y+25),controlPoint2:NSPoint(x:x-d/3,y:y+25))
                }
                rim(cable,black,1.3)
            }
            fillIn(NSBezierPath(rect:cr(-4,50,159,80)),black)
            for i in 0...4 {
                let x=CGFloat(i)*29
                fillIn(NSBezierPath(rect:cr(x+5,82,23,37)),ink(s.signal,0.32))
                stroke([(x+10,86),(x+23,86)],ink(s.ink,0.74),1.5)
                for y:CGFloat in [96,105] {stroke([(x+5,y),(x+28,y)],black,2)}
            }
            for i in 0...12 {
                let x=CGFloat(i)*13-10
                label(cr(x,61,20,12),i%2==0 ? dusk:black,slant:7)
            }
            withGState {
                let skew=NSAffineTransform()
                skew.rotate(byDegrees:-4);skew.concat()
                fillIn(clipBox(cr(-7,47,163,14),3),black)
                stroke([(-6,49),(155,49)],orange,2)
                for i in 0...4 {
                    let x=CGFloat(i)*30
                    stroke([(x+4,56),(x+24,56)],ink(s.ink,0.8),2)
                }
            }
            fillIn(NSBezierPath(rect:cr(-500,111,735,6)),black)
        }
    }
    static func record(_ x:CGFloat,_ y:CGFloat) {
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:x,yBy:y);t.rotate(byDegrees:-10);t.concat()
            for d:CGFloat in [49,45,40,36,32,28] {
                let ring=NSBezierPath(ovalIn:cr(-d,-d,2*d,2*d))
                if d==49 {fillIn(ring,black)}
                rim(ring,d==49 ? paper:ink(Skin.current.ink,0.24), d==49 ? 1.4:0.8)
            }
            fillIn(NSBezierPath(ovalIn:cr(-24,-24,48,48)),orange)
            fillIn(NSBezierPath(ovalIn:cr(-5,-5,10,10)),black)
            rim(NSBezierPath(ovalIn:cr(-19,-19,38,38)),black,1.2)
            fillIn(NSBezierPath(ovalIn:cr(-2,-2,4,4)),paper)
        }
    }

    static func cassette(_ box:CRect,name:String,phase:CGFloat) {
        let mark:String,tint:CColor
        switch name {
        case "影像","图片": (mark,tint)=("camera.fill",orange)
        case "笔记","文稿": (mark,tint)=("book.closed.fill",paper)
        case "声音","音乐": (mark,tint)=("waveform",lime)
        case "项目": (mark,tint)=("chevron.left.forwardslash.chevron.right",lime)
        case "下载": (mark,tint)=("arrow.down.to.line",orange)
        case "应用程序": (mark,tint)=("square.grid.2x2.fill",orange)
        case "桌面": (mark,tint)=("desktopcomputer",paper)
        default: (mark,tint)=("folder.fill",lime)
        }
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:box.midX,yBy:box.midY);t.rotate(byDegrees:-4+phase*5);t.concat()
            let rear=polygon([(-41,-22),(-37,-26),(-16,-26),(-11,-21),(37,-21),(41,-17),(41,27),(36,31),(-37,31),(-41,27)])
            fillIn(rear,tint);rim(rear,black,2)
            stroke([(-35,-22),(-20,-22)],black,1.6)
            let lift=phase*8
            let body=clipBox(cr(-40,-16-lift,82,47),4)
            fillIn(body,black);rim(body,black,2)
            let inset=clipBox(cr(-38,-14-lift,78,43),2)
            fillIn(inset,gray);rim(inset,ink(Skin.current.ink,0.55),0.85)
            let face=clipBox(cr(-33,-11-lift,68,23),3)
            fillIn(face,black)
            for x:CGFloat in [-20,22] {
                let y=0.7-lift
                fillIn(NSBezierPath(ovalIn:cr(x-9,y-9,18,18)),paper)
                fillIn(NSBezierPath(ovalIn:cr(x-6,y-6,12,12)),black)
                for i in 0...5 {
                    let a=CGFloat(i)*CGFloat.pi/3+phase*2.6
                    stroke([(x+3.3*cos(a),y+3.3*sin(a)),(x+6.6*cos(a),y+6.6*sin(a))],paper,1.8)
                }
            }
            fillIn(clipBox(cr(-7,-6-lift,16,13),1),ink(Skin.current.ink,0.27))
            for j in -1...1 {stroke([(1+CGFloat(j)*4,-3-lift),(1+CGFloat(j)*4,4-lift)],paper,0.8)}
            let tab=clipBox(cr(-44,12,89,20),3)
            fillIn(tab,tint);rim(tab,black,2)
            symbol(mark,cr(-10,14,21,16),black,weight:.heavy)
            for x:CGFloat in [-37,20] {
                for j in 0...2 {label(cr(x+CGFloat(j)*5,17,8,10),black,slant:5)}
            }
            stroke([(-36,33),(39,33)],black,2)
        }
    }

    static func sleeve(_ box:CRect, ext:String,phase:CGFloat) {
        let glyph:String, tint:CColor
        switch ext {
        case "png","jpg","jpeg","gif","heic","webp","tif","svg": (glyph,tint)=("photo.fill",orange)
        case "wav","m4a","aac","mp3","flac","aiff": (glyph,tint)=("waveform",lime)
        case "mov","mp4","mkv","m4v": (glyph,tint)=("film",orange)
        case "swift","js","jsx","ts","tsx","py","html","json","css","rs","c","go","java","sh":
            (glyph,tint)=("chevron.left.forwardslash.chevron.right",lime)
        case "zip","7z","dmg","rar","gz","tar": (glyph,tint)=("archivebox.fill",lime)
        case "xlsx","csv","xls","numbers": (glyph,tint)=("tablecells",paper)
        default: (glyph,tint)=("doc.text.fill",paper)
        }
        withGState {
            let t=NSAffineTransform()
            t.translateX(by:box.midX,yBy:box.midY);t.rotate(byDegrees:3-6*phase);t.concat()
            let card=polygon([(-27,-33),(15,-33),(28,-20),(28,34),(-27,34)])
            fillIn(card,tint);rim(card,black,3)
            fillIn(polygon([(15,-33),(28,-20),(15,-20)]),black)
            stroke([(-22,-32),(-22,34)],black,1.3)
            halftone(cr(-20,-30,32,12),color:ink(Skin.current.base,0.42),pitch:3,reverse:true)
            symbol(glyph,cr(-12,-11,30,27),black,weight:.heavy)
            marks(-10,22,count:3,color:black,height:6)
        }
    }
}

private extension Shelf {
    func tapeEntry(_ entry:ShelfEntry,cell r:CRect,box:CRect,chosen:Bool,hot:Bool,phase:CGFloat) {
        let p=TapePrint.self
        let focused=chosen || hot
        let ext=entry.url.pathExtension.lowercased()
        if focused || phase>0 {
            let panel=clipBox(r.insetBy(dx:4,dy:2),9)
            fillIn(panel,ink(Skin.current.accent,chosen ? 0.13:0.06+0.025*phase))
            rim(panel,chosen ? p.lime:ink(Skin.current.ink,0.32),chosen ? 2:1)
        }
        if entry.folder { cabinetFolder(entry.name,in:box,phase:phase) }
        else if ext=="app" {
            p.label(box.insetBy(dx:8,dy:10),p.black,slant:9)
            p.label(box.insetBy(dx:8,dy:10).offsetBy(dx:-3,dy:-2),p.paper,slant:9)
            drawNativeIcon(entry.url,in:box.insetBy(dx:8,dy:8))
        } else {p.sleeve(box,ext:ext,phase:phase)}
        let w=min(r.width-9,lineWidth(entry.name,nameSize)+24)
        let tag=cr(r.midX-w/2,r.minY+98,w,labelHeight)
        if focused {p.label(tag,chosen ? p.lime:p.paper)}
        typeLine(entry.name,cr(r.minX+12,tag.minY,r.width-24,labelHeight),nameSize,focused ? p.black:p.paper,.regular,.center,0,.byTruncatingMiddle)
    }
}

private extension CabinButton {
    func tapeButton(_ r:CRect,active:Bool) {
        let p=TapePrint.self
        let mid=r.midY, focus=active || picked
        let color=focus ? p.black:ink(Skin.current.ink,isEnabled ? 1:0.32)
        if focus {p.label(r,isHighlighted ? p.orange:p.lime,slant:7)}
        switch effect {
        case .place:
            symbol(mark,cr(14,mid-9,19,18),color,weight:.bold)
            typeLine(caption,cr(43,0,r.width-47,bounds.height),cabinetControlSize,color,picked ? .semibold:.regular)
            if picked {p.fastForward(r.maxX-28,mid-5,10,p.black)}
        case .exit:
            if !active {p.label(r,p.orange)}
            symbol(mark,cr(r.midX-7,mid-7,14,14),p.black,weight:.black)
        case .path:
            pathLabel(color,focus ? color:p.lime)
        case .finder:
            symbol(mark,cr(r.midX-9,mid-9,18,18),focus ? color:p.lime,weight:.bold)
        default: symbol(mark,cr(r.midX-8,mid-8,16,16),color,weight:.heavy)
        }
    }
}

private extension CabinetShell {
    func tapeShell() {
        let s=Skin.current, p=TapePrint.self, w=bounds.width,h=bounds.height
        let frame=clipBox(bounds.insetBy(dx:2,dy:2),14)
        fillIn(frame,p.black)
        withGState {
            frame.addClip()
            let area=cr(rail,top,w-rail,floor-top)
            fillIn(NSBezierPath(rect:area),p.gray)
            if drawMap {p.street(area)}
            let rule=ink(s.ink,0.22)
            stroke([(rail,top),(rail,h)],rule,1)
            stroke([(rail+19,top+59),(w-25,top+59)],p.black,2)
            stroke([(rail+122,top+19),(rail+122,top+41)],rule,2)
            stroke([(rail,floor),(w,floor)],p.black,3)
            p.halftone(cr(18,3,w-48,60),color:ink(s.ink,0.14),pitch:5)
            p.fastForward(35,29,24,p.orange)
            p.fastForward(32,26,24,p.lime)
            p.marks(86,33,count:3,color:p.paper,height:11)
            let search=clipBox(cr(w-279,22,206,35),6)
            fillIn(search,p.black);rim(search,ink(s.ink,0.76),1.6)
            symbol("magnifyingglass",cr(w-268,32,15,15),p.paper,weight:.bold)
            stroke([(0,top),(w,top)],p.paper,2)
            if h>=535 {
                p.halftone(cr(4,h-73,rail-9,68),color:ink(s.ink,0.16),pitch:5)
                p.record(rail/2,h-89)
            }
            let widthFoot=w-rail-51
            symbol("square.grid.2x2.fill",cr(rail+23,floor+17,14,14),p.lime,weight:.bold)
            typeLine(footLeft,cr(rail+45,floor+2,widthFoot*0.43-21,43),12,p.paper,.semibold,.left,0,.byTruncatingMiddle)
            typeLine(footRight,cr(rail+29+widthFoot*0.43,floor+2,widthFoot*0.57-4,43),12,p.paper,.semibold,.right)
        }
        rim(frame,p.black,3)
        rim(clipBox(bounds.insetBy(dx:4,dy:4),12),ink(s.ink,0.65),1)
    }
}
