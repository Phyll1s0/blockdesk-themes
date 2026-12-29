import AppKit

enum LakeItem: String, CaseIterable {
    case compass, mail, folder, book, camera, clock, gear, terminal, chest, desktop, applications, light, downloads, arcade, phone, radio, assistant
    static let belt:[LakeItem] = [.compass,.mail,.folder,.book,.camera,.clock,.gear]
    var name:String {
        switch self {
        case .compass: return "浏览器"
        case .mail: return "邮件"
        case .folder: return "访达"
        case .book: return "备忘录"
        case .camera: return "照片"
        case .clock: return "时钟"
        case .gear: return "系统设置"
        case .terminal: return "终端"
        case .chest: return "访达"
        case .desktop: return "桌面"
        case .applications: return "应用程序"
        case .light: return "系统外观"
        case .downloads: return "下载"
        case .arcade: return "云·绝区零"
        case .phone: return "企业微信"
        case .radio: return "音乐"
        case .assistant: return "ChatGPT"
        }
    }
    var bundleID:String? {
        switch self {
        case .compass:
            let defaultBrowser = NSWorkspace.shared.urlForApplication(toOpen:URL(string:"https://example.org")!)
            return defaultBrowser.flatMap{Bundle(url:$0)?.bundleIdentifier} ?? "com.apple.Safari"
        case .mail: return "com.apple.mail"
        case .book: return "com.apple.Notes"
        case .camera: return "com.apple.Photos"
        case .clock: return "com.apple.clock"
        case .gear: return "com.apple.systempreferences"
        case .terminal: return "com.apple.Terminal"
        case .arcade: return "com.miHoYo.cloudgames.Nap"
        case .phone: return "com.tencent.WeWorkMac"
        case .radio: return "com.apple.Music"
        case .assistant:
            let ws=NSWorkspace.shared
            if ws.urlForApplication(withBundleIdentifier:"com.openai.chat") != nil{return "com.openai.chat"}
            if let u=ws.urlForApplication(withBundleIdentifier:"com.openai.codex"),
               u.deletingPathExtension().lastPathComponent.lowercased()=="chatgpt"{return "com.openai.codex"}
            return "com.openai.chat"
        default: return nil
        }
    }
}

func lakeColor(_ value:Int, _ a:CGFloat = 1) -> NSColor {
    NSColor(srgbRed:CGFloat((value>>16)&255)/255, green:CGFloat((value>>8)&255)/255,
            blue:CGFloat(value&255)/255, alpha:a)
}
func lakePath(_ r:NSRect,_ cut:CGFloat) -> NSBezierPath {
    let p=NSBezierPath(), l=r.minX,h=r.maxY,b=r.minY,t=r.maxX
    p.move(to:.init(x:l+cut,y:b))
    for (x,y) in [(t-cut,b),(t,b+cut),(t,h-cut),(t-cut,h),(l+cut,h),(l,h-cut),(l,b+cut)] {
        p.line(to:.init(x:x,y:y))
    }
    p.close()
    return p
}
func lakeStroke(_ p:NSBezierPath, _ color:NSColor,_ width:CGFloat) {
    p.lineWidth=width;p.lineJoinStyle = .round;color.setStroke();p.stroke()
}
func lakeGradient(_ p:NSBezierPath, _ colors:[Int], angle:CGFloat = -90) {
    NSGradient(colors:colors.map{lakeColor($0)})?.draw(in:p,angle:angle)
}
func lakeShadow(_ blur:CGFloat,_ dy:CGFloat,_ color:NSColor,_ job:()->Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow=NSShadow()
    shadow.shadowColor=color;shadow.shadowOffset=NSSize(width:0,height:dy);shadow.shadowBlurRadius=blur;shadow.set()
    job()
    NSGraphicsContext.restoreGraphicsState()
}

// Both graphic rails share the existing slots, animation clock, and hit regions.
// Choose the renderer at construction time so icon caches remain theme-local.
private protocol ThemedRail {
    func hint(_ label:String,center:NSPoint,size:CGFloat)
    func art(_ tool:DockPiece,icon:NSImage?,in r:NSRect,phase:CGFloat)
    func bezel(_ r:NSRect,cell:CGFloat)
    func bay(_ r:NSRect,phase:CGFloat,active:Bool,divider:Bool)
    func indicator(_ r:NSRect,active:Bool)
}
extension OrbitRail: ThemedRail {}
extension TapeRail: ThemedRail {}

