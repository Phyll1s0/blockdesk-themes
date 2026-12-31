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
    private let fixtures=DemoApps.catalog()

    static func main()throws {
        let app=NSApplication.shared
        let checking=CommandLine.arguments.contains("--check")
        app.setActivationPolicy(checking ? .prohibited:.regular)
        let trial=ChannelTrial()
        defer{trial.prefs.removePersistentDomain(forName:trial.domain)}
        try trial.prepare()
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
        view.onClose={NSApp.terminate(nil)}
        view.onOpen={ [weak view] app in view?.say("预览中，未启动"+app.title) }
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
        panel.contentView=view
        panel.delegate=self
        panel.center()
        panel.makeFirstResponder(view)
        for (i,entry) in packs.enumerated(){
            let item=NSMenuItem(title:entry.info.name,action:#selector(pick(_:)),keyEquivalent:"")
            item.target=self
            item.tag=i
            selectorMenu.addItem(item)
        }
        refresh()
    }
    private func refresh(){
        panel.title="景匣试用 · "+packs[index].info.name+"    仅预览，关闭后重置"
        for (i,item) in selectorMenu.items.enumerated(){item.state=i==index ? .on:.off}
        canvas.enter(.scene)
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
        actions.addItem(.separator())
        actions.addItem(withTitle:"关闭试用",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=bar
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){prefs.removePersistentDomain(forName:domain)}
    func windowDidChangeOcclusionState(_ notification:Notification){canvas.air.refresh()}

    private func check()throws{
        let v=canvas!
        for i in packs.indices {
            try load(i)
            precondition(v.surface == .scene && v.onImport==nil && !v.canApply && !v.canReview)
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
            print("PASS ·",i+1,v.theme.phases.count,"phases, menu, app search, wheel edit and clear")
        }
        v.choose(.nextWorld)
        precondition(index==0 && v.phaseOverride==nil && !panel.isVisible)
        print("PASS · \(packs.count) read-only themes in a separate window")
    }
}
