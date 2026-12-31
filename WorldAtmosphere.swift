import AppKit

/// Draw only the pack's ambient lights. Let the normal view hierarchy handle
/// all clicks, keyboard input and accessibility.
final class WorldAtmosphere:NSView {
    private struct Current:Equatable{
        let id:String
        let frame:NSRect
        let phase:WorldPhase
        let light:NSRect?
    }
    private var current:Current?
    private weak var host:WorldCanvas?
    override func hitTest(_ point:NSPoint)->NSView?{nil}
    override func isAccessibilityElement()->Bool{false}
    init(canvas:WorldCanvas){
        host=canvas
        super.init(frame:canvas.bounds)
        wantsLayer=true
        layer?.masksToBounds=true
        layer?.opacity=0.66
        NotificationCenter.default.addObserver(self,selector:#selector(energyChanged),
            name:ProcessInfo.thermalStateDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(energyChanged),
            name:.NSProcessInfoPowerStateDidChange,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(energyChanged),
            name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
    }
    required init?(coder:NSCoder){nil}
    @objc private func energyChanged(){
        DispatchQueue.main.async{[weak self] in self?.refresh()}
    }
    func refresh(){
        guard let host,let layer,let panel=host.window,panel.isVisible,panel.isKeyWindow,
              panel.occlusionState.contains(.visible),host.busy.isEmpty,
              (host.surface == .scene || host.surface == .scenery),
              host.theme.skin.appearance.enabled,
              host.theme.recipe?.style("launcher",host.phase).motion != "none",
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              ![.serious,.critical].contains(ProcessInfo.processInfo.thermalState)
        else {stop();return}
        let scene=host.theme
        let phase=host.phase
        let image=WorldJourney.fit(scene.picture(phase).size,in:host.visibleBoard,cover:true)
        let light=SceneZone.defaultZones(scene.skin).first{$0.action == .light}.map{ spot -> NSRect in
            let v=host.rect(NSRect(x:image.minX+spot.x*image.width,y:image.minY+spot.y*image.height,
                                   width:spot.w*image.width,height:spot.h*image.height))
            return NSRect(x:v.minX,y:host.bounds.height-v.maxY,width:v.width,height:v.height)
        }
        let next=Current(id:scene.id,frame:host.bounds,phase:phase,light:light)
        if current==next{return}
        stop()
        current=next
        frame=host.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        SceneAtmosphere.install(on:layer,skin:host.skin,night:phase.dark,light:light,tuning:scene.skin.appearance.tuning)
        CATransaction.commit()
    }
    func stop(){
        if current != nil{layer?.sublayers=[];current=nil}
    }
}
