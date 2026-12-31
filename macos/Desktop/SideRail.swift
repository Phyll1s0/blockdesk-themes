import AppKit

/// The scene's first four favorites, in their own nonactivating window.
/// A single narrow panel leaves the scroll bar at the right edge usable.
final class SceneSideRail {
    enum Action:Equatable {case scene, app(LakeApp), fold, expand}
    private let panel=RailPanel("景匣 · 常用应用")
    private let strip=SideStrip(frame:.zero)
    private let icons=NSCache<NSString,NSImage>()
    private var items=[Action]()
    private var themeID:String?
    private var phase:WorldPhase?
    var perform:((Action)->Void)?
    var context:((LakeApp,NSEvent,NSView)->Void)?
    var isVisible:Bool{panel.isVisible}
    var isFolded:Bool{items == [.expand]}
    var count:Int{items.filter{if case .app=$0{return true};return false}.count}
    var window:NSPanel{panel}

    init(){
        icons.countLimit=12
        panel.contentView=strip
        panel.hasShadow=true
        strip.setAccessibilityLabel("常用应用")
    }
    func hide(){
        if panel.isVisible {panel.orderOut(nil)}
    }
    func update(on screen:NSScreen,theme:WorldTheme,phase:WorldPhase,apps:[LakeApp],folded:Bool,front:Bool){
        let next:[Action]=folded ? [.expand]:[.scene]+apps.prefix(4).map{Action.app($0)}+[.fold]
        let area=screen.visibleFrame
        let width:CGFloat=folded ? 24:54
        let row:CGFloat=folded ? 55:32
        let height=folded ? row:2*row+CGFloat(next.count-2)*49+8
        let center=theme.illustrated(at:phase) ? area.maxY-area.height*0.382:area.midY
        let origin=max(area.minY,min(center-height/2,area.maxY-height))
        let rect=NSRect(x:floor(area.maxX-width-(folded ? 5:10)),y:floor(origin),width:width,height:height)
        guard area.contains(rect) else{hide();return}
        if panel.frame != rect {panel.setFrame(rect,display:false)}
        if next != items || themeID != theme.id || self.phase != phase {
            items=next
            themeID=theme.id
            self.phase=phase
            let style=WorldPaint(theme:theme,phase:phase)
            strip.paint=style
            strip.subviews.forEach{$0.removeFromSuperview()}
            var y:CGFloat=folded ? 0:4
            for action in next{
                let h:CGFloat
                let label:String
                switch action {
                case .scene:label="回到场景";h=row
                case .app(let app):label="打开"+app.title;h=49
                case .fold:label="收起常用栏";h=row
                case .expand:label="展开常用栏";h=row
                }
                let button=SideButton(frame:NSRect(x:0,y:y,width:width,height:h))
                button.title=""
                button.isBordered=false
                button.wantsLayer=true
                button.bezelStyle = .regularSquare
                button.target=button
                button.action = #selector(SideButton.clicked)
                button.toolTip=label
                button.setAccessibilityLabel(label)
                button.fire={ [weak self] in self?.perform?(action) }
                if case .app(let app)=action{
                    button.secondary={ [weak self] event,view in self?.context?(app,event,view) }
                }
                button.paint={ [weak self] r,hot in
                    guard let self else{return}
                    self.draw(action,in:r,hot:hot,style:style)
                }
                strip.addSubview(button)
                y+=h
            }
            strip.needsDisplay=true
            panel.invalidateShadow()
        }
        if !panel.isVisible || front {panel.orderFrontRegardless()}
    }
    private func draw(_ action:Action,in r:NSRect,hot:Bool,style:WorldPaint){
        if style.theme.recipe?.interface?.rail == .rack {
            switch action {
            case .app(let app):
                if style.theme.recipe?.interface?.scene == .transit {
                    style.rackBadge(app,at:.init(x:r.midX,y:r.midY),radius:hot ? 23:22,hot:hot,icons:icons)
                    return
                }
                let tile=r.insetBy(dx:5,dy:2.5)
                style.box(tile,hot ? style.marker:style.rubber,hot ? style.chalk:lakeColor(0x494B4E),round:13)
                style.item(app,in:tile.insetBy(dx:2,dy:2),icons:icons)
                if app.isRunning {
                    style.disk(tile.maxX-5,tile.maxY-5,4.5,style.pilot,style.carbon)
                }
            case .fold,.expand,.scene:
                let symbol=action == .scene ? "tv.fill":(action == .fold ? "chevron.right.2":"chevron.left.2")
                let pad=r.insetBy(dx:action == .expand ? 2:6,dy:3)
                let light=hot || action == .scene
                style.box(pad,light ? style.marker:style.rubber,round:10)
                style.symbol(symbol,pad,action == .scene ? 15:12,light ? style.carbon:style.chalk,.heavy)
            }
            return
        }
        if style.theme.illustrated(at:style.phase){
            switch action{
            case .app(let app):
                let x=r.midX,y=r.midY-2
                style.companionPortrait(app,center:.init(x:x,y:y),radius:hot ? 20:18.8,hot:hot,icons:icons)
                let bar=NSRect(x:x-13,y:y+19,width:26,height:2.5)
                style.box(bar.insetBy(dx:-1,dy:-1),style.skyInk.withAlphaComponent(0.76),round:2)
                style.box(bar,app.isRunning ? lakeColor(0x92E77A):style.ivory.withAlphaComponent(0.38),round:1)
            default:
                let folded=action == .expand
                let icon=action == .scene ? "arrow.uturn.backward":folded ? "chevron.left":"chevron.right"
                style.shadow(0.5,blur:2){
                    style.disk(r.midX,r.midY,folded ? 10:12,hot ? style.brass:style.ivory,style.menuInk.withAlphaComponent(0.34))
                    style.symbol(icon,r,folded ? 10:12,style.menuInk,.bold)
                }
            }
            return
        }
        let ivory=lakeColor(0xFFF7E1),gold=style.gem.blended(withFraction:0.3,of:ivory) ?? ivory
        switch action{
        case .app(let app):
            let radius:CGFloat=hot ? 21.5:20
            let base=NSRect(x:r.midX-radius,y:r.midY-radius,width:2*radius,height:2*radius)
            let path=NSBezierPath(ovalIn:base)
            (hot ? style.fill:lakeColor(0x0C1A30,0.84)).setFill()
            path.fill()
            lakeStroke(path,hot || app.active ? gold:ivory.withAlphaComponent(0.64),hot || app.active ? 2:1)
            style.item(app,in:base.insetBy(dx:3,dy:3),icons:icons)
            if app.isRunning{
                let dot=NSBezierPath(ovalIn:NSRect(x:r.midX+10,y:r.midY+11,width:7.5,height:7.5))
                lakeColor(0x71F0CC).setFill()
                dot.fill()
                lakeStroke(dot,lakeColor(0x10243B),1)
            }
        default:
            let symbol=action == .scene ? "arrow.uturn.backward":(action == .fold ? "chevron.right":"chevron.left")
            style.symbol(symbol,r,action == .scene ? 16:13,hot ? gold:ivory,.bold)
        }
    }
    deinit{hide()}
}

