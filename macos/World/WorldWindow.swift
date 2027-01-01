import AppKit
import UniformTypeIdentifiers

// The desktop and a resting scene stay below all document windows. The
// active launcher can receive keys without moving the wallpaper itself.
enum SceneWindowLevels {
    static let desktop=NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
    static let restingScene=NSWindow.Level(rawValue:desktop.rawValue+1)
}

private final class InventoryPanel:NSWindow {
    override func constrainFrameRect(_ rect:NSRect,to screen:NSScreen?)->NSRect{
        // Only the backdrop may extend to the top. Retain AppKit's normal
        // constraints for any other window position, including test windows.
        if let screen,rect==WorldJourney.panelFrame(frame:screen.frame,usable:screen.visibleFrame){return rect}
        return super.constrainFrameRect(rect,to:screen)
    }
    var waitingForGate=false
    override func sendEvent(_ event:NSEvent){
        if waitingForGate {
            switch event.type {
            case .keyDown,.leftMouseDown,.rightMouseDown,.scrollWheel: return
            default:break
            }
        }
        super.sendEvent(event)
    }
    override var canBecomeMain:Bool{true}
    override var canBecomeKey:Bool{true}
}

/// Window-local browsing only. A switch is always a separate, explicit
/// operation with a bound digest. No host action is triggered by a pack.
@MainActor final class WorldWindow:NSObject, NSWindowDelegate {
    nonisolated static let request=Notification.Name("studio.scenepack.importer.showInventory")
    nonisolated static let removalReview=Notification.Name("studio.scenepack.importer.reviewRemoval")
    nonisolated static let visibility=Notification.Name("studio.scenepack.importer.inventoryVisibility")
    private func announceVisibility(_ shown:Bool){
        guard Bundle.main.bundleIdentifier=="studio.scenepack.importer" else{return}
        // The manager has its own preview window. Share visibility only,
        // never which apps or which theme the user is browsing.
        DistributedNotificationCenter.default().postNotificationName(Self.visibility,
            object:String(getpid()),userInfo:["shown":shown],deliverImmediately:true)
    }
    private let engine:WorldEngine?
    private let catalog:LakeCatalog
    private let inventory:WorldInventory
    private let defaults:UserDefaults
    private let panel:InventoryPanel
    private var sources:[WorldSource]=[]
    private var cache=[URL:WorldTheme]()
    private var initial:WorldTheme
    private var index=0
    private var openingSource:WorldSource?
    private var savedSelections=[String:WorldRecall]()
    private var loading=0
    private var lastSwitch:String?
    private var activeID:String?
    private var refreshTimer:Timer?
    private var prior:NSRunningApplication?
    private var returnWatch:WorldReturnWatch?
    var isAway:Bool{returnWatch != nil}
    var allowReturn:()->Bool = {true}
    var onAwayChanged:((Bool)->Void)?
    private let allowSwitch:Bool
    let canvas:WorldCanvas
    var review:((URL?)->Void)?
    var onClose:(()->Void)?
    var didApply:(()->Void)?
    var isVisible:Bool{panel.isVisible}
    var writing=false

