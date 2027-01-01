import AppKit
import Carbon.HIToolbox
import ServiceManagement
import UniformTypeIdentifiers

private final class LakeDeskWindow:NSWindow {
    override var canBecomeKey:Bool{true}
    override var canBecomeMain:Bool{true}
    var handle:((NSEvent)->Bool)?
    override func sendEvent(_ e:NSEvent){
        if e.type == .keyDown && handle?(e)==true{return}
        super.sendEvent(e)
    }
}
private final class LakeChoice:NSObject{
    let body:()->Void
    init(_ f:@escaping ()->Void){body=f}
    @objc(runBlockdeskMenuItem:) func runChoice(_ sender:NSMenuItem){body()}
}
@discardableResult private func pick(_ name:String,in menu:NSMenu,_ action:@escaping ()->Void)->NSMenuItem{
    let target=LakeChoice(action)
    let m=NSMenuItem(title:name,action:#selector(LakeChoice.runChoice(_:)),keyEquivalent:"")
    m.representedObject=target;m.target=target;menu.addItem(m);return m
}

// Capture the process represented when the menu opens. A relaunch must
// never transfer this action to another instance, even if its PID is reused.
private func appendQuit(to menu:NSMenu, app:LakeApp, live:Bool, request:@escaping ()->Void){
    let reserved=["com.apple.finder","com.apple.dock","com.apple.systemuiserver","studio.blockdesk.workshop"]
    guard live, !reserved.contains(app.id.lowercased()) else{return}
    menu.addItem(.separator())
    let item=pick("退出",in:menu,request)
    item.toolTip="退出“"+app.title+"”"
    item.identifier=NSUserInterfaceItemIdentifier("blockdesk.quitApp")
}

// Exercise AppKit's actual target/action dispatch. "perform" would resolve
// to NSObject.performSelector: and silently lose actions from the menu.
func verifyMenuDispatch(){
    let sample=NSMenu()
    var callbacks=0
    let entry=pick("测试选项",in:sample){callbacks += 1}
    precondition(entry.action == NSSelectorFromString("runBlockdeskMenuItem:"))
    sample.performActionForItem(at:0)
    precondition(callbacks==1)
    let url=URL(fileURLWithPath:"/Applications/Sample.app")
    for (id,live,show) in [("example.sample",true,true),("example.sample",false,false),("com.apple.finder",true,false),("com.apple.dock",true,false),("studio.blockdesk.workshop",true,false)] {
        let target=LakeApp(id:id,title:"Sample",url:url,isRunning:live,pinned:true,active:false)
        let dock=NSMenu()
        var requested=0
        pick("打开",in:dock){}
        appendQuit(to:dock,app:target,live:live){requested += 1}
        precondition((dock.item(withTitle:"退出") != nil)==show)
        precondition(requested==0)
        if show{
            precondition(dock.items.last?.title=="退出")
            dock.performActionForItem(at:dock.numberOfItems-1)
            precondition(requested==1)
        }
    }
    print("PASS · Quit dispatch, running app, closed app, Finder, Dock and self")
    print("PASS · AppKit menu activation")
}

final class Workshop:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var mainWindow:LakeDeskWindow!
    private var world:LakeWorld!
    private var status:NSStatusItem!
    private let nativeMenu=NativeMenuStyle()
    private let focusTrim=FocusTrim()
    private var themedNative:Bool{!prefs.bool(forKey:"PlainSystemMenu")}
    private var loggingOut=false
    private var savedWallTargets:[String]{prefs.stringArray(forKey:"BackdropDisplays") ?? []}
    private var wallCache:[String:Data]=[:]
    private var cabinet:LakeCabinet?
    private var inventoryWindow:WorldWindow?
    private var inventoryAway=false
    private var managerPreview:NSRunningApplication?
    private var previewInFront:Bool {managerPreview?.isTerminated==false && managerPreview?.isActive==true}
    private var viewingInventory:Bool{inventoryWindow != nil && !inventoryAway}
    private var recipe:WorldRecipe?
    private var currentMoment:WorldPhase?
    private var worldTheme:WorldTheme?
    private var clockTimer:Timer?
    private var pointerTimer:Timer?
    private var sampling=DockSampling()
    private var locked=false
    // Capture the release that launched this process before its bundle can be replaced.
    private let launchInfo=Workshop.importerURL.flatMap { Bundle(url:$0) }?.infoDictionary
    private var tick=0
    private var keys=[Int:EventHotKeyRef]()
    private var receiver:EventHandlerRef?
    private var present=false, paused=false
    private var changingScreen=false
    private var lastFrame=NSRect.zero
    private var previous:NSRunningApplication?
    private let ws=NSWorkspace.shared
    private var quiet:Bool{ws.accessibilityDisplayShouldReduceMotion}
    private var gate=GateLatch()
    private var inventoryLatch=GateLatch()
    private var arrivalSequence=0
    private var inventoryEvent:String?
    private var preparedApps:[LakeApp]?
    private var loginLaunch=false
    private var sleepReasons=Set<Notification.Name>()
    private var motionEnabled:Bool{LiveDesign.value.appearance.enabled}
    private let menu=NSMenu()
    private var wallpaper:NSImage
    private var backLevel:NSWindow.Level{SceneWindowLevels.desktop}
    private let catalog:LakeCatalog
    private let quitRequest=DockQuit()
    private lazy var receipt=DockReceipt()
    private var items=[LakeApp]()
    private var rails=[WorkRail]()
    private let desktopScene=DesktopScene()
    private let sideRail=SceneSideRail()
    private let sideInventory=WorldInventory()
    private var sideTrip:WorldReturnWatch?
    private var sideDirty=true
    private let guardDock=DockSession()
    private let dockMirror=DockMirror()
    private var mirrorsDock:Bool{canUpdateBackdrop && prefs.bool(forKey:"MirrorDockApplications")}
    private let backdrop=MenuBackdrop()
    private var backingJob:DispatchWorkItem?
    private var matchMenu:Bool{prefs.bool(forKey:"MatchMenuBackdrop")}
    private var canUpdateBackdrop:Bool{!CommandLine.arguments.contains("--no-system-change")}
    private var enableDock=true
    private let prefs:UserDefaults
    private var alsoSecondary:Bool{prefs.bool(forKey:"BothScreens")}
    private var screens:[NSScreen]{
        let displays=NSScreen.screens
        return Array(displays.prefix(alsoSecondary ? displays.count:1))
    }
    init(image:NSImage,catalog:LakeCatalog=LakeCatalog(),preferences:UserDefaults = .standard){
        wallpaper=image;self.catalog=catalog;self.prefs=preferences
        super.init()
    }
    func applicationWillFinishLaunching(_ n:Notification){
        loginLaunch=LoginArrival.requested(NSAppleEventManager.shared().currentAppleEvent)
    }
    func applicationDidFinishLaunching(_ n:Notification){
        loginLaunch=loginLaunch || LoginArrival.requested(NSAppleEventManager.shared().currentAppleEvent)
        NSApp.setActivationPolicy(.accessory)
        prefs.register(defaults:["BothScreens":true])
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"house.fill",accessibilityDescription:"景匣桌面")
        status.button?.toolTip="景匣 · 桌面、常驻 Dock 与登录设置"
        status.menu=menu;menu.delegate=self
        if canUpdateBackdrop && CommandLine.arguments.contains("--match-menu"){prefs.set(true,forKey:"MatchMenuBackdrop")}
        if canUpdateBackdrop && !matchMenu{backdrop.restore()}
        ws.notificationCenter.addObserver(self,selector:#selector(sessionEnding),name:NSWorkspace.willPowerOffNotification,object:nil)
        if canUpdateBackdrop{
            for event in [GateLatch.lock,GateLatch.unlock]{
                DistributedNotificationCenter.default().addObserver(self,selector:#selector(lockChanged(_:)),
                    name:event,object:nil,suspensionBehavior:.deliverImmediately)
            }
        }
        dockMirror.onVerified={ [weak self] problem in
            guard let self,self.mirrorsDock else{return}
            self.refresh(true)
            if let problem {self.notifyDock(problem.localizedDescription)}
        }
        sideRail.perform={ [weak self] action in
            MainActor.assumeIsolated{self?.useSideRail(action)}
        }
        sideRail.context={ [weak self] app,event,view in
            guard let self,GateSession.current == .desktop else{return}
            NSMenu.popUpContextMenu(self.actions(for:app),with:event,for:view)
        }
        bindHotKeys()
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(previewChanged(_:)),name:WorldWindow.visibility,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(changedSkin(_:)),name:Skin.changed,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(reportMotion(_:)),name:DesktopMotion.request,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(syncMotion(_:)),name:DesktopMotion.changed,object:nil)
        locked=canUpdateBackdrop && GateSession.current == .locked
        for name in [NSWorkspace.didActivateApplicationNotification,NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didWakeNotification,NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didHideApplicationNotification,NSWorkspace.didUnhideApplicationNotification]{
            ws.notificationCenter.addObserver(self,selector:#selector(changed(_:)),name:name,object:nil)
        }
        ws.notificationCenter.addObserver(self,selector:#selector(motion),name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification,NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.notificationCenter.addObserver(self,selector:#selector(screenActivity(_:)),name:name,object:nil)
        }
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange,ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self,selector:#selector(motion),name:name,object:nil)
        }
        enableDock = !CommandLine.arguments.contains("--no-system-change") && !prefs.bool(forKey:"PreserveSystemDock")
        recipe=WorldRecipe.active(for:LiveDesign.base)
        configure()
        if !loginLaunch,CommandLine.arguments.contains("--enter-world"){
            MainActor.assumeIsolated{playSwitch()}
        }
        if enableDock{hideSystemDock(retry:true)}
        if loginLaunch{
            DispatchQueue.main.async{[weak self] in self?.showLoginArrival(retries:20)}
        }
        if canUpdateBackdrop && CommandLine.arguments.contains("--enable-login"){
            do{try DesktopLogin.setEnabled(true)}
            catch{NSLog("Desktop login item registration failed: %@",error.localizedDescription)}
        }
        let timer=Timer(timeInterval:1,repeats:true){[weak self] _ in self?.timeChanged()}
        timer.tolerance=0.09;clockTimer=timer;RunLoop.main.add(timer,forMode:.common)
        if !CommandLine.arguments.contains("--desktop") && Self.importerURL == nil {
            DispatchQueue.main.async{self.enter()}
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+1.4){[weak self] in
            guard let self=self else{return}
            self.refresh(true)
            if CommandLine.arguments.contains("--show-dock") && !self.paused{
                self.rails.forEach{$0.summon()}
            }
            self.report()
        }
    }
    private var canPollDock:Bool{
        mainWindow != nil && !paused && !locked && !loggingOut && sleepReasons.isEmpty && !viewingInventory
    }
    private func syncPointerClock(){
        if !canPollDock {
            pointerTimer?.invalidate()
            pointerTimer=nil
            sampling=DockSampling()
        } else if pointerTimer==nil {
            pollDock(at:DockSampling.movingHz)
        }
    }
    private func pollDock(at hz:Int){
        pointerTimer?.invalidate()
        let timer=Timer(timeInterval:1.0/Double(hz),repeats:true){ [weak self] timer in
            guard let self else{timer.invalidate();return}
            guard self.canPollDock else{self.syncPointerClock();return}
            let point=NSEvent.mouseLocation,now=ProcessInfo.processInfo.systemUptime
            self.rails.forEach{$0.poll(point,now)}
            self.focusTrim.update(now,allowed:!self.present)
            let next=self.sampling.rate(at:point,now:now,dragging:NSEvent.pressedMouseButtons != 0)
            if next != hz && timer.isValid {self.pollDock(at:next)}
        }
        timer.tolerance=0.006
        pointerTimer=timer
        RunLoop.main.add(timer,forMode:.common)
    }
    @objc private func previewChanged(_ note:Notification){
        guard canUpdateBackdrop,let raw=note.object as? String,let pid=pid_t(raw),pid>1,
              let app=NSRunningApplication(processIdentifier:pid),app.bundleIdentifier=="studio.scenepack.importer",
              let visible=note.userInfo?["shown"] as? Bool else{return}
        DispatchQueue.main.async{ [weak self] in
            guard let self else{return}
            self.managerPreview=visible ? app:nil
            if visible{self.sideRail.hide()}
            else{
                self.sideDirty=true
                self.refresh(true)
            }
        }
    }
    @objc private func changedSkin(_ n:Notification){
        DispatchQueue.main.async{[weak self] in
            guard let s=self,let next=SkinStore.get() else{return}
            if next.source==Skin.current.source && WorldRecipe.active(for:next)?.id==s.recipe?.id{return}
            s.activateSkin(next)
        }
    }
    private func activateSkin(_ new:Skin) {
        do{
            let scene=try new.picture()
            cabinet?.close();cabinet=nil
            // External switches must also dismiss a foreground view of the
            // previous scene. A switch started in that view owns its refresh.
            MainActor.assumeIsolated{inventoryWindow?.close(restore:false)}
            rails.forEach{$0.hide()};rails.removeAll()
            wallCache.removeAll()
            LiveDesign.select(new);wallpaper=scene
            let previous=worldTheme?.id
            recipe=WorldRecipe.active(for:new)
            if previous != (recipe?.id ?? SceneRevision.key(for:new)) {
                MainActor.assumeIsolated{GatePlayback.shared.stop()}
            }
            configure()
            if previous != worldTheme?.id {MainActor.assumeIsolated{playSwitch()}}
            NSLog("Lake theme applied (%@)",new.scene)
        }catch{warn(error.localizedDescription)}
    }
    private func selectSkin(_ new:Skin){
        do{try SkinStore.choose(new);if Skin.current.source != new.source{activateSkin(new)}}
        catch{warn(error.localizedDescription)}
    }
    private func importSkin(){
        let chooser=NSOpenPanel()
        chooser.title="装入景匣桌面主题";chooser.prompt="应用主题"
        chooser.allowedContentTypes=[UTType(filenameExtension:"blockskin") ?? .json,.json]
        chooser.canChooseDirectories=false;chooser.allowsMultipleSelection=false
        NSApp.activate(ignoringOtherApps:true)
        if chooser.runModal() == .OK, let file=chooser.url{
            do{selectSkin(try Skin.read(file))}catch{warn(error.localizedDescription)}
        }
    }
    @objc @MainActor private func sessionEnding(){
        loggingOut=true;backingJob?.cancel()
        syncPointerClock()
        stopSideTrip();sideRail.hide();receipt.hide()
        gate=GateLatch();GatePlayback.shared.stop()
    }
    private func syncNative(){
        guard let item=status else{return}
        nativeMenu.sync(item,enabled:themedNative && !paused)
    }
    private func wallID(_ screen:NSScreen)->String?{
        guard let n=screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber,
              let uuid=CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue() else{return nil}
        return CFUUIDCreateString(nil,uuid) as String
    }
    private func chooseWallDisplays(_ screens:[NSScreen]){
        let ids=screens.compactMap(wallID)
        guard !ids.isEmpty else{return}
        prefs.set(ids,forKey:"BackdropDisplays")
        prefs.set(true,forKey:"MatchMenuBackdrop")
    }
    private func updateBackdrop(interactive:Bool=false){
        backingJob?.cancel()
        guard canUpdateBackdrop,!loggingOut else{return}
        guard !paused,matchMenu else{backdrop.restore();return}
        if savedWallTargets.isEmpty,let primary=NSScreen.screens.first{chooseWallDisplays([primary])}
        let job=DispatchWorkItem{[weak self] in
            guard let s=self,!s.paused,s.matchMenu,!s.loggingOut else{return}
            var notices=Set<String>()
            for screen in NSScreen.screens {
                guard let uid=s.wallID(screen),s.savedWallTargets.contains(uid) else{
                    s.backdrop.restore(on:screen);continue
                }
                let size=screen.frame.size
                // Match the normal menu height even when a full-screen app hides it.
                let row=max(screen.safeAreaInsets.top+6,NSStatusBar.system.thickness+1,MenuTrim.height(for:screen))
                // A local day/night override is never a request to rewrite the system wallpaper.
                let night=Skin.current.nightImage != nil && SystemAppearance.isDark
                let key="\(uid)-\(Int(size.width))-\(Int(size.height))-\(Int(row))-\(night)"
                do{
                    let png:Data
                    if let saved=s.wallCache[key]{png=saved}
                    else{
                        let view=LakeWorld(size:size,picture:s.wallpaper)
                        view.menuHeight=row
                        view.night=night
                        png=try view.desktopBacking()
                        if s.wallCache.count>=5{s.wallCache.removeAll()}
                        s.wallCache[key]=png
                    }
                    try s.backdrop.present(png,on:screen)
                }catch{
                    NSLog("Workshop backdrop unchanged: %@",error.localizedDescription)
                    notices.insert(error.localizedDescription)
                }
            }
            if interactive && !notices.isEmpty{s.warn(notices.sorted().joined(separator:"\n"))}
        }
        backingJob=job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55,execute:job)
    }
    private func selectBackdrop(){
        guard canUpdateBackdrop else{return}
        if matchMenu{
            prefs.set(false,forKey:"MatchMenuBackdrop");prefs.removeObject(forKey:"BackdropDisplays")
            backingJob?.cancel();backdrop.restore();wallCache.removeAll()
        }else{
            chooseWallDisplays(NSScreen.screens)
            updateBackdrop(interactive:true)
        }
    }
    private func skinsMenu()->NSMenuItem{
        let top=NSMenuItem(title:"桌面风格",action:nil,keyEquivalent:"")
        let choices=NSMenu()
        for theme in [Skin.lake,Skin.orbit,Skin.sixth].compactMap({$0}) {
            let item=pick(theme.name,in:choices){[weak self] in self?.selectSkin(theme)}
            if theme.source == Skin.current.source {item.state = .on}
        }
        if let other=SkinStore.get("Custom"){
            let item=pick("自定义 · "+other.name,in:choices){[weak self] in self?.selectSkin(other)}
            if other.source == Skin.current.source{item.state = .on}
        }
        choices.addItem(.separator())
        pick("导入 .blockskin 主题…",in:choices){[weak self] in self?.importSkin()}
        if let prev=SkinStore.get("Previous"){
            pick("上一个风格 · "+prev.name,in:choices){[weak self] in self?.selectSkin(prev)}
        }
        if canUpdateBackdrop{
            choices.addItem(.separator())
            let sync=pick("系统墙纸跟随主题",in:choices){[weak self] in self?.selectBackdrop()}
            sync.state=matchMenu ? .on:.off
            sync.toolTip="同步目前连接的屏幕。锁屏背景由系统决定。关闭后恢复原图。"
        }
        top.submenu=choices;return top
    }
    private func hideSystemDock(retry:Bool=false){
        do{try guardDock.begin()}catch{
            if retry && NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").isEmpty{
                DispatchQueue.main.asyncAfter(deadline:.now()+4){[weak self] in
                    guard let self=self, self.enableDock, !self.paused else{return}
                    self.hideSystemDock()
                }
                return
            }
            enableDock=false
            let reason=error.localizedDescription
            NSLog("Lake dock preserved: %@",reason)
            DispatchQueue.main.async{[weak self] in self?.warn(reason+" 景匣 Dock 仍可使用，系统程序坞将保持原样。")}
        }
    }
    private func bindHotKeys(){
        var event=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let context=Unmanaged.passUnretained(self).toOpaque()
        let result=InstallEventHandler(GetApplicationEventTarget(),{_,e,ctx in
            guard let ctx=ctx,let e=e else{return OSStatus(eventNotHandledErr)}
            var id=EventHotKeyID()
            guard GetEventParameter(e,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)==noErr,id.signature==0x4C414B45 else{return OSStatus(eventNotHandledErr)}
            Unmanaged<Workshop>.fromOpaque(ctx).takeUnretainedValue().keyID(Int(id.id))
            return noErr
        },1,&event,context,&receiver)
        guard result==noErr else{return}
        for (i,code) in [kVK_ANSI_L,kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_D,kVK_ANSI_A].enumerated(){
            var key:EventHotKeyRef?
            let id=EventHotKeyID(signature:0x4C414B45,id:UInt32(i))
            if RegisterEventHotKey(UInt32(code),UInt32(controlKey|optionKey),id,GetApplicationEventTarget(),0,&key)==noErr{keys[i]=key}
        }
    }
    private func keyID(_ id:Int){
        if id==0{toggle();return}
        if paused{return}
        if id==5{fold();return}
        if id==6{showInventory();return}
        if items.indices.contains(id-1){open(items[id-1])}
    }
    private func makeRail(_ screen:NSScreen)->WorkRail{
        let rail=WorkRail(screen:screen)
        rail.shelf.choose={ [weak self,weak rail] item in
            guard let s=self, let dock=rail else{return}
            switch item{
            case .program(let app):s.open(app)
            case .cabinet:s.openFolder(FinderPlaces.desktop,on:dock.display)
            case .home:s.toggle()
            case .all:
                s.showInventory(on:dock.display)
            case .fold,.unfold:s.fold()
            }
        }
        rail.shelf.rightClick={ [weak self,weak rail] piece,_,_ in
            guard let s=self,let d=rail else{return}
            if case .program(let app)=piece{d.popup(s.actions(for:app),piece:piece)}
            else if case .cabinet=piece{
                let menu=NSMenu();s.addFinderPlaces(to:menu);d.popup(menu,piece:piece)
            }else{d.popup(s.appMenu(),piece:piece)}
        }
        rail.shelf.rearrange={ [weak self] app,offset in
            self?.editDock(.move(app,offset))
        }
        rail.shelf.addApp={ [weak self] url in self?.add(url) }
        return rail
    }
    private func showInventory(on screen:NSScreen?=nil){
        MainActor.assumeIsolated{presentInventory(on:screen)}
    }
    @MainActor private func presentInventory(on screen:NSScreen?,arrival:String?=nil,behindGate:Bool=false){
        guard !paused,let theme=worldTheme else{return}
        stopSideTrip()
        sideRail.hide()
        if let opened=inventoryWindow,opened.isVisible {
            if opened.isAway {
                opened.show(on:screen,behindGate:behindGate)
                inventoryEvent=arrival ?? "manual"
            }else if arrival==nil{opened.close()}
            return
        }
        cabinet?.close()
        focusTrim.hide()
        rails.forEach{$0.dismiss()}
        let url=Self.importerURL
        let engine=url.flatMap{Bundle(url:$0)}.flatMap{WorldEngine.bundled($0)}
        let controller=WorldWindow(theme:theme,engine:engine,catalog:catalog,allowSwitch:canUpdateBackdrop,prepared:arrival==nil ? nil:preparedApps)
        controller.allowReturn={ [weak self] in
            guard let self else{return false}
            return !self.paused && !self.loggingOut && self.sleepReasons.isEmpty && GateSession.current == .desktop
        }
        controller.onAwayChanged={ [weak self] away in
            guard let self else{return}
            self.inventoryAway=away
            self.syncPointerClock()
            if away{self.sideDirty=true;self.refresh(true)}
            else{
                self.sideRail.hide()
                self.focusTrim.hide()
                self.rails.forEach{$0.dismiss()}
            }
        }
        controller.onClose={ [weak self] in
            guard let self else{return}
            self.inventoryWindow=nil
            self.inventoryAway=false
            self.syncPointerClock()
            self.sideDirty=true
            self.refresh(true)
            if self.present && NSApp.isActive{self.mainWindow.makeKeyAndOrderFront(nil)}
        }
        if let url {
            controller.review={ file in
                let workspace=NSWorkspace.shared
                if let file {workspace.open([file],withApplicationAt:url,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)}
                else {workspace.openApplication(at:url,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)}
            }
        }
        inventoryWindow=controller
        syncPointerClock()
        controller.show(on:screen,behindGate:behindGate)
        inventoryEvent=arrival ?? "manual"
        preparedApps=nil
    }
    private func configure(){
        guard let screen=NSScreen.screens.first else{return}
        let f=screen.frame
        let base=LiveDesign.value.rendering(LiveDesign.base)
        let visual=WorldTheme(skin:base,recipe:recipe,scene:wallpaper)
        if worldTheme?.id != visual.id {
            stopSideTrip()
            sideRail.hide()
            if let previous=worldTheme,visual.recipe?.start != nil {
                sideInventory.seedWheel(from:previous.id,to:visual.id)
            }
            sideInventory.update([],theme:visual.id,start:visual.recipe?.start)
            sideDirty=true
        }
        worldTheme=visual
        let dark=canUpdateBackdrop ? SystemAppearance.isDark : (world?.night ?? false)
        let moment=visual.automaticPhase(systemDark:dark)
        currentMoment=moment
        if recipe != nil {Skin.current=visual.rendering(moment)}
        lastFrame=f
        let win=LakeDeskWindow(contentRect:f,styleMask:.borderless,backing:.buffered,defer:false)
        win.title=Skin.current.name;win.backgroundColor=lakeColor(Skin.current.base);win.hasShadow=false
        win.acceptsMouseMovedEvents=true;win.isReleasedWhenClosed=false;win.isOpaque=true
        win.collectionBehavior=[.stationary,.canJoinAllSpaces,.ignoresCycle,.fullScreenNone]
        win.level=backLevel
        win.handle={ [weak self] e in self?.localKey(e) ?? false }
        let view=LakeWorld(size:f.size,picture:wallpaper)
        view.menuHeight=MenuTrim.height(for:screen)
        view.showsTrim=showsTrim
        view.previewOnly = !canUpdateBackdrop
        view.localLight=LiveDesign.value.localLight
        view.hasSchedule=recipe != nil
        view.timedPicture=recipe?.image("desktop","background",moment)
        view.tune(LiveDesign.value.appearance.tuning,systemDark:recipe==nil ? dark:moment.dark)
        view.hit={ [weak self] in self?.use($0) }
        view.context={ [weak self] e,v,k in self?.context(e,v,k) }
        view.clickSky={ [weak self] in
            guard let self=self else{return}
            if self.cabinet?.window.isVisible==true{self.cabinet?.close()}
            if !self.present{self.enter()}
        }
        win.contentView=view;win.setFrame(f,display:false)
        let old=mainWindow
        if let old=old {
            NotificationCenter.default.removeObserver(self,name:NSWindow.didChangeOcclusionStateNotification,object:old)
            world?.motionState = .covered
        }
        mainWindow=win;world=view
        Skin.current.barNight=view.night
        NotificationCenter.default.addObserver(self,selector:#selector(motion),name:NSWindow.didChangeOcclusionStateNotification,object:win)
        if !paused{
            if present{
                if inventoryWindow != nil {win.orderBack(nil)}
                else{win.makeKeyAndOrderFront(nil)}
            }
            else{win.orderFrontRegardless()}
        }
        old?.orderOut(nil)
        syncDesktopEdge()
        refresh(true);motion();updateBackdrop()
    }
    private func report(){
        let primary=rails.first
        NSLog("Lake dock: %@, visible=%d level=%d pieces=%d hotkeys=%d foregroundWorkshop=%d",
              NSStringFromRect(primary?.rect ?? .zero),primary?.showing==true ? 1:0,primary?.window.level.rawValue ?? 0,primary?.shelf.tools.count ?? 0,keys.count,NSApp.isActive ? 1:0)
    }
    func applicationDidChangeScreenParameters(_ notification:Notification){
        guard !changingScreen else{return}
        changingScreen=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[weak self] in
            guard let self=self else{return}
            self.changingScreen=false
            if let f=NSScreen.screens.first?.frame,f != self.lastFrame{self.cabinet?.close();self.cabinet=nil;self.configure()}
            else{
                self.syncDesktopEdge()
                self.updateBackdrop()
                self.refresh(true)
            }
        }
    }
    @MainActor private var allowsArrival:Bool{
        let info=ProcessInfo.processInfo
        let conserve=info.isLowPowerModeEnabled || [.serious,.critical].contains(info.thermalState)
        return canUpdateBackdrop && !paused && !loggingOut && !quiet && !conserve && motionEnabled && GateSettings.enabled
    }
    private func tuner(_ event:WorldInterface.Entry.Event)->GateTuner?{
        guard let design=recipe?.interface,let entry=design.transition(for:event) else{return nil}
        return GateTuner(channel:design.channel ?? "01",duration:entry.duration)
    }
    // A real change of world may request a short ident. Opening the file for
    // review, changing the time of day or restarting the host never triggers it.
    @MainActor private func playSwitch(){
        guard let shown=worldTheme?.id,let effect=tuner(.switched),allowsArrival,
              sleepReasons.isEmpty,GateSession.current == .desktop else{return}
        let played=GatePlayback.shared.play(on:screens,tuner:effect){[weak self] _ in
            guard let self,self.worldTheme?.id==shown else{return}
            self.refresh(true)
        }
        if played{sideRail.hide()}
    }
    @MainActor private func showLoginArrival(retries:Int){
        let movie=allowsArrival && (try? EntryChoice.read()?.atLogin)==true
        let inventory=allowsInventory && InventoryArrival.current.loginEnabled
        let enabled=(movie || inventory) && sleepReasons.isEmpty && (try? DesktopLogin.read()) == .enabled
        switch LoginArrival.action(isLogin:loginLaunch,allowed:enabled,session:GateSession.current,retries:retries){
        case .wait:
            DispatchQueue.main.asyncAfter(deadline:.now()+0.2){[weak self] in self?.showLoginArrival(retries:retries-1)}
        case .skip:loginLaunch=false
        case .play:
            loginLaunch=false
            arrive("login",movie:movie,inventory:inventory)
        }
    }
    private var allowsInventory:Bool{canUpdateBackdrop && !paused && !loggingOut}
    @MainActor private func arrive(_ event:String,movie:Bool,inventory:Bool){
        guard GateSession.current == .desktop,sleepReasons.isEmpty else{return}
        let token=arrivalSequence
        var playing=false
        if movie{
            // Submit the opaque opening before showing the normal-level
            // inventory. It becomes interactive when the movie clears.
            playing=GatePlayback.shared.play(on:screens,prepared:event=="unlock",
                                             tuner:event=="unlock" ? tuner(.unlock):nil){[weak self] _ in
                guard let self,self.arrivalSequence==token else{return}
                self.inventoryWindow?.gateFinished()
                if !self.viewingInventory {self.refresh(true)}
            }
        }
        guard inventory,allowsInventory else{
            preparedApps=nil
            if !playing && !viewingInventory {refresh(true)}
            return
        }
        let reveal={ [weak self] in
            guard let self,self.arrivalSequence==token,self.allowsInventory,self.sleepReasons.isEmpty,
                  GateSession.current == .desktop else{return}
            let mode=InventoryArrival.current
            guard event=="login" ? mode.loginEnabled:mode.unlockEnabled else{return}
            self.presentInventory(on:self.screens.first,arrival:event,behindGate:GatePlayback.shared.playing)
        }
        if playing{DispatchQueue.main.async{reveal()}}else{reveal()}
    }
    @objc private func lockChanged(_ note:Notification){
        guard Thread.isMainThread else{
            DispatchQueue.main.async{[weak self] in self?.lockChanged(note)}
            return
        }
        MainActor.assumeIsolated{handleLockEvent(note.name)}
    }
    @MainActor private func handleLockEvent(_ event:Notification.Name){
        let session=GateSession.current
        if event==GateLatch.lock && session == .locked {
            locked=true
            rails.forEach{$0.hide()}
            syncPointerClock()
        }else if event==GateLatch.unlock && session == .desktop {
            locked=false
            syncPointerClock()
        }
        guard event==GateLatch.lock || gate.armed || inventoryLatch.armed else{
            if event==GateLatch.unlock && session == .desktop {refresh(true)}
            return
        }
        loginLaunch=false
        let show=gate.observe(event,session:session,enabled:allowsArrival)
        let inventory=inventoryLatch.observe(event,session:session,enabled:allowsInventory && InventoryArrival.current.unlockEnabled)
        if event==GateLatch.lock{
            arrivalSequence+=1
            inventoryWindow?.close(restore:false)
            stopSideTrip();sideRail.hide();receipt.hide()
            inventoryEvent=nil
            focusTrim.hide()
            GatePlayback.shared.stop()
            // No display window is created while locked. Cache only the local
            // launch list so scanning applications cannot delay the movie.
            if gate.armed{GatePlayback.shared.prepare(tuner:tuner(.unlock))}
            preparedApps=inventoryLatch.armed ? catalog.inventory():nil
        }else if show || inventory{
            completeUnlock(token:arrivalSequence,movie:show,inventory:inventory,attempts:15)
        }else{
            preparedApps=nil
            GatePlayback.shared.stop()
        }
    }
    @MainActor private func completeUnlock(token:Int,movie:Bool,inventory:Bool,attempts:Int){
        guard token==arrivalSequence,GateSession.current == .desktop else{return}
        if sleepReasons.isEmpty{
            arrive("unlock",movie:movie && allowsArrival,inventory:inventory)
        }else if attempts>0{
            DispatchQueue.main.asyncAfter(deadline:.now()+0.06){[weak self] in
                self?.completeUnlock(token:token,movie:movie,inventory:inventory,attempts:attempts-1)
            }
        }
    }
    @objc private func screenActivity(_ note:Notification) {
        switch note.name {
        case NSWorkspace.didWakeNotification:sleepReasons.remove(NSWorkspace.willSleepNotification)
        case NSWorkspace.screensDidWakeNotification:sleepReasons.remove(NSWorkspace.screensDidSleepNotification)
        case NSWorkspace.sessionDidBecomeActiveNotification:sleepReasons.remove(NSWorkspace.sessionDidResignActiveNotification)
        default:sleepReasons.insert(note.name)
        }
        if !sleepReasons.isEmpty {stopSideTrip();sideRail.hide();receipt.hide();focusTrim.hide()}
        else{refresh(true)}
        motion()
    }
    @objc private func motion(_ note:Notification?=nil){
        guard Thread.isMainThread else{DispatchQueue.main.async{[weak self] in self?.motion()};return}
        syncPointerClock()
        guard let world=world,let win=mainWindow else{return}
        let info=ProcessInfo.processInfo,reduce=quiet
        if paused || reduce || !motionEnabled || !sleepReasons.isEmpty{
            MainActor.assumeIsolated{
                if GatePlayback.shared.playing{GatePlayback.shared.stop()}
            }
            if paused || reduce || !motionEnabled{gate=GateLatch()}
        }
        if reduce && !world.reduce{world.hover(-1)}
        world.reduce=reduce
        world.motionState=DesktopMotion.state(enabled:motionEnabled,reduced:reduce,
            power:info.isLowPowerModeEnabled,thermal:info.thermalState,asleep:!sleepReasons.isEmpty,
            paused:paused,visible:win.isVisible && win.occlusionState.contains(.visible))
        rails.forEach{$0.shelf.reduce=reduce}
    }
    @objc private func reportMotion(_ note:Notification) {
        guard let id=note.object as? String,UUID(uuidString:id) != nil else{return}
        // A status probe may arrive before the cross-process change notification.
        syncMotion(note)
        guard var report=world?.motionReport else{return}
        report.appVersion=launchInfo?["CFBundleShortVersionString"] as? String
        report.appBuild=launchInfo?["CFBundleVersion"] as? String
        report.dockPollHz=pointerTimer.map{Int((1.0/$0.timeInterval).rounded())} ?? 0
        report.worldID=worldTheme?.id
        report.barLayers=Skin.current.barImages.count
        report.expectedBarLayers=LiveDesign.value.appearance.bars?.art?.count ?? 0
        report.barNight=Skin.current.barNight
        report.topArtwork=world?.showsTrim == true && Skin.current.layer("top") != nil
        report.dockArtwork=Skin.current.layer("dock") != nil
        report.headerMode="system"
        report.menuBadge=nativeMenu.showsBadge
        report.menuInset=world.map{Double($0.menuHeight)}
        if canUpdateBackdrop && Thread.isMainThread {
            report.inventoryMode=InventoryArrival.current.rawValue
            report.inventoryVisible=MainActor.assumeIsolated{inventoryWindow?.isVisible ?? false}
            report.inventoryAway=inventoryAway
            report.desktopScene=MainActor.assumeIsolated{desktopScene.canvas?.surface == .scene}
            report.sceneSize=MainActor.assumeIsolated{desktopScene.canvas?.inventory.hudSize.rawValue}
            report.dockMirrored=mirrorsDock && dockMirror.snapshot != nil
            report.sideRailVisible=sideRail.isVisible
            report.sideRailFolded=sideInventory.foldsSideRail
            report.sideRailCount=sideRail.isVisible ? sideRail.count:0
            report.inventoryEvent=inventoryEvent
            report.inventoryPage=MainActor.assumeIsolated{inventoryWindow?.canvas.surface.rawValue}
            report.worldPhase=recipe==nil ? nil:currentMoment?.rawValue
            report.unlockGate=GateSettings.enabled
            if report.unlockGate==true{
                report.unlockEffect=tuner(.unlock)==nil ? "personal":"tuner"
                report.switchEffect=tuner(.switched)==nil ? nil:"tuner"
                report.lastGateChannel=MainActor.assumeIsolated{GatePlayback.shared.lastChannel}
                report.gateFrames=MainActor.assumeIsolated{GatePlayback.shared.presentedFrames}
                report.gateVideo=MainActor.assumeIsolated{GatePlayback.shared.usedVideo}
                report.gateOpeningReady=MainActor.assumeIsolated{GatePlayback.shared.openingReady}
                report.gateFirstFrameMS=MainActor.assumeIsolated{GatePlayback.shared.firstFrameMS}
            }
        }
        guard let data=try? JSONEncoder().encode(report) else{return}
        DistributedNotificationCenter.default().postNotificationName(DesktopMotion.response,object:id,
            userInfo:["report":data],deliverImmediately:true)
    }
    @objc private func syncMotion(_ note:Notification) {
        // Take no configuration from a distributed message. Only read our own preferences.
        let previousDesign=LiveDesign.value
        do{try LiveDesign.reload()}catch{NSLog("Scene settings: %@",error.localizedDescription);return}
        let design=LiveDesign.value
        if design.changesRendering(comparedWith:previousDesign) || (recipe != nil && design.appearance.tuning.look != previousDesign.appearance.tuning.look){
            cabinet?.close();cabinet=nil
            rails.forEach{$0.hide()};rails.removeAll()
            wallCache.removeAll()
            configure()
            return
        }
        let value=design.appearance.tuning
        world?.localLight=design.localLight
        if let view=world, view.tuning != value {
            let previous=view.night
            view.tune(value,systemDark:recipe != nil ? (currentMoment?.dark ?? view.night):(canUpdateBackdrop ? SystemAppearance.isDark:view.night))
            if previous != view.night {updateBarLight()}
        }
        if design.appearance.dockSize != previousDesign.appearance.dockSize{refresh(true)}
        motion()
    }
    private func addMotionSwitch(_ menu:NSMenu) {
        let state=world?.motionState ?? .paused
        let suffix=motionEnabled && state != .playing ? "（"+state.rawValue+"）" : ""
        let item=pick("动态桌面"+suffix,in:menu){[weak self] in
            guard let self=self else{return}
            do{try LiveDesign.update{$0.appearance.enabled.toggle()};self.motion()}
            catch{self.warn(error.localizedDescription)}
        }
        item.state=motionEnabled ? .on:.off
        item.toolTip="点空白处可荡起涟漪。桌面不可见、低电量或开启「减少动态效果」时自动暂停。"
    }
    private func stopSideTrip(){
        MainActor.assumeIsolated{sideTrip?.stop();sideTrip=nil}
    }
    @MainActor private func refreshSideRail(_ list:[LakeApp],front:Bool){
        guard canUpdateBackdrop,!paused,!loggingOut,!viewingInventory,!previewInFront,sleepReasons.isEmpty,
              let theme=worldTheme,let screen=screens.first,
              GateSession.current == .desktop,!MainActor.assumeIsolated({ GatePlayback.shared.playing })
        else {
            sideRail.hide()
            if inventoryAway{MainActor.assumeIsolated{inventoryWindow?.canvas.partyInPanel=false}}
            return
        }
        guard sideInventory.showsDesktopHUD || sideInventory.showsSideRail else{
            desktopScene.detach()
            sideRail.hide()
            if inventoryAway{MainActor.assumeIsolated{inventoryWindow?.canvas.partyInPanel=false}}
            return
        }
        if sideDirty {
            sideInventory.update(catalog.inventory(),theme:theme.id,start:theme.recipe?.start)
            sideInventory.rememberSideFavorites()
            sideDirty=false
        }
        if !sideInventory.showsSideRail || present {sideRail.hide()}
        else{updateFloatingRail(on:screen,theme:theme,list:list,front:front)}
        if inventoryAway {MainActor.assumeIsolated{inventoryWindow?.canvas.partyInPanel=sideRail.isVisible}}
        let f=screen.visibleFrame.offsetBy(dx:-screen.frame.minX,dy:-screen.frame.minY)
        // Reserve the measured Dock footprint even while auto-hidden so that
        // pointing at the bottom edge never moves a button out from under the cursor.
        let shelf=rails.first{$0.display==screen}
        let dockHeight=max(0,(shelf?.rect.maxY ?? screen.visibleFrame.minY)-screen.visibleFrame.minY)
        desktopScene.update(host:world,frame:f,theme:theme,phase:currentMoment ?? .day,
                            inventory:sideInventory,hasRail:sideRail.isVisible,dockHeight:dockHeight){[weak self] key in
            self?.useDesktopScene(key)
        }
    }
    private func updateFloatingRail(on screen:NSScreen,theme:WorldTheme,list:[LakeApp],front:Bool){
        let apps=sideInventory.firstFour.compactMap{ app -> LakeApp? in
            if let live=list.first(where:{$0.id==app.id}){return live}
            guard FileManager.default.fileExists(atPath:app.url.path) else{return nil}
            var icon=app
            icon.isRunning=false;icon.active=false
            return icon
        }
        sideRail.update(on:screen,theme:theme,phase:currentMoment ?? .day,apps:apps,
                        folded:sideInventory.foldsSideRail,front:front)
    }
    @MainActor private func useDesktopScene(_ key:WorldHit){
        guard allowsInventory,!viewingInventory,!previewInFront,sleepReasons.isEmpty,
              GateSession.current == .desktop,!GatePlayback.shared.playing else{return}
        switch key{
        case .scene:desktopScene.hideControls(false)
        case .scenery:desktopScene.hideControls(true)
        case .targetSlot(let slot):
            presentInventory(on:screens.first)
            inventoryWindow?.canvas.beginPicking(slot)
        case .quick(let slot):
            if let app=sideInventory.app(at:slot){launchFromDesktop(app)}
            else {
                presentInventory(on:screens.first)
                inventoryWindow?.canvas.beginPicking(slot)
            }
        default:
            presentInventory(on:screens.first)
            guard let view=inventoryWindow?.canvas else{return}
            view.enter(.scene)
            view.choose(key)
        }
    }
    @MainActor private func useSideRail(_ action:SceneSideRail.Action){
        guard canUpdateBackdrop,!paused,!loggingOut,!viewingInventory,!previewInFront,sleepReasons.isEmpty,
              sideInventory.showsSideRail,GateSession.current == .desktop,!GatePlayback.shared.playing else{return}
        switch action{
        case .fold,.expand:
            sideInventory.foldsSideRail=action == .fold
            refresh(true)
        case .scene:
            presentInventory(on:screens.first)
            inventoryWindow?.canvas.enter(.scene)
        case .app(let app):
            guard sideInventory.firstFour.contains(where:{$0.id==app.id}) else{return}
            launchFromDesktop(app)
        }
    }
    // Both the floating rail and the physical desktop use the same return
    // policy. Dock launches from another app are deliberately left alone.
    @MainActor private func launchFromDesktop(_ app:LakeApp) {
        stopSideTrip()
        if inventoryAway{inventoryWindow?.close(restore:false)}
        if sideInventory.returnsToScene,app.id != Bundle.main.bundleIdentifier {
            let prior=ws.frontmostApplication
            let watch=WorldReturnWatch(app.id,previous:prior?.processIdentifier==getpid() ? previous:prior,
                                       allowed:{ [weak self] in
                guard let self else{return false}
                return self.allowsInventory && self.sleepReasons.isEmpty && !self.viewingInventory &&
                    GateSession.current == .desktop && !GatePlayback.shared.playing
            }){ [weak self] decision in
                guard let self else{return}
                self.sideTrip=nil
                if decision == .resume {
                    self.presentInventory(on:self.screens.first)
                    self.inventoryWindow?.canvas.enter(.scene)
                }
            }
            sideTrip=watch
            watch.start()
        }
        if present{lower()}
        rails.forEach{$0.dismiss()}
        let started=sideTrip
        catalog.launch(app){[weak self,weak started] error in
            if self?.sideTrip === started{self?.stopSideTrip()}
            self?.warn(error)
        }
    }
    private func refresh(_ force:Bool=false){
        guard canPollDock else{return}
        let displays=screens
        let scale=DockScale.current()
        if mirrorsDock{_=try? dockMirror.refresh(catalog)}
        let list=catalog.list()
        items=list
        while rails.count>displays.count{rails.removeLast().hide()}
        for (index,screen) in displays.enumerated(){
            if rails.count<=index{rails.append(makeRail(screen))}
            let rail=rails[index]
            var labels:[String:String]=[:]
            for (i,a) in list.prefix(4).enumerated() where keys[i+1] != nil{labels[a.id]=a.title+"   ⌃⌥"+String(i+1)}
            if keys[0] != nil {labels["#home"]=(present ? "返回应用":Skin.current.name)+"   ⌃⌥L"}
            if keys[6] != nil {labels["#all"]="应用图鉴   ⌃⌥A"}
            if keys[5] != nil {labels["#fold"]="收起 Dock   ⌃⌥D";labels["#unfold"]="展开 Dock   ⌃⌥D"}
            rail.labels=labels
            rail.refresh(list,screen:screen,size:scale.points,active:present,cabinet:cabinet?.window.isVisible==true,force:force,system:scale.followsSystem,mirrored:mirrorsDock)
        }
        MainActor.assumeIsolated{refreshSideRail(list,front:force)}
    }
    @objc private func changed(_ note:Notification){
        if note.name==NSWorkspace.didLaunchApplicationNotification || note.name==NSWorkspace.didTerminateApplicationNotification {
            sideDirty=true
        }
        let wake=note.name==NSWorkspace.didActivateApplicationNotification || note.name==NSWorkspace.didWakeNotification || note.name==NSWorkspace.activeSpaceDidChangeNotification
        let recheck=note.name==NSWorkspace.didWakeNotification || note.name==NSWorkspace.activeSpaceDidChangeNotification
        DispatchQueue.main.asyncAfter(deadline:.now()+0.12){ [weak self] in
            self?.refresh(wake);self?.syncNative()
            if recheck{self?.updateBackdrop()}
        }
    }
    func applicationDidBecomeActive(_ notification:Notification){syncDesktopEdge();refresh()}
    private func timeChanged(){
        guard !paused,!loggingOut,sleepReasons.isEmpty else{return}
        if locked {
            // A missed notification can resume input but must never replay an unlock.
            guard GateSession.current == .desktop else{return}
            locked=false
            syncPointerClock()
            refresh(true)
        }
        if canUpdateBackdrop && !viewingInventory{focusTrim.reload()}
        if let recipe {
            if world?.tuning.look == .auto && recipe.phase() != currentMoment {
                rails.forEach{$0.hide()};rails.removeAll()
                wallCache.removeAll()
                configure()
            }
        }else if canUpdateBackdrop && world?.tuning.look == .auto { syncAppearance(dark:SystemAppearance.isDark) }
        tick += 1
        syncNative()
        if tick%4==0{refresh()}
        rails.forEach{$0.tick()}
    }
    private func enter(){
        guard let w=mainWindow else{return}
        if !present,let other=ws.frontmostApplication,other.processIdentifier != getpid(){previous=other}
        if paused{
            paused=false
            updateBackdrop()
            if enableDock{hideSystemDock()}
        }
        present=true
        // A click on the wallpaper gives it keyboard focus, never document height.
        w.level=backLevel
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
        motion()
        syncDesktopEdge()
        if let fileWindow=cabinet?.window,fileWindow.isVisible{fileWindow.makeKeyAndOrderFront(nil)}
        refresh(true)
    }
    private func lower(){
        present=false
        syncDesktopEdge()
        guard let w=mainWindow else{return}
        w.level=backLevel
        if !paused{w.orderFrontRegardless()}
        world.showHints=false;world.hover(-1)
        refresh()
    }
    private func dismiss(){
        cabinet?.close()
        lower()
        if let p=previous,!p.isTerminated{p.activate(options:[])}
        else{NSApp.deactivate()}
    }
    private func toggle(){if present{dismiss()}else{enter()}}
    private func fold(){
        if paused {enter();return}
        if rails.contains(where:{$0.showing}){
            rails.forEach{$0.dismiss()}
        }else{
            let p=NSEvent.mouseLocation
            (rails.first(where:{$0.display.frame.contains(p)}) ?? rails.first)?.summon()
        }
    }
    private func pause(){
        MainActor.assumeIsolated{inventoryWindow?.close()}
        focusTrim.hide()
        paused=true
        stopSideTrip();sideRail.hide();receipt.hide()
        motion()
        syncNative()
        if present{dismiss()}else{cabinet?.close()}
        mainWindow.orderOut(nil)
        rails.forEach{$0.hide()}
        backingJob?.cancel();if canUpdateBackdrop && matchMenu{backdrop.restore()}
        guardDock.end()
    }
    func applicationDidResignActive(_ notification:Notification){
        if present{lower()}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{enter();return true}
    private func localKey(_ event:NSEvent)->Bool{
        if !paused,!viewingInventory,!previewInFront,cabinet?.window.isVisible != true,
           MainActor.assumeIsolated({desktopScene.handle(event)}){return true}
        if event.keyCode==53{dismiss();return true}
        if event.modifierFlags.contains(.command){
            switch event.charactersIgnoringModifiers?.lowercased(){
            case "q":NSApp.terminate(nil)
            case "w":dismiss()
            default:return false
            }
            return true
        }
        guard event.modifierFlags.intersection([.control,.option]).isEmpty,!event.isARepeat else{return false}
        if let value=Int(event.charactersIgnoringModifiers ?? ""),value>0,let rail=rails.first,rail.shelf.tools.indices.contains(value-1){
            rail.shelf.choose?(rail.shelf.tools[value-1]);return true
        }
        if event.keyCode==49 || event.keyCode==36 {use(.folder);return true}
        if event.charactersIgnoringModifiers?.lowercased()=="h" {world.showHints.toggle();return true}
        return false
    }
    private func syncAppearance(dark:Bool){
        guard let view=world,view.night != dark else{return}
        view.night=dark
        updateBarLight()
        if matchMenu && view.skin.nightImage != nil{updateBackdrop()}
    }
    private var requestingAppearance=false
    private func restoreSchedule(){
        guard canUpdateBackdrop,recipe != nil,world.tuning.look != .auto else{return}
        do{
            try LiveDesign.update{$0.appearance.tuning.look = .auto}
            rails.forEach{$0.hide()};rails.removeAll()
            wallCache.removeAll()
            configure()
        }catch{warn(error.localizedDescription)}
    }
    private func toggleAppearance(){
        guard world.hasNightLight,!requestingAppearance else{return}
        if !canUpdateBackdrop {
            if world.skin.nightImage != nil{syncAppearance(dark:!world.night)}
            else{warn("预览模式不会更改系统外观。")}
            return
        }
        if recipe != nil || world.tuning.look != .auto || world.localLight {
            var next=world.tuning
            next.look=world.night ? .day:.night
            do {
                try LiveDesign.update{$0.appearance.tuning=next}
                if recipe != nil{
                    rails.forEach{$0.hide()};rails.removeAll()
                    wallCache.removeAll();configure();return
                }
                world.tune(next,systemDark:SystemAppearance.isDark)
                updateBarLight()
            } catch {warn(error.localizedDescription)}
            return
        }
        requestingAppearance=true
        defer{requestingAppearance=false}
        if !prefs.bool(forKey:"ConfirmedSystemAppearance") {
            let a=NSAlert()
            a.messageText=SystemAppearance.title(dark:SystemAppearance.isDark,preview:false)+"？"
            a.informativeText="此操作会更改 macOS 和跟随系统的应用外观，可能取代自动模式。可在「系统设置 → 外观」恢复。首次使用需要允许景匣桌面控制“系统事件”。"
            a.addButton(withTitle:"切换");a.addButton(withTitle:"取消")
            NSApp.activate(ignoringOtherApps:true)
            guard a.runModal() == .alertFirstButtonReturn else{return}
        }
        do{
            let dark=try SystemAppearance.toggle()
            prefs.set(true,forKey:"ConfirmedSystemAppearance")
            syncAppearance(dark:dark)
        }catch{warn(error.localizedDescription)}
    }
    private func use(_ item:LakeItem){
        world.showHints=false
        switch item {
        case .folder,.chest,.desktop:openFolder(FinderPlaces.desktop)
        case .downloads:openFolder(FinderPlaces.downloads)
        case .applications:showInventory()
        case .sceneMenu:
            MainActor.assumeIsolated{
                presentInventory(on:screens.first)
                inventoryWindow?.canvas.enter(.menu)
            }
        case .light:toggleAppearance()
        default:
            guard let id=item.bundleID else{return}
            let app=items.first(where:{$0.id.lowercased()==id.lowercased()}) ??
                ws.urlForApplication(withBundleIdentifier:id).map{LakeApp(id:id,title:item.name,url:$0,isRunning:false,pinned:false,active:false)}
            if let app{
                if canUpdateBackdrop,sideInventory.returnsToScene {
                    MainActor.assumeIsolated{launchFromDesktop(app)}
                }else{open(app)}
            }
            else{warn("找不到“"+item.name+"”。")}
        }
    }
    private func addFinderPlaces(to menu:NSMenu){
        for (label,mark,url) in FinderPlaces.locations(){
            let item=pick(label,in:menu){[weak self] in self?.openFolder(url)}
            item.image=NSImage(systemSymbolName:mark,accessibilityDescription:label)
        }
        if canUpdateBackdrop{
            menu.addItem(.separator())
            for (title,enabled) in [("应用文件夹图标",true),("恢复文件夹图标",false)]{
                pick(title,in:menu){[weak self] in
                    do{
                        let count=try FinderFolders(home:FileManager.default.homeDirectoryForCurrentUser).sync(enabled:enabled)
                        if enabled && count==0{self?.warn("没有可更新的系统文件夹，已有自定义图标会保留。")}
                    }catch{self?.warn(error.localizedDescription)}
                }
            }
        }
    }
    private func openFolder(_ dir:URL,on screen:NSScreen?=nil){
        // The custom browser is a one-off alternate, never the default file handler.
        guard NSApp.currentEvent?.modifierFlags.contains(.option)==true else{
            if present{lower()}
            cabinet?.close();rails.forEach{$0.dismiss()}
            if !ws.open(dir){warn("无法在访达中打开此文件夹。")}
            return
        }
        if paused{enter()}
        world.showHints=false
        if cabinet==nil{
            cabinet=LakeCabinet(root:FinderPlaces.desktop,onClosed:{[weak self] in
                guard let self=self else{return}
                self.refresh()
                if self.present{self.mainWindow.makeKeyAndOrderFront(nil)}
            })
        }
        cabinet?.show(dir,on:screen)
        refresh(true)
    }
    private func open(_ app:LakeApp){
        if present{lower()}
        rails.forEach{$0.dismiss()}
        catalog.launch(app){ [weak self] in self?.warn($0) }
    }
    private func editDock(_ edit:DockMirror.Edit){
        do{
            if mirrorsDock {
                try dockMirror.edit(edit,catalog:catalog)
            }else{
                switch edit {
                case .move(let app,let offset):catalog.move(app,by:offset)
                case .insert(let apps):for app in apps{catalog.pin(app)}
                case .remove(let app):catalog.unpin(app)
                }
            }
        }catch{warn(error.localizedDescription)}
        refresh(true)
    }
    private func add(_ url:URL){addApps([url])}
    private func addApps(_ urls:[URL]){
        do{
            if mirrorsDock{editDock(.insert(try urls.map{try catalog.candidate($0)}))}
            else{for url in urls{try catalog.add(url)};refresh(true)}
        }catch{warn(error.localizedDescription)}
    }
    private func toggleMirror(){
        guard canUpdateBackdrop else{return}
        if mirrorsDock {
            prefs.set(false,forKey:"MirrorDockApplications")
            dockMirror.disconnect(catalog)
        }else{
            do{
                try dockMirror.refresh(catalog)
                prefs.set(true,forKey:"MirrorDockApplications")
            }catch{warn(error.localizedDescription);return}
        }
        refresh(true)
    }
    private func selectApp(){
        let p=NSOpenPanel()
        p.title=mirrorsDock ? "同时固定到景匣和 Mac Dock":"把应用固定到景匣 Dock";p.prompt="固定"
        p.canChooseDirectories=false;p.canChooseFiles=true;p.allowsMultipleSelection=true
        p.allowedContentTypes=[.applicationBundle];p.directoryURL=URL(fileURLWithPath:"/Applications",isDirectory:true)
        NSApp.activate(ignoringOtherApps:true)
        if p.runModal() == .OK{addApps(p.urls)}
    }
    private func warn(_ details:String){
        let a=NSAlert();a.messageText="景匣桌面";a.informativeText=details;a.addButton(withTitle:"好");a.runModal()
    }
    private func appendRunningActions(_ app:LakeApp, to menu:NSMenu){
        guard let target=catalog.running(app).first(where: {
            !$0.isTerminated && $0.activationPolicy != .prohibited &&
            ($0.bundleURL ?? $0.executableURL)?.standardizedFileURL.resolvingSymlinksInPath()==app.url.standardizedFileURL.resolvingSymlinksInPath()
        }) else{return}
        menu.addItem(.separator())
        let hidden=target.isHidden
        pick(hidden ? "显示":"隐藏",in:menu){ [weak self] in
            guard !target.isTerminated else{return}
            if hidden {
                target.unhide()
                if let host=self,host.present{host.lower()}
                target.activate(options:[])
            }else{target.hide()}
        }
        if quitRequest.contains(target){
            menu.addItem(withTitle:"正在等待"+app.title+"退出…",action:nil,keyEquivalent:"")
            return
        }
        appendQuit(to:menu,app:app,live:!target.isTerminated){[weak self] in
            self?.requestQuit(app,target:target,remove:false)
        }
        if app.pinned,let quit=menu.item(withTitle:"退出"){
            quit.toolTip="退出应用，保留固定图标。"
            let both=mirrorsDock
            let extra=pick(both ? "退出并从两个 Dock 移除":"退出并从景匣 Dock 移除",in:menu){[weak self] in
                guard self?.mirrorsDock==both else{return}
                self?.requestQuit(app,target:target,remove:true)
            }
            extra.toolTip="仅在确认退出后取消固定。"
        }
    }
    private func notifyDock(_ message:String){
        guard mainWindow != nil,!paused,!loggingOut,sleepReasons.isEmpty,
              GateSession.current == .desktop else{return}
        receipt.show(message)
    }
    private func requestQuit(_ app:LakeApp,target:NSRunningApplication,remove:Bool){
        let both=mirrorsDock
        let pins=dockMirror.snapshot
        let name="“"+app.title+"”"
        quitRequest.request(target,progress:{[weak self] in
            self?.notifyDock("正在等待"+name+"退出，请留意保存提示")
        }){[weak self] result in
            guard let self else{return}
            self.refresh(true)
            switch result{
            case .stopped:
                // A replacement process, changing the sync setting or a new
                // Dock layout invalidates any pending combined removal.
                if !self.catalog.running(app).isEmpty{
                    self.notifyDock(name+"还有其他实例在运行")
                    return
                }
                let fixed=self.catalog.list().contains{$0.id==app.id && $0.pinned}
                if fixed && remove {
                    guard !self.paused,!self.loggingOut,GateSession.current == .desktop,
                          both==self.mirrorsDock,(!both || (pins != nil &&
                            DockMirror.same(pins ?? [],self.dockMirror.snapshot ?? []))) else{
                        self.notifyDock("已退出"+name+"，Dock 有变化，保留了固定图标")
                        return
                    }
                    self.editDock(.remove(app))
                    if self.catalog.list().contains(where:{$0.id==app.id && $0.pinned}){return}
                    self.notifyDock("已退出"+name+"并取消固定")
                }else{
                    self.notifyDock("已退出"+name+(fixed ? "，已保留固定图标":""))
                }
            case .refused:self.notifyDock(name+"没有接受退出请求，请切回应用查看")
            case .waiting:self.notifyDock(name+"仍在运行，请检查保存提示或重新选择退出")
            }
        }
    }
    func actions(for app:LakeApp)->NSMenu{
        let m=NSMenu()
        pick(app.title,in:m){[weak self] in self?.open(app)}
        pick("在访达中显示",in:m){[weak self] in self?.ws.activateFileViewerSelecting([app.url])}
        m.addItem(.separator())
        if !mirrorsDock || app.id.lowercased() != "com.apple.finder" {
            let remove=mirrorsDock ? "从两个 Dock 移除":"从景匣 Dock 移除"
            let add=mirrorsDock ? "固定到两个 Dock":"固定到景匣 Dock"
            let pin=pick(app.pinned ? remove:add,in:m){ [weak self] in
                self?.editDock(app.pinned ? .remove(app):.insert([app]))
            }
            if app.pinned && app.isRunning {pin.toolTip="仍在运行的应用会保留到退出。"}
            if app.pinned {
                for (name,n) in [("移到首位",-10000),("向左移",-1),("向右移",1)] {
                    let move=pick(name,in:m){ [weak self] in self?.editDock(.move(app,n)) }
                    if mirrorsDock{move.toolTip="同时调整 Mac Dock 的图标顺序。"}
                }
            }
        }
        pick("固定其他应用…",in:m){[weak self] in self?.selectApp()}
        m.addItem(.separator())
        pick("在访达中打开桌面",in:m){[weak self] in self?.openFolder(FinderPlaces.desktop)}
        pick("收起 Dock",in:m){[weak self] in self?.fold()}
        appendRunningActions(app,to:m)
        return m
    }
    // Build the same NSMenus as a real secondary click. Never dispatch them.
    func inspectDockMenus(){
        if mirrorsDock{_=try? dockMirror.refresh(catalog)}
        for app in catalog.list(){
            let m=actions(for:app)
            m.update()
            print(app.id,app.isRunning ? "running":"closed","quit",m.item(withTitle:"退出")?.isEnabled==true)
        }
    }
    private func appMenu()->NSMenu{
        let m=NSMenu()
        pick("浏览应用程序文件夹",in:m){ [weak self] in self?.openFolder(FinderPlaces.applications)}
        pick("固定其他应用…",in:m){[weak self] in self?.selectApp()}
        let more=NSMenu()
        for a in items{
            let icon=ws.icon(forFile:a.url.path);icon.size=NSSize(width:18,height:18)
            let entry=pick(a.title,in:more){ [weak self] in self?.open(a) }
            entry.image=icon
            if a.active{entry.state = .on}
        }
        let list=NSMenuItem(title:"常用与运行中的应用",action:nil,keyEquivalent:"")
        list.submenu=more;m.addItem(list)
        for tool in [LakeItem.camera,.clock,.terminal]{
            pick(tool.name,in:m){[weak self] in self?.use(tool)}
        }
        m.addItem(.separator());populate(m);return m
    }
    private func context(_ event:NSEvent,_ host:NSView,_ item:LakeItem?){
        if let id=item?.bundleID,let target=items.first(where:{$0.id==id}){
            NSMenu.popUpContextMenu(actions(for:target),with:event,for:host)
            return
        }
        let popup=appMenu()
        if let object=item,object != .light{
            let t=LakeChoice{ [weak self] in self?.use(object) }
            let entry=NSMenuItem(title:"打开"+object.name,action:#selector(LakeChoice.runChoice(_:)),keyEquivalent:"")
            entry.representedObject=t;entry.target=t;popup.insertItem(entry,at:0)
        }
        NSMenu.popUpContextMenu(popup,with:event,for:host)
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        menu.addItem(withTitle:Skin.current.name+"   ·   常驻桌面",action:nil,keyEquivalent:"")
        populate(menu)
    }
    private static var importerURL:URL? {
        let helper=Bundle.main.bundleURL.standardizedFileURL
        let app=helper.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard helper.path==app.appendingPathComponent("Contents/Helpers/SceneDesktop.app").path,
              Bundle(url:app)?.bundleIdentifier=="studio.scenepack.importer" else{return nil}
        return app
    }
    private func populate(_ m:NSMenu){
        if let app=Self.importerURL {
            pick("打开景匣…",in:m){[weak self] in
                if self?.present==true{self?.lower()}
                NSWorkspace.shared.openApplication(at:app,configuration:.init()){[weak self] _,error in
                    if let error=error{self?.warn(error.localizedDescription)}
                }
            }
        }
        if !paused{
            let hint=keys[6] == nil ? "":"     ⌃⌥A"
            pick("应用图鉴"+hint,in:m){[weak self] in self?.showInventory()}
            if canUpdateBackdrop {
                let side=pick("在其他应用右侧保留常用栏",in:m){[weak self] in
                    guard let self else{return}
                    self.sideInventory.showsSideRail.toggle()
                    self.sideInventory.foldsSideRail=false
                    self.sideDirty=true
                    self.refresh(true)
                }
                side.state=sideInventory.showsSideRail ? .on:.off
                if sideInventory.showsSideRail {
                    pick(sideInventory.foldsSideRail ? "展开右侧常用栏":"收起右侧常用栏",in:m){[weak self] in
                        self?.sideInventory.foldsSideRail.toggle()
                        self?.refresh(true)
                    }
                }
            }
        }
        m.addItem(skinsMenu())
        addMotionSwitch(m)
        addEdgeOptions(m)
        let hint=keys[0] == nil ? "":"     ⌃⌥L"
        pick((present ? "回到应用":"进入景匣桌面")+hint,in:m){[weak self] in self?.toggle()}
        if !paused{
            pick((rails.contains(where:{$0.showing}) ? "收起 Dock":"唤出 Dock")+(keys[5] == nil ? "":"     ⌃⌥D"),in:m){[weak self] in self?.fold()}
        }
        let fm=NSMenuItem(title:"访达",action:nil,keyEquivalent:"")
        let options=NSMenu()
        addFinderPlaces(to:options)
        fm.submenu=options;m.addItem(fm)
        m.addItem(.separator())
        pick("固定应用…",in:m){[weak self] in self?.selectApp()}
        let settings=NSMenuItem(title:"Dock 与显示器",action:nil,keyEquivalent:"")
        let sub=NSMenu()
        let scale=DockScale.current()
        let match=pick("跟随 Mac 程序坞大小",in:sub){[weak self] in
            self?.setThemeDockSize(0)
        }
        match.state=scale.followsSystem ? .on:.off
        match.toolTip="使用系统程序坞的图标尺寸，保留景匣桌面的主题、排序和触底显示。"
        sub.addItem(.separator())
        for (name,v) in zip(["小","标准","大","特大"],DockScale.presets){
            let i=pick(name,in:sub){[weak self] in self?.setThemeDockSize(v)}
            if !scale.followsSystem && CGFloat(v)==scale.points{i.state = .on}
        }
        sub.addItem(.separator())
        let second=pick("副屏也显示景匣 Dock",in:sub){[weak self] in
            guard let s=self else{return}
            s.prefs.set(!s.alsoSecondary,forKey:"BothScreens");s.refresh(true)
        };second.state=alsoSecondary ? .on:.off
        if canUpdateBackdrop{
            let bridge=pick("与 Mac Dock 双向同步固定和排序",in:sub){[weak self] in self?.toggleMirror()}
            bridge.state=mirrorsDock ? .on:.off
            bridge.toolTip="打开时读取 Mac 当前排列。之后固定、移除和拖动会同时更新两个 Dock。关闭后用回景匣独立列表。"
            let native=pick("运行期间自动隐藏系统程序坞",in:sub){[weak self] in
                guard let s=self else{return}
                s.enableDock.toggle()
                if !s.paused{if s.enableDock{s.hideSystemDock()}else{s.guardDock.end()}}
                s.prefs.set(!s.enableDock,forKey:"PreserveSystemDock");s.refresh(true)
            };native.state=enableDock ? .on:.off
        }
        if mirrorsDock {
            pick("重新读取 Mac Dock",in:sub){ [weak self] in
                guard let self else{return}
                do{try self.dockMirror.refresh(self.catalog);self.refresh(true)}
                catch{self.warn(error.localizedDescription)}
            }
        }else{
            pick("恢复默认应用排列…",in:sub){[weak self] in
                let a=NSAlert();a.messageText="恢复景匣桌面的默认应用排列？"
                a.informativeText="将重新读取系统程序坞并替换景匣桌面里自定的常用列表，系统程序坞的图标不会改变。"
                a.addButton(withTitle:"恢复");a.addButton(withTitle:"取消")
                if a.runModal() == .alertFirstButtonReturn{self?.catalog.reset();self?.refresh(true)}
            }
        }
        settings.submenu=sub;m.addItem(settings)
        if canUpdateBackdrop,recipe != nil {
            let schedule=pick("按主题时间自动换景",in:m){[weak self] in self?.restoreSchedule()}
            schedule.state = world.tuning.look == .auto ? .on:.off
            schedule.isEnabled = world.tuning.look != .auto
        }
        if world.hasNightLight && (canUpdateBackdrop || world.skin.nightImage != nil) {
            pick(world.lightActionTitle,in:m){[weak self] in self?.use(.light)}
        }
        pick("显示物件名称     H",in:m){[weak self] in if self?.present==false {self?.enter()};self?.world.showHints=true}
        let login=try? DesktopLogin.read()
        let title = login == .enabled ? "取消登录时进入景匣桌面" : (login == .requiresApproval ? "在系统设置中确认登录项…" : "登录时进入景匣桌面…")
        if canUpdateBackdrop{pick(title,in:m){[weak self] in self?.toggleLogin()}}
        pick("使用说明",in:m){[weak self] in self?.help()}
        m.addItem(.separator())
        if !paused{pick("暂停景匣桌面并还原系统 Dock",in:m){[weak self] in self?.pause()}}
        pick("退出景匣桌面并还原系统 Dock",in:m){NSApp.terminate(nil)}
        if let app=Self.importerURL,canUpdateBackdrop {
            m.addItem(.separator())
            pick("卸载景匣…",in:m){[weak self] in self?.reviewRemoval(in:app)}
        }
    }
    // The helper can request the review. Only the manager's explicit
    // confirmation can start an uninstall, even when it is already open.
    private func reviewRemoval(in app:URL){
        guard GateSession.current == .desktop else{return}
        if present{lower()}
        if let manager=NSRunningApplication.runningApplications(withBundleIdentifier:"studio.scenepack.importer")
            .first(where:{$0.bundleURL?.standardizedFileURL==app && !$0.isTerminated}){
            manager.activate()
            DistributedNotificationCenter.default().postNotificationName(WorldWindow.removalReview,
                object:String(ProcessInfo.processInfo.processIdentifier),userInfo:nil,deliverImmediately:true)
        }else{
            let config=NSWorkspace.OpenConfiguration()
            config.arguments=["--review-removal"]
            NSWorkspace.shared.openApplication(at:app,configuration:config){[weak self] _,error in
                if let error{self?.warn(error.localizedDescription)}
            }
        }
    }
    private func setThemeDockSize(_ size:Int){
        do{try LiveDesign.update{$0.appearance.dockSize=size};refresh(true)}
        catch{warn(error.localizedDescription)}
    }
    private func toggleLogin(){
        do{
            let current=try DesktopLogin.read()
            let next=try DesktopLogin.setEnabled(current != .enabled)
            if next == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
        }catch{warn(error.localizedDescription)}
    }
    private func help(){
        warn("点 Dock 的图鉴或按 ⌃⌥A 进入场景或图鉴。在场景里按 B 直接打开应用图鉴，按 Esc 或点向导展开主菜单，Tab 打开轮盘，点空位直接添加应用。按 ⌘W 回到之前的窗口。\n\n从左到右，前四格可用 ⌃⌥1–4 切换。右键可固定、移除或正常退出运行中的应用，左右拖动可排序。打开「与 Mac Dock 双向同步固定和排序」后，这些修改也会写到系统 Dock。点文件夹或按空格，用访达打开桌面。按住 ⌥ 点文件夹可临时使用主题视图。\n\n在主题名菜单点「在其他应用右侧保留常用栏」，即可从右栏切换应用。上方箭头回场景，下方箭头收起。指针贴屏幕底边可唤出 Dock，移开自动收起。按 ⌃⌥D 临时显示或收起，⌃⌥L 进出景匣桌面。点 Mac 菜单栏里的景匣徽记或右键桌面即可换主题，桌面上沿的淡纹和菜单栏徽记可以分别关闭。暂停或退出会恢复系统程序坞设置。")
    }
    func applicationWillTerminate(_ notification:Notification){
        paused=true;present=false
        stopSideTrip();sideRail.hide();receipt.hide()
        inventoryWindow?.close()
        focusTrim.stop()
        GatePlayback.shared.stop()
        syncDesktopEdge()
        cabinet?.close();mainWindow?.orderOut(nil)
        rails.forEach{$0.hide()}
        ws.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        for k in keys.values{UnregisterEventHotKey(k)}
        if let h=receiver{RemoveEventHandler(h)}
        pointerTimer?.invalidate()
        DistributedNotificationCenter.default().removeObserver(self)
        clockTimer?.invalidate()
        if let item=status{NSStatusBar.system.removeStatusItem(item)}
        backingJob?.cancel()
        if canUpdateBackdrop && matchMenu && !(loggingOut && SMAppService.mainApp.status == .enabled){backdrop.restore()}
        guardDock.end()
    }
}

// macOS always owns the menu. The desktop has no status overlay or clickable title.
private extension Workshop {
    var showsTrim:Bool{!prefs.bool(forKey:"HideDesktopTrim")}

    func syncDesktopEdge(){
        if let screen=NSScreen.screens.first{world?.menuHeight=MenuTrim.height(for:screen)}
        syncNative()
    }
    func updateBarLight(){
        guard let night=world?.night,Skin.current.barNight != night else{return}
        Skin.current.barNight=night
        if Skin.current.barImages.keys.contains(where:{$0.hasSuffix("-dark")}){
            rails.forEach{$0.hide()};rails.removeAll()
            refresh(true)
        }
        world?.needsDisplay=true
        syncNative()
    }
    func addEdgeOptions(_ m:NSMenu){
        let trim=pick("桌面上沿显示主题淡纹",in:m){[weak self] in
            guard let s=self else{return}
            s.prefs.set(s.showsTrim,forKey:"HideDesktopTrim")
            s.world?.showsTrim=s.showsTrim
        }
        trim.state=showsTrim ? .on:.off
        trim.toolTip="只在桌面上画淡纹，Mac 菜单栏始终可用。"
        let mark=pick("菜单栏显示主题徽记",in:m){[weak self] in
            guard let s=self else{return}
            s.prefs.set(s.themedNative,forKey:"PlainSystemMenu")
            s.syncNative()
        }
        mark.state=themedNative ? .on:.off
        mark.toolTip="关闭后，景匣在 Mac 菜单栏里使用简洁的房子图标。"
    }
}
