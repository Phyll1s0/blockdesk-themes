import AppKit

/// One trip from a scene to one application. A launch can spend several
/// seconds without a window. Only a transition from a visible window to
/// stable absence is a reason to return. An unknown sample never counts.
struct WorldReturn {
    enum Decision:Equatable { case wait, resume, cancel }
    let bundleID:String
    let started:TimeInterval
    private(set) var owner:pid_t?
    private(set) var sawWindow=false
    private var emptySince:TimeInterval?

    init(_ id:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        bundleID=id.lowercased()
        started=now
    }
    func accepts(_ id:String?,pid:pid_t)->Bool {
        pid>0 && bundleID==id?.lowercased() && (owner==nil || owner==pid)
    }
    mutating func sample(pid:pid_t,id:String?,hasWindow:Bool?,now:TimeInterval)->Decision {
        guard accepts(id,pid:pid) else{return .cancel}
        owner=pid
        if hasWindow==true {
            sawWindow=true
            emptySince=nil
            return .wait
        }
        guard sawWindow else{return now-started<20 ? .wait:.cancel}
        guard hasWindow==false else{emptySince=nil;return .wait}
        if let first=emptySince {return now-first>=0.32 ? .resume:.wait}
        emptySince=now
        return .wait
    }

    // Workspace and WindowServer can report the same quit in either order.
    // Never restore focus on an unconfirmed exit, even at the deadline.
    func quitDecision(terminated:Bool,hasWindow:Bool?,idle:Bool,last:Bool)->Decision {
        guard sawWindow else{return .cancel}
        if terminated && hasWindow==false && idle {return .resume}
        return last ? .cancel:.wait
    }

    /// No screen pixels, window titles, file paths or accessibility tree.
    /// Include covered windows on all displays of the active Space, including
    /// small document windows. Menu extras and fully transparent surfaces do
    /// not keep a scene waiting. A failed lookup is not an empty window list.
    static func hasWindow(_ rows:[[String:Any]]?,pid:pid_t)->Bool? {
        guard let rows,!rows.isEmpty,pid>0 else{return nil}
        var uncertain=false
        for row in rows {
            guard row[kCGWindowOwnerPID as String] as? Int == Int(pid),
                  row[kCGWindowLayer as String] as? Int == 0,
                  (row[kCGWindowAlpha as String] as? Double ?? 1)>0.01 else{continue}
            guard let map=row[kCGWindowBounds as String] as? [String:Any],
                  let frame=CGRect(dictionaryRepresentation:map as CFDictionary),
                  frame.width.isFinite,frame.height.isFinite else{uncertain=true;continue}
            if frame.width>2 && frame.height>2 {return true}
        }
        return uncertain ? nil:false
    }
}

/// The scene waits at desktop level. Restore keyboard focus only after a
/// last close/minimize in the foreground or a verified quit back to the
/// pre-scene app. A deliberate switch to another app ends the trip.
@MainActor final class WorldReturnWatch:NSObject {
    private var trip:WorldReturn
    private var timer:Timer?
    private let allowed:()->Bool
    private let finish:(WorldReturn.Decision)->Void
    private var active=false
    private let previous:NSRunningApplication?
    private var target:NSRunningApplication?
    private var checkingExit=false
    private var center:NotificationCenter {NSWorkspace.shared.notificationCenter}

