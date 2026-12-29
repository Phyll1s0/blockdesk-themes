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
    @objc func perform(_ sender:NSMenuItem){body()}
}
@discardableResult private func pick(_ name:String,in menu:NSMenu,_ action:@escaping ()->Void)->NSMenuItem{
    let target=LakeChoice(action)
    let m=NSMenuItem(title:name,action:#selector(LakeChoice.perform(_:)),keyEquivalent:"")
    m.representedObject=target;m.target=target;menu.addItem(m);return m
}

final class Workshop:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var mainWindow:LakeDeskWindow!
    private var world:LakeWorld!
    private var status:NSStatusItem!
    private var cabinet:LakeCabinet?
    private var clockTimer:Timer?
    private var pointerTimer:Timer?
    private var tick=0
    private var keys=[Int:EventHotKeyRef]()
    private var receiver:EventHandlerRef?
    private var present=false, paused=false
    private var changingScreen=false,displayedHelp=false
    private var lastFrame=NSRect.zero
    private var previous:NSRunningApplication?
    private let ws=NSWorkspace.shared
    private let desktop=FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
    private var bench:URL{desktop.appendingPathComponent("方境 · 工作台",isDirectory:true)}
    private var quiet:Bool{ws.accessibilityDisplayShouldReduceMotion}
    private let menu=NSMenu()
    private var wallpaper:NSImage
    private var backLevel:NSWindow.Level{NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)}
    private let catalog=LakeCatalog()
    private var items=[LakeApp]()
    private var rails=[WorkRail]()
    private let guardDock=DockSession()
    private var enableDock=true
    private let prefs=UserDefaults.standard
    private var alsoSecondary:Bool{prefs.bool(forKey:"BothScreens")}
    private var size:CGFloat{
        let stored=prefs.integer(forKey:"DockSize")
        return [42,52,62,72].contains(stored) ? CGFloat(stored):52
    }
    private var screens:[NSScreen]{
        let displays=NSScreen.screens
        return Array(displays.prefix(alsoSecondary ? displays.count:1))
    }
    init(image:NSImage){wallpaper=image;super.init()}
    func applicationDidFinishLaunching(_ n:Notification){
        NSApp.setActivationPolicy(.accessory)
        prefs.register(defaults:["BothScreens":true])
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"house.fill",accessibilityDescription:"湖畔工坊")
        status.button?.toolTip="湖畔工坊 · 桌面、常驻 Dock 与登录设置"
        status.menu=menu;menu.delegate=self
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
        if CommandLine.arguments.contains("--enable-login"){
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
        DispatchQueue.main.asyncAfter(deadline:.now()+1.4){[weak self] in self?.refresh(true);self?.report()}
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
            Skin.current=new;wallpaper=scene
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
    private func skinsMenu()->NSMenuItem{
        let top=NSMenuItem(title:"桌面风格",action:nil,keyEquivalent:"")
        let choices=NSMenu()
        for theme in [Skin.lake,Skin.orbit] {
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
            case .cabinet:s.browse(s.bench,raise:false,on:dock.display)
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
        motion();refresh(true)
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
            else{self.refresh(true)}
        }
    }
    @objc private func motion(){
        world?.reduce=quiet;world?.ambient()
        rails.forEach{$0.shelf.reduce=quiet}
    }
    private func refresh(_ force:Bool=false){
        guard !paused else{return}
        let displays=screens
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
            rail.refresh(list,screen:screen,size:size,active:present,cabinet:cabinet?.window.isVisible==true,force:force)
        }
    }
    @objc private func changed(_ note:Notification){
        let wake=note.name==NSWorkspace.didActivateApplicationNotification || note.name==NSWorkspace.didWakeNotification || note.name==NSWorkspace.activeSpaceDidChangeNotification
        DispatchQueue.main.asyncAfter(deadline:.now()+0.12){ [weak self] in self?.refresh(wake) }
    }
    func applicationDidBecomeActive(_ notification:Notification){refresh()}
    private func timeChanged(){
        guard !paused else{return}
        tick += 1
        if tick%4==0{refresh()}
        rails.forEach{$0.tick()}
    }
    private func enter(){
        guard let w=mainWindow else{return}
        if !present,let other=ws.frontmostApplication,other.processIdentifier != getpid(){previous=other}
        if paused{
            paused=false
            if enableDock{hideSystemDock()}
        }
        present=true
        w.level = .normal
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
        if let fileWindow=cabinet?.window,fileWindow.isVisible{fileWindow.makeKeyAndOrderFront(nil)}
        refresh(true)
        if !displayedHelp && !quiet{
            displayedHelp=true
            world.showHints=true
            DispatchQueue.main.asyncAfter(deadline:.now()+2.4){[weak self] in self?.world.showHints=false}
        }
    }
    private func lower(){
        present=false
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
        if present{dismiss()}else{cabinet?.close()}
        mainWindow.orderOut(nil)
        rails.forEach{$0.hide()}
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
        case .folder,.chest: browse(bench)
        case .desktop: browse(desktop)
        case .downloads: browse(FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0])
        case .applications:browse(URL(fileURLWithPath:"/Applications",isDirectory:true),raise:false)
        case .light:if !present{enter()};world.night.toggle()
        default:
            guard let id=item.bundleID else{return}
            if let a=items.first(where:{$0.id==id}){open(a)}
            else if let url=ws.urlForApplication(withBundleIdentifier:id){open(LakeApp(id:id,title:item.name,url:url,isRunning:false,pinned:false,active:false))}
            else{warn("找不到“"+item.name+"”。")}
        }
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
        pick("打开工作台",in:m){[weak self] in guard let s=self else{return};s.browse(s.bench,raise:false)}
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
            let entry=NSMenuItem(title:"打开"+object.name,action:#selector(LakeChoice.perform(_:)),keyEquivalent:"")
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
        let hint=keys[0] == nil ? "":"     ⌃⌥L"
        pick((present ? "回到应用":"进入工坊")+hint,in:m){[weak self] in self?.toggle()}
        if !paused{
            pick((rails.contains(where:{$0.showing}) ? "收起 Dock":"唤出 Dock")+(keys[5] == nil ? "":"     ⌃⌥D"),in:m){[weak self] in self?.fold()}
        }
        pick("打开储物柜",in:m){[weak self] in guard let s=self else{return};s.browse(s.bench,raise:false)}
        pick("在访达中打开桌面",in:m){[weak self] in guard let s=self else{return};s.ws.open(s.desktop)}
        m.addItem(.separator())
        pick("固定应用…",in:m){[weak self] in self?.selectApp()}
        let settings=NSMenuItem(title:"Dock 与显示器",action:nil,keyEquivalent:"")
        let sub=NSMenu()
        for (name,v) in [("小",42),("标准",52),("大",62),("特大",72)]{
            let i=pick(name,in:sub){[weak self] in self?.prefs.set(v,forKey:"DockSize");self?.refresh(true)}
            if CGFloat(v)==size{i.state = .on}
        }
        sub.addItem(.separator())
        let second=pick("副屏也显示工坊 Dock",in:sub){[weak self] in
            guard let s=self else{return}
            s.prefs.set(!s.alsoSecondary,forKey:"BothScreens");s.refresh(true)
        };second.state=alsoSecondary ? .on:.off
        let native=pick("运行期间自动隐藏系统程序坞",in:sub){[weak self] in
            guard let s=self else{return}
            s.enableDock.toggle()
            if !s.paused{if s.enableDock{s.hideSystemDock()}else{s.guardDock.end()}}
            s.prefs.set(!s.enableDock,forKey:"PreserveSystemDock");s.refresh(true)
        };native.state=enableDock ? .on:.off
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
        pick(title,in:m){[weak self] in self?.toggleLogin()}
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
        warn("从左到右，前四格可用 ⌃⌥1–4 切换。右键固定或移除，左右拖动可排序。文件夹打开工作台，飞船或木箱回到桌面。\n\n其他应用在前台时，指针贴屏幕底边可唤出 Dock，移开自动收起。按 ⌃⌥D 临时显示或收起，⌃⌥L 进出工坊。小屋菜单可以切换风格。暂停或退出会恢复系统程序坞设置。")
    }
    func applicationWillTerminate(_ notification:Notification){
        paused=true;present=false
        cabinet?.close();mainWindow?.orderOut(nil)
        rails.forEach{$0.hide()}
        ws.notificationCenter.removeObserver(self)
        for k in keys.values{UnregisterEventHotKey(k)}
        if let h=receiver{RemoveEventHandler(h)}
        pointerTimer?.invalidate()
        DistributedNotificationCenter.default().removeObserver(self)
        clockTimer?.invalidate()
        if let item=status{NSStatusBar.system.removeStatusItem(item)}
        guardDock.end()
    }
}
