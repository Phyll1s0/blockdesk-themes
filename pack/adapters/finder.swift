// Built by the importer. A theme supplies one or two static PNGs.
// Window tracking and drag edge feathering derive from the local 0.4 Finder companion.
import CryptoKit
import ImageIO
import Cocoa
import CoreGraphics

// Only observe onscreen window geometry. No AX, CGEvent taps, title queries or captured pixels.
struct Anchor:Equatable {
    let number:Int
    let rect:CGRect
    static func make(_ item:[String:Any],pid:pid_t,top:CGFloat)->Anchor? {
        guard let owner=item[kCGWindowOwnerPID as String] as? Int,owner==Int(pid),
              (item[kCGWindowLayer as String] as? Int)==0,
              (item[kCGWindowAlpha as String] as? Double ?? 1)>0.88,
              let dict=item[kCGWindowBounds as String] as? [String:Any],
              let r=CGRect(dictionaryRepresentation:dict as CFDictionary),
              r.width>=370,r.height>=210,r.width.isFinite,r.height.isFinite,r.minX.isFinite,r.minY.isFinite,
              let number=item[kCGWindowNumber as String] as? Int else{return nil}
        return Anchor(number:number,rect:CGRect(x:r.minX,y:top-r.maxY,width:r.width,height:r.height))
    }
}
// Check the decoded extent as well as the archive's size limits before drawing.
func readPaper(_ url: URL) -> (CGImage, String)? {
    guard let data=try? Data(contentsOf:url), data.count <= 24*1024*1024,
          let source=CGImageSourceCreateWithData(data as CFData,nil),
          CGImageSourceGetCount(source)==1,
          CGImageSourceGetType(source) as String? == "public.png",
          let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any],
          let w=properties[kCGImagePropertyPixelWidth as String] as? Int,
          let h=properties[kCGImagePropertyPixelHeight as String] as? Int,
          (1...8192).contains(w), (1...8192).contains(h), w*h<=16777216,
          let bitmap=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary),
          CGImageSourceGetStatusAtIndex(source,0) == .statusComplete else{return nil}
    return (bitmap,SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined())
}


// Composite the original paper illustration as translucent ink in memory.
// A constant opacity on the entire sheet would fade Finder's icons and text.
func inkLayer(_ input:CGImage,dark:Bool=false,paired:Bool=false)->CGImage? {
    guard let space=CGColorSpace(name:CGColorSpace.sRGB) else{return nil}
    let w=input.width,h=input.height
    guard let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,space:space,
                            bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
          let pixels=ctx.data?.assumingMemoryBound(to:UInt8.self) else{return nil}
    ctx.draw(input,in:CGRect(x:0,y:0,width:w,height:h))
    for i in stride(from:0,to:w*h*4,by:4){
        // Retain highlights from a dark scene without tinting the whole window.
        // Channels are premultiplied. An empty pixel must stay empty.
        if dark && paired {
            let alpha=Int(pixels[i+3])
            let r=max(0,Int(pixels[i])-10*alpha/255)
            let g=max(0,Int(pixels[i+1])-16*alpha/255)
            let b=max(0,Int(pixels[i+2])-28*alpha/255)
            pixels[i]=UInt8(r);pixels[i+1]=UInt8(g);pixels[i+2]=UInt8(b)
            pixels[i+3]=UInt8(max(r,g,b))
            continue
        }
        // Composite transparent pixels onto paper before extracting the ink.
        let transparent=255-Int(pixels[i+3])
        let r=max(0,253-Int(pixels[i])-transparent)
        let g=max(0,246-Int(pixels[i+1])-transparent)
        let b=max(0,238-Int(pixels[i+2])-transparent)
        let peak=max(r,g,b)
        let a=max(0,peak-5)
        pixels[i]=UInt8(min(a,peak-r))
        pixels[i+1]=UInt8(min(a,peak-g))
        pixels[i+2]=UInt8(min(a,peak-b))
        pixels[i+3]=UInt8(a)
        if dark {
            // Single-image packs keep the same strokes, tinted for dark mode.
            pixels[i]=UInt8((a*5+Int(pixels[i])*5)/10)
            pixels[i+1]=UInt8((a*6+Int(pixels[i+1])*4)/10)
            pixels[i+2]=UInt8((a*7+Int(pixels[i+2])*3)/10)
        }
    }
    return ctx.makeImage()
}

// Layout is in AppKit points, independent of backing-scale changes across displays.
func cover(_ image:CGSize, _ box:CGSize, focus:CGPoint) -> CGRect {
    let s=max(box.width/image.width,box.height/image.height)
    let w=image.width*s, h=image.height*s
    return CGRect(x:(box.width-w)*focus.x, y:(box.height-h)*focus.y, width:w, height:h)
}