private func themedRail() -> ThemedRail? {
    if Skin.current.tape {return TapeRail()}
    if Skin.current.modern {return OrbitRail()}
    return nil
}

func lakeHint(_ label:String, center:NSPoint, opacity:CGFloat = 1, size:CGFloat = 14) {
    guard opacity > 0.01, let cg=NSGraphicsContext.current?.cgContext else{return}
    cg.saveGState();defer{cg.restoreGState()};cg.setAlpha(opacity)
    if let rail=themedRail() {
        rail.hint(label,center:center,size:size)
        return
    }
    let text=NSAttributedString(string:label,attributes:[.foregroundColor:lakeColor(0xfff3cc),
        .font:NSFont.systemFont(ofSize:size,weight:.semibold),.kern:0.25])
    let m=text.size()
    let r=NSRect(x:center.x-m.width/2-15,y:center.y-m.height/2-7,width:m.width+30,height:m.height+14).integral
    let p=lakePath(r,6)
    lakeShadow(7,-3,lakeColor(0x180b05,0.45)){lakeColor(0x21160f,0.96).setFill();p.fill()}
    lakeStroke(p,lakeColor(0x331504),2.6);lakeStroke(p,lakeColor(0xe6b967),1.1)
    text.draw(at:.init(x:(r.midX-m.width/2).rounded(),y:(r.midY-m.height/2).rounded()))
}


// Never launch a user-supplied shell command. Slots represent an installed app or a built-in action.
enum DockPiece:Equatable {
    case program(LakeApp), cabinet, home, all, fold, unfold
    var id:String{
        switch self{
        case .program(let app): return app.id
        case .cabinet:return "#cabinet"
        case .home:return "#home"
        case .all:return "#all"
        case .fold:return "#fold"
        case .unfold:return "#unfold"
        }
    }
    var name:String{
        switch self{
        case .program(let app):return app.title
        case .cabinet:return "访达"
        case .home:
            if Skin.current.tape {return "回到录像店"}
            return Skin.current.modern ? "回到飞船":"湖畔桌面"
        case .all:return Skin.current.tape ? "启动台" : "全部应用与设置"
        case .fold:return "收起工具栏"
        case .unfold:return "展开工具栏"
        }
    }
    var artifact:String?{
        if Skin.current.modern {return nil} // Keep every installed app's native artwork.
        switch id {
        case "#cabinet":return "folder"
        case "#home":return "chest"
        case "com.apple.Notes":return "book"
        case "com.apple.mail":return "mail"
        case "com.apple.systempreferences":return "gear"
        case "com.apple.Photos":return "camera"
        case "com.apple.Terminal":return "terminal"
        case "com.apple.Safari":return "compass"
        case "com.apple.clock":return "clock"
        default:return nil
        }
    }
    var running:Bool{if case .program(let a)=self{return a.isRunning};return false}
    var active:Bool{if case .program(let a)=self{return a.active};return false}
}