private final class SideStrip:NSView {
    var paint:WorldPaint?
    override var isFlipped:Bool{true}
    override func draw(_ dirtyRect:NSRect){
        NSColor.clear.setFill();bounds.fill(using:.copy)
        guard let style=paint else{return}
        let r=bounds.insetBy(dx:0.8,dy:0.8)
        if style.theme.recipe?.interface?.rail == .rack {
            style.box(r,style.carbon.withAlphaComponent(0.96),lakeColor(0x484A4C),width:1.5,round:min(16,r.width/2))
            if r.width>30 {
                style.hazard(.init(x:r.midX-11,y:r.maxY-6,width:22,height:4),ink:style.marker,step:6)
            }
            return
        }
        guard !style.theme.illustrated(at:style.phase) else{return}
        let base=lakeColor(0x0A1A31).blended(withFraction:0.22,of:style.base) ?? style.base
        let path=NSBezierPath(roundedRect:r,xRadius:r.width*0.5,yRadius:r.width*0.5)
        base.withAlphaComponent(0.91).setFill();path.fill()
        lakeStroke(path,style.gem.withAlphaComponent(0.88),1.2)
    }
}

private final class SideButton:NSButton {
    var fire:(()->Void)?
    var secondary:((NSEvent,NSView)->Void)?
    var paint:((NSRect,Bool)->Void)?
    private var area:NSTrackingArea?
    private var hot=false{didSet{needsDisplay=true}}
    override var isFlipped:Bool{true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let area {removeTrackingArea(area)}
        let next=NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil)
        area=next;addTrackingArea(next)
    }
    override func mouseEntered(with event:NSEvent){hot=true}
    override func mouseExited(with event:NSEvent){hot=false}
    override func rightMouseDown(with event:NSEvent){secondary?(event,self)}
    override func draw(_ dirtyRect:NSRect){paint?(bounds,hot || isHighlighted)}
    @objc func clicked(){fire?()}
}