func settle(_ changes:()->Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    changes()
    CATransaction.commit()
}

final class Paper:NSView {
    let day,night:CGImage
    private(set) var dark=false
    var bitmap:CGImage {dark ? night:day}
    let picture=CALayer()
    let tint=CAGradientLayer()
    let edges=CAGradientLayer()
    let shade=CAGradientLayer()
    private var margin = NSEdgeInsetsZero
    private var holdUntil=0.0
    var strong=false { didSet { refresh() } }
    init?(_ image:CGImage,darkImage:CGImage?=nil) {
        guard let light=inkLayer(image),
              let dim=inkLayer(darkImage ?? image,dark:true,paired:darkImage != nil) else{return nil}
        day=light;night=dim
        super.init(frame:.zero)
        autoresizingMask=[.width,.height]
        wantsLayer=true
        guard let backing=layer else{return nil}
        backing.cornerRadius=11;backing.cornerCurve = .continuous
        backing.masksToBounds=true
        edges.startPoint=CGPoint(x:0,y:0.5)
        edges.endPoint=CGPoint(x:1,y:0.5)
        edges.colors=[0,0,1,1,0,0].map{NSColor(white:1,alpha:$0).cgColor}
        backing.mask=edges
        backing.addSublayer(tint)
        backing.addSublayer(picture)
        picture.contentsGravity = .resize
        picture.magnificationFilter = .linear
        picture.minificationFilter = .trilinear
        shade.startPoint=CGPoint(x:0.5,y:0)
        shade.endPoint=CGPoint(x:0.5,y:1)
        shade.colors=[0,0,0.32,0.45,1,1,0.45,0.33,0,0].map{NSColor(white:1,alpha:$0).cgColor}
        picture.mask=shade
        refresh()
    }
    required init?(coder:NSCoder){fatalError()}
    override func hitTest(_ p:NSPoint)->NSView?{nil}
    override var isOpaque:Bool{false}
    override func viewDidChangeEffectiveAppearance(){
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }
    func refresh(){
        dark=effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        settle{
            let wash=dark ? NSColor(srgbRed:0.26,green:0.49,blue:0.80,alpha:0.025)
                          : NSColor(srgbRed:1,green:0.71,blue:0.42,alpha:0.04)
            let clear=wash.withAlphaComponent(0).cgColor
            tint.colors=[clear,clear,wash.cgColor,wash.cgColor,clear,clear]
            picture.contents=bitmap
            // Bound both intensities because the overlay also covers file names.
            picture.opacity=dark ? (strong ? 0.27:0.20):(strong ? 0.40:0.31)
            adjust()
        }
    }
    override func layout(){
        super.layout()
        settle{adjust()}
    }
    func adjust(){
        guard bounds.width>0,bounds.height>0 else{return}
        let ratio=CGSize(width:bitmap.width,height:bitmap.height)
        let art=cover(ratio,bounds.size,focus:CGPoint(x:0.57,y:0.19))
        tint.frame=bounds
        picture.frame=art
        edges.frame=bounds
        shade.frame=CGRect(origin:CGPoint(x:-art.minX,y:-art.minY),size:bounds.size)
        feather()
    }
    // Only soften the receding edge during a fast drag. Keep the artwork's
    // coordinates fixed and ease the edge back after the last movement.
    func motion(from previous:CGRect?,to rect:CGRect,now:Double){
        var next=margin
        if let p=previous, p != rect, p.intersects(rect) {
            let x=min(64,rect.width*0.15), y=min(32,rect.height*0.10)
            // Budget up to two compositor updates of lag on a display crossing.
            next.left=max(next.left,min(x,2*(rect.minX-p.minX)))
            next.right=max(next.right,min(x,2*(p.maxX-rect.maxX)))
            next.bottom=max(next.bottom,min(y,2*(rect.minY-p.minY)))
            next.top=max(next.top,min(y,2*(p.maxY-rect.maxY)))
            holdUntil=now+0.046
        }else if previous != rect{
            next=NSEdgeInsetsZero
        }else if now>=holdUntil {
            next.left=max(0,next.left-6);next.right=max(0,next.right-6)
            next.bottom=max(0,next.bottom-4);next.top=max(0,next.top-4)
        }
        if !NSEdgeInsetsEqual(next,margin){
            margin=next
            settle{feather()}
        }
    }
    func feather(){
        let w=bounds.width,h=bounds.height
        guard w>0,h>0 else{return}
        let dx=min(0.09,16/w),dy=min(0.09,16/h)
        let l=min(0.15,margin.left/w),r=min(0.15,margin.right/w)
        let b=min(0.1,margin.bottom/h),t=min(0.1,margin.top/h)
        edges.locations=[CGFloat(0),l,l+dx,1-r-dx,1-r,1].map{NSNumber(value:Double($0))}
        tint.locations=[CGFloat(0),b,b+dy,1-t-dy,1-t,1].map{NSNumber(value:Double($0))}
        let bottom=max(b+dy,min(0.19,49/h)), top=max(t+dy,min(0.20,54/h))
        shade.locations=[CGFloat(0),b,b+dy,bottom,bottom+0.065,1-top-0.065,1-top,1-t-dy,1-t,1].map{NSNumber(value:Double($0))}
    }
}
final class ClearPanel:NSPanel {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
    init(_ art:Paper){
        super.init(contentRect:NSRect(x:0,y:0,width:800,height:480),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        ignoresMouseEvents=true;isOpaque=false;backgroundColor = .clear
        isReleasedWhenClosed=false;hasShadow=false;hidesOnDeactivate=false
        level = .normal;animationBehavior = .none;isMovable=false;isExcludedFromWindowsMenu=true
        collectionBehavior=[.canJoinAllSpaces,.transient,.ignoresCycle,.fullScreenAuxiliary]
        contentView=art
    }
}

let directory=URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent()
let paperURL=directory.appendingPathComponent("background.png")
let darkURL=directory.appendingPathComponent("background-dark.png")
let statusURL=directory.appendingPathComponent("active.txt")
final class Delegate:NSObject,NSApplicationDelegate{
    let desk=NSWorkspace.shared
    var window:ClearPanel!
    var art:Paper!
    var item:NSStatusItem!
    var timer:Timer?
    var anchor:Anchor?
    var currentPID:pid_t?
    var digest=""
    var enabled=true
    var asleep=false, inactive=false
    var fastUntil=0.0, scanAfter=0.0, probeAfter=0.0
    var pressed=false
    var primaryTop:CGFloat=0
    let trackingHz=120.0
    func applicationDidFinishLaunching(_ n:Notification){
        guard let (bitmap,hash)=readPaper(paperURL) else{NSApp.terminate(nil);return}
        digest=hash
        var darkImage:CGImage?
        if FileManager.default.fileExists(atPath:darkURL.path) {
            guard let (image,darkHash)=readPaper(darkURL) else{NSApp.terminate(nil);return}
            darkImage=image
            digest += " " + darkHash
        }
        guard let view=Paper(bitmap,darkImage:darkImage) else{NSApp.terminate(nil);return}
        art=view;window=ClearPanel(art)
        setupMenu()
        let nc=desk.notificationCenter
        nc.addObserver(self,selector:#selector(activated),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        nc.addObserver(self,selector:#selector(switchSpace),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        nc.addObserver(self,selector:#selector(suspend),name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        nc.addObserver(self,selector:#selector(resume),name:NSWorkspace.sessionDidBecomeActiveNotification,object:nil)
        nc.addObserver(self,selector:#selector(sleepNow),name:NSWorkspace.screensDidSleepNotification,object:nil)
        nc.addObserver(self,selector:#selector(wake),name:NSWorkspace.screensDidWakeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(displaysChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        displaysChanged()
        announce()
    }
    func announce(){
        let result="\(getpid()) \(digest) \(enabled ? 1 : 0)"
        do{try result.write(to:statusURL,atomically:true,encoding:.utf8)}
        catch{NSApp.terminate(nil)}
    }
    func setupMenu(){
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image=NSImage(systemSymbolName:"tram.fill",accessibilityDescription:"访达街景")
        item.button?.toolTip="访达街景"
        let menu=NSMenu()
        for (title,act) in [("显示背景",#selector(toggle(_:))),("加深线条",#selector(stronger(_:))),("退出访达街景",#selector(stop))]{
            let cmd=menu.addItem(withTitle:title,action:act,keyEquivalent:"");cmd.target=self
            if act == #selector(toggle(_:)){cmd.state = .on}
        }
        menu.insertItem(.separator(),at:menu.items.count-1)
        item.menu=menu
    }
    func hide(){
        if window.isVisible{window.orderOut(nil)}
        anchor=nil
    }
    func stopChecking(){
        timer?.invalidate();timer=nil;currentPID=nil;pressed=false
        hide()
    }
    @objc func displaysChanged(){
        primaryTop=NSScreen.screens.first?.frame.maxY ?? 0
        timer?.invalidate();timer=nil
        focus()
    }
    @objc func activated(){focus()}
    @objc func switchSpace(){stopChecking();focus()}
    @objc func suspend(){inactive=true;stopChecking()}
    @objc func resume(){inactive=false;focus()}
    @objc func sleepNow(){asleep=true;stopChecking()}
    @objc func wake(){asleep=false;displaysChanged()}
    func focus(){
        let active=desk.frontmostApplication
        guard !inactive,!asleep,enabled,primaryTop>0,
              active?.bundleIdentifier=="com.apple.finder", let pid=active?.processIdentifier
              else{stopChecking();return}
        if currentPID != pid{stopChecking();currentPID=pid}
        if timer==nil{
            let t=Timer(timeInterval:1/trackingHz,repeats:true){[weak self] _ in self?.update()}
            t.tolerance=0.001;RunLoop.main.add(t,forMode:.common);timer=t
        }
        scanAfter=0;probeAfter=0
        update()
    }
    func update(){
        guard let pid=currentPID else{return}
        let now=ProcessInfo.processInfo.systemUptime
        let down=(NSEvent.pressedMouseButtons & 1) != 0
        let edge=down != pressed
        if edge {pressed=down;fastUntil=now+0.20;scanAfter=0}
        guard edge || (down && anchor != nil) || now>=probeAfter || now<fastUntil else{return}
        // During motion query only the tracked window. Reconfirm other windows' order periodically.
        if now<scanAfter,let current=anchor,window.isVisible,
           let items=CGWindowListCopyWindowInfo(.optionIncludingWindow,CGWindowID(current.number)) as? [[String:Any]],
           let row=items.first,(row[kCGWindowIsOnscreen as String] as? Bool)==true,
           let next=Anchor.make(row,pid:pid,top:primaryTop),next.number==current.number {
            place(next,reorder:false,now:now)
            return
        }
        if desk.frontmostApplication?.processIdentifier != pid {stopChecking();return}
        scanAfter=now+0.092
        guard let items=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else{hide();probeAfter=now+0.08;return}
        let mine=Int(getpid())
        var target:Anchor?
        var ownIndex:Int?,targetIndex:Int?
        var foreground=[CGRect]()
        for (i,w) in items.enumerated(){
            guard let owner=w[kCGWindowOwnerPID as String] as? Int,(w[kCGWindowLayer as String] as? Int)==0 else{continue}
            if owner==mine {if w[kCGWindowNumber as String] as? Int==window.windowNumber{ownIndex=i};continue}
            guard let b=w[kCGWindowBounds as String] as? [String:Any],let r=CGRect(dictionaryRepresentation:b as CFDictionary),
                  r.width>32 && r.height>32,(w[kCGWindowAlpha as String] as? Double ?? 1)>0.01 else{continue}
            // The front window on the other display can belong to a different
            // app. Only suppress the panel when a window actually covers Finder.
            if owner != Int(pid){foreground.append(r);continue}
            if foreground.contains(where:{$0.intersects(r)}) {break}
            target=Anchor.make(w,pid:pid,top:primaryTop);targetIndex=i;break
        }
        guard let next=target else{hide();probeAfter=now+0.078;fastUntil=0;return}
        let ordered=ownIndex.map{$0+1==targetIndex} ?? false
        place(next,reorder:!ordered,now:now)
    }
    func place(_ next:Anchor,reorder:Bool,now:Double){
        let fresh=anchor?.number != next.number
        art.motion(from:fresh ? nil:anchor?.rect,to:next.rect,now:now)
        if anchor != next || !window.isVisible || reorder {
            if anchor != next {fastUntil=now+0.18}
            settle {
                let f=window.frame
                if f.size != next.rect.size {
                    window.setFrame(next.rect,display:false,animate:false)
                    art.layoutSubtreeIfNeeded()
                }else if f.origin != next.rect.origin {
                    window.setFrameOrigin(next.rect.origin)
                }
                if fresh || !window.isVisible || reorder {
                    window.order(.above,relativeTo:next.number)
                }
            }
            anchor=next
        }
        probeAfter=now+0.048
    }
    @objc func toggle(_ sender:NSMenuItem){enabled.toggle();sender.state=enabled ? .on:.off;announce();focus()}
    @objc func stronger(_ sender:NSMenuItem){art.strong.toggle();sender.state=art.strong ? .on:.off}
    @objc func stop(){NSApp.terminate(nil)}
    func applicationWillTerminate(_ n:Notification){timer?.invalidate();if window != nil{hide()}}
}

if (3...4).contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--check" {
    guard let (image,hash)=readPaper(URL(fileURLWithPath:CommandLine.arguments[2])),
          inkLayer(image) != nil else{exit(2)}
    if CommandLine.arguments.count == 4 {
        guard let (second,other)=readPaper(URL(fileURLWithPath:CommandLine.arguments[3])),
              inkLayer(second,dark:true,paired:true) != nil else{exit(2)}
        print(hash,other)
    }else{
        guard inkLayer(image,dark:true) != nil else{exit(2)}
        print(hash)
    }
    exit(0)
}
guard CommandLine.arguments.count==2 && CommandLine.arguments[1]=="--attach" else{exit(64)}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate=Delegate();app.delegate=delegate
app.run()
