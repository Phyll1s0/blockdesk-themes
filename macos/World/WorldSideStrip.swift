import AppKit

/// Shared in-window and desktop rail. Keep the same buttons while processes
/// change state, so mouse tracking, a pressed button and VoiceOver focus survive.
final class WorldSideStrip:NSView {
    enum Action:Equatable {
        case scene, app(LakeApp), fold, expand
        var label:String {
            switch self {
            case .scene:return "回到场景"
            case .app(let a):return (a.isRunning ? "切换到":"打开")+a.title
            case .fold:return "收起常用栏"
            case .expand:return "展开常用栏"
            }
        }
        var height:CGFloat {
            switch self {case .app:return 43;case .expand:return 48;default:return 28}
        }
    }
    var perform:((Action)->Void)?
    var context:((LakeApp,NSEvent,NSView)->Void)?
    private let icons=NSCache<NSString,NSImage>()
    private var items=[Action]()
    private var style:WorldPaint?
    private var buttons=[SideButton]()
    var isFolded:Bool{items == [.expand]}
    var count:Int{max(0,items.count-2)}
    override var isFlipped:Bool{true}
    static func size(apps:Int,folded:Bool)->NSSize {
        if folded {return NSSize(width:20,height:Action.expand.height)}
        return NSSize(width:48,height:2*Action.fold.height+CGFloat(min(4,max(0,apps)))*43+6)
    }

    /// True only if the outer shape or material may have changed.
    @discardableResult
    func update(theme:WorldTheme,phase:WorldPhase,apps:[LakeApp],folded:Bool)->Bool {
        let next:[Action]=folded ? [.expand]:[.scene]+apps.prefix(4).map{.app($0)}+[.fold]
        let repaint=style?.theme.id != theme.id || style?.theme.digest != theme.digest ||
            style?.theme.desktopID != theme.desktopID || style?.phase != phase
        if next==items && !repaint {return false}
        if repaint {style=WorldPaint(theme:theme,phase:phase)}
        let resize=items.count != next.count
        if resize {
            buttons.forEach{$0.removeFromSuperview()}
            buttons=next.indices.map { index in
                let button=SideButton(frame:.zero)
                button.title="";button.isBordered=false;button.bezelStyle = .regularSquare
                button.target=button;button.action = #selector(SideButton.clicked)
                button.fire={ [weak self] in
                    guard let self,self.items.indices.contains(index) else{return}
                    self.perform?(self.items[index])
                }
                button.secondary={ [weak self] event,view in
                    guard let self,self.items.indices.contains(index),case .app(let app)=self.items[index] else{return}
                    self.context?(app,event,view)
                }
                button.paint={ [weak self] r,hot in
                    guard let self,let style=self.style,self.items.indices.contains(index) else{return}
                    style.drawRailItem(self.items[index],in:r,hot:hot,icons:self.icons)
                }
                addSubview(button)
                return button
            }
            icons.countLimit=12
        }
        var y:CGFloat=folded ? 0:3
        let size=Self.size(apps:apps.count,folded:folded)
        for (index,action) in next.enumerated(){
            let button=buttons[index]
            if resize {button.frame=NSRect(x:0,y:y,width:size.width,height:action.height)}
            if resize || repaint || items[index] != action {
                button.toolTip=action.label
                button.setAccessibilityLabel(action.label)
                button.needsDisplay=true
            }
            y+=action.height
        }
        items=next
        if resize || repaint {needsDisplay=true}
        return resize || repaint
    }

    override func draw(_ dirtyRect:NSRect){
        NSColor.clear.setFill();bounds.fill(using:.copy)
        style?.drawRailBase(bounds,folded:isFolded)
    }
}

private extension WorldPaint {
    var industrialRail:Bool{theme.recipe?.interface?.rail == .rack}
    var railInk:NSColor{
        if industrialRail{return carbon}
        return lakeColor(0x0E1929).blended(withFraction:0.28,of:glass) ?? glass
    }
    var railLight:NSColor{
        if industrialRail{return marker}
        let seed=theme.illustrated(at:phase) ? brass:gem
        return seed.blended(withFraction:0.32,of:.white) ?? seed
    }
    func drawRailBase(_ bounds:NSRect,folded:Bool){
        let r=bounds.insetBy(dx:0.75,dy:0.75)
        let solid=NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let rim=NSColor.white.withAlphaComponent(industrialRail ? 0.26:0.22)
        if theme.hasHotbar(phase) {
            lakeColor(0x151617,solid ? 1:0.95).setFill();bounds.fill()
            slab(bounds.insetBy(dx:2,dy:2),lakeColor(0x4B4B47,solid ? 1:0.9))
        }else{
            box(r,railInk.withAlphaComponent(solid ? 1:0.91),rim,width:1,round:folded ? 10:industrialRail ? 13:19)
        }
        if !folded {
            let x=r.midX, y=r.minY+29
            line(x-10,y,x+10,y,rim,0.7)
            line(x-10,r.maxY-29,x+10,r.maxY-29,rim,0.7)
        }
    }

    func drawRailItem(_ action:WorldSideStrip.Action,in r:NSRect,hot:Bool,icons:NSCache<NSString,NSImage>){
        let tint=railLight
        switch action{
        case .app(let app):
            if theme.hasHotbar(phase) {
                slab(r.insetBy(dx:4,dy:0),lakeColor(hot ? 0x767866:0x3C3C38),inset:true,lit:app.active,edge:1.5)
            }else if hot || app.active {
                box(r.insetBy(dx:5,dy:2.5),NSColor.white.withAlphaComponent(hot ? 0.18:0.095),round:11)
            }
            let side:CGFloat=hot ? 35:33
            let tile=NSRect(x:r.midX-side/2,y:r.midY-side/2,width:side,height:side)
            if skin.appearance.bars?.appIcons=="theme"{item(app,in:tile,icons:icons)}
            else{image(originalIcon(app,icons),tile)}
            if app.active && !theme.hasHotbar(phase) {
                let mark=NSRect(x:2.5,y:r.midY-7,width:2.5,height:14)
                tint.setFill()
                NSBezierPath(roundedRect:mark,xRadius:1.25,yRadius:1.25).fill()
            }else if app.isRunning && !app.active {
                disk(4,r.midY,1.65,tint.withAlphaComponent(0.88))
            }
        case .scene,.fold,.expand:
            let symbol=action == .scene ? (industrialRail ? "tv":"arrow.uturn.backward") :
                (action == .fold ? "chevron.right":"chevron.left")
            let color=hot ? tint:NSColor.white.withAlphaComponent(0.86)
            self.symbol(symbol,r,action == .scene ? 13:11,color,.semibold)
        }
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
