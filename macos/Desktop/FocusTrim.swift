import AppKit
import QuartzCore

// A non-interactive rim outside the front window. No screenshot, window titles,
// keyboard or Accessibility query. No panel exists until this effect is chosen.
struct TrimAnchor:Equatable {
    let number:Int
    let rect:CGRect
    static func locate(_ rows:[[String:Any]],pid:pid_t,top:CGFloat,screens:[CGRect],own:Int)->Self? {
        guard top>0,pid>0 else{return nil}
        for row in rows {
            guard let owner=row[kCGWindowOwnerPID as String] as? Int,owner != own,
                  row[kCGWindowLayer as String] as? Int==0,
                  (row[kCGWindowAlpha as String] as? Double ?? 1)>0.06,
                  let map=row[kCGWindowBounds as String] as? [String:Any],
                  let b=CGRect(dictionaryRepresentation:map as CFDictionary),
                  b.width.isFinite,b.height.isFinite,b.minX.isFinite,b.minY.isFinite,
                  b.width>36,b.height>36 else{continue}
            let rect=CGRect(x:b.minX,y:top-b.maxY,width:b.width,height:b.height)
            // Suppress popovers, dialogs, full-screen windows and other spaces.
            guard owner==Int(pid),let id=row[kCGWindowNumber as String] as? Int,id>0,
                  rect.width>=340,rect.height>=215,rect.width<=8192,rect.height<=8192,
                  (row[kCGWindowAlpha as String] as? Double ?? 1)>0.88,
                  screens.contains(where:{$0.insetBy(dx:6,dy:6).contains(rect)}) else{return nil}
            return Self(number:id,rect:rect)
        }
        return nil
    }
}

private final class TrimPanel:NSPanel {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
}

final class FocusTrim {
    private var panel:TrimPanel?
    private var anchor:TrimAnchor?
    private var gradient:CAGradientLayer?
    private var path:CAShapeLayer?
    private var last=[String]()
    private var next=0.0
    private let url=FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Blockdesk Workshop/AppColors/focus.json")
    func hide(){
        panel?.orderOut(nil)
        anchor=nil
    }
    func stop(){
        hide()
        panel=nil;gradient=nil;path=nil;last=[]
    }
    func reload(){
        let dark=NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        guard url.resolvingSymlinksInPath().path==url.path,
              let attr=try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),
              attr.isRegularFile==true,(attr.fileSize ?? 2048)<=1024,
              let bytes=try? Data(contentsOf:url),bytes.count<=1024,
              let payload=try? JSONDecoder().decode([String:[String:String]].self,from:bytes),
              let look=payload[dark ? "dark":"light"],
              let a=look["accent"],let b=look["signal"],let first=SceneColors.parse(a),
              let second=SceneColors.parse(b) else{if panel != nil{stop()};return}
        if last==[a,b]{return}
        last=[a,b]
        if panel==nil{
            let window=TrimPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            window.isOpaque=false;window.backgroundColor = .clear;window.hasShadow=false
            window.ignoresMouseEvents=true;window.hidesOnDeactivate=false
            window.collectionBehavior=[.transient,.ignoresCycle,.moveToActiveSpace]
            window.isReleasedWhenClosed=false;window.animationBehavior = .none
            window.level = .normal
            let content=NSView()
            content.wantsLayer=true;window.contentView=content
            let layer=CAGradientLayer(),mask=CAShapeLayer()
            mask.fillColor=nil;mask.lineWidth=1.7;mask.strokeColor=NSColor.white.cgColor
            layer.startPoint=CGPoint(x:0,y:1);layer.endPoint=CGPoint(x:1,y:0)
            layer.mask=mask;content.layer?.addSublayer(layer)
            panel=window;gradient=layer;path=mask
        }
        func tint(_ n:Int,_ alpha:CGFloat)->CGColor{
            NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:alpha).cgColor
        }
        gradient?.colors=[tint(first,0.9),tint(first,0.46),tint(second,0.85)]
    }
    func update(_ time:Double,allowed:Bool){
        guard let panel else{return}
        guard allowed else{if anchor != nil{hide()};return}
        guard time>=next else{return}
        let info=ProcessInfo.processInfo
        next=time+(info.isLowPowerModeEnabled ? 0.5:0.20)
        guard GateSession.current == .desktop,!info.isLowPowerModeEnabled,
              info.thermalState != .critical, info.thermalState != .serious,
              NSEvent.pressedMouseButtons==0,let active=NSWorkspace.shared.frontmostApplication,
              active.activationPolicy == .regular,active.processIdentifier != getpid(),
              let top=NSScreen.screens.first?.frame.maxY,
              let rows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]],
              let target=TrimAnchor.locate(rows,pid:active.processIdentifier,top:top,
                  screens:NSScreen.screens.map(\.frame),own:Int(getpid())) else{if anchor != nil{hide()};return}
        guard anchor != target || !panel.isVisible else{return}
        anchor=target
        let rect=target.rect.insetBy(dx:-3,dy:-3)
        CATransaction.begin();CATransaction.setDisableActions(true)
        panel.setFrame(rect,display:false)
        let bounds=CGRect(origin:.zero,size:rect.size)
        gradient?.frame=bounds
        path?.frame=bounds
        path?.contentsScale=panel.backingScaleFactor
        let radius:CGFloat
        if #available(macOS 26.0,*){radius=18}else{radius=12}
        path?.path=CGPath(roundedRect:bounds.insetBy(dx:1.5,dy:1.5),cornerWidth:radius,cornerHeight:radius,transform:nil)
        CATransaction.commit()
        // Place BELOW the frontmost window. The inner panel stays fully transparent.
        panel.order(.below,relativeTo:target.number)
    }
}
