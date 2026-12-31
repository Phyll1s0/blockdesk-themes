import AppKit

/// Transparent controls on the existing desktop, below normal application
/// windows. Nothing here orders a window, activates an app or polls the user.
@MainActor final class DesktopScene {
    nonisolated init(){}
    private(set) weak var canvas:WorldCanvas?
    private var size:WorldHUDSize?
    private var favorites=[LakeApp]()
    private var hidden=false

    func detach(){
        canvas?.removeFromSuperview()
        canvas=nil
        favorites=[]
        size=nil
    }

    func update(host:LakeWorld,frame:NSRect,theme:WorldTheme,phase:WorldPhase,
                inventory:WorldInventory,hasRail:Bool,dockHeight:CGFloat=0,perform:@escaping (WorldHit)->Void){
        guard inventory.showsDesktopHUD,frame.width>0,frame.height>0 else{detach();return}
        let fresh=canvas?.superview !== host || canvas?.theme.id != theme.id
        if fresh{
            detach()
            let view=WorldCanvas(theme:theme,inventory:inventory,systemDark:phase.dark)
            view.onDesktopHit=perform
            view.surface = .scene
            view.applied=true
            view.wantsLayer=true
            view.layer?.isOpaque=false
            view.setAccessibilityElement(true)
            view.setAccessibilityRole(.group)
            view.setAccessibilityLabel("桌面场景")
            view.unregisterDraggedTypes()
            view.frame=frame
            host.addSubview(view)
            canvas=view
            hidden=false
        }
        guard let c=canvas else{return}
        let current=inventory.favorites
        let resize=c.frame != frame
        if !fresh && !resize && c.automatic==phase && c.partyInPanel==hasRail &&
            c.desktopBottomInset==dockHeight && size==inventory.hudSize && current==favorites{return}
        if resize{c.frame=frame}
        size=inventory.hudSize
        favorites=current
        c.automatic=phase
        c.systemDark=phase.dark
        c.desktopBottomInset=dockHeight
        c.partyInPanel=hasRail
        c.sync()
    }
    func hideControls(_ hide:Bool) {
        guard let c=canvas else{return}
        hidden=hide
        c.surface=hide ? .scenery:.scene
        c.highlighted=nil
        c.sync()
    }

    // Local events only, when the desktop itself is key. Never intercept
    // Escape, B, Tab or typing from another application.
    func handle(_ event:NSEvent)->Bool{
        guard let c=canvas,event.modifierFlags.intersection([.control,.option]).isEmpty else{return false}
        let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.modifierFlags.contains(.command){
            if key=="f" && !hidden {if !event.isARepeat{c.choose(.search)};return true}
            return false
        }
        if key=="h" || hidden && event.keyCode==53{
            if !event.isARepeat{hideControls(!hidden)}
            return true
        }
        if hidden{return false}
        let hit:WorldHit
        if event.keyCode==53 {hit = .menu}
        else if key=="b" || event.keyCode==11 {hit = .book}
        else if event.keyCode==48 {hit = .wheel}
        else if key=="m" {hit = .atlas}
        else if let number=Int(key),(1...WorldInventory.slots).contains(number){hit = .quick(number-1)}
        else{return false}
        if !event.isARepeat {c.choose(hit)}
        return true
    }
}
