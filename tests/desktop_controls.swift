import AppKit

@main @MainActor struct DesktopControlsTest {
    static let root=URL(fileURLWithPath:CommandLine.arguments[1])
    static let names=["Running","Pinned","Delayed","Cancel"]
    static func exists(_ file:String)->Bool{
        FileManager.default.fileExists(atPath:root.appendingPathComponent(file).path)
    }
    static func until(_ why:String,seconds:Double=5,_ condition:()->Bool)async throws{
        let end=ProcessInfo.processInfo.systemUptime+seconds
        while !condition(){
            if ProcessInfo.processInfo.systemUptime>end{throw Skin.Invalid("等待失败 · "+why)}
            try await Task.sleep(nanoseconds:45_000_000)
        }
    }
    static func dock(_ catalog:LakeCatalog,apps:[LakeApp],prefs:UserDefaults)throws{
        let a=apps[0],b=apps[1],c=apps[2]
        let spacer:DockMirror.Tile=["tile-type":"spacer-tile","GUID":13,"opaque":Data([3,2,1])]
        let other:DockMirror.Tile=["tile-type":"file-tile","tile-data":["bundle-identifier":"example.missing"]]
        var rows=try DockMirror.edited(.insert([a,b,c]),in:[],visible:[])
        rows.insert(spacer,at:1);rows.insert(other,at:3)
        rows[0]["bookmark"]=Data([9,7,2,6])
        let original=rows
        var writes=0
        let sync=DockMirror(read:{rows},save:{before,after in
            guard DockMirror.same(before,rows) else{throw DockMirror.Issue.changed}
            rows=after;writes+=1
        })
        let privateList=catalog.list().filter{$0.pinned}.map(\.id)
        try sync.refresh(catalog)
        func visible()->[String]{catalog.list().filter{$0.pinned && $0.id != "com.apple.finder"}.map(\.id)}
        precondition(visible()==[a.id,b.id,c.id] && writes==0)
        try sync.edit(.move(a,2),catalog:catalog)
        precondition(visible()==[b.id,c.id,a.id])
        precondition(DockMirror.same([rows[1],rows[3],rows[4]],[spacer,other,original[0]]))
        try sync.edit(.remove(c),catalog:catalog)
        precondition(visible()==[b.id,a.id])
        try sync.edit(.insert([a,c]),catalog:catalog)
        precondition(visible()==[b.id,a.id,c.id] && writes==3)
        rows=original // A change from the other direction must win.
        do{try sync.edit(.remove(a),catalog:catalog);preconditionFailure("stale write")}
        catch DockMirror.Issue.changed{}
        precondition(writes==3 && visible()==[a.id,b.id,c.id])
        try sync.edit(.move(c,-10000),catalog:catalog)
        precondition(visible()==[c.id,a.id,b.id])
        rows=original+[original[0]]
        try sync.refresh(catalog)
        do{try sync.edit(.remove(a),catalog:catalog);preconditionFailure("ambiguous write")}
        catch DockMirror.Issue.ambiguous{}
        sync.disconnect(catalog)
        precondition(catalog.list().filter{$0.pinned}.map(\.id)==privateList)
        let inv=WorldInventory(defaults:prefs)
        inv.update(apps,theme:"demo")
        inv.showsSideRail=true;inv.foldsSideRail=true
        let keys=inv.favoritesIDs
        inv.update(apps,theme:"other")
        precondition(!inv.showsSideRail && !inv.foldsSideRail)
        inv.update(apps.reversed(),theme:"demo")
        precondition(inv.showsSideRail && inv.foldsSideRail && inv.favoritesIDs==keys)
        print("PASS · mirror, reorder, new native edit, stale/duplicate guard, independent sidebar")
    }
    static func bookmarkReplay(_ catalog:LakeCatalog,apps:[LakeApp])async throws{
        let original=try DockMirror.edited(.insert(apps),in:[],visible:[])
        var rows=original
        var commits=0
        let sync=DockMirror(read:{rows},save:{before,after in
            guard DockMirror.same(before,rows) else{throw DockMirror.Issue.changed}
            rows=after
            commits+=1
        })
        var result=""
        sync.onVerified={issue in result=issue==nil ? "confirmed":"conflict"}
        try sync.refresh(catalog)
        try sync.edit(.move(apps[1],-1),catalog:catalog)
        // Dock quits with a pending write of the *old* order, filling the
        // bookmark of the item just inserted in a previous transaction.
        rows=original
        var data=rows[0]["tile-data"] as! DockMirror.Tile
        data["book"]=Data([9,8,7])
        rows[0]["tile-data"]=data
        try await until("bookmark recovery"){!result.isEmpty}
        precondition(commits==2 && result=="confirmed" && DockMirror.id(rows[0])==apps[1].id)
        precondition((rows[1]["tile-data"] as? DockMirror.Tile)?["book"] as? Data==Data([9,8,7]))
        result=""
        try sync.edit(.remove(apps[0]),catalog:catalog)
        rows=Array(original.reversed())
        var changed=rows[0]["tile-data"] as! DockMirror.Tile
        changed["book"]=Data([1])
        rows[0]["tile-data"]=changed
        try await until("concurrent edit"){!result.isEmpty}
        precondition(commits==3 && result=="conflict" && DockMirror.id(rows[0])==apps.last!.id)
        sync.disconnect(catalog)
        print("PASS · late bookmark write resolved, newer user order wins")
    }
    static func sidebar(_ apps:[LakeApp])throws{
        guard let screen=NSScreen.screens.first else{throw Skin.Invalid("missing test screen")}
        let rail=SceneSideRail()
        defer{rail.hide()}
        rail.window.alphaValue=0
        rail.window.ignoresMouseEvents=true
        let theme=WorldTheme(skin:Skin.lake,recipe:nil,scene:NSImage(size:.init(width:100,height:80)))
        var actions=[SceneSideRail.Action]()
        func show(_ folded:Bool){
            rail.update(on:screen,theme:theme,phase:.day,apps:apps,folded:folded,front:false)
        }
        rail.perform={action in
            actions.append(action)
            if action == .fold{show(true)}
            if action == .expand{show(false)}
        }
        show(false)
        guard let content=rail.window.contentView else{throw Skin.Invalid("missing controls")}
        func press(_ n:Int){
            let choices=content.subviews.compactMap{$0 as? NSButton}
            precondition(choices.indices.contains(n))
            choices[n].performClick(nil)
        }
        precondition(rail.isVisible && rail.count==4 && !rail.window.canBecomeKey)
        precondition(!rail.window.hidesOnDeactivate && screen.visibleFrame.contains(rail.window.frame))
        for i in 0...5 {press(i)}
        precondition(rail.isFolded && rail.count==0 && rail.isVisible)
        press(0)
        precondition(!rail.isFolded && rail.count==4 && !rail.window.isKeyWindow)
        precondition(actions==[.scene]+apps.map{.app($0)}+[.fold,.expand])
        rail.hide()
        precondition(!rail.isVisible)
        print("PASS · four separate sidebar buttons, return, collapse, expand and hide")
    }
    static func desktopHUD(_ apps:[LakeApp],_ prefs:UserDefaults)throws{
        // A physical desktop has its own flipped-vs-unflipped and hit-testing
        // path. Only visible controls should intercept the underlying scene.
        let prior=Skin.current
        defer{Skin.current=prior}
        var skin=Skin.lake
        skin.targets=[SceneZone(.sceneMenu,CGRect(x:0.38,y:0.42,width:0.08,height:0.2)).point]
        Skin.current=skin
        let theme=WorldTheme(skin:skin,recipe:nil,scene:NSImage(size:.init(width:1585,height:992)))
        let inventory=WorldInventory(defaults:prefs)
        inventory.update(apps,theme:theme.id)
        inventory.opensScene=true
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1440,height:900),styleMask:.borderless,
                            backing:.buffered,defer:false)
        let host=LakeWorld(size:window.frame.size,picture:theme.scene)
        window.contentView=host
        let hud=DesktopScene()
        let available=NSRect(x:0,y:52,width:1440,height:815)
        var hits=[WorldHit]()
        func render(_ rail:Bool,dockHeight:CGFloat=0){
            hud.update(host:host,frame:available,theme:theme,phase:.day,inventory:inventory,hasRail:rail,dockHeight:dockHeight){hits.append($0)}
        }
        render(false)
        guard let view=hud.canvas else{throw Skin.Invalid("missing desktop controls")}
        precondition(view.desktopLayer && !view.isOpaque && view.position(.close).isEmpty)
        precondition(!view.position(.quick(0)).isEmpty)
        let wheel=view.rect(view.position(.wheel))
        render(false,dockHeight:94)
        for target:WorldHit in [.nextWorld,.previousWorld,.wheel]{
            let r=view.rect(view.position(target))
            precondition(r.maxY<=view.bounds.maxY-94)
        }
        precondition(abs(view.rect(view.position(.wheel)).maxY+94-wheel.maxY)<0.001)
        render(false)
        precondition(view.rect(view.position(.wheel))==wheel)
        let menu=view.rect(view.position(.menu))
        let button=view.convert(NSPoint(x:menu.midX,y:menu.midY),to:host)
        let hit=host.hitTest(button)
        guard let control=hit as? NSButton else{throw Skin.Invalid("menu was not clickable")}
        control.performClick(nil)
        let p=NSPoint(x:host.plate.minX+host.plate.width*0.42,y:host.plate.maxY-host.plate.height*0.52)
        precondition(host.target(at:p) == .sceneMenu && host.hitTest(p) === host)
        var items=[LakeItem]()
        host.hit={items.append($0)}
        for t in [NSEvent.EventType.leftMouseDown,.leftMouseUp]{
            let e=NSEvent.mouseEvent(with:t,location:host.convert(p,to:nil),modifierFlags:[],timestamp:0,
                                     windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            if t == .leftMouseDown{host.mouseDown(with:e)}else{host.mouseUp(with:e)}
        }
        precondition(items == [.sceneMenu])
        func key(_ code:UInt16,_ text:String)->Bool{
            hud.handle(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                       windowNumber:window.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,
                       isARepeat:false,keyCode:code)!)
        }
        precondition(key(53,"\u{1b}") && key(11,"b") && key(48,"\t") && key(18,"1"))
        precondition(hits==[.menu,.menu,.book,.wheel,.quick(0)] && !key(0,"a"))
        precondition(key(4,"h") && view.surface == .scenery && host.hitTest(button) === host)
        precondition(key(53,"\u{1b}") && view.surface == .scene)
        render(true)
        precondition(hud.canvas === view && view.position(.quick(0)).isEmpty)
        inventory.showsDesktopHUD=false
        render(false)
        precondition(hud.canvas==nil && view.superview==nil && !key(53,"\u{1b}"))
        print("PASS · nonactivating desktop, clickable menu, pass-through, shortcuts, hide, detach")
    }
    static func run()async throws{
        let key="studio.scenepack.tests."+UUID().uuidString
        let prefs=UserDefaults(suiteName:key)!
        prefs.set(false,forKey:"MirrorDockApplications")
        let catalog=LakeCatalog(defaults:prefs)
        let apps=try names.map{try catalog.candidate(root.appendingPathComponent($0+".app"))}
        let host=Workshop(image:NSImage(size:.init(width:20,height:20)),catalog:catalog,preferences:prefs)
        defer{
            for n in names{FileManager.default.createFile(atPath:root.appendingPathComponent(n+".done").path,contents:Data())}
            prefs.removePersistentDomain(forName:key)
        }
        try dock(catalog,apps:apps,prefs:prefs)
        try await bookmarkReplay(catalog,apps:apps)
        try sidebar(apps)
        try desktopHUD(apps,prefs)
        for (name,app) in zip(names,apps){
            let pin=name != "Running"
            let combined=name=="Cancel" || name=="Delayed"
            if pin{catalog.pin(app)}
            guard app.id.hasPrefix("studio.scenepack.test.dock.") else{throw Skin.Invalid("fixture identifier")}
            guard app.url.deletingLastPathComponent().resolvingSymlinksInPath().path==root.resolvingSymlinksInPath().path
                else{throw Skin.Invalid("fixture location")}
            guard catalog.running(app).isEmpty else{throw Skin.Invalid("fixture already running")}
            let config=NSWorkspace.OpenConfiguration()
            config.activates=false
            config.addsToRecentItems=false
            let process=try await NSWorkspace.shared.openApplication(at:app.url,configuration:config)
            try await until(name+" launch"){exists(name+".started") && catalog.list().contains{$0.id==app.id && $0.isRunning}}
            guard catalog.running(app).count==1,catalog.running(app).first==process,
                  let live=catalog.list().first(where:{$0.id==app.id}),live.pinned==pin else{throw Skin.Invalid("wrong target")}
            let menu=host.actions(for:live)
            menu.update()
            let title=combined ? "退出并从景匣 Dock 移除":"退出"
            guard let item=menu.item(withTitle:title),item.isEnabled else{throw Skin.Invalid("menu missing "+title)}
            menu.performActionForItem(at:menu.index(of:item))
            try await until(name+" quit delivery"){exists(name+".requested")}
            if combined{
                precondition(catalog.list().contains{$0.id==app.id && $0.pinned && $0.isRunning})
            }
            if name=="Cancel"{
                try await until("cancel resets menu",seconds:8){host.actions(for:live).item(withTitle:"退出") != nil}
                precondition(!process.isTerminated && catalog.list().contains{$0.id==app.id && $0.isRunning && $0.pinned})
                FileManager.default.createFile(atPath:root.appendingPathComponent(name+".done").path,contents:Data())
            }
            try await until(name+" actual exit"){process.isTerminated}
            try await until(name+" final shelf state"){
                let row=catalog.list().first{$0.id==app.id}
                return pin && name != "Delayed" ? row?.pinned==true && row?.isRunning==false:row==nil
            }
            print("PASS · actual AppKit right-click command",name,"confirmed")
        }
    }
    static func main(){
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        DispatchQueue.main.async{
            Task { @MainActor in
                do{try await run();NSApp.terminate(nil)}
                catch{print("FAIL",error);exit(1)}
            }
        }
        app.run()
    }
}
