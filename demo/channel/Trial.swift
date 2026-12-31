import AppKit

/// A local, windowed trial of the Mac canvas. No WorldEngine, desktop service,
/// launch handler or installation hooks are attached to the canvas.
@main @MainActor
final class ChannelTrial:NSObject,NSApplicationDelegate,NSWindowDelegate {
    private struct Source {
        let url:URL
        let info:WorldEngine.Info
        func theme()throws->WorldTheme{
            try WorldTheme.read(url.appendingPathComponent("profile"),name:info.name,components:info.available ?? info.components)
        }
    }
    private let domain="studio.scenepack.trial."+UUID().uuidString
    private lazy var prefs=UserDefaults(suiteName:domain)!
    private lazy var inventory=WorldInventory(defaults:prefs)
    private var packs=[Source]()
    private var index=0
    private var canvas:WorldCanvas!
    private var panel:NSWindow!
    private let selectorMenu=NSMenu(title:"预览主题")
    private let railButton=NSButton()
    private let fixtures=DemoApps.trialCatalog()
    private let workspace=TrialWorkspace(frame:.zero)

    static func main()throws {
        let app=NSApplication.shared
        let args=CommandLine.arguments
        let rendering=args.count==3 && args[1]=="--render"
        let checking=rendering || args.contains("--check")
        app.setActivationPolicy(checking ? .prohibited:.regular)
        let trial=ChannelTrial()
        defer{trial.prefs.removePersistentDomain(forName:trial.domain)}
        try trial.prepare()
        if rendering {
            try TrialProof.render(trial.canvas,window:trial.panel,output:URL(fileURLWithPath:args[2]))
            return
        }
        if checking{
            try trial.check()
            return
        }
        app.delegate=trial
        withExtendedLifetime(trial){app.run()}
    }