    init(_ appID:String,previous:NSRunningApplication?,allowed:@escaping ()->Bool,finish:@escaping (WorldReturn.Decision)->Void) {
        trip=WorldReturn(appID)
        self.previous=previous
        self.allowed=allowed
        self.finish=finish
        super.init()
    }
    func start() {
        guard !active else{return}
        active=true
        center.addObserver(self,selector:#selector(activated(_:)),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        for event in [NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.willSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.screensDidSleepNotification] {
            center.addObserver(self,selector:#selector(interrupted),name:event,object:nil)
        }
        let interval:TimeInterval=ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.95:0.45
        let clock=Timer(timeInterval:interval,repeats:true){ [weak self] tick in
            MainActor.assumeIsolated {
                guard let self else{tick.invalidate();return}
                self.check()
            }
        }
        timer=clock
        clock.tolerance=0.08
        RunLoop.main.add(clock,forMode:.common)
        probeLaunch()
    }
    // The activation notification can precede the first document. A short
    // burst catches brief visits, including an already frontmost application.
    // Stop probing as soon as a real window has been seen.
    private func probeLaunch(){
        for delay in [0.055,0.15,0.30] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay){[weak self] in
                guard let self,self.active,!self.trip.sawWindow else{return}
                self.check()
            }
        }
    }
    func stop() {
        active=false
        timer?.invalidate()
        timer=nil
        center.removeObserver(self)
    }
    private func end(_ decision:WorldReturn.Decision) {
        guard active else{return}
        stop()
        finish(decision)
    }
    @objc private func interrupted(){end(.cancel)}
    @objc private func activated(_ note:Notification) {
        guard active,let app=note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else{return}
        if app.processIdentifier==getpid(){return}
        if checkingExit {
            if app != previous{end(.cancel)}
            return
        }
        guard trip.accepts(app.bundleIdentifier,pid:app.processIdentifier) else{switched(to:app);return}
        check()
        if !trip.sawWindow{probeLaunch()}
    }
    private var inputIdle:Bool{
        NSEvent.pressedMouseButtons==0 &&
            NSEvent.modifierFlags.intersection([.command,.option,.control]).isEmpty
    }
    private func visibleWindow(_ pid:pid_t)->Bool?{
        let rows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]]
        return WorldReturn.hasWindow(rows,pid:pid)
    }
    private func switched(to app:NSRunningApplication){
        // An accessory launcher is absent from the Cmd-Tab list. When an
        // app quits on last close, macOS can reactivate the pre-scene app
        // a few milliseconds BEFORE announcing the exit. Confirm both events.
        // The departing window may still be in the first WindowServer sample.
        guard trip.sawWindow,let target,trip.owner==target.processIdentifier,
              app==previous,allowed() else{end(.cancel);return}
        checkingExit=true
        verifyExit(of:target,restoring:app,attempts:4)
    }
    private func verifyExit(of target:NSRunningApplication,restoring app:NSRunningApplication,attempts:Int){
        DispatchQueue.main.asyncAfter(deadline:.now()+0.14){[weak self] in
            guard let self,self.active,self.checkingExit else{return}
            guard app.isActive,self.allowed(),NSWorkspace.shared.frontmostApplication==app
            else{self.end(.cancel);return}
            // A held Command key during Quit is common. Only allow a short
            // hand-off to the previous app and require confirmed termination.
            let terminated=target.isTerminated
            let visible=terminated ? self.visibleWindow(target.processIdentifier):nil
            let decision=self.trip.quitDecision(terminated:terminated,hasWindow:visible,
                                                idle:self.inputIdle,last:attempts==1)
            if decision == .wait {self.verifyExit(of:target,restoring:app,attempts:attempts-1)}
            else{self.end(decision)}
        }
    }
    private func check() {
        guard active,!checkingExit else{return}
        guard allowed() else{end(.cancel);return}
        let now=ProcessInfo.processInfo.systemUptime
        guard let app=NSWorkspace.shared.frontmostApplication,app.processIdentifier != getpid() else{
            if now-trip.started>20 {end(.cancel)}
            return
        }
        let pid=app.processIdentifier
        // A nonactivating shortcut leaves the previous app in front while
        // Launch Services starts its replacement. Do not cancel that launch.
        if trip.owner==nil,app==previous,!trip.accepts(app.bundleIdentifier,pid:pid),now-trip.started<20{return}
        guard trip.accepts(app.bundleIdentifier,pid:pid) else{switched(to:app);return}
        if app.isTerminated{return}
        target=app
        let visible=visibleWindow(pid)
        let decision=trip.sample(pid:pid,id:app.bundleIdentifier,hasWindow:visible,now:now)
        switch decision {
        case .wait:break
        case .cancel:end(.cancel)
        case .resume:
            // Do not win a race with a click, a drag, Cmd-Tab or Spaces.
            guard inputIdle else{return}
            guard allowed(),app.isActive,!app.isHidden,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else{end(.cancel);return}
            end(.resume)
        }
    }
}
