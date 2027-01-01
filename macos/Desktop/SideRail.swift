import AppKit

/// Only the desktop service creates a floating window. Trials embed the same strip.
final class SceneSideRail {
    typealias Action = WorldSideStrip.Action
    private let panel=RailPanel("景匣 · 常用应用")
    private let strip=WorldSideStrip(frame:.zero)
    var perform:((Action)->Void)? {
        get {strip.perform} set {strip.perform=newValue}
    }
    var context:((LakeApp,NSEvent,NSView)->Void)? {
        get {strip.context} set {strip.context=newValue}
    }
    var isVisible:Bool{panel.isVisible}
    var isFolded:Bool{strip.isFolded}
    var count:Int{strip.count}
    var window:NSPanel{panel}

    init(){
        panel.contentView=strip
        panel.hasShadow=true
        strip.setAccessibilityLabel("常用应用")
    }
    func hide(){
        if panel.isVisible {panel.orderOut(nil)}
    }
    func update(on screen:NSScreen,theme:WorldTheme,phase:WorldPhase,apps:[LakeApp],folded:Bool,front:Bool){
        let area=screen.visibleFrame
        let size=WorldSideStrip.size(apps:apps.count,folded:folded)
        let center=theme.illustrated(at:phase) ? area.maxY-area.height*0.382:area.midY
        let origin=max(area.minY,min(center-size.height/2,area.maxY-size.height))
        let rect=NSRect(x:floor(area.maxX-size.width-(folded ? 6:12)),y:floor(origin),width:size.width,height:size.height)
        guard area.contains(rect) else{hide();return}
        if panel.frame != rect {panel.setFrame(rect,display:false)}
        if strip.update(theme:theme,phase:phase,apps:apps,folded:folded){panel.invalidateShadow()}
        if !panel.isVisible || front {panel.orderFrontRegardless()}
    }
    deinit{hide()}
}