final class LakeShelf:NSView {
    private let renderer = themedRail()
    private(set) var tools=[DockPiece]()
    private(set) var cell:CGFloat=54
    var choose:((DockPiece)->Void)?
    var rightClick:((DockPiece,NSView,NSPoint)->Void)?
    var hint:((Int)->Void)?
    var rearrange:((LakeApp,Int)->Void)?
    var addApp:((URL)->Void)?
    var folderOpen=false{didSet{if oldValue != folderOpen {animate()}}}
    var atHome=false{didSet{if oldValue != atHome {needsDisplay=true}}}
    var reduce=false
    private(set) var selected:Int = -1
    private var down = -1
    private var dragStart=NSPoint.zero
    private var moved=false
    private var pose=[CGFloat](),depression=[CGFloat]()
    private var track:NSTrackingArea?
    private var timer:Timer?
    private var last=0.0
    var secondHand=Date(){didSet{atRest["com.apple.clock"]=nil}}
    private var atRest=[String:NSImage]()
    private var icons=[String:NSImage]()
    private var systemSize=false
    var margin:CGFloat {systemSize ? max(2,(cell*0.094).rounded()):ceil(cell*0.098)}
    func artSide(_ item:DockPiece)->CGFloat{
        // The system app icon already includes its transparent margins. Use
        // its entire native canvas. Workshop props use their own silhouette.
        if renderer != nil,case .program=item{
            return systemSize ? cell:cell*0.823*(Skin.current.tape ? 1.08:1.10)
        }
        return cell*0.823
    }
    var bar:NSRect {bounds.insetBy(dx:1.5,dy:1.5)}
    func slot(_ i:Int)->NSRect{
        NSRect(x:bar.minX+margin+CGFloat(i)*cell,y:bar.minY+margin,width:cell,height:cell)
    }
    override init(frame:NSRect){
        super.init(frame:frame)
        setAccessibilityElement(true);setAccessibilityRole(.group)
        setAccessibilityLabel(Skin.current.tape ? "录像店常驻 Dock" : (renderer == nil ? "湖畔常驻 Dock":"轨道常驻 Dock"))
        registerForDraggedTypes([.fileURL]);wantsLayer=true
    }
    required init?(coder:NSCoder){fatalError()}
    deinit{timer?.invalidate()}
    // Keep the four primary shortcuts contiguous. Collapse overflow into the applications menu.
    func configure(_ list:[LakeApp], available:CGFloat, requested:CGFloat, folded:Bool,system:Bool=false) {
        let native=system && !folded
        let bezel:CGFloat=native ? 2*max(2,(requested*0.094).rounded())+3:22
        let limit=max(5,Int((available-bezel)/requested)-4)
        var pieces=list.prefix(limit).map{DockPiece.program($0)}
        pieces.insert(.cabinet,at:min(4,pieces.count))
        pieces += [.home,.all,.fold]
        if folded {pieces=[.unfold]}
        let width=folded ? CGFloat(36) : min(requested,floor((available-bezel)/CGFloat(pieces.count)))
        let changed=systemSize != native || cell != width || tools.map(\.id) != pieces.map(\.id)
        guard pieces != tools || changed else{return}
        if changed{
            selected = -1;down = -1;moved=false;hint?(-1)
            pose = .init(repeating:0,count:pieces.count);depression=pose
            if cell != width || systemSize != native{atRest.removeAll()}
            let valid=Set(pieces.map(\.id))
            atRest=atRest.filter{valid.contains($0.key)}
            icons=icons.filter{valid.contains($0.key)}
        }
        tools=pieces;cell=width;systemSize=native
        for piece in pieces {
            if case .program(let app)=piece,icons[app.id]==nil && piece.artifact==nil {
                let img=NSWorkspace.shared.icon(forFile:app.url.path)
                img.size=NSSize(width:128,height:128);icons[app.id]=img
            }
        }
        if changed{
            setFrameSize(NSSize(width:cell*CGFloat(tools.count)+2*margin+3,height:cell+2*margin+3))
            setAccessibilityChildren(tools.enumerated().map{ i,tool in
                let button=LakeAXButton()
                button.setAccessibilityParent(self)
                button.setAccessibilityRole(.button)
                button.setAccessibilityLabel(tool.name)
                button.setAccessibilityEnabled(true)
                button.action = { [weak self] in
                    guard let s=self, s.tools.indices.contains(i),s.tools[i].id==tool.id else{return}
                    s.choose?(s.tools[i])
                }
                button.screenBounds = { [weak self] in
                    guard let s=self, let w=s.window else{return .zero}
                    return w.convertToScreen(s.convert(s.slot(i),to:nil))
                }
                return button
            })
            window?.invalidateCursorRects(for:self)
            NSAccessibility.post(element:self,notification:.layoutChanged)
        }
        needsDisplay=true
    }
    func art(_ tool:DockPiece,_ rect:NSRect,_ phase:CGFloat){
        if let renderer {
            renderer.art(tool,icon:icons[tool.id],in:rect,phase:phase)
        } else if let shape=tool.artifact{
            drawArtifact(shape,in:rect,phase:phase,time:secondHand)
        } else if let image=icons[tool.id]{
            drawDockGem(id:tool.id,icon:image,in:rect,phase:phase)
        } else if tool == .all{
            let s=rect.width/4.35
            for i in -1...1{for j in -1...1{
                let x=rect.midX+CGFloat(i)*s*(1.28+0.13*phase), y=rect.midY+CGFloat(j)*s*(1.28+0.13*phase)
                let tile=lakePath(.init(x:x-s/2,y:y-s/2,width:s,height:s),s*0.19)
                lakeStroke(tile,lakeColor(0x26110d),2)
                lakeGradient(tile,i+j==0 ? [0xd3fdea,0x48b69e,0x176c68]:[0xfff4c6,0xe9ad5a,0x9e5520])
                lakeStroke(tile,lakeColor(0xffe6bc,0.67),0.85)
            }}
        } else{
            let s=rect.width*0.23
            let sy:CGFloat = tool == .fold ? 1:-1
            let p=NSBezierPath()
            for t in [-0.52,0.46]{
                let y=rect.midY+sy*s*(t-0.22*phase)
                p.move(to:.init(x:rect.midX-s,y:y+sy*0.28*s))
                p.line(to:.init(x:rect.midX,y:y-sy*0.32*s))
                p.line(to:.init(x:rect.midX+s,y:y+sy*0.28*s))
            }
            p.lineCapStyle = .round
            lakeStroke(p,lakeColor(0x1b1007),max(4,s*0.56))
            lakeStroke(p,lakeColor(0xffda90),max(2.1,s*0.29))
        }
    }
    private func idle(_ item:DockPiece)->NSImage{
        if let image=atRest[item.id]{return image}
        let base=artSide(item)
        let side=ceil(base*2)
        let w=renderer == nil ? base:side/2
        let image=NSImage(size:NSSize(width:w,height:w))
        if let b=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(side),pixelsHigh:Int(side),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),let ctx=NSGraphicsContext(bitmapImageRep:b) {
            NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=ctx
            ctx.cgContext.clear(.init(x:0,y:0,width:side,height:side))
            ctx.imageInterpolation = .high
            ctx.cgContext.scaleBy(x:side/w,y:side/w)
            art(item,.init(x:0,y:0,width:w,height:w),0)
            ctx.flushGraphics();NSGraphicsContext.restoreGraphicsState()
            b.size=image.size;image.addRepresentation(b)
        }
        image.cacheMode = .never
        atRest[item.id]=image;return image
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let a=track{removeTrackingArea(a)}
        let a=NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.mouseMoved,.inVisibleRect,.enabledDuringMouseDrag],owner:self,userInfo:nil)
        addTrackingArea(a);track=a
    }
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    func index(_ point:NSPoint)->Int {
        guard bounds.contains(point),!tools.isEmpty else{return -1}
        return max(0,min(tools.count-1,Int((point.x-bar.minX-margin)/cell)))
    }
    func hover(_ i:Int) {
        guard i != selected else{return}
        selected=i;hint?(i);animate()
    }
    func location(_ event:NSEvent)->Int{index(convert(event.locationInWindow,from:nil))}
    override func mouseMoved(with e:NSEvent){hover(location(e))}
    override func mouseEntered(with e:NSEvent){hover(location(e))}
    override func mouseExited(with e:NSEvent){hover(-1)}
    override func mouseDragged(with e:NSEvent){
        if abs(e.locationInWindow.x-dragStart.x)>6 && down>=0{moved=true}
        hover(location(e))
    }
    override func mouseDown(with e:NSEvent){
        if e.modifierFlags.contains(.control){rightMouseDown(with:e);return}
        dragStart=e.locationInWindow;moved=false
        down=location(e);hover(down);animate()
    }
    override func mouseUp(with e:NSEvent){
        let i=location(e),a=down
        down = -1;animate()
        guard tools.indices.contains(a),tools.indices.contains(i) else{return}
        if a==i{hover(-1);choose?(tools[i]);return}
        if moved{
            guard case .program(let from)=tools[a], case .program(let dest)=tools[i], from.pinned,dest.pinned else{return}
            let apps=tools.compactMap{p->String? in if case .program(let app)=p{return app.id};return nil}
            if let start=apps.firstIndex(of:from.id),let end=apps.firstIndex(of:dest.id),start != end{
                hover(-1);rearrange?(from,end-start)
            }
        }
    }
    override func rightMouseDown(with e:NSEvent){
        let i=location(e);hover(-1)
        if tools.indices.contains(i){rightClick?(tools[i],self,NSPoint(x:slot(i).midX,y:bounds.maxY+3))}
    }
    private func droppedApp(_ info:NSDraggingInfo)->URL?{
        let paths=info.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL]
        guard let paths=paths, paths.count==1,paths[0].pathExtension.lowercased()=="app" else{return nil}
        return paths[0]
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{
        droppedApp(sender)==nil ? []:.copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        guard let url=droppedApp(sender) else{return false};addApp?(url);return true
    }
    private func animate(){
        needsDisplay=true
        if reduce{_ = step(0,instant:true);return}
        guard timer==nil else{return}
        last=ProcessInfo.processInfo.systemUptime
        let t=Timer(timeInterval:1/60,repeats:true){[weak self] t in
            guard let s=self else{t.invalidate();return}
            let now=ProcessInfo.processInfo.systemUptime
            let done=s.step(max(0.005,min(now-s.last,0.1)));s.last=now
            s.needsDisplay=true
            if done{t.invalidate();s.timer=nil}
        }
        timer=t;RunLoop.main.add(t,forMode:.common)
    }
    @discardableResult func step(_ dt:CGFloat,instant:Bool=false)->Bool{
        var done=true
        func advance(_ x:CGFloat, _ target:CGFloat,_ rate:CGFloat)->CGFloat{
            let v=target+(x-target)*exp(-dt*rate)
            if instant || abs(v-target)<0.008{return target}
            done=false;return v
        }
        for i in tools.indices{
            let target:CGFloat=(i==selected || (tools[i] == .cabinet && folderOpen)) ? 1:0
            pose[i]=advance(pose[i],target,18)
            depression[i]=advance(depression[i],i==down ? 1:0,32)
        }
        return done
    }
    private func bezel(){
        let u=cell/100,frame=bar
        let rim=lakePath(frame,12*u)
        lakeShadow(12*u,-8*u,lakeColor(0x140703,0.84)){
            lakeColor(0x1b0c03).setFill();rim.fill()
        }
        lakeStroke(rim,lakeColor(0x1a0c04),3*u)
        lakeGradient(rim,[0xffe092,0x9c571e,0x4e2510,0x45200b,0xac6622,0x562400])
        func inset(_ n:CGFloat)->NSRect{frame.insetBy(dx:n*u,dy:n*u)}
        let wood=lakePath(inset(2.6),10*u)
        lakeGradient(wood,[0xba7938,0x743617,0x412115,0x6c3817,0x321813])
        lakeStroke(wood,lakeColor(0x4b1d04),1.5*u)
        let liner=lakePath(inset(7.1),7*u)
        lakeColor(0x261713).setFill();liner.fill()
        lakeStroke(liner,lakeColor(0xf1b05c,0.65),1.1*u)
        for side in [-1,1]{
            let y=side<0 ? frame.minY+3*u:frame.maxY-4.2*u
            let rail=NSBezierPath(roundedRect:.init(x:frame.minX+14*u,y:y,width:frame.width-28*u,height:2.7*u),xRadius:u,yRadius:u)
            lakeGradient(rail,side>0 ? [0xffeda1,0xfad279,0xa15813]:[0xcf8133,0xb86a29,0x552800])
            for j in 1...19 {
                let x=frame.minX+CGFloat((j*47)%97)*frame.width/98
                guard x>frame.minX+19*u,x<frame.maxX-40*u else{continue}
                lakeColor(0x3b1405,0.34).setFill()
                NSRect(x:x,y:y+(side>0 ? -2.25:3.2)*u,width:CGFloat((j*13)%31+2)*u,height:u*0.7).fill()
            }
        }
    }
    private func corners(){
        guard let cg=NSGraphicsContext.current?.cgContext else{return}
        for (x,y,sx,sy) in [(bar.minX,bar.maxY,1.0,-1.0),(bar.maxX,bar.maxY,-1.0,-1.0),
                            (bar.minX,bar.minY,1.0,1.0),(bar.maxX,bar.minY,-1.0,1.0)] {
            cg.saveGState();cg.translateBy(x:x,y:y);cg.scaleBy(x:sx*cell/100,y:sy*cell/100)
            let p=NSBezierPath();p.move(to:.init(x:12,y:-1))
            for (a,b) in [(24,0),(20,7),(16,7),(7,16),(7,20),(0,24),(-1,12)]{p.line(to:.init(x:a,y:b))}
            p.close()
            lakeStroke(p,lakeColor(0x431d09),2.6)
            lakeGradient(p,sy<0 ? [0xffefac,0xc1721d,0xffdd79,0x6f3003,0xe69c33]:[0xffcf53,0x9d4706,0xe49028,0x763b0f],angle:45)
            lakeStroke(p,lakeColor(0xffdf7f,0.80),0.8)
            let rivet=NSBezierPath(ovalIn:.init(x:5.9,y:5.9,width:4.4,height:4.4))
            lakeStroke(rivet,lakeColor(0x672600),1.8);lakeGradient(rivet,[0xfffce0,0xffc454,0x9d4907])
            cg.restoreGState()
        }
    }

    private func isActive(_ tool:DockPiece) -> Bool {
        tool.active || (atHome && tool == .home) || (folderOpen && tool == .cabinet)
    }

    override func draw(_ dirtyRect:NSRect){
        guard !tools.isEmpty else{return}
        if let renderer {
            renderer.bezel(bar,cell:cell)
        } else {bezel()}
        let u=cell/100
        for i in tools.indices{
            let tool=tools[i]
            let active=isActive(tool)
            if let renderer {
                renderer.bay(slot(i),phase:pose[i],active:active,divider:tool == .home && i>0)
                continue
            }
            let r=slot(i),p=lakePath(r.insetBy(dx:0.8*u,dy:0.8*u),7*u)
            lakeGradient(p,[0x935832,0x462619,0x874824])
            lakeStroke(p,lakeColor(0x210f09),2.3*u)
            let bg=lakePath(r.insetBy(dx:2.8*u,dy:2.8*u),6*u)
            lakeGradient(bg,[0x190f0b,0x31221a,0x483022,0x30221a,0x1a110c])
            lakeStroke(bg,lakeColor(0x100806),1.2*u)
            if i==selected || active{
                let amount:CGFloat = i==selected ? 1:0.68
                lakeColor(0xf99709,0.11*amount).setFill();bg.fill()
                let p=lakePath(r.insetBy(dx:2*u,dy:2*u),8*u)
                lakeShadow(9*u,0,lakeColor(0xff7700,amount)){lakeStroke(p,lakeColor(0xff6d00,amount),5.0*u)}
                lakeStroke(p,lakeColor(0xffbd20,amount),3.2*u);lakeStroke(p,lakeColor(0xfff8ac,amount),1.65*u)
            }
        }
        if renderer==nil{corners()}
        NSGraphicsContext.current?.imageInterpolation = .high
        for i in tools.indices {
            let r=slot(i),v=pose[i],pressed=depression[i]
            let s=artSide(tools[i])+cell*(reduce ? 0 : 0.07*v-0.068*pressed)
            let y=r.midY+u*(1.5+(reduce ? 0 : 4.7*v-4*pressed))
            let rect=NSRect(x:r.midX-s/2,y:y-s/2,width:s,height:s)
            if v==0 && pressed==0{
                let image=idle(tools[i])
                if renderer != nil {
                    // Keep cached icon pixels aligned on Retina displays.
                    let x=(rect.minX*2).rounded()/2,y=(rect.minY*2).rounded()/2
                    image.draw(in:NSRect(origin:.init(x:x,y:y),size:image.size))
                } else {image.draw(in:rect)}
            }
            else{art(tools[i],rect,v)}
            if let renderer {
                let tool=tools[i]
                let active=isActive(tool)
                if tool.running || active {renderer.indicator(r,active:active)}
            } else if tools[i].running || (tools[i] == .cabinet && folderOpen) {
                let gem=NSBezierPath(roundedRect:NSRect(x:r.midX-7*u,y:r.minY+4.1*u,width:14*u,height:max(1.8,3.6*u)),xRadius:2*u,yRadius:2*u)
                lakeShadow(5*u,0,lakeColor(0x39fcd3)){lakeColor(0x83ffde).setFill();gem.fill()}
            }
        }
    }
}
private final class LakeAXButton:NSAccessibilityElement {
    var action:(()->Void)?
    var screenBounds:(()->NSRect)?
    override func accessibilityPerformPress()->Bool{action?();return true}
    override func accessibilityFrame()->NSRect{screenBounds?() ?? .zero}
}
