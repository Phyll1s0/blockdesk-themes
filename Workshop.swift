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

// Exercise AppKit's actual target/action dispatch. "perform" would resolve
// to NSObject.performSelector: and silently lose actions from the menu.
func verifyMenuDispatch(){
    let sample=NSMenu()
    var callbacks=0
    let entry=pick("测试选项",in:sample){callbacks += 1}
    precondition(entry.action == NSSelectorFromString("runBlockdeskMenuItem:"))
    sample.performActionForItem(at:0)
    precondition(callbacks==1)
    print("PASS · AppKit menu activation")
}

final class Workshop:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var mainWindow:LakeDeskWindow!
    private var world:LakeWorld!
    private var status:NSStatusItem!
    private let nativeMenu=NativeMenuStyle()
    private var themedNative:Bool{!prefs.bool(forKey:"PlainSystemMenu")}
    private var loggingOut=false
    private var savedWallTargets:[String]{prefs.stringArray(forKey:"BackdropDisplays") ?? []}
    private var wallCache:[String:Data]=[:]
    private var cabinet:LakeCabinet?
    private var clockTimer:Timer?
    private var pointerTimer:Timer?
    private var tick=0
    private var keys=[Int:EventHotKeyRef]()
    private var receiver:EventHandlerRef?
    private var present=false, paused=false
    private var changingScreen=false
    private var lastFrame=NSRect.zero
    private var previous:NSRunningApplication?
    private let ws=NSWorkspace.shared
    private let desktop=FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
    private var bench:URL{desktop.appendingPathComponent("方境 · 工作台",isDirectory:true)}
    private lazy var finderIcons=FinderWorkbench(root:bench)
    private var finderMode:Bool{prefs.bool(forKey:"UseFinderWorkbench")}
    private var useIcons:Bool{prefs.bool(forKey:"ThemeWorkbenchIcons")}
    private var quiet:Bool{ws.accessibilityDisplayShouldReduceMotion}
    private let menu=NSMenu()
    private var wallpaper:NSImage
    private var backLevel:NSWindow.Level{NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)}
    private let catalog=LakeCatalog()
    private var items=[LakeApp]()
    private var rails=[WorkRail]()
    private var headers=[HeaderPanel]()
    private var themedMenu:Bool{!prefs.bool(forKey:"UseNativeMenu")}
    private var heldOptions:NSApplication.PresentationOptions?
    private var latest=LiveStatus()
    private var readingStatus=false
    private let guardDock=DockSession()
    private let backdrop=MenuBackdrop()
    private var backingJob:DispatchWorkItem?
    private var matchMenu:Bool{prefs.bool(forKey:"MatchMenuBackdrop")}
    private var canUpdateBackdrop:Bool{!CommandLine.arguments.contains("--no-system-change")}
    private var enableDock=true
    private let prefs=UserDefaults.standard
    private var alsoSecondary:Bool{prefs.bool(forKey:"BothScreens")}
    private var screens:[NSScreen]{
        let displays=NSScreen.screens
        return Array(displays.prefix(alsoSecondary ? displays.count:1))
    }
    init(image:NSImage){wallpaper=image;super.init()}
    func applicationDidFinishLaunching(_ n:Notification){
        NSApp.setActivationPolicy(.accessory)
        prefs.register(defaults:["BothScreens":true])
        status=NSStatusBar.system.statusItem(withLength:24)
        status.button?.image=NSImage(systemSymbolName:"house.fill",accessibilityDescription:"湖畔工坊")
        status.button?.toolTip="湖畔工坊 · 桌面、常驻 Dock 与登录设置"
        status.menu=menu;menu.delegate=self
        if canUpdateBackdrop && CommandLine.arguments.contains("--match-menu"){prefs.set(true,forKey:"MatchMenuBackdrop")}
        if canUpdateBackdrop && !matchMenu{backdrop.restore()}
        ws.notificationCenter.addObserver(self,selector:#selector(sessionEnding),name:NSWorkspace.willPowerOffNotification,object:nil)
        if canUpdateBackdrop && CommandLine.arguments.contains("--finder-workbench"){
            prefs.set(true,forKey:"UseFinderWorkbench")
            prefs.set(true,forKey:"ThemeWorkbenchIcons")
        }
        if canUpdateBackdrop && useIcons{syncFinderIcons()}
        bindHotKeys()
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(changedSkin(_:)),name:Skin.changed,object:nil)
        let pointer=Timer(timeInterval:1.0/30.0,repeats:true){[weak self] _ in
            guard let s=self,!s.paused else{return}
            let pt=NSEvent.mouseLocation,time=ProcessInfo.processInfo.systemUptime
            s.rails.forEach{$0.poll(pt,time)}
        }
        pointer.tolerance=0.006;pointerTimer=pointer
        RunLoop.main.add(pointer,forMode:.common)
        for name in [NSWorkspace.didActivateApplicationNotification,NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didWakeNotification,NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didHideApplicationNotification,NSWorkspace.didUnhideApplicationNotification]{
            ws.notificationCenter.addObserver(self,selector:#selector(changed(_:)),name:name,object:nil)
        }
        ws.notificationCenter.addObserver(self,selector:#selector(motion),name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
        enableDock = !CommandLine.arguments.contains("--no-system-change") && !prefs.bool(forKey:"PreserveSystemDock")
        configure()
        if enableDock{hideSystemDock(retry:true)}
        if canUpdateBackdrop && CommandLine.arguments.contains("--enable-login"){
            let s=SMAppService.mainApp
            if s.status != .enabled && s.status != .requiresApproval{
                do{try s.register()}catch{NSLog("Lake login item registration failed: %@",error.localizedDescription)}
            }
            NSLog("Lake login status %ld",s.status.rawValue)
        }
        let timer=Timer(timeInterval:1,repeats:true){[weak self] _ in self?.timeChanged()}
        timer.tolerance=0.09;clockTimer=timer;RunLoop.main.add(timer,forMode:.common)
        if !CommandLine.arguments.contains("--desktop"){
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
    @objc private func changedSkin(_ n:Notification){
        DispatchQueue.main.async{[weak self] in
            guard let s=self,let next=SkinStore.get(),next.source != Skin.current.source else{return}
            s.activateSkin(next)
        }
    }
    private func activateSkin(_ new:Skin) {
        do{
            let scene=try new.picture()
            cabinet?.close();cabinet=nil
            rails.forEach{$0.hide()};rails.removeAll()
            wallCache.removeAll()
            Skin.current=new;wallpaper=scene
            if canUpdateBackdrop && useIcons{syncFinderIcons()}
            world?.night=false
            configure()
            NSLog("Lake theme applied (%@)",new.scene)
        }catch{warn(error.localizedDescription)}
    }
    private func selectSkin(_ new:Skin){
        do{try SkinStore.choose(new);if Skin.current.source != new.source{activateSkin(new)}}
        catch{warn(error.localizedDescription)}
    }
    private func importSkin(){
        let chooser=NSOpenPanel()
        chooser.title="装入工坊主题";chooser.prompt="应用主题"
        chooser.allowedContentTypes=[UTType(filenameExtension:"blockskin") ?? .json,.json]
        chooser.canChooseDirectories=false;chooser.allowsMultipleSelection=false
        NSApp.activate(ignoringOtherApps:true)
        if chooser.runModal() == .OK, let file=chooser.url{
            do{selectSkin(try Skin.read(file))}catch{warn(error.localizedDescription)}
        }
    }
    @objc private func sessionEnding(){loggingOut=true;backingJob?.cancel()}
    private func syncNative(){
        guard let item=status else{return}
        nativeMenu.sync(item,enabled:themedNative && !paused,workshopVisible:!headers.isEmpty)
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
                // Use the normal desktop menu height, even while AppKit is presenting
                // the immersive header or a full-screen app has hidden the system bar.
                let row=max(screen.safeAreaInsets.top+6,NSStatusBar.system.thickness+1,MenuTrim.height(for:screen))
                let key="\(uid)-\(Int(size.width))-\(Int(size.height))-\(Int(row))"
                do{
                    let png:Data
                    if let saved=s.wallCache[key]{png=saved}
                    else{
                        let view=LakeWorld(size:size,picture:s.wallpaper)
                        view.menuHeight=row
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
            DispatchQueue.main.async{[weak self] in self?.warn(reason+" 工坊 Dock 仍可使用，系统程序坞将保持原样。")}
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
        for (i,code) in [kVK_ANSI_L,kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_D].enumerated(){
            var key:EventHotKeyRef?
            let id=EventHotKeyID(signature:0x4C414B45,id:UInt32(i))
            if RegisterEventHotKey(UInt32(code),UInt32(controlKey|optionKey),id,GetApplicationEventTarget(),0,&key)==noErr{keys[i]=key}
        }
    }
    private func keyID(_ id:Int){
        if id==0{toggle();return}
        if paused{return}
        if id==5{fold();return}
        if items.indices.contains(id-1){open(items[id-1])}
    }
    private func makeRail(_ screen:NSScreen)->WorkRail{
        let rail=WorkRail(screen:screen)
        rail.shelf.choose={ [weak self,weak rail] item in
            guard let s=self, let dock=rail else{return}
            switch item{
            case .program(let app):s.open(app)
            case .cabinet:s.openWorkbench(raise:false,on:dock.display)
            case .home:s.toggle()
            case .all:dock.popup(s.appMenu(),piece:item)
            case .fold,.unfold:s.fold()
            }
        }
        rail.shelf.rightClick={ [weak self,weak rail] piece,_,_ in
            guard let s=self,let d=rail else{return}
            if case .program(let app)=piece{d.popup(s.actions(for:app),piece:piece)}
            else{d.popup(s.appMenu(),piece:piece)}
        }
        rail.shelf.rearrange={ [weak self] app,offset in
            self?.catalog.move(app,by:offset);self?.refresh()
        }
        rail.shelf.addApp={ [weak self] url in self?.add(url) }
        return rail
    }
    private func configure(){
        guard let screen=NSScreen.screens.first else{return}
        let f=screen.frame
        lastFrame=f
        let win=LakeDeskWindow(contentRect:f,styleMask:.borderless,backing:.buffered,defer:false)
        win.title=Skin.current.name;win.backgroundColor=lakeColor(Skin.current.base);win.hasShadow=false
        win.acceptsMouseMovedEvents=true;win.isReleasedWhenClosed=false;win.isOpaque=true
        win.collectionBehavior=[.stationary,.canJoinAllSpaces,.ignoresCycle,.fullScreenNone]
        win.level=backLevel
        win.handle={ [weak self] e in self?.localKey(e) ?? false }
        let view=LakeWorld(size:f.size,picture:wallpaper)
        view.menuHeight=MenuTrim.height(for:screen)
        view.tab.openMenu={ [weak self,weak view] in
            guard let s=self,let desk=view else{return}
            let item=s.skinsMenu()
            guard let choices=item.submenu else{return}
            let t=desk.tab.frame
            choices.popUp(positioning:nil,at:NSPoint(x:t.midX-choices.size.width/2,y:t.minY-2),in:desk)
            desk.tabLit=false
        }
        view.night=world?.night ?? false
        view.hit={ [weak self] in self?.use($0) }
        view.context={ [weak self] e,v,k in self?.context(e,v,k) }
        view.clickSky={ [weak self] in
            guard let self=self else{return}
            if self.cabinet?.window.isVisible==true{self.cabinet?.close()}
            if !self.present{self.enter()}
        }
        win.contentView=view;win.setFrame(f,display:false)
        let old=mainWindow
        mainWindow=win;world=view
        if !paused{
            if present{win.level = .normal;win.makeKeyAndOrderFront(nil)}
            else{win.orderFrontRegardless()}
        }
        old?.orderOut(nil)
        syncHeader(rebuild:true)
        motion();refresh(true);updateBackdrop()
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
                if let primary=NSScreen.screens.first{
                    let h=MenuTrim.height(for:primary)
                    if self.headers.isEmpty && h != self.world?.menuHeight{self.world?.menuHeight=h}
                }
                self.syncHeader(rebuild:true)
                self.updateBackdrop()
                self.refresh(true)
            }
        }
    }
    @objc private func motion(){
        world?.reduce=quiet;world?.ambient()
        rails.forEach{$0.shelf.reduce=quiet}
    }
    private func refresh(_ force:Bool=false){
        guard !paused else{return}
        let displays=screens
        let scale=DockScale.current()
        let list=catalog.list()
        items=list
        while rails.count>displays.count{rails.removeLast().hide()}
        for (index,screen) in displays.enumerated(){
            if rails.count<=index{rails.append(makeRail(screen))}
            let rail=rails[index]
            var labels:[String:String]=[:]
            for (i,a) in list.prefix(4).enumerated() where keys[i+1] != nil{labels[a.id]=a.title+"   ⌃⌥"+String(i+1)}
            if keys[0] != nil {labels["#home"]=(present ? "返回应用":Skin.current.name)+"   ⌃⌥L"}
            if keys[5] != nil {labels["#fold"]="收起 Dock   ⌃⌥D";labels["#unfold"]="展开 Dock   ⌃⌥D"}
            rail.labels=labels
            rail.refresh(list,screen:screen,size:scale.points,active:present,cabinet:cabinet?.window.isVisible==true,force:force,system:scale.followsSystem)
        }
    }
    @objc private func changed(_ note:Notification){
        let wake=note.name==NSWorkspace.didActivateApplicationNotification || note.name==NSWorkspace.didWakeNotification || note.name==NSWorkspace.activeSpaceDidChangeNotification
        let recheck=note.name==NSWorkspace.didWakeNotification || note.name==NSWorkspace.activeSpaceDidChangeNotification
        DispatchQueue.main.asyncAfter(deadline:.now()+0.12){ [weak self] in
            self?.refresh(wake);self?.syncNative()
            if recheck{self?.updateBackdrop()}
        }
    }
    func applicationDidBecomeActive(_ notification:Notification){syncHeader();refresh()}
    private func timeChanged(){
        guard !paused else{return}
        tick += 1
        syncNative()
        if tick%4==0{refresh()}
        if !headers.isEmpty{
            if tick%3==0{readStatus()}
            updateHeaders()
        }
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
        w.level = .normal
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
        syncHeader()
        if let fileWindow=cabinet?.window,fileWindow.isVisible{fileWindow.makeKeyAndOrderFront(nil)}
        refresh(true)
    }
    private func lower(){
        present=false
        syncHeader()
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
        paused=true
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
    private func use(_ item:LakeItem){
        world.showHints=false
        switch item {
        case .folder,.chest: openWorkbench()
        case .desktop: browse(desktop)
        case .downloads: browse(FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0])
        case .applications:browse(URL(fileURLWithPath:"/Applications",isDirectory:true),raise:false)
        case .light:if !present{enter()};world.night.toggle();updateHeaders()
        default:
            guard let id=item.bundleID else{return}
            if let a=items.first(where:{$0.id==id}){open(a)}
            else if let url=ws.urlForApplication(withBundleIdentifier:id){open(LakeApp(id:id,title:item.name,url:url,isRunning:false,pinned:false,active:false))}
            else{warn("找不到“"+item.name+"”。")}
        }
    }
    private func openWorkbench(raise:Bool=true,on screen:NSScreen?=nil){
        let alternate=NSApp.currentEvent?.modifierFlags.contains(.option) ?? false
        if finderMode != alternate{openFinder()}
        else{browse(bench,raise:raise,on:screen)}
    }
    private func openFinder(){
        if present{lower()}
        cabinet?.close();rails.forEach{$0.dismiss()}
        let whereTo=FileManager.default.fileExists(atPath:bench.path) ? bench:desktop
        if !ws.open(whereTo){warn("无法在访达中打开此文件夹。")}
    }
    private func syncFinderIcons(interactive:Bool=false){
        guard canUpdateBackdrop else{return}
        do{
            let count=try finderIcons.sync(enabled:useIcons)
            if interactive && useIcons && count==0{
                prefs.set(false,forKey:"ThemeWorkbenchIcons")
                warn("未找到可更新的工作台文件夹。已有的自定义图标会保留。")
            }
        }catch{if interactive{warn(error.localizedDescription)}}
    }
    private func browse(_ dir:URL,raise:Bool=true,on screen:NSScreen?=nil){
        if paused || (raise && !present){enter()}
        world.showHints=false
        let root=FileManager.default.fileExists(atPath:bench.path) ? bench:desktop
        if cabinet==nil{
            cabinet=LakeCabinet(root:root,onClosed:{[weak self] in
                guard let self=self else{return}
                self.refresh()
                if self.present{self.mainWindow.makeKeyAndOrderFront(nil)}
            })
        }
        cabinet?.show(dir==bench ? root:dir,on:screen)
        refresh(true)
    }
    private func open(_ app:LakeApp){
        if present{lower()}
        rails.forEach{$0.dismiss()}
        catalog.launch(app){ [weak self] in self?.warn($0) }
    }
    private func add(_ url:URL){
        do{try catalog.add(url);refresh(true)}catch{warn(error.localizedDescription)}
    }
    private func selectApp(){
        let p=NSOpenPanel()
        p.title="把应用固定到工坊 Dock";p.prompt="固定"
        p.canChooseDirectories=false;p.canChooseFiles=true;p.allowsMultipleSelection=true
        p.allowedContentTypes=[.applicationBundle];p.directoryURL=URL(fileURLWithPath:"/Applications",isDirectory:true)
        NSApp.activate(ignoringOtherApps:true)
        if p.runModal() == .OK{for u in p.urls{add(u)}}
    }
    private func warn(_ details:String){
        let a=NSAlert();a.messageText="湖畔工坊";a.informativeText=details;a.addButton(withTitle:"好");a.runModal()
    }
    private func actions(for app:LakeApp)->NSMenu{
        let m=NSMenu()
        pick(app.title,in:m){[weak self] in self?.open(app)}
        pick("在访达中显示",in:m){[weak self] in self?.ws.activateFileViewerSelecting([app.url])}
        m.addItem(.separator())
        pick(app.pinned ? "从常用中移除":"固定到工坊 Dock",in:m){ [weak self] in
            guard let s=self else{return}
            if app.pinned{s.catalog.unpin(app)}else{s.catalog.pin(app)}
            s.refresh()
        }
        if app.pinned{
            for (name,n) in [("移到首位",-10000),("向左移",-1),("向右移",1)] {
                pick(name,in:m){ [weak self] in self?.catalog.move(app,by:n);self?.refresh() }
            }
        }
        pick("固定其他应用…",in:m){[weak self] in self?.selectApp()}
        m.addItem(.separator())
        pick("打开工作台",in:m){[weak self] in self?.openWorkbench(raise:false)}
        pick("收起 Dock",in:m){[weak self] in self?.fold()}
        return m
    }
    private func appMenu()->NSMenu{
        let m=NSMenu()
        pick("浏览应用程序",in:m){ [weak self] in self?.use(.applications)}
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
        let popup=appMenu()
        if let object=item{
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
    private func populate(_ m:NSMenu){
        m.addItem(skinsMenu())
        addHeaderSwitch(m)
        let hint=keys[0] == nil ? "":"     ⌃⌥L"
        pick((present ? "回到应用":"进入工坊")+hint,in:m){[weak self] in self?.toggle()}
        if !paused{
            pick((rails.contains(where:{$0.showing}) ? "收起 Dock":"唤出 Dock")+(keys[5] == nil ? "":"     ⌃⌥D"),in:m){[weak self] in self?.fold()}
        }
        let fm=NSMenuItem(title:"工作台",action:nil,keyEquivalent:"")
        let options=NSMenu()
        let prefer=pick("默认用访达打开",in:options){[weak self] in
            guard let self=self else{return}
            self.prefs.set(!self.finderMode,forKey:"UseFinderWorkbench")
        }
        prefer.state=finderMode ? .on:.off
        if canUpdateBackdrop{
            let custom=pick("文件夹图标跟随主题",in:options){[weak self] in
                guard let self=self else{return}
                self.prefs.set(!self.useIcons,forKey:"ThemeWorkbenchIcons")
                self.syncFinderIcons(interactive:true)
            }
            custom.state=useIcons ? .on:.off
        }
        options.addItem(.separator())
        pick("在访达中打开",in:options){[weak self] in self?.openFinder()}
        fm.submenu=options;m.addItem(fm)
        pick("打开储物柜",in:m){[weak self] in guard let s=self else{return};s.browse(s.bench,raise:false)}
        pick("在访达中打开桌面",in:m){[weak self] in guard let s=self else{return};s.ws.open(s.desktop)}
        m.addItem(.separator())
        pick("固定应用…",in:m){[weak self] in self?.selectApp()}
        let settings=NSMenuItem(title:"Dock 与显示器",action:nil,keyEquivalent:"")
        let sub=NSMenu()
        let scale=DockScale.current()
        let match=pick("跟随 Mac 程序坞大小",in:sub){[weak self] in
            self?.prefs.removeObject(forKey:"DockSize");self?.refresh(true)
        }
        match.state=scale.followsSystem ? .on:.off
        match.toolTip="使用系统程序坞的图标尺寸，保留工坊的主题、排序和触底显示。"
        sub.addItem(.separator())
        for (name,v) in zip(["小","标准","大","特大"],DockScale.presets){
            let i=pick(name,in:sub){[weak self] in self?.prefs.set(v,forKey:"DockSize");self?.refresh(true)}
            if !scale.followsSystem && CGFloat(v)==scale.points{i.state = .on}
        }
        sub.addItem(.separator())
        let second=pick("副屏也显示工坊 Dock",in:sub){[weak self] in
            guard let s=self else{return}
            s.prefs.set(!s.alsoSecondary,forKey:"BothScreens");s.refresh(true)
        };second.state=alsoSecondary ? .on:.off
        if canUpdateBackdrop{
            let native=pick("运行期间自动隐藏系统程序坞",in:sub){[weak self] in
                guard let s=self else{return}
                s.enableDock.toggle()
                if !s.paused{if s.enableDock{s.hideSystemDock()}else{s.guardDock.end()}}
                s.prefs.set(!s.enableDock,forKey:"PreserveSystemDock");s.refresh(true)
            };native.state=enableDock ? .on:.off
        }
        pick("恢复默认应用排列…",in:sub){[weak self] in
            let a=NSAlert();a.messageText="恢复工坊的默认应用排列？"
            a.informativeText="将重新读取系统程序坞并替换工坊里自定的常用列表，系统程序坞的图标不会改变。"
            a.addButton(withTitle:"恢复");a.addButton(withTitle:"取消")
            if a.runModal() == .alertFirstButtonReturn{self?.catalog.reset();self?.refresh(true)}
        }
        settings.submenu=sub;m.addItem(settings)
        pick(world.night ? "恢复照明":"打开夜灯",in:m){[weak self] in self?.use(.light)}
        pick("显示物件名称     H",in:m){[weak self] in if self?.present==false {self?.enter()};self?.world.showHints=true}
        let login=SMAppService.mainApp.status
        let title = login == .enabled ? "取消登录时进入工坊" : (login == .requiresApproval ? "在系统设置中确认登录项…" : "登录时进入工坊…")
        if canUpdateBackdrop{pick(title,in:m){[weak self] in self?.toggleLogin()}}
        pick("使用说明",in:m){[weak self] in self?.help()}
        m.addItem(.separator())
        if !paused{pick("暂停工坊并还原系统 Dock",in:m){[weak self] in self?.pause()}}
        pick("退出并还原系统 Dock",in:m){NSApp.terminate(nil)}
    }
    private func toggleLogin(){
        let service=SMAppService.mainApp
        do{
            switch service.status{
            case .enabled:try service.unregister()
            case .requiresApproval:SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
            }
        }catch{warn("系统未能更新登录项。请在“系统设置 → 通用 → 登录项与扩展”里选择湖畔工坊。")}
    }
    private func help(){
        warn("从左到右，前四格可用 ⌃⌥1–4 切换。右键固定或移除，左右拖动可排序。文件夹打开工作台，飞船、录像带或木箱回到桌面。\n\n其他应用在前台时，指针贴屏幕底边可唤出 Dock，移开自动收起。按 ⌃⌥D 临时显示或收起，⌃⌥L 进出工坊。点顶栏的主题名切换风格，点「工坊」可分别关闭主题顶栏和系统菜单栏装饰。按 Esc 或切回应用即可使用系统菜单。点系统菜单栏里的主题标记可回到工坊。暂停或退出会恢复系统程序坞设置。")
    }
    func applicationWillTerminate(_ notification:Notification){
        paused=true;present=false
        syncHeader()
        cabinet?.close();mainWindow?.orderOut(nil)
        rails.forEach{$0.hide()}
        ws.notificationCenter.removeObserver(self)
        for k in keys.values{UnregisterEventHotKey(k)}
        if let h=receiver{RemoveEventHandler(h)}
        pointerTimer?.invalidate()
        DistributedNotificationCenter.default().removeObserver(self)
        clockTimer?.invalidate()
        nativeMenu.hide()
        if let item=status{NSStatusBar.system.removeStatusItem(item)}
        backingJob?.cancel()
        if canUpdateBackdrop && matchMenu && !(loggingOut && SMAppService.mainApp.status == .enabled){backdrop.restore()}
        guardDock.end()
    }
}

// Presentation options are managed by AppKit for this running application.
// Never change the user's system-wide menu visibility or intercept other apps.
private extension Workshop {
    func syncHeader(rebuild:Bool=false){
        defer{syncNative()}
        let active=present && !paused && themedMenu && NSApp.isActive
        if !active || rebuild{
            for p in headers{p.orderOut(nil)}
            headers.removeAll()
        }
        guard active else{
            if let previous=heldOptions{
                heldOptions=nil;NSApp.presentationOptions=previous
            }
            world?.headerHeight=0
            if let first=NSScreen.screens.first{
                let h=MenuTrim.height(for:first)
                if h>0 && h != world?.menuHeight{world?.menuHeight=h}
            }
            return
        }
        guard headers.isEmpty else{return}
        if heldOptions==nil{
            heldOptions=NSApp.presentationOptions
            NSApp.presentationOptions=[.hideDock,.hideMenuBar]
        }
        // Hiding the native menu affects the whole desktop, independently of
        // whether a user enabled the optional dock on secondary displays.
        for screen in NSScreen.screens{
            let p=HeaderPanel(screen:screen,data:latest)
            p.bar.select={ [weak self] k,r,v in self?.showHeader(k,frame:r,in:v) }
            headers.append(p)
            p.orderFrontRegardless()
        }
        world?.headerHeight=headers.first?.frame.height ?? 0
        updateHeaders();readStatus()
    }
    func updateHeaders(){
        for p in headers{p.bar.update(latest,night:world?.night ?? false)}
    }
    func readStatus(){
        guard !readingStatus,!headers.isEmpty else{return}
        readingStatus=true
        DispatchQueue.global(qos:.utility).async{
            let data=LiveStatus.read()
            DispatchQueue.main.async{[weak self] in
                guard let s=self else{return}
                s.readingStatus=false;s.latest=data;s.updateHeaders()
            }
        }
    }
    func addHeaderSwitch(_ m:NSMenu){
        let entry=pick("工坊前台使用主题菜单栏",in:m){[weak self] in
            guard let s=self else{return}
            s.prefs.set(s.themedMenu,forKey:"UseNativeMenu")
            s.syncHeader()
        }
        entry.state=themedMenu ? .on:.off
        entry.toolTip="进入工坊时使用整排主题控件，切换应用后恢复系统菜单。"
        let mark=pick("系统菜单栏跟随主题",in:m){[weak self] in
            guard let s=self else{return}
            s.prefs.set(s.themedNative,forKey:"PlainSystemMenu")
            s.syncNative()
        }
        mark.state=themedNative ? .on:.off
        mark.toolTip="给其他应用上方的系统菜单栏加上工坊标记和底线，保留原生菜单功能。"
    }
    func settingsPane(_ id:String){
        guard let url=URL(string:"x-apple.systempreferences:"+id),ws.open(url) else{use(.gear);return}
        if present{lower()}
    }
    func sound(_ action:()->Bool){
        if !action(){settingsPane("com.apple.Sound-Settings.extension")}
        else{readStatus()}
    }
    func showHeader(_ key:HeaderItem,frame r:NSRect,in bar:WorkshopHeader){
        guard present,NSApp.isActive,headers.contains(where:{$0.bar===bar}) else{return}
        var m=NSMenu()
        func caption(_ t:String){m.addItem(withTitle:t,action:nil,keyEquivalent:"")}
        switch key {
        case .home:populate(m)
        case .back:dismiss();return
        case .files:
            for tool in [LakeItem.folder,.desktop,.downloads,.applications]{
                pick(tool.name,in:m){[weak self] in self?.use(tool)}
            }
            m.addItem(.separator())
            pick("在访达中打开桌面",in:m){[weak self] in guard let s=self else{return};s.ws.open(s.desktop)}
        case .apps:
            for (index,app) in items.enumerated(){
                let hint=index<4 && keys[index+1] != nil ? "     ⌃⌥"+String(index+1):""
                let entry=pick(app.title+hint,in:m){[weak self] in self?.open(app)}
                let icon=ws.icon(forFile:app.url.path);icon.size=NSSize(width:18,height:18)
                entry.image=icon
                if app.isRunning{entry.state = .on}
            }
            m.addItem(.separator())
            pick("固定其他应用…",in:m){[weak self] in self?.selectApp()}
            pick("浏览应用程序",in:m){[weak self] in self?.use(.applications)}
        case .view:
            m.addItem(skinsMenu())
            pick(world.night ? "恢复照明":"打开夜灯",in:m){[weak self] in self?.use(.light)}
            pick((world.showHints ? "隐藏物件名称":"显示物件名称")+"     H",in:m){[weak self] in self?.world.showHints.toggle()}
            pick(rails.contains(where:{$0.showing}) ? "收起 Dock":"唤出 Dock",in:m){[weak self] in self?.fold()}
            m.addItem(.separator());addHeaderSwitch(m)
            pick("回到应用     Esc",in:m){[weak self] in self?.dismiss()}
        case .skin:
            let item=skinsMenu()
            guard let choices=item.submenu else{return}
            item.submenu=nil;m=choices
        case .network:
            caption(latest.online ? "已连接网络":"暂无网络连接")
            if let wifi=latest.wifi{
                caption(wifi ? "Wi-Fi 已开启":"Wi-Fi 已关闭")
                pick("Wi-Fi 设置…",in:m){[weak self] in self?.settingsPane("com.apple.wifi-settings-extension")}
            }
            pick("网络设置…",in:m){[weak self] in self?.settingsPane("com.apple.Network-Settings.extension")}
        case .audio:
            if let n=latest.volume{caption("输出音量  \(n)%"+(latest.muted ? "   已静音":""))}
            if latest.canAdjustVolume{
                for (title,delta) in [("提高音量  5%",5),("降低音量  5%",-5)]{
                    pick(title,in:m){[weak self] in self?.sound{LiveStatus.changeVolume(by:delta)}}
                }
                pick(latest.muted ? "取消静音":"静音",in:m){[weak self] in self?.sound{LiveStatus.toggleMute()}}
                m.addItem(.separator())
            }
            pick("声音设置…",in:m){[weak self] in self?.settingsPane("com.apple.Sound-Settings.extension")}
        case .battery:
            if let n=latest.battery{caption("电量  \(n)%")}
            caption(latest.charging ? "正在充电":latest.pluggedIn ? "已接入电源":"使用电池供电")
            pick("电池设置…",in:m){[weak self] in self?.settingsPane("com.apple.Battery-Settings.extension")}
        case .date:
            caption(DateFormatter.localizedString(from:Date(),dateStyle:.full,timeStyle:.short))
            if let url=ws.urlForApplication(withBundleIdentifier:"com.apple.iCal"){
                pick("打开日历",in:m){[weak self] in self?.ws.open(url)}
            }
            pick("打开时钟",in:m){[weak self] in self?.use(.clock)}
            pick("系统设置…",in:m){[weak self] in self?.use(.gear)}
        }
        let width=m.size.width
        let anchor=key == .skin ? r.midX-width/2:r.minX
        let x=max(4,min(anchor,bar.bounds.width-width-4))
        m.popUp(positioning:nil,at:.init(x:floor(x),y:-1),in:bar)
    }
}
