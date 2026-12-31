import AppKit

@main @MainActor struct WorldReturnTest {
    static let root=URL(fileURLWithPath:CommandLine.arguments[1])
    static var unlocked:Bool {
        guard let s=CGSessionCopyCurrentDictionary() as? [String:Any] else{return false}
        return s["CGSSessionScreenIsLocked"] as? Bool != true &&
               s["kCGSSessionOnConsoleKey"] as? Bool == true && s["kCGSessionLoginDoneKey"] as? Bool == true
    }
    static func until(_ what:String,seconds:Double=4,_ condition:()->Bool)async throws{
        let deadline=ProcessInfo.processInfo.systemUptime+seconds
        while !condition(){
            if ProcessInfo.processInfo.systemUptime>deadline || !unlocked{throw Skin.Invalid("等待失败 · "+what)}
            try await Task.sleep(nanoseconds:40_000_000)
        }
    }
    static func mark(_ name:String){
        FileManager.default.createFile(atPath:root.appendingPathComponent(name).path,contents:Data())
    }
    static func exists(_ name:String)->Bool{
        FileManager.default.fileExists(atPath:root.appendingPathComponent(name).path)
    }
    static func run()async throws{
        let key="studio.scenepack.tests."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        let catalog=LakeCatalog(defaults:defaults)
        let theme=try WorldTheme.read(root.appendingPathComponent("profile"))
        let prior=NSWorkspace.shared.frontmostApplication
        let names=["Close","Minimize","Quit","Quick","Switch","Other"]
        let testIDs=names.compactMap{Bundle(url:root.appendingPathComponent($0+".app"))?.bundleIdentifier}
        defer{
            for n in names {mark(n+".done")}
            defaults.removePersistentDomain(forName:key)
            if let current=NSWorkspace.shared.frontmostApplication,
               current.processIdentifier==getpid() || testIDs.contains(current.bundleIdentifier ?? ""){
                prior?.activate(options:[])
            }
        }
        guard unlocked else{throw Skin.Invalid("请在解锁的桌面运行")}
        guard testIDs.count==names.count else{throw Skin.Invalid("临时应用未组装齐全")}
        defaults.set(true,forKey:"Inventory.OpenScene."+theme.id)
        for name in names.dropLast(){
            let file=root.appendingPathComponent(name+".app")
            try catalog.add(file)
            let controller=WorldWindow(theme:theme,engine:nil,catalog:catalog,defaults:defaults,allowSwitch:false)
            let c=controller.canvas
            let win=c.window!
            let screen=NSScreen.main!
            controller.show(on:screen)
            let panel=WorldJourney.panelFrame(frame:screen.frame,usable:screen.visibleFrame)
            precondition(win.collectionBehavior.contains(.stationary) && win.level == .normal)
            precondition(win.frame==panel && c.menuInset==panel.maxY-screen.visibleFrame.maxY)
            precondition(c.usableBounds.size==screen.visibleFrame.size)
            c.menuInset=0
            win.setFrame(NSRect(x:screen.visibleFrame.maxX-440,y:screen.visibleFrame.minY+28,width:414,height:259),display:true)
            try await until("激活场景"){NSApp.isActive && win.isKeyWindow}
            guard let offered=c.inventory.apps.first(where:{$0.id==Bundle(url:file)?.bundleIdentifier}),
                  offered.url.resolvingSymlinksInPath()==file.resolvingSymlinksInPath() else{
                throw Skin.Invalid("临时应用未入册")
            }
            print("START",name,"preference",c.inventory.returnsToScene)
            c.enter(.inventory)
            c.inventory.select(offered)
            c.choose(.launch)
            precondition(win.level==SceneWindowLevels.restingScene && win.level.rawValue<NSWindow.Level.normal.rawValue)
            if name != "Quick" {
                try await until(name+" 两个窗口"){exists(name+".one")}
                try await Task.sleep(nanoseconds:810_000_000)
                let observed=NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
                guard controller.isAway,controller.isVisible,observed==offered.id else{
                    throw Skin.Invalid(name+" 还有窗口，过早返回或取消。away=\(controller.isAway),visible=\(controller.isVisible),active=\(NSApp.isActive)")
                }
            }
            try await until(name+" 最后窗口"){exists(name+".last")}
            if name=="Switch" {
                try await until("用户切走后释放场景"){exists("Other.started") && !controller.isVisible && !controller.isAway}
                try await Task.sleep(nanoseconds:1_010_000_000)
                guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier==testIDs.last else{
                    throw Skin.Invalid("不应抢走另一个应用的焦点")
                }
                print("PASS · switch to another application cancels return")
            }else{
                try await until("回到场景 \(name)"){!controller.isAway && controller.isVisible && win.isKeyWindow && NSApp.isActive}
                let alive=NSRunningApplication.runningApplications(withBundleIdentifier:offered.id).contains(where:{!$0.isTerminated})
                guard c.surface == .scene,win.firstResponder===c,(name=="Quit" || alive) else{
                    throw Skin.Invalid("场景没有恢复键盘操作")
                }
                precondition(win.level == .normal && win.isKeyWindow)
                print("PASS ·",name,name=="Quick" ? "short visit":"2 → 1 → 0 visible windows","process alive",alive,"scene key")
                controller.close()
                if let prior,prior.activationPolicy == .regular{try await until("恢复原应用"){prior.isActive}}
            }
            mark(name+".done")
        }
    }
    static func main(){
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        DispatchQueue.main.async {
            Task { @MainActor in
                do {try await run();NSApp.terminate(nil)}
                catch {print("FAIL",error);exit(1)}
            }
        }
        app.run()
    }
}
