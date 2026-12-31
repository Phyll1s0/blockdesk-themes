import AppKit

// Independent non-activating panels. All transparent space used by labels is
// in a separate click-through window, so app windows keep their input focus.
final class RailPanel:NSPanel {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect{frameRect}
    init(_ name:String){
        super.init(contentRect:.init(x:0,y:0,width:1,height:1),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title=name;isReleasedWhenClosed=false
        isOpaque=false;backgroundColor = .clear
        hidesOnDeactivate=false;isFloatingPanel=true;becomesKeyOnlyIfNeeded=true
        level = .floating
        collectionBehavior=[.canJoinAllSpaces,.canJoinAllApplications,.stationary,.ignoresCycle,.fullScreenAuxiliary]
        isMovable=false;acceptsMouseMovedEvents=true;hasShadow=true
        animationBehavior = .none
        isExcludedFromWindowsMenu=true
    }
}
private final class RailHint:NSView{
    var name=""
    override func draw(_ dirtyRect:NSRect){
        NSColor.clear.setFill();bounds.fill(using:.copy)
        lakeHint(name,center:NSPoint(x:bounds.midX,y:bounds.midY),size:13)
    }
}

final class WorkRail {
    let shelf=LakeShelf(frame:.zero)
    private var trigger=EdgeTrigger()
    private var menuOpen=false
    private var home=false
    private var target=NSRect.zero
    private var onStage=false
    private let panel=RailPanel("景匣常驻 Dock")
    private let floatingHint=RailPanel("工具名称")
    private let bubble=RailHint(frame:.zero)
    private(set) var display:NSScreen
    var labels:[String:String]=[:]
    var showing:Bool{onStage}
    var rect:NSRect{panel.frame}
    var window:NSWindow{panel}
    init(screen:NSScreen) {
        display=screen
        panel.setFrame(.init(x:screen.frame.midX,y:screen.frame.minY,width:80,height:80),display:false)
        panel.contentView=shelf
        shelf.autoresizingMask=[.width,.height]
        floatingHint.contentView=bubble
        floatingHint.level=NSWindow.Level(rawValue:NSWindow.Level.floating.rawValue+1)
        floatingHint.hasShadow=false;floatingHint.ignoresMouseEvents=true
        floatingHint.setAccessibilityElement(false)
        shelf.hint={ [weak self] i in self?.hint(i) }
    }
    private func hint(_ i:Int){
        guard shelf.tools.indices.contains(i),panel.isVisible else{floatingHint.orderOut(nil);return}
        let t=shelf.tools[i]
        let name=labels[t.id] ?? t.name
        bubble.name=name
        let r=panel.convertToScreen(shelf.convert(shelf.slot(i),to:nil))
        let width=min(510,max(112,ceil((name as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:14,weight:.semibold)]).width)+64))
        let f=display.frame
        let x=min(f.maxX-width-2,max(f.minX+2,r.midX-width/2))
        floatingHint.setFrame(NSRect(x:round(x),y:panel.frame.maxY+1,width:width,height:52),display:true)
        bubble.needsDisplay=true;floatingHint.orderFrontRegardless()
    }
    func refresh(_ list:[LakeApp], screen:NSScreen, size:CGFloat, active:Bool, cabinet:Bool, force:Bool=false,system:Bool=false,mirrored:Bool=false){
        display=screen
        home=active
        let f=screen.frame
        let available=DockScale.available(f.width,system:system)
        shelf.reduce=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        shelf.configure(list,available:available,requested:size,folded:false,system:system,mirrored:mirrored)
        shelf.atHome=active;shelf.folderOpen=cabinet
        let w=shelf.frame.width,h=shelf.frame.height
        // If the native Dock has been brought back manually, avoid covering it.
        let inset=max(0,screen.visibleFrame.minY-f.minY)
        let y=f.minY+(inset>12 ? inset:0)+6
        let x=f.midX-w/2
        let dest=NSRect(x:round(x),y:round(y),width:w,height:h)
        if target != dest{
            target=dest
            shelf.hover(-1);panel.setFrame(dest,display:true)
            shelf.frame=NSRect(origin:.zero,size:dest.size)
        }
        poll(NSEvent.mouseLocation,ProcessInfo.processInfo.systemUptime)
        if force && onStage{panel.orderFrontRegardless()}
    }
    func poll(_ point:NSPoint,_ time:TimeInterval) {
        guard !target.isEmpty else{return}
        let keep=menuOpen || (onStage && NSEvent.pressedMouseButtons != 0)
        let wanted=trigger.update(now:time,point:point,screen:display.frame,bar:target,atHome:home,locked:keep)
        if wanted != onStage {reveal(wanted)}
    }
    func dismiss(){
        trigger.dismiss()
        reveal(false)
    }
    func summon(){
        trigger.summon(now:ProcessInfo.processInfo.systemUptime)
        reveal(true)
    }
    private func reveal(_ visible:Bool){
        guard onStage != visible else{return}
        onStage=visible
        if !visible{
            shelf.hover(-1);floatingHint.orderOut(nil)
            // Remove the hit region immediately, including during the fade.
            panel.ignoresMouseEvents=true
            if shelf.reduce {panel.orderOut(nil);return}
            NSAnimationContext.runAnimationGroup({ c in
                c.duration=0.095
                panel.animator().alphaValue=0
            },completionHandler:{ [weak self] in
                guard let s=self,!s.onStage else{return}
                s.panel.orderOut(nil)
            })
        }else{
            panel.ignoresMouseEvents=false
            panel.alphaValue=shelf.reduce ? 1:0.16
            panel.setFrame(target,display:true)
            panel.orderFrontRegardless()
            if !shelf.reduce{
                // Animate the drawing layer only. The panel and its click area
                // stay inside the screen throughout the transition.
                let slide=CABasicAnimation(keyPath:"transform.translation.y")
                slide.fromValue = -6;slide.toValue=0;slide.duration=0.13
                slide.timingFunction=CAMediaTimingFunction(name:.easeOut)
                shelf.layer?.add(slide,forKey:"reveal")
                NSAnimationContext.runAnimationGroup{ c in
                    c.duration=0.13;c.timingFunction=CAMediaTimingFunction(name:.easeOut)
                    panel.animator().alphaValue=1
                }
            }
        }
    }
    func tick(){
        guard showing else{return}
        if let i=shelf.tools.firstIndex(where:{$0.artifact=="clock"}){
            shelf.secondHand=Date();shelf.setNeedsDisplay(shelf.slot(i).insetBy(dx:-2,dy:-3))
        }
        if shelf.selected >= 0 && !panel.frame.contains(NSEvent.mouseLocation){shelf.hover(-1)}
    }
    func hide(){
        onStage=false;trigger=EdgeTrigger()
        shelf.hover(-1);floatingHint.orderOut(nil);panel.orderOut(nil)
    }
    func popup(_ m:NSMenu, piece:DockPiece){
        let i=shelf.tools.firstIndex(where:{$0.id==piece.id}) ?? max(0,shelf.tools.count-1)
        shelf.hover(-1);hint(-1)
        let origin=NSPoint(x:max(0,shelf.slot(i).midX-m.size.width/2),y:shelf.bounds.maxY+m.size.height+3)
        menuOpen=true;defer{menuOpen=false}
        m.popUp(positioning:nil,at:origin,in:shelf)
    }
    deinit{hide()}
}