    private func prepare()throws {
        guard let dir=Bundle.main.resourceURL?.appendingPathComponent("Themes") else{throw Skin.Invalid("缺少预览资源")}
        let folders=try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
        for url in folders.sorted(by:{$0.lastPathComponent<$1.lastPathComponent}){
            let info=try JSONDecoder().decode(WorldEngine.Info.self,from:WorldTheme.data(url.appendingPathComponent("info.json"),max:262144))
            packs.append(Source(url:url,info:info))
        }
        guard let first=packs.first,fixtures.count>=12 else{throw Skin.Invalid("缺少预览主题或示例应用")}
        let initial=try first.theme()
        inventory.update(fixtures,theme:initial.id,start:"scene")
        let view=WorldCanvas(theme:initial,inventory:inventory,systemDark:false)
        canvas=view
        view.applied=true
        view.exampleBrowserID="com.apple.Safari"
        view.onClose={NSApp.terminate(nil)}
        view.onOpen={ [weak self] app in self?.preview(app) }
        workspace.returnHome={ [weak self] in self?.leaveWorkspace() }
        view.onChoose={ [weak self] key in
            guard let self,let view=self.canvas else{return}
            switch key {
            case .previousWorld:self.cycle(-1)
            case .nextWorld:self.cycle(1)
            case .themes:
                let r=view.rect(view.position(.themes))
                self.selectorMenu.popUp(positioning:nil,at:NSPoint(x:r.minX,y:r.maxY),in:view)
            default:self.canvas.say("预览不会更改你的 Mac")
            }
        }
        let screen=NSScreen.main?.visibleFrame.size ?? NSSize(width:1280,height:800)
        let w=min(1536,min(screen.width*0.91,(screen.height-90)*16/9))
        panel=NSWindow(contentRect:NSRect(x:0,y:0,width:w,height:w*9/16),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        panel.contentMinSize=NSSize(width:860,height:540)
        panel.acceptsMouseMovedEvents=true
        panel.isReleasedWhenClosed=false
        let host=panel.contentView!
        for child in [view as NSView,workspace]{
            child.frame=host.bounds
            child.autoresizingMask=[.width,.height]
            host.addSubview(child)
        }
        workspace.isHidden=true
        panel.delegate=self
        panel.center()
        panel.makeFirstResponder(view)
        for (i,entry) in packs.enumerated(){
            let item=NSMenuItem(title:entry.info.name,action:#selector(pick(_:)),keyEquivalent:"")
            item.target=self
            item.tag=i
            selectorMenu.addItem(item)
        }
        let tools=NSStackView()
        tools.spacing=6
        func add(_ button:NSButton,_ title:String,_ hint:String,_ command:Selector){
            button.bezelStyle = .accessoryBarAction
            button.controlSize = .small
            button.title=title
            button.toolTip=hint
            button.target=self
            button.action=command
            button.sizeToFit()
            tools.addArrangedSubview(button)
        }
        if packs.count>1 {add(NSButton(),"切换主题","上一个 ⌘[   下一个 ⌘]",#selector(selectTheme(_:)))}
        add(railButton,"常用栏","试用右侧常用栏或返回场景  ⌘R",#selector(toggleWorkspace))
        tools.edgeInsets=NSEdgeInsets(top:0,left:0,bottom:0,right:10)
        tools.frame=NSRect(origin:.zero,size:tools.fittingSize)
        let accessory=NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        accessory.view=tools
        panel.addTitlebarAccessoryViewController(accessory)
        refresh()
    }
    @objc private func selectTheme(_ sender:NSButton){
        selectorMenu.popUp(positioning:nil,at:NSPoint(x:sender.bounds.minX,y:sender.bounds.minY),in:sender)
    }
    private func refresh(){
        workspace.isHidden=true
        railButton.title="常用栏"
        panel.title="景匣试用 · "+packs[index].info.name+"    仅预览，关闭后重置"
        for (i,item) in selectorMenu.items.enumerated(){item.state=i==index ? .on:.off}
        canvas.enter(.scene)
        panel.makeFirstResponder(canvas)
    }
    private func preview(_ app:LakeApp){
        canvas.say("预览中，未启动"+app.title)
        workspace.show(app,apps:inventory.firstFour,theme:canvas.theme,phase:canvas.phase)
        workspace.isHidden=false
        railButton.title="回场景"
        panel.makeFirstResponder(workspace)
    }
    private func leaveWorkspace(){
        workspace.isHidden=true
        railButton.title="常用栏"
        canvas.enter(.scene)
        panel.makeFirstResponder(canvas)
    }
    @objc private func toggleWorkspace(){
        if workspace.isHidden {preview(inventory.firstFour.first ?? fixtures[0])}
        else {leaveWorkspace()}
    }
    private func load(_ i:Int)throws {
        guard packs.indices.contains(i) else{return}
        let next=try packs[i].theme()
        index=i
        canvas.show(next)
        refresh()
    }
    private func cycle(_ offset:Int){
        do{try load((index+offset+packs.count)%packs.count)}
        catch{canvas.say("未能读取预览主题，已保留原界面。")}
    }
    @objc private func pick(_ item:NSMenuItem){cycle(item.tag-index)}
    @objc private func previous(){cycle(-1)}
    @objc private func next(){cycle(1)}

    func applicationDidFinishLaunching(_ notification:Notification) {
        let bar=NSMenu(),actions=NSMenu(title:"景匣试用")
        let appItem=NSMenuItem()
        bar.addItem(appItem)
        appItem.submenu=actions
        actions.addItem(withTitle:"上个主题",action:#selector(previous),keyEquivalent:"[").target=self
        actions.addItem(withTitle:"下个主题",action:#selector(next),keyEquivalent:"]").target=self
        actions.addItem(withTitle:"试用常用栏 / 回到场景",action:#selector(toggleWorkspace),keyEquivalent:"r").target=self
        actions.addItem(.separator())
        actions.addItem(withTitle:"关闭试用",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=bar
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){prefs.removePersistentDomain(forName:domain)}
    func windowDidChangeOcclusionState(_ notification:Notification){canvas.air.refresh()}

    private func checkHotbar(_ v:WorldCanvas){
        func press(_ key:String,_ code:UInt16) {
            guard let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],
                timestamp:0,windowNumber:panel.windowNumber,context:nil,characters:key,
                charactersIgnoringModifiers:key,isARepeat:false,keyCode:code) else{preconditionFailure()}
            v.keyDown(with:event)
        }
        let slots=inventory.favoritesIDs
        for (key,code) in [("e",UInt16(14)),("b",11),("9",25)] {
            press(key,code)
            precondition(v.showsHotbarBag && v.step==9 && inventory.visible.count==min(27,fixtures.count))
            precondition(v.liveControls[.wheel]==HotbarGrid.favorite(8))
            press("e",14)
            precondition(v.surface == .scene)
        }
        press("e",14);press("\t",48)
        precondition(v.surface == .wheel)
        v.enter(.scene)
        if inventory.app(at:7)==nil{
            press("8",28)
            precondition(v.surface == .picker && v.picker?.slot==7)
            v.choose(.app(9))
            precondition(v.surface == .scene && inventory.app(at:7) != nil)
            v.alternate(.quick(7));v.choose(.clearSlot)
            precondition(v.surface == .scene && slots==inventory.favoritesIDs)
        }
        for (i,point) in v.journey.landmarks.enumerated() where v.liveControls[.landmark(i)] != nil{
            switch point.item {
            case .sceneMenu:
                v.choose(.landmark(i));precondition(v.surface == .menu);v.back()
            case .light:
                let phase=v.phase;v.choose(.landmark(i))
                precondition(v.phase != phase);v.setLight(nil)
            case .folder,.chest,.clock,.compass:
                if let app=point.app{
                    v.choose(.landmark(i))
                    precondition(!workspace.isHidden && workspace.current?.id==app.id)
                    leaveWorkspace()
                }
            default:break
            }
        }
        print("PASS · E / B / 9, 27 cells, Tab, direct slot edit, scene objects and return")
    }
    private func check()throws{
        let v=canvas!
        for i in packs.indices {
            try load(i)
            precondition(v.surface == .scene && v.onImport==nil && !v.canApply && !v.canReview)
            if v.hotbar {checkHotbar(v)}
            let start=inventory.favoritesIDs
            v.back()
            precondition(v.surface == .menu)
            v.choose(.profile)
            precondition(v.surface == .settings)
            v.back();v.back()
            v.choose(.book)
            precondition(v.surface == .inventory)
            v.restoreQuery(fixtures[0].title)
            v.sync()
            v.choose(.launch)
            precondition(v.notice.contains("未启动"))
            precondition(!workspace.isHidden && workspace.rail.count==inventory.firstFour.count)
            let buttons=workspace.rail.subviews.compactMap{$0 as? NSButton}
            if inventory.firstFour.count>1 {
                buttons[2].performClick(nil)
                precondition(workspace.current?.id==inventory.firstFour[1].id)
                precondition(workspace.rail.subviews[2] === buttons[2])
            }
            buttons.last!.performClick(nil)
            precondition(workspace.rail.isFolded)
            (workspace.rail.subviews[0] as! NSButton).performClick(nil)
            precondition(!workspace.rail.isFolded)
            (workspace.rail.subviews[0] as! NSButton).performClick(nil)
            precondition(workspace.isHidden && v.surface == .scene)
            v.choose(.book)
            v.clearSearch()
            v.enter(.wheel)
            v.alternate(.quick(7))
            precondition(v.surface == .picker && v.picker?.slot==7)
            v.choose(.app(9))
            precondition(v.surface == .wheel && inventory.app(at:7) != nil)
            v.alternate(.quick(7));v.choose(.clearSlot)
            precondition(start==inventory.favoritesIDs)
            for phase in v.theme.phases {
                v.setLight(phase)
                v.enter(.atlas)
                precondition(!v.liveControls.isEmpty && !v.liveControls.keys.contains(.apply))
            }
            print("PASS ·",i+1,v.theme.phases.count,"phases, menu, app search, rail switch, fold, return, wheel edit and clear")
        }
        v.choose(.nextWorld)
        precondition(index==0 && v.phaseOverride==nil && !panel.isVisible)
        print("PASS · \(packs.count) read-only themes in a separate window")
    }
}

/// Simulate the foreground transition inside this window. Never front another app.
private final class TrialWorkspace:NSView {
    let rail=WorldSideStrip(frame:.zero)
    var returnHome:(()->Void)?
    private(set) var current:LakeApp?
    private var style:WorldPaint?
    private var favorites=[LakeApp]()
    private let icons=NSCache<NSString,NSImage>()
    override var acceptsFirstResponder:Bool{true}
    override var isFlipped:Bool{true}

    func show(_ app:LakeApp,apps:[LakeApp],theme:WorldTheme,phase:WorldPhase){
        current=app
        favorites=apps
        style=WorldPaint(theme:theme,phase:phase)
        if rail.superview==nil {
            addSubview(rail)
            rail.perform={ [weak self] action in
                guard let self else{return}
                switch action{
                case .scene:self.returnHome?()
                case .app(let next):self.current=next;self.updateRail(folded:false)
                case .fold,.expand:self.updateRail(folded:action == .fold)
                }
            }
        }
        updateRail(folded:false)
    }
    private func updateRail(folded:Bool){
        guard let style else{return}
        for i in favorites.indices {
            favorites[i].active=favorites[i].id==current?.id
            if favorites[i].active{favorites[i].isRunning=true}
        }
        rail.setFrameSize(WorldSideStrip.size(apps:favorites.count,folded:folded))
        rail.update(theme:style.theme,phase:style.phase,apps:favorites,folded:folded)
        needsLayout=true
        needsDisplay=true
    }
    override func layout(){
        super.layout()
        let center=style.map{$0.theme.illustrated(at:$0.phase) ? bounds.height*0.382:bounds.midY} ?? bounds.midY
        rail.setFrameOrigin(NSPoint(x:bounds.maxX-rail.frame.width-(rail.isFolded ? 6:12),
                                    y:floor(center-rail.frame.height/2)))
    }
    override func keyDown(with event:NSEvent){
        if event.keyCode==53{returnHome?()}
        else{super.keyDown(with:event)}
    }
    override func mouseDown(with event:NSEvent){returnHome?()}
    override func draw(_ dirtyRect:NSRect){
        guard let style,let current else{return}
        style.image(style.theme.picture(style.phase),bounds,cover:true)
        lakeColor(0x0B1221,0.76).setFill()
        bounds.fill()
        let x=bounds.midX,y=bounds.midY
        style.image(style.originalIcon(current,icons),NSRect(x:x-44,y:y-90,width:88,height:88))
        style.label(current.title,NSRect(x:90,y:y+10,width:bounds.width-180,height:32),22,.white,.semibold)
        style.label("常用栏试用 · 没有启动应用",NSRect(x:90,y:y+48,width:bounds.width-180,height:24),14,.white)
        style.label("点右侧图标切换，按 Esc 回到场景",NSRect(x:90,y:y+75,width:bounds.width-180,height:24),
                    13,NSColor.white.withAlphaComponent(0.86))
    }
}