    static func liveTheme() -> WorldTheme? {
        guard var skin=SkinStore.get() else{return nil}
        let id=SceneRevision.key(for:skin)
        let settings=UserDefaults(suiteName:"studio.blockdesk.workshop")
        if let bytes=settings?.data(forKey:"SceneDesignV1."+id),
           let saved=try? SceneRevision.decode(SceneRevision.self,bytes),saved.id==id,
           UUID(uuidString:saved.revision) != nil,(try? saved.design.validated(for:skin)) != nil {
            skin=saved.design.rendering(skin)
        }
        guard let scene=try? skin.picture() else{return nil}
        return WorldTheme(skin:skin,recipe:WorldRecipe.active(for:skin),scene:scene)
    }
    init(theme:WorldTheme,engine:WorldEngine?,catalog:LakeCatalog=LakeCatalog(),
         defaults:UserDefaults=WorldInventory.favorites, allowSwitch:Bool=true,active:WorldTheme?=nil,prepared:[LakeApp]?=nil) {
        self.engine=engine;self.catalog=catalog;self.allowSwitch=allowSwitch
        self.defaults=defaults
        initial=theme
        let inventory=WorldInventory(defaults:defaults)
        self.inventory=inventory
        let current=active ?? (theme.file == nil ? theme:nil)
        activeID=current?.id
        inventory.update(prepared ?? catalog.inventory(),theme:theme.id,start:theme.recipe?.start)
        let canvas=WorldCanvas(theme:theme,inventory:inventory,systemDark:Self.dark)
        self.canvas=canvas
        panel=InventoryPanel(contentRect:canvas.bounds,styleMask:.borderless,backing:.buffered,defer:false)
        super.init()
        catalogSources(current:current)
        panel.delegate=self
        panel.title="景匣 · 应用图鉴"
        panel.contentView=canvas
        panel.isReleasedWhenClosed=false
        panel.hidesOnDeactivate=false
        panel.isOpaque=true
        panel.acceptsMouseMovedEvents=true
        panel.backgroundColor=lakeColor(theme.skin.base)
        // A full-size moving document can cause WindowServer to replace
        // the transparent menu backing after a delay. Treat the scene as
        // stationary while keeping all menu items owned by macOS.
        panel.collectionBehavior=[.stationary,.moveToActiveSpace,.fullScreenAuxiliary]
        panel.isExcludedFromWindowsMenu=false
        panel.hasShadow=false
        canvas.onOpen={ [weak self] app in self?.open(app) }
        canvas.onClose={ [weak self] in self?.close() }
        canvas.onChoose={ [weak self] key in self?.handle(key) }
        if engine != nil {
            canvas.onImport={ [weak self] file in
                self?.load(.init(name:file.deletingPathExtension().lastPathComponent,url:file))
            }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(refresh),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(screensChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        updateButtons()
    }
    static var dark:Bool{NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua}
    private func catalogSources(current:WorldTheme?) {
        sources=[WorldSource(name:initial.name,url:initial.file,digest:initial.digest,current:initial.file==nil,
                             worldID:initial.id,components:initial.components)]
        if let file=initial.file {cache[file]=initial}
        if let current, current.id != initial.id {
            sources.append(WorldSource(name:current.name,url:nil,current:true))
            live=current
        }
        if let engine {
            for source in engine.examples where source.url != initial.file {sources.append(source)}
            Task{ [weak self] in
                let items = try? await Task.detached(priority:.utility){try engine.library()}.value
                guard let self,let items else{return}
                self.savedSelections=Dictionary(uniqueKeysWithValues:items.compactMap{item in
                    item.recall.map{($0.key,$0)}
                })
                // A library can contain a short clip, a full film and an
                // older package with the same title. Link the opening scene by
                // content, favoring the package with matching Dock artwork.
                let openingKey=self.live?.id ?? (self.initial.file==nil ? self.initial.id:nil)
                if let openingKey {
                    let matching=items.filter{$0.worldID==openingKey}
                    self.openingSource=matching.first{$0.includesBars} ?? matching.first
                }
                self.updateButtons()
                for item in items where !self.sources.contains(where:{$0.digest==item.digest || $0.url==item.url}) {
                    if item.worldID != nil && item.worldID==openingKey {continue}
                    self.sources.append(item)
                }
            }
        }
    }
    private var live:WorldTheme?
    func gateFinished(){panel.waitingForGate=false}
    func show(on screen:NSScreen?=nil,behindGate:Bool=false) {
        stopReturn()
        panel.level = .normal
        panel.waitingForGate=behindGate
        if let app=NSWorkspace.shared.frontmostApplication,app.activationPolicy == .regular,app.processIdentifier != getpid(){prior=app}
        let chosen=screen ?? NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main
        guard let chosen else{return}
        place(on:chosen)
        updateButtons()
        panel.animationBehavior = .none
        announceVisibility(true)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        panel.makeFirstResponder(canvas)
        refreshTimer?.invalidate()
        let timer=Timer(timeInterval:20,repeats:true){[weak self] _ in
            MainActor.assumeIsolated{
                guard let self else{return}
                self.canvas.systemDark=Self.dark
                let next=self.canvas.theme.automaticPhase(systemDark:Self.dark)
                if next != self.canvas.automatic { self.canvas.updateLight() }
                else if self.canvas.surface == .layout {self.canvas.needsDisplay=true}
            }
        }
        RunLoop.main.add(timer,forMode:.common)
        refreshTimer=timer
    }
    func close(restore:Bool=true){
        guard !writing else{return}
        stopReturn()
        let wasActive=NSApp.isActive
        loading+=1
        refreshTimer?.invalidate();refreshTimer=nil
        canvas.air.stop()
        panel.orderOut(nil)
        announceVisibility(false)
        onClose?()
        if restore,wasActive,let prior,!prior.isTerminated{prior.activate(options:[])}
        prior=nil
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{close();return false}
    func windowDidChangeOcclusionState(_ notification:Notification){canvas.air.refresh()}
    func windowDidBecomeKey(_ notification:Notification){
        if isAway {stopReturn();panel.level = .normal;panel.makeFirstResponder(canvas)}
        announceVisibility(true)
        canvas.air.refresh()
    }
    func windowDidResignKey(_ notification:Notification){
        canvas.air.stop()
        // Activation may change one run loop after the key window does.
        DispatchQueue.main.async{[weak self] in
            guard let self,!self.isAway,!self.writing,self.panel.attachedSheet==nil,
                  self.panel.isVisible,!self.panel.isKeyWindow,!NSApp.isActive else{return}
            self.close(restore:false)
        }
    }
    private func place(on screen:NSScreen){
        let usable=screen.visibleFrame
        let frame=WorldJourney.panelFrame(frame:screen.frame,usable:usable)
        canvas.menuInset=max(0,frame.maxY-usable.maxY)
        panel.setFrame(frame,display:false)
        canvas.sync()
        panel.displayIfNeeded()
    }
    @objc private func screensChanged(){
        guard isVisible,let current=panel.screen ?? NSScreen.main else{return}
        place(on:current)
    }
    @objc private func refresh(){
        guard isVisible else{return}
        inventory.update(catalog.inventory(),theme:canvas.theme.id,start:canvas.theme.recipe?.start)
        canvas.sync()
    }
    private var librarySource:WorldSource?{
        guard canvas.theme.file==nil,let source=openingSource,source.worldID==canvas.theme.id else{return nil}
        return source
    }
    private func updateButtons(){
        canvas.availableComponents=librarySource?.components ?? canvas.theme.components
        canvas.canApply=engine != nil && allowSwitch
        let digest=canvas.theme.digest ?? librarySource?.digest
        canvas.remembered=canvas.canApply && canvas.theme.supported ? digest.flatMap{savedSelections[$0]}:nil
        canvas.canReview=review != nil
        canvas.canUndo=lastSwitch != nil
        canvas.applied=activeID==canvas.theme.id && (canvas.theme.file==nil || appliedDigest==canvas.theme.digest)
        canvas.sync()
    }
    private var appliedDigest:String?
    private func stopReturn(){
        guard let watch=returnWatch else{return}
        watch.stop()
        returnWatch=nil
        canvas.partyInPanel=false
        onAwayChanged?(false)
    }
    // Keep the theme, chosen phase and original pre-scene application.
    // Switching to an unrelated application abandons this trip entirely.
    private func leave(for id:String){
        guard panel.isVisible,!panel.waitingForGate,inventory.returnsToScene,
              id != Bundle.main.bundleIdentifier,allowReturn() else{close(restore:false);return}
        stopReturn()
        canvas.enter(.scene)
        canvas.air.stop()
        let watch=WorldReturnWatch(id,previous:prior,allowed:{ [weak self] in
            guard let self else{return false}
            return self.panel.isVisible && self.panel.isOnActiveSpace && self.allowReturn()
        }){ [weak self] decision in
            guard let self,self.isAway else{return}
            self.stopReturn()
            if decision == .resume {
                self.panel.level = .normal
                self.panel.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps:true)
                self.panel.makeFirstResponder(self.canvas)
                self.canvas.air.refresh()
            }else if !self.panel.isKeyWindow || !NSApp.isActive{
                self.close(restore:false)
            }else{self.panel.level = .normal;self.canvas.air.refresh()}
        }
        returnWatch=watch
        // Keep a transparent menu backing for the desktop. Do not leave a
        // screen-sized document in front of the user's other apps.
        panel.level=SceneWindowLevels.restingScene
        watch.start()
        if Bundle.main.bundleIdentifier=="studio.scenepack.importer",inventory.showsSideRail,
           !NSRunningApplication.runningApplications(withBundleIdentifier:"studio.blockdesk.workshop").isEmpty{
            canvas.partyInPanel=true
        }
        announceVisibility(false)
        onAwayChanged?(true)
    }
    private func open(_ app:LakeApp){
        guard !writing,canvas.busy.isEmpty else{return}
        // Dispatch only the item looked up locally. No external ID or URL
        // from a theme reaches NSWorkspace.
        let local=catalog
        leave(for:app.id)
        local.launch(app){ [weak self] reason in
            if let self,self.isAway{
                self.stopReturn()
                self.panel.level = .normal
                self.announceVisibility(true)
                self.canvas.air.refresh()
                self.canvas.say(reason)
                return
            }
            let alert=NSAlert()
            alert.messageText="无法打开应用"
            alert.informativeText=reason
            alert.runModal()
        }
    }
    func load(_ ref:WorldSource) {
        if let i=sources.firstIndex(where:{$0.url == ref.url && $0.digest==ref.digest}) {select(i);return}
        sources.append(ref)
        select(sources.count-1)
    }
    private func select(_ next:Int){
        guard sources.indices.contains(next),canvas.busy.isEmpty else{return}
        var candidate=sources[next]
        if candidate.current,let original=openingSource,original.worldID != activeID {
            candidate=original
        }
        let source=candidate
        let existing=source.url.flatMap{cache[$0]} ?? (source.current ? (live ?? initial):nil)
        if let existing{display(existing,index:next);return}
        guard let engine else{return}
        loading+=1
        let number=loading
        canvas.busy="正在核对主题…"
        Task { [weak self] in
            do {
                let theme=try await Task.detached(priority:.userInitiated){try engine.load(source)}.value
                guard let self,self.loading==number else{return}
                self.canvas.busy=""
                if !self.sources[next].current{self.sources[next].acceptPreview(theme)}
                self.cacheTheme(theme)
                self.display(theme,index:next)
            }catch{
                guard let self,self.loading==number else{return}
                self.canvas.busy=""
                self.alert("无法预览这套主题",error.localizedDescription)
            }
        }
    }
    private func cacheTheme(_ theme:WorldTheme){
        guard let url=theme.file else{return}
        if cache[url]==nil,cache.count>=3,let discard=cache.keys.first(where:{$0 != initial.file && $0 != canvas.theme.file}){
            cache.removeValue(forKey:discard)
        }
        cache[url]=theme
    }
    private func display(_ theme:WorldTheme,index:Int){
        self.index=index
        canvas.show(theme)
        updateButtons()
        if !theme.supported {canvas.say("这套主题有 Mac 无法完整启用的必需项。图鉴仍可使用。")}
    }
    private func alert(_ title:String,_ text:String) {
        let warning=NSAlert()
        warning.messageText=title
        warning.informativeText=text
        warning.beginSheetModal(for:panel)
    }
    private func handle(_ key:WorldHit){
        switch key{
        case .nextWorld:select((index+1)%sources.count)
        case .previousWorld:select((index+sources.count-1)%sources.count)
        case .landmark(let i):
            guard canvas.journey.landmarks.indices.contains(i),canvas.journey.landmarks[i].item == .downloads,
                  let directory=FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask).first else{return}
            let returning=panel.isVisible && inventory.returnsToScene
            if returning{leave(for:"com.apple.finder")}
            if NSWorkspace.shared.open(directory) {
                if !returning{close(restore:false)}
            }else{
                stopReturn();panel.level = .normal;canvas.air.refresh()
                canvas.say("无法打开下载文件夹。")
            }
        case .themes:menu()
        case .recall:
            if let saved=canvas.remembered,saved.immediate,let engine{applySelection(saved,engine:engine)}
            else{reviewSelection()}
        case .apply:
            if canvas.surface != .scope,let saved=canvas.remembered,saved.immediate,let engine {
                applySelection(saved,engine:engine)
            }else{confirm()}
        case .undo:apply(undo:true)
        case .review:
            let go=review,file=canvas.theme.file ?? librarySource?.url
            close(restore:false);go?(file)
        default:break
        }
    }
    private func menu(){
        let menu=NSMenu()
        // Preview navigation never writes. Only these explicitly named items
        // can repeat a previously confirmed local selection in a single step.
        if allowSwitch {
            var shown=Set<String>()
            for (i,source) in sources.enumerated(){
                let pack=source.current ? openingSource:source
                guard let pack,let digest=pack.digest,let saved=savedSelections[digest],
                      saved.immediate,let id=pack.worldID,id != activeID,shown.insert(digest).inserted else{continue}
                let label="切换到 "+pack.name+"   ·   联动 "+String(saved.selected.count)+" 项"
                let item=NSMenuItem(title:label,action:#selector(switchWorkspace(_:)),keyEquivalent:"")
                item.image=NSImage(systemSymbolName:"arrow.triangle.2.circlepath",accessibilityDescription:nil)
                item.toolTip=saved.asPack ? ("随包启用"+(saved.selected.contains("lock") ? "，同步系统墙纸和锁屏":"，保留锁屏")+(saved.selected.contains("entry") ? "，同步进入片段":"")):"保留锁屏和个人视频，联动配色 "+String(saved.targets.count)+" 项"
                item.tag=i;item.target=self;menu.addItem(item)
            }
            if menu.items.count>0{
                menu.addItem(.separator())
                let preview=NSMenuItem(title:"仅预览",action:nil,keyEquivalent:"")
                preview.isEnabled=false;menu.addItem(preview)
            }
        }
        for (i,source) in sources.enumerated(){
            let itemSource=source.current ? (openingSource ?? source):source
            let edition=itemSource.version.map{"  ·  v"+$0+"  ·  "+String(itemSource.components.count)+" 项"} ?? ""
            let title=source.name+edition+(source.current ? "  ·  打开时的桌面":"")
            let item=NSMenuItem(title:title,action:#selector(menuPick(_:)),keyEquivalent:"")
            item.target=self;item.tag=i
            if i==index{item.state = .on}
            let symbol=source.current ? "display":source.bundled ? "sparkles":"square.stack.3d.up"
            item.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let first=NSMenuItem(title:"这套主题先进入场景",action:#selector(toggleScene),keyEquivalent:"")
        first.state=inventory.opensScene ? .on:.off
        first.target=self
        menu.addItem(first)
        let back=NSMenuItem(title:"关闭或最小化最后一个窗口后回到场景",action:#selector(toggleReturn),keyEquivalent:"")
        back.state=inventory.returnsToScene ? .on:.off
        back.target=self
        menu.addItem(back)
        let side=NSMenuItem(title:"在其他应用右侧保留常用栏",action:#selector(toggleSideRail),keyEquivalent:"")
        side.state=inventory.showsSideRail ? .on:.off
        side.target=self
        menu.addItem(side)
        if engine != nil {
            menu.addItem(.separator())
            let item=NSMenuItem(title:"打开其他 .scenepack…",action:#selector(pickFile),keyEquivalent:"")
            item.target=self
            menu.addItem(item)
            if defaults.bool(forKey:"World.QuickDesktop.1"){
                let ask=NSMenuItem(title:"恢复切换桌面前的确认",action:#selector(restoreConfirm),keyEquivalent:"")
                ask.target=self
                menu.addItem(ask)
            }
        }
        let r=canvas.rect(canvas.position(.themes))
        menu.popUp(positioning:nil,at:.init(x:r.minX,y:r.maxY+6),in:canvas)
    }
    @objc private func toggleScene(){
        inventory.opensScene.toggle()
        canvas.enter(inventory.opensScene ? .scene:.inventory)
        canvas.returnToScene=false
        canvas.say(inventory.opensScene ? "下次打开这套图鉴，先进入场景。":"下次打开这套图鉴，先显示应用列表。")
    }
    @objc private func toggleSideRail(){
        inventory.showsSideRail.toggle()
        inventory.foldsSideRail=false
        canvas.say(inventory.showsSideRail ? "回到桌面或打开应用时，右侧保留前四个常用应用。":"已关闭这套主题的常驻侧栏。")
    }
    @objc private func toggleReturn(){
        inventory.returnsToScene.toggle()
        canvas.say(inventory.returnsToScene ? "从这里打开应用，关闭或最小化最后一个窗口就会回到场景。":"已关闭自动返回。仍可从 Dock 打开图鉴。")
    }
    @objc private func restoreConfirm(){
        defaults.removeObject(forKey:"World.QuickDesktop.1")
        canvas.say("下次应用到桌面时会先确认。")
    }
    @objc private func switchWorkspace(_ sender:NSMenuItem){
        guard let engine,allowSwitch,sources.indices.contains(sender.tag) else{return}
        let source=sources[sender.tag]
        let pack=source.current ? openingSource:source
        guard let pack,let key=pack.digest,let saved=savedSelections[key],saved.immediate else{return}
        applySelection(saved,engine:engine,destination:sender.tag)
    }
    @objc private func menuPick(_ sender:NSMenuItem){select(sender.tag)}
    @objc private func pickFile(){
        let picker=NSOpenPanel()
        picker.title="在图鉴里打开主题"
        picker.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        picker.prompt="在图鉴中打开"
        picker.beginSheetModal(for:panel){[weak self] response in
            if response == .OK,let file=picker.url {self?.load(.init(name:file.deletingPathExtension().lastPathComponent,url:file))}
        }
    }

    // A repeat of a full selection always has a separate preflight and
    // confirmation. The quick-switch checkbox never applies to this route.
    private func reviewSelection(){
        guard let engine,allowSwitch,!writing,panel.isVisible,panel.attachedSheet==nil,
              canvas.surface == .scope,let saved=canvas.remembered else{return}
        let sequence=loading
        canvas.busy="正在核对上次选择…"
        Task { [self] in
            do {
                let details=try await Task.detached(priority:.userInitiated){try engine.review(saved)}.value
                guard loading==sequence,panel.isVisible else{return}
                canvas.busy=""
                guard canvas.surface == .scope,panel.attachedSheet==nil,canvas.remembered==saved else{return}
                let question=NSAlert()
                question.messageText="按上次选择启用「"+canvas.theme.name+"」？"
                question.informativeText=details
                question.addButton(withTitle:"启用 \(saved.selected.count) 项")
                question.addButton(withTitle:"取消")
                question.beginSheetModal(for:panel){[weak self] answer in
                    guard let self,answer == .alertFirstButtonReturn,self.panel.isVisible,
                          self.loading==sequence,self.canvas.surface == .scope,
                          self.canvas.remembered==saved else{return}
                    self.applySelection(saved,engine:engine)
                }
            }catch{
                guard loading==sequence,panel.isVisible else{return}
                canvas.busy=""
                alert("上次选择暂时不能启用",error.localizedDescription+"\n请点「选择组件」检查，已保留原设置。")
            }
        }
    }
    private func applySelection(_ saved:WorldRecall,engine:WorldEngine,destination:Int?=nil){
        guard allowSwitch,!writing,canvas.busy.isEmpty,panel.isVisible,panel.attachedSheet==nil,
              savedSelections[saved.key]==saved else{return}
        let position=destination ?? index
        guard sources.indices.contains(position) else{return}
        let source=sources[position]
        let target=source.current ? openingSource:source
        guard (destination == nil && canvas.remembered==saved) || (saved.immediate && target?.digest==saved.key) else{return}
        writing=true
        canvas.busy="正在应用中…"
        Task {
            defer{writing=false;canvas.busy="";updateButtons()}
            do{
                let result=try await Task.detached(priority:.userInitiated){try engine.repeatSelection(saved)}.value
                // A later full switch supersedes the quick-undo target. Its
                // own receipt remains available from the manager's history.
                lastSwitch=nil
                if saved.immediate {
                    guard let now=Self.liveTheme(),now.id==(target?.worldID ?? canvas.theme.id) else{
                        throw Skin.Invalid("桌面已变化，请重新打开图鉴核对。")
                    }
                    let applied=WorldTheme(skin:now.skin,recipe:now.recipe,scene:now.scene,
                                           file:target?.url,digest:saved.key,components:target?.components ?? canvas.packageComponents)
                    cacheTheme(applied)
                    display(applied,index:position)
                    canvas.enter(inventory.opensScene ? .scene:.inventory)
                }
                if saved.selected.contains("desktop"){
                    activeID=canvas.theme.id
                    appliedDigest=saved.key
                    canvas.setLight(nil)
                }
                savedSelections[saved.key]=nil
                if let latest=try? await Task.detached(priority:.utility,operation:{try engine.library()}).value {
                    savedSelections[saved.key]=latest.first{$0.digest==saved.key}?.recall
                }
                didApply?()
                if panel.isVisible && saved.immediate && result.complete != false {
                    let warning=[result.codexWarning,result.googleWarning].compactMap{$0}.joined(separator:"\n")
                    if !warning.isEmpty{alert("已切换桌面，有应用需要检查",warning)}
                    else if saved.asPack{canvas.say("已切换至"+canvas.theme.name+" · 已启用 "+String(saved.selected.count)+" 项")}
                    else{canvas.say("已切换至"+canvas.theme.name+(canvas.design?.entry == nil ? " · 锁屏和开门已保留":" · 锁屏已保留"))}
                }else if panel.isVisible {
                    alert(result.complete==false ? "有些更改需要检查":"已按上次选择启用",
                          result.message ?? "可以在景匣的记录中查看应用结果。")
                }
            }catch{if panel.isVisible{alert("没能完成切换",error.localizedDescription)}}
        }
    }
    private func confirm(){
        guard allowSwitch,engine != nil,canvas.theme.file != nil,canvas.theme.supported,!writing else{return}
        let message=NSAlert()
        message.messageText="将「\(canvas.theme.name)」用到桌面？"
        message.informativeText="切换景匣桌面、应用图鉴和包内的主题栏。需要时会启动景匣桌面，并按原设置暂时隐藏 Mac 程序坞。锁屏、解锁动画、访达文件和其他软件保持原样。"
        message.addButton(withTitle:"应用到桌面")
        message.addButton(withTitle:"取消")
        message.showsSuppressionButton=true
        message.suppressionButton?.title="以后点「应用到桌面」直接切换"
        let consent="World.QuickDesktop.1"
        if defaults.bool(forKey:consent){apply(undo:false);return}
        message.beginSheetModal(for:panel){[weak self] result in
            guard result == .alertFirstButtonReturn,let self else{return}
            if message.suppressionButton?.state == .on{self.defaults.set(true,forKey:consent)}
            self.apply(undo:false)
        }
    }
    private func apply(undo:Bool) {
        guard let engine,allowSwitch,!writing,(!undo || lastSwitch != nil) else{return}
        let target=canvas.theme,transaction=undo ? lastSwitch:nil
        writing=true
        canvas.busy=undo ? "正在撤销切换…":"正在应用中…"
        Task{
            defer {writing=false;canvas.busy="";updateButtons()}
            do {
                let reply=try await Task.detached(priority:.userInitiated){
                    if let token=transaction {return try engine.undo(token)}
                    return try engine.activate(target)
                }.value
                lastSwitch=undo ? nil:reply.transaction
                if undo {
                    let restored=Self.liveTheme()
                    activeID=restored?.id;appliedDigest=nil
                    if let restored{
                        if let found=sources.firstIndex(where:{$0.current && (live ?? initial).id==restored.id ||
                            $0.url.flatMap{cache[$0]}?.id==restored.id || $0.worldID==restored.id}) {
                            display(restored,index:found)
                        }else{
                            live=restored
                            openingSource=nil
                            sources.removeAll{$0.current}
                            sources.append(.init(name:restored.name,url:nil,current:true))
                            display(restored,index:sources.count-1)
                        }
                    }
                }else{
                    activeID=target.id;appliedDigest=target.digest
                    canvas.setLight(nil)
                }
                canvas.say(undo ? "已撤销这次切换":"已应用到桌面。锁屏和其他软件保持原样。")
                didApply?()
            }catch{alert(undo ? "没能撤销切换":"没有完成桌面切换",error.localizedDescription)}
        }
    }
}

private extension WorldSource {
    mutating func acceptPreview(_ theme:WorldTheme) {
        self = WorldSource(name:theme.name,url:url,digest:theme.digest,current:current,bundled:bundled,
                           worldID:theme.id,components:theme.components,version:version,recall:recall)
    }
}
