import AppKit

/// terminate() only acknowledges delivery. Bind completion to the exact
/// instance captured at menu-open, including when another copy is launched.
final class DockQuit {
    enum Result:Equatable {case stopped, refused, waiting}
    private var pending=[pid_t:NSRunningApplication]()
    var timeout:TimeInterval=6
    func contains(_ target:NSRunningApplication)->Bool{pending[target.processIdentifier]==target}
    func request(_ target:NSRunningApplication,progress:@escaping ()->Void,
                 finish:@escaping (Result)->Void){
        let pid=target.processIdentifier
        guard pid>1,pid != getpid(),!contains(target) else{return}
        pending[pid]=target
        // Leave NSMenu's tracking loop before asking another app to show
        // save sheets. No force quit, repeated Apple Events or synthetic keys.
        DispatchQueue.main.async{[weak self] in
            guard let self,self.contains(target) else{return}
            func complete(_ result:Result){
                guard self.contains(target) else{return}
                self.pending.removeValue(forKey:pid)
                finish(result)
            }
            if target.isTerminated{complete(.stopped);return}
            let accepted=target.terminate()
            if target.isTerminated{complete(.stopped);return}
            guard accepted else{complete(.refused);return}
            let start=ProcessInfo.processInfo.systemUptime
            var reported=false
            let timer=Timer(timeInterval:0.12,repeats:true){timer in
                guard self.contains(target) else{timer.invalidate();return}
                let elapsed=ProcessInfo.processInfo.systemUptime-start
                if target.isTerminated {timer.invalidate();complete(.stopped)}
                else if elapsed>=self.timeout{timer.invalidate();complete(.waiting)}
                else if elapsed>0.48 && !reported{reported=true;progress()}
            }
            RunLoop.main.add(timer,forMode:.common)
        }
    }
}

/// Small click-through receipt. Never take focus from a document's Save
/// dialog, or leave a message visible when the desktop is locked.
final class DockReceipt {
    private let panel=RailPanel("景匣 · Dock 操作结果")
    private let text=NSTextField(labelWithString:"")
    private var dismissal:DispatchWorkItem?
    init(){
        panel.ignoresMouseEvents=true
        panel.level=NSWindow.Level(rawValue:NSWindow.Level.floating.rawValue+2)
        let view=NSView(frame:.zero)
        view.wantsLayer=true
        view.layer?.backgroundColor=lakeColor(0x101F34,0.96).cgColor
        view.layer?.cornerRadius=16
        view.layer?.borderWidth=1
        view.layer?.borderColor=lakeColor(0xECD3A2,0.94).cgColor
        text.font = .systemFont(ofSize:14,weight:.medium)
        text.textColor=lakeColor(0xFFFAEF)
        text.alignment = .center
        text.lineBreakMode = .byTruncatingMiddle
        view.addSubview(text)
        panel.contentView=view
    }
    func hide(){dismissal?.cancel();dismissal=nil;panel.orderOut(nil)}
    func show(_ value:String){
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main else{return}
        dismissal?.cancel()
        let area=screen.visibleFrame
        text.stringValue=value
        let width=min(area.width-40,ceil(text.intrinsicContentSize.width)+36)
        panel.setFrame(.init(x:floor(area.midX-width/2),y:floor(area.minY+min(area.height/3,154)),width:width,height:40),display:false)
        text.frame=NSRect(x:12,y:10,width:width-24,height:20)
        panel.orderFrontRegardless()
        NSAccessibility.post(element:panel,notification:.announcementRequested,
            userInfo:[.announcement:value,.priority:NSAccessibilityPriorityLevel.medium.rawValue])
        let job=DispatchWorkItem{[weak self] in self?.hide()}
        dismissal=job
        DispatchQueue.main.asyncAfter(deadline:.now()+2.65,execute:job)
    }
}
