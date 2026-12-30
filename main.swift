import AppKit

if DockSession.runHelperIfNeeded(){exit(0)}

let args=CommandLine.arguments
let fm=FileManager.default

func fail(_ text:String)->Never{
    fputs((text+"\n").cString(using:.utf8)!,stderr)
    exit(2)
}
let mode=args.dropFirst().first ?? ""
if mode=="--gate-state" || mode=="--gate-off" {
    guard args.count==2,geteuid() != 0 else{fail("请使用当前普通账户。")}
    if mode=="--gate-off" && GateSettings.enabled {
        let domain="studio.scenepack.importer" as CFString
        CFPreferencesSetAppValue(GateSettings.key as CFString,kCFBooleanFalse,domain)
        guard CFPreferencesAppSynchronize(domain),!GateSettings.enabled else{fail("未能关闭解锁动画。")}
    }
    print(GateSettings.enabled ? "on":"off")
    exit(0)
}
// Finish before starting AppKit or touching the desktop, Dock, or theme.
if mode=="--login-state" || mode=="--login-set" {
    do {
        let result:DesktopLogin
        switch Array(args.dropFirst()) {
        case ["--login-state"]:result=try DesktopLogin.read()
        case ["--login-set","on"]:result=try DesktopLogin.setEnabled(true)
        case ["--login-set","off"]:result=try DesktopLogin.setEnabled(false)
        default:fail("用法：--login-state 或 --login-set on|off")
        }
        print(result.rawValue)
    } catch {fail(error.localizedDescription)}
    exit(0)
}
// A verified source may be edited before import. The helper only returns
// bounded visual data and never copies or replaces the original .blockskin.
func loadSelection()throws->Skin{
    if let skin=SkinStore.get(){return skin}
    guard !SkinStore.hasSelection else{throw Skin.Invalid("当前桌面文件已损坏，请重新导入。")}
    return .lake
}
if ["--design-read","--design-write"].contains(mode){
    guard args.count==3, geteuid() != 0 else{fail("请指定要编辑的桌面。")}
    do {
        let store=SceneProfiles.standard
        let active=try loadSelection()
        let skin=args[2]=="active" ? active:try Skin.read(URL(fileURLWithPath:args[2]))
        let revision:SceneRevision
        if mode=="--design-read"{
            revision=try store.load(skin,legacy:skin.source==active.source)
        }else{
            let data=FileHandle.standardInput.readData(ofLength:16385)
            let request=try SceneRevision.decode(SceneRevision.self,data)
            guard request.id==SceneRevision.key(for:skin) else{throw Skin.Invalid("桌面已经切换，请重新打开编辑器。")}
            let original=try store.load(skin,legacy:skin.source==active.source)
            guard original.revision==request.revision else{throw Skin.Invalid("此主题最近已被修改，请重新打开编辑器。")}
            try store.migrate(active)
            let migrated=try store.load(skin)
            guard migrated.revision==original.revision || (original.revision=="default" && migrated.design==original.design) else{
                throw Skin.Invalid("设置刚刚变化，原有改动未被覆盖。")
            }
            revision=try store.update(skin,expected:migrated){$0=request.design}
            DesktopMotion.notify()
        }
        print(String(decoding:try JSONEncoder().encode(revision),as:UTF8.self))
    } catch{fail(error.localizedDescription)}
    exit(0)
}
// Administrative entry points only address the normal, same-session Workshop app.
// Its pipe-owned --dock-guard is never stopped independently.
if ["--host-state","--ensure-desktop","--quit-and-restore","--motion-status","--motion-on","--motion-off","--tune"].contains(mode) {
    let id="studio.blockdesk.workshop"
    func running()->[NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier:id).filter{
            $0.processIdentifier != getpid() && !$0.isTerminated && $0.activationPolicy != .prohibited
                && $0.executableURL?.lastPathComponent=="Workshop"
        }
    }
    func token(_ app:NSRunningApplication)->String {
        "\(app.processIdentifier)-\(Int((app.launchDate?.timeIntervalSince1970 ?? 0)*1000))"
    }
    func waitFor(_ seconds:Double,_ ready:()->Bool) {
        let end=ProcessInfo.processInfo.systemUptime+seconds
        while !ready() && ProcessInfo.processInfo.systemUptime<end{
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.05))
        }
    }
    let hosts=running()
    let elsewhere=hosts.contains{ target in
        guard let location=target.bundleURL else{return false}
        return location.resolvingSymlinksInPath().path != Bundle.main.bundleURL.resolvingSymlinksInPath().path
    }
    switch mode {
    case "--host-state":
        print(hosts.isEmpty ? "stopped":elsewhere && args.contains("--check-location") ? "other":"running")
    case "--ensure-desktop":
        guard Bundle.main.bundleIdentifier==id,geteuid() != 0 else{fail("请以普通用户运行完整的景匣桌面。")}
        guard !elsewhere else{fail("请先停止来自其他位置的桌面，再启动当前版本。")}
        if !hosts.isEmpty{print("running");exit(0)}
        let options=NSWorkspace.OpenConfiguration()
        options.activates=false
        options.createsNewApplicationInstance=true
        options.arguments=["--desktop"]
        var launched:NSRunningApplication?,finished=false
        NSWorkspace.shared.openApplication(at:Bundle.main.bundleURL,configuration:options){ target,_ in
            launched=target;finished=true
        }
        waitFor(12){finished}
        guard let target=launched,target.processIdentifier != getpid(),!target.isTerminated else{fail("未能启动桌面，请在景匣中重试。")}
        print(token(target))
    case "--quit-and-restore":
        guard args.count<=3 else{fail("无效的退出请求。")}
        let selected=hosts.filter{args.count==2 || token($0)==args[2]}
        if args.count==3 && selected.isEmpty{print("original host no longer running");exit(0)}
        for host in selected where !host.isTerminated {
            if !host.terminate() && !host.isTerminated {fail("景匣桌面暂未接受退出请求，请检查未关闭的对话框。")}
        }
        // In a short-lived CLI the NSRunningApplication snapshot can outlive the
        // process. Signal 0 only asks the kernel whether the original PID exists.
        func stopped(_ target:NSRunningApplication)->Bool {
            if target.isTerminated {return true}
            let pid=target.processIdentifier
            return pid>1 && Darwin.kill(pid,0) == -1 && errno==ESRCH
        }
        waitFor(8){selected.allSatisfy(stopped) && !DockSession.restorePending}
        guard selected.allSatisfy(stopped) else{fail("景匣桌面尚未退出。")}
        guard !DockSession.restorePending else{fail("系统 Dock 还原尚未完成。")}
        print("stopped")
    default:
        let local:SceneRevision
        do{
            let base=try loadSelection()
            let store=SceneProfiles.standard
            if mode=="--motion-status" {
                local=try store.load(base,legacy:true)
            }else{
                guard !elsewhere else{fail("检测到其他桌面版本，请先停止它。")}
                try store.migrate(base)
                let current=try store.load(base)
                if mode=="--tune" {
                    guard args.count==3 || args.count==4 else{fail("请提供一份完整的桌面设置 JSON。")}
                    if args.count==4 && args[3] != current.id+":"+current.revision {
                        fail("主题或动效已变化，请重新执行调节命令。")
                    }
                    let tuning=try DesktopMotion.Tuning.parse(Data(args[2].utf8))
                    local=try store.update(base,expected:current){$0.appearance.tuning=tuning}
                }else{
                    if args.count==3 && args[2] != current.id {fail("主题已变化，请重试。")}
                    local=try store.update(base,expected:current){$0.appearance.enabled=mode=="--motion-on"}
                }
                DesktopMotion.notify()
            }
        }catch{fail(error.localizedDescription)}
        var answer=DesktopMotion.Report(enabled:local.design.appearance.enabled,running:!hosts.isEmpty,
                                        state:hosts.isEmpty ? "未运行":"等待响应",tuning:local.design.appearance.tuning,
                                        themeID:local.id,revision:local.revision,hotspotCount:local.design.zones.count,
                                        dockSize:local.design.appearance.dockSize)
        if elsewhere {
            answer.state="其他版本运行中"
        } else if !hosts.isEmpty {
            let center=DistributedNotificationCenter.default(),probe=UUID().uuidString
            var result:DesktopMotion.Report?
            let observer=center.addObserver(forName:DesktopMotion.response,object:probe,queue:.main){ note in
                if let data=note.userInfo?["report"] as? Data,data.count<=1024,
                   let decoded=try? JSONDecoder().decode(DesktopMotion.Report.self,from:data),
                   decoded.tuning.valid, decoded.themeID==local.id, decoded.revision==local.revision,
                   DesktopMotion(rawValue:decoded.state) != nil {
                    result=decoded
                }
            }
            center.postNotificationName(DesktopMotion.request,object:probe,userInfo:nil,deliverImmediately:true)
            waitFor(1.5){result != nil}
            center.removeObserver(observer)
            if let result=result {answer=result}
        }
        guard let json=try? JSONEncoder().encode(answer) else{fail("无法读取动态桌面状态。")}
        print(String(decoding:json,as:UTF8.self))
    }
    exit(0)
}
// A mistyped or newer diagnostic command must never fall through to a live
// desktop. Validate command-only modes before setting up AppKit or Dock.
let launchOptions:Set<String>=["--desktop","--show-dock","--no-system-change","--match-menu","--enable-login"]
switch mode {
case "--icons","--verify":
    guard args.count==3 else{fail("请提供输出目录。")}
case "--preview","--theme","--apply-skin","--check-skin","--undo-theme","--finder-folders",
     "--inspect-dock-menus","--status":break
default:
    guard args.dropFirst().allSatisfy({launchOptions.contains($0) || $0.hasPrefix("-psn_")}) else{
        fail("桌面组件不认识此命令，请检查景匣版本。")
    }
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let preview=mode=="--preview"
if ["--theme","--check-skin","--apply-skin","--preview","--undo-theme"].contains(mode){
    do{
        let skin:Skin
        if mode=="--undo-theme"{
            guard args.count==2,let prev=SkinStore.get("Previous") else{throw Skin.Invalid("没有可还原的主题")}
            skin=prev
        }else{
            guard args.count==(preview ? 4:3) else{throw Skin.Invalid("请提供主题，预览时还需指定新的输出目录")}
            if args[2]=="tape",let t=Skin.sixth{skin=t}
            else if args[2]=="lake" || args[2]=="orbit"{skin=args[2]=="lake" ? .lake:.orbit}
            else{skin=try Skin.read(URL(fileURLWithPath:args[2]))}
        }
        _ = try skin.picture()
        if preview {Skin.current=skin}
        else if mode=="--check-skin"{print("OK",skin.name);exit(0)}
        else{try SceneProfiles.standard.migrate(SkinStore.get() ?? .lake);try SkinStore.choose(skin);print("Selected",skin.name);exit(0)}
    }catch{fail(error.localizedDescription)}
}else if mode != "--verify" && mode != "--icons"{
    if mode=="--status" || mode.isEmpty || mode=="--desktop" || mode.hasPrefix("--no-system-change") || mode=="--enable-login" {
        LiveDesign.select(SkinStore.get() ?? .lake)
    }else{Skin.current=SkinStore.get() ?? .lake}
}
if mode=="--finder-folders"{
    guard args.count==3,["on","off"].contains(args[2]) else{fail("使用 --finder-folders on 或 off")}
    do{
        let count=try FinderFolders(home:fm.homeDirectoryForCurrentUser).sync(enabled:args[2]=="on")
        print("Finder",args[2],count)
        exit(0)
    }catch{fail(error.localizedDescription)}
}
guard let picture=try? Skin.current.picture() else{fail("缺少景匣桌面底图")}
func artData(size:NSSize, paint:()->Void)throws ->Data{
    let w=Int(size.width),h=Int(size.height)
    guard let b=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
          let gc=NSGraphicsContext(bitmapImageRep:b) else{throw CocoaError(.fileWriteUnknown)}
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=gc;gc.imageInterpolation = .high
    gc.cgContext.clear(CGRect(origin:.zero,size:size));paint()
    gc.flushGraphics();NSGraphicsContext.restoreGraphicsState()
    guard let data=b.representation(using:.png,properties:[:]) else{throw CocoaError(.fileWriteUnknown)}
    return data
}
func writeArt(_ file:URL, size:NSSize, paint:()->Void)throws {
    try artData(size:size,paint:paint).write(to:file,options:.withoutOverwriting)
}
// All testing/export modes are offline, independent of the running desktop.
if args.count==3 && args[1]=="--icons" {
    Skin.current=Skin.sixth ?? .orbit
    let folder=URL(fileURLWithPath:args[2])
    for v in [16,32,128,256,512]{for scale in [1,2]{
        let w=CGFloat(v*scale),sz=NSSize(width:w,height:w)
        let n="icon_\(v)x\(v)"+(scale==1 ? "":"@2x")+".png"
        try writeArt(folder.appendingPathComponent(n),size:sz){
            TapeRail().appIcon(in:.init(origin:.zero,size:sz))
        }
    }}
    exit(0)
}
if preview || (args.count==3 && args[1]=="--verify") {
    verifyMenuDispatch()
    precondition(DockScale(manual:0,system:nil).points==64)
    precondition(DockScale(manual:0,system:55.2).points==55)
    precondition(DockScale(manual:52,system:64).points==52)
    precondition(DockScale(manual:0,system:140).points==128)
    precondition(DockScale(manual:0,system:8).points==16)
    let demoStatus=LiveStatus(battery:82,charging:true,pluggedIn:true,wifi:true,online:true,viaWifi:true,volume:55,canAdjustVolume:true)
    for w:CGFloat in [640,768,900,1024,1152,1280,1470,1920,2560]{
        for gap:ClosedRange<CGFloat>? in [nil,(w/2-97)...(w/2+97)]{
            let bar=WorkshopHeader(size:NSSize(width:w,height:38),gap:gap,data:demoStatus)
            bar.checkButtons()
            bar.update(LiveStatus(),night:true)
            bar.checkButtons()
        }
    }
    print("PASS · header actions, screen edges, battery hotplug and notch exclusion")
    let output=URL(fileURLWithPath:args.last!,isDirectory:true)
    guard !fm.fileExists(atPath:output.path) else{fail("请选择新的预览目录")}
    try fm.createDirectory(at:output,withIntermediateDirectories:false)
    let skin=Skin.current
    let badge=NativeMark.badge(skin)
    precondition(!badge.isTemplate && badge.size.width>=20 && badge.size.width<40)
    precondition(NativeEdge.layout(frame:.init(x:0,y:0,width:1470,height:956),visible:.init(x:0,y:0,width:1470,height:924),cutout:32)==nil)
    precondition(NativeEdge.layout(frame:.init(x:0,y:0,width:1920,height:1080),visible:.init(x:0,y:0,width:1920,height:1080),cutout:0)==nil)
    try writeArt(output.appendingPathComponent("系统栏标记.png"),size:NSSize(width:1000,height:56)){
        NSGraphicsContext.current?.cgContext.scaleBy(x:2,y:2)
        lakeColor(skin.tape ? 0x101113:skin.base).setFill();NSRect(x:0,y:0,width:500,height:28).fill()
        NativeMark.drawEdge(.init(x:0,y:0,width:500,height:3),skin)
        badge.draw(in:.init(x:round(250-badge.size.width/2),y:6,width:badge.size.width,height:badge.size.height))
    }
    let test=output.appendingPathComponent("示例目录",isDirectory:true)
    for part in ["笔记","项目","影像","声音"]{try fm.createDirectory(at:test.appendingPathComponent(part),withIntermediateDirectories:true)}
    let case1=LakeCabinet(root:test,onClosed:{})
    try case1.renderPreview(test,to:output.appendingPathComponent("储物柜.png"))
    for size in [NSSize(width:1920,height:1080),NSSize(width:1470,height:956),NSSize(width:1280,height:720)]{
        let desktop=LakeWorld(size:size,picture:picture)
        desktop.localLight=true
        desktop.menuHeight = size.width==1470 ? 38:25
        precondition(desktop.tab.frame.maxY<=size.height-desktop.menuHeight)
        precondition(desktop.tab.isAccessibilityElement() && desktop.accessibilityChildren()?.count==desktop.lakeTargets.count+1)
        precondition(desktop.hitTest(NSPoint(x:desktop.tab.frame.midX,y:desktop.tab.frame.midY))===desktop.tab)
        if size.width==1470{
            let background=try desktop.desktopBacking()
            precondition(!background.isEmpty && !desktop.backgroundOnly)
        }
        let notch=size.width==1470
        let header=WorkshopHeader(size:.init(width:size.width,height:notch ? 38:36),gap:notch ? 646...825:nil,data:demoStatus)
        desktop.headerHeight=header.bounds.height
        precondition(desktop.tab.isHidden && desktop.accessibilityChildren()?.count==desktop.lakeTargets.count)
        header.checkButtons()
        if size.width == 1920 || notch{
            let file=output.appendingPathComponent(notch ? "刘海屏顶栏.png":"主题顶栏.png")
            try writeArt(file,size:header.bounds.size){header.draw(header.bounds)}
        }
        let tools=LakeShelf(frame:.zero)
        // Previews use a fixed demonstration set. Never include the user's pins or activity.
        let demo=["com.apple.finder","com.apple.Safari","com.apple.mail","com.apple.Notes","com.apple.Terminal","com.apple.systempreferences","com.apple.Photos","com.apple.clock"]
        let list=demo.enumerated().map{ i,id -> LakeApp in
            let u=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) ?? Bundle.main.bundleURL
            return LakeApp(id:id,title:id,url:u,isRunning:[0,2].contains(i),pinned:true,active:false)
        }
        tools.configure(list,available:DockScale.available(size.width,system:true),requested:64,folded:false,system:true)
        precondition(tools.cell==64 && tools.frame.height+6==85)
        if Skin.current.modern{precondition(tools.artSide(tools.tools[0])==64)}
        precondition(tools.bounds.width<=size.width*0.88)
        precondition(tools.tools.prefix(4).map{$0.id}.prefix(min(4,list.count)).elementsEqual(list.prefix(4).map{$0.id}))
        for i in tools.tools.indices {
            let point=tools.slot(i)
            precondition(tools.index(NSPoint(x:point.midX,y:point.midY))==i)
        }
        for target in desktop.lakeTargets {
            let pt=NSPoint(x:desktop.plate.minX+target.area.midX*desktop.scale,y:desktop.plate.maxY-target.area.midY*desktop.scale)
            guard desktop.target(at:pt)==target.item else{fail("热点中心存在冲突 "+target.title)}
            if !desktop.bounds.contains(pt) || pt.y < tools.frame.height+6 || pt.y > size.height-48{
                print("WARN",Int(size.width),"检查裁切或遮挡",target.title)
            }
        }
        tools.atHome=false
        func compose(_ name:String) throws{
            try writeArt(output.appendingPathComponent(name+".png"),size:size){
                desktop.draw(desktop.bounds)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.cgContext.translateBy(x:0,y:size.height-header.bounds.height)
                header.update(demoStatus,night:desktop.night)
                header.draw(header.bounds)
                NSGraphicsContext.restoreGraphicsState()
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.cgContext.translateBy(x:round((size.width-tools.bounds.width)/2),y:6)
                tools.draw(tools.bounds)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        try compose("工坊-\(Int(size.width))")
        if size.width==1920{
            try writeArt(output.appendingPathComponent("常驻Dock.png"),size:NSSize(width:tools.bounds.width*2,height:tools.bounds.height*2)){
                NSGraphicsContext.current!.cgContext.scaleBy(x:2,y:2)
                tools.draw(tools.bounds)
            }
            tools.hover(min(4,list.count));tools.step(0,instant:true);try compose("工具栏")
            if desktop.skin.nightImage != nil {
                desktop.night=true;tools.hover(1);tools.step(0,instant:true);try compose("夜晚")
            }
            tools.hover(-1);desktop.showHints=true;desktop.night=false;tools.step(0,instant:true);try compose("提示")
        }
        var invoked=[String]()
        tools.choose={invoked.append($0.id)}
        for (i,item) in tools.tools.prefix(4).enumerated(){
            let c=tools.slot(i)
            func localClick(_ type:NSEvent.EventType,offset:CGFloat) -> NSEvent{
                NSEvent.mouseEvent(with:type,location:NSPoint(x:c.midX+offset,y:c.midY),modifierFlags:[],timestamp:0,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            tools.mouseDown(with:localClick(.leftMouseDown,offset:0))
            tools.mouseDragged(with:localClick(.leftMouseDragged,offset:7))
            tools.mouseUp(with:localClick(.leftMouseUp,offset:7))
            precondition(invoked.last==item.id)
        }
        precondition(invoked.count==4)
        for width in [42,52,62,72]{
            tools.configure(list,available:size.width*0.88,requested:CGFloat(width),folded:false)
            precondition(tools.bounds.width<=size.width*0.88 && tools.cell==CGFloat(width))
        }
        tools.configure(list,available:size.width*0.88,requested:52,folded:true)
        precondition(tools.tools == [.unfold] && tools.bounds.width < 50)
    }
    for key in (Skin.current.tape ? [.arcade,.phone,.assistant,.radio] : LakeItem.belt+[.terminal]){
        let location=key.bundleID.flatMap{NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0)}
        print(key.name,key == .folder || location != nil ? "OK":"Missing")
    }
    print("PASS · 3 screen layouts, four shortcut click targets, dock sizes, folded controls, scene targets and cabinet rendering")
    exit(0)
}
if mode=="--inspect-dock-menus"{
    let workshop=Workshop(image:picture)
    workshop.inspectDockMenus()
    exit(0)
}
if args.contains("--status"){
    let running=NSRunningApplication.runningApplications(withBundleIdentifier:"studio.blockdesk.workshop").filter{$0.processIdentifier != getpid()}
    print("Workshop instances",running.count,"active",running.first?.isActive ?? false)
    for screen in NSScreen.screens{print("Screen",screen.frame,"visible",screen.visibleFrame)}
    print("Theme",Skin.current.name,"material",Skin.current.tape ? "tape":Skin.current.modern ? "alloy":"timber")
    print("Workshop menu",UserDefaults.standard.bool(forKey:"UseNativeMenu") ? "native":"themed", "presentation",app.currentSystemPresentationOptions.rawValue)
    let walls=MenuBackdrop()
    let dockSize=DockScale.current()
    print("Dock size",dockSize.followsSystem ? "macOS":"manual",Int(dockSize.points),"pt")
    print("Native menu style",UserDefaults.standard.bool(forKey:"PlainSystemMenu") ? "plain":"themed",NativeMark.caption(Skin.current))
    print("Wallpaper matching",UserDefaults.standard.bool(forKey:"MatchMenuBackdrop"))
    for (i,screen) in NSScreen.screens.enumerated(){
        print("Display",i+1,"matching wallpaper",walls.owns(screen),"restore journal",walls.hasRecord(screen))
    }
    print("Login",(try? DesktopLogin.read().rawValue) ?? "unknown")
    print(DockSession.describe())
    let list=LakeCatalog().list()
    print("Apps",list.count,"running",list.filter{$0.isRunning}.count,"pinned",list.filter{$0.pinned}.count)
    let ids=Set(running.map{$0.processIdentifier})
    if let windows=CGWindowListCopyWindowInfo(.optionAll,kCGNullWindowID) as? [[String:Any]]{
        for window in windows where window[kCGWindowIsOnscreen as String] as? Bool == true && ids.contains(window[kCGWindowOwnerPID as String] as? Int32 ?? -1){
            if let level=window[kCGWindowLayer as String] as? Int, let rect=window[kCGWindowBounds as String] as? [String:NSNumber]{
                print("Workshop window level",level,rect)
            }
        }
    }
    exit(0)
}
if let id=Bundle.main.bundleIdentifier,
   let existing=NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{$0.processIdentifier != getpid() && $0.activationPolicy != .prohibited && !$0.isTerminated}){
    if let url=existing.bundleURL,!args.contains("--desktop"){
        NSWorkspace.shared.open(url)
    }
    exit(0)
}
let workshop=Workshop(image:picture)
app.delegate=workshop
app.run()
