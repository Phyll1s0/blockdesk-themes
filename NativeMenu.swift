import AppKit

/// The status item belongs to the real macOS menu bar. Only the accent beneath
/// it is a panel, deliberately limited to the last three points of the row.
enum NativeMark {
    static func caption(_ s:Skin)->String{
        if s.source==Skin.lake.source{return "湖畔"}
        if s.source==Skin.orbit.source{return "空间站"}
        if s.source==Skin.sixth?.source{return "六分街"}
        return String(s.name.prefix(4))
    }
    static func badge(_ s:Skin)->NSImage{
        let image=NSImage(size:NSSize(width:26,height:20),flipped:false){rect in
            let chip=lakePath(rect.insetBy(dx:0.5,dy:0.5),s.tape ? 3:5)
            lakeColor(s.base).setFill();chip.fill()
            lakeStroke(chip,lakeColor(s.accent,0.8),0.8)
            HeaderArt.emblem(in:.init(x:3.5,y:0.5,width:19,height:19),skin:s)
            return true
        }
        image.isTemplate=false;image.accessibilityDescription=s.name+" · 景匣菜单"
        return image
    }
    static func drawEdge(_ r:NSRect,_ s:Skin){
        guard let g=NSGraphicsContext.current?.cgContext,r.width>20 else{return}
        g.saveGState();defer{g.restoreGState()}
        g.clip(to:r);g.translateBy(x:r.minX,y:r.minY)
        let width=r.width
        func bar(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ tint:Int,_ alpha:CGFloat=1){
            lakeColor(tint,alpha).setFill();NSRect(x:x,y:y,width:w,height:h).fill()
        }
        func slash(_ x:CGFloat,_ w:CGFloat,_ tint:Int){
            let p=NSBezierPath();p.move(to:.init(x:x,y:0))
            p.line(to:.init(x:x+3,y:3));p.line(to:.init(x:x+3+w,y:3));p.line(to:.init(x:x+w,y:0));p.close()
            lakeColor(tint).setFill();p.fill()
        }
        bar(0,0,width,2,s.base)
        if s.tape{
            let edge=round(min(280,width*0.216))
            bar(0,0,width,3,0x101116)
            bar(0,0,edge,3,s.accent)
            bar(width-edge*0.68,0,edge*0.68,3,s.signal)
            bar(edge+60,0.5,max(0,width-edge*1.68-120),0.8,s.accent,0.58)
            for i in 0..<7{
                let k=CGFloat(i)*7
                slash(edge+1+k,4,i<5 ? s.accent:s.signal)
                slash(width-edge*0.68-8-k,4,i<5 ? s.signal:s.accent)
                if i<4{slash(8+k,2,s.base)}
            }
        }else if s.modern{
            NSGradient(colors:[lakeColor(s.accent),lakeColor(s.accent,0.53),lakeColor(s.signal),
                               lakeColor(s.accent,0.53),lakeColor(s.accent)])?.draw(in:.init(x:0,y:0,width:width,height:1.5),angle:0)
            for x in [CGFloat(0),width-118]{bar(x,0,118,3,s.accent)}
            for i in 0..<5{
                let k=CGFloat(i)*6
                slash(122+k,3,s.accent);slash(width-128-k,3,s.accent)
            }
            bar(width/2-24,0,48,2.5,s.signal)
        }else{
            bar(0,0,width,3,0x402010)
            bar(0,1,width,1.1,0xffcd79)
            for x in [CGFloat(0),width-72]{
                bar(x,0,72,3,0xc38135);bar(x,1,72,1.5,0xffdf92)
            }
            for i in 0..<3{
                slash(76+CGFloat(i)*7,3,0xffefc0)
                slash(width-82-CGFloat(i)*7,3,0xffefc0)
            }
        }
    }
}

private final class EdgeView:NSView{
    private let skin=Skin.current
    override func draw(_ dirty:NSRect){NativeMark.drawEdge(bounds,skin)}
}
final class NativeEdge:NSPanel{
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    override func constrainFrameRect(_ r:NSRect,to screen:NSScreen?)->NSRect{r}
    static func layout(frame:NSRect,visible:NSRect,cutout:CGFloat)->NSRect?{
        let row=frame.maxY-visible.maxY
        guard row>=18,row<=64,row>cutout else{return nil}
        // The last point may be the native menu shadow. Leave it to AppKit.
        return NSRect(x:frame.minX,y:visible.maxY+1,width:frame.width,height:3)
    }
    init(rect:NSRect){
        super.init(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;isOpaque=false;backgroundColor = .clear;hasShadow=false
        isMovable=false;ignoresMouseEvents=true;hidesOnDeactivate=false;animationBehavior = .none
        level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenNone]
        isExcludedFromWindowsMenu=true
        contentView=EdgeView(frame:.init(origin:.zero,size:rect.size))
        setAccessibilityElement(false)
        setFrame(rect,display:false)
    }
}

final class NativeMenuStyle {
    private var lines=[NativeEdge]()
    private var lastSkin:Data?
    private var lastEnabled:Bool?
    func sync(_ status:NSStatusItem,enabled:Bool,workshopVisible:Bool){
        let s=Skin.current
        if lastSkin != s.source || lastEnabled != enabled{
            hide()
            lastSkin=s.source;lastEnabled=enabled
            status.length = enabled ? NSStatusItem.variableLength:24
            if let b=status.button{
                b.imagePosition = .imageOnly
                b.imageScaling = .scaleNone
                b.image=enabled ? NativeMark.badge(s):NSImage(systemSymbolName:"house.fill",accessibilityDescription:"景匣桌面")
                b.toolTip=s.name+" · 点此进入景匣桌面或更换主题"
                b.setAccessibilityLabel(s.name+" · 景匣菜单")
            }
        }
        guard enabled,!workshopVisible else{hide();return}
        let frames=NSScreen.screens.compactMap{NativeEdge.layout(frame:$0.frame,visible:$0.visibleFrame,cutout:$0.safeAreaInsets.top)}
        guard lines.map({$0.frame}) != frames else{return}
        hide()
        lines=frames.map{NativeEdge(rect:$0)}
        for p in lines{p.orderFrontRegardless()}
    }
    func hide(){for p in lines{p.orderOut(nil)};lines.removeAll()}
}
