import AppKit

// Offscreen native UI tests. The inventory launch callback is a recorder.
// All preferences and rendered output are kept in an isolated test folder.
@main struct WorldRender {
    static func checkReturn(){
        func row(_ owner:Int,layer:Int=0,alpha:Double=1,w:CGFloat=280)->[String:Any]{
            [kCGWindowOwnerPID as String:owner,kCGWindowLayer as String:layer,kCGWindowAlpha as String:alpha,
             kCGWindowBounds as String:CGRect(x:-200,y:0,width:w,height:220).dictionaryRepresentation]
        }
        let target=row(4)
        let backdrop=[row(7),row(4,layer:6),row(4,alpha:0),row(4,w:1)]
        precondition(WorldReturn.hasWindow(nil,pid:4)==nil)
        precondition(WorldReturn.hasWindow([],pid:4)==nil)
        precondition(WorldReturn.hasWindow(backdrop,pid:4)==false)
        precondition(WorldReturn.hasWindow(backdrop+[target,target],pid:4)==true)
        precondition(WorldReturn.hasWindow(backdrop+[target],pid:4)==true)
        precondition(WorldReturn.hasWindow([[kCGWindowOwnerPID as String:4,kCGWindowLayer as String:0]],pid:4)==nil)
        var trip=WorldReturn("studio.App",now:0)
        func take(_ live:Bool?,_ time:Double)->WorldReturn.Decision{
            trip.sample(pid:4,id:"studio.app",hasWindow:live,now:time)
        }
        precondition(take(false,0) == .wait && take(false,3) == .wait)
        precondition(take(true,4) == .wait && take(false,4.1) == .wait)
        precondition(take(true,4.2) == .wait && take(false,6) == .wait)
        precondition(take(nil,7) == .wait && take(false,8) == .wait)
        precondition(take(false,8.1) == .wait && take(false,8.5) == .resume)
        precondition(trip.sample(pid:8,id:"studio.app",hasWindow:false,now:10) == .cancel)
        precondition(trip.sample(pid:4,id:"studio.other",hasWindow:false,now:10) == .cancel)
        var slow=WorldReturn("studio.app",now:0)
        precondition(slow.sample(pid:4,id:"studio.app",hasWindow:false,now:21) == .cancel)
        let zone=NSRect(x:34,y:80,width:80,height:160)
        let blocked=NSRect(x:0,y:20,width:160,height:120)
        let icon=NSRect(x:50,y:70,width:46,height:46)
        let slot=WorldJourney.marker(icon,inside:zone,avoiding:[blocked])!
        precondition(!slot.intersects(blocked) && zone.contains(NSPoint(x:slot.midX,y:slot.midY)))
        precondition(WorldJourney.marker(icon,inside:icon,avoiding:[blocked])==nil)
        for frame in [NSRect(x:0,y:0,width:1470,height:956),NSRect(x:-1920,y:180,width:1920,height:1080)]{
            for dock in [NSPoint(x:0,y:0),NSPoint(x:58,y:0),NSPoint(x:0,y:82)]{
                let usable=NSRect(x:frame.minX+dock.x,y:frame.minY+dock.y,
                                  width:frame.width-dock.x,height:frame.height-dock.y-33)
                let scale=min(usable.width/1280,usable.height/800)
                let board=NSRect(x:-50,y:-3,width:usable.width/scale,height:usable.height/scale)
                let viewport=WorldJourney.desktopViewport(board:board,scale:scale,window:usable,screen:frame)
                let size=NSSize(width:1586,height:992)
                let actual=Skin.lake.desktopPlate(size,in:viewport)
                let desktop=Skin.lake.desktopPlate(size,in:frame)
                precondition(abs((actual.minX-board.minX)*scale+usable.minX-desktop.minX)<0.01)
                precondition(abs((actual.minY-board.minY)*scale+33-(frame.maxY-desktop.maxY))<0.01)
                precondition(abs(actual.height*scale-desktop.height)<0.01)
                precondition(abs(actual.width*scale-desktop.width)<0.01)
            }
        }
        print("PASS · foreground and window lifecycle, displaced displays, menu and Dock crop")
    }
    static func checkSlots(_ defaults:UserDefaults){
        let list=(0..<10).map{n in
            LakeApp(id:"test.app.\(n)",title:"App \(n)",url:URL(fileURLWithPath:"/App\(n).app"),
                    isRunning:false,pinned:n<3,active:false)
        }
        let model=WorldInventory(defaults:defaults)
        model.update(list,theme:"slots")
        precondition(model.firstFour == Array(list.prefix(3)))
        precondition(model.assign(list[8],to:7))
        precondition(model.remove(at:1) && model.app(at:1)==nil && model.app(at:2)==list[2])
        precondition(model.firstFour==[list[0],list[2]] && model.app(at:7)==list[8])
        precondition(model.assign(list[8],to:0) && model.app(at:7)==list[0])
        precondition(model.assign(list[2],to:1) && model.app(at:2)==nil)
        precondition(!model.assign(list[2],to:8) && !model.remove(at:-1) && !model.remove(at:5))
        let saved=model.favoritesIDs
        model.update(list,theme:"unrelated")
        precondition(model.favoritesIDs != saved && model.app(at:7)==nil)
        let copy=WorldInventory(defaults:defaults)
        copy.update(list+[list[0]],theme:"slots")
        precondition(copy.apps.count==list.count && copy.favoritesIDs==saved && copy.app(at:7)==list[0])
        precondition(copy.app(at:0)==list[8] && copy.app(at:1)==list[2] && copy.app(at:2)==nil)
        copy.update(Array(list.prefix(5)),theme:"slots")
        precondition(!copy.assign(list[8],to:2) && copy.app(at:0)==nil && copy.app(at:1)==list[2])
        defaults.set(["",list[0].id,list[0].id,"bad",list[2].id],forKey:copy.preferenceKey)
        copy.update(list,theme:"slots")
        precondition(copy.slot(of:list[0].id)==1 && copy.slot(of:list[2].id)==4 && copy.firstFour==[list[0]])
        precondition(copy.remove(at:1) && copy.remove(at:4))
        copy.update(list,theme:"slots")
        precondition(copy.favoritesIDs.isEmpty)
        print("PASS · sparse wheel slots, move, swap, removal, per-theme persistence")
    }
    static func checkRecall()throws{
        let digest=String(repeating:"e",count:64)
        let keys=["desktop","bars","terminal"]
        func selection(_ ids:[String],_ replace:Bool=false)->WorldRecall?{
            WorldRecall(key:digest,revision:18,components:keys+["items","lock"],selected:ids,
                        targets:[],replace:replace,native:false,look:"dark")
        }
        precondition(selection([])==nil && selection(["desktop","bars"])==nil)
        precondition(selection(["items"])==nil && selection(["desktop","lock"])==nil)
        precondition(selection(["terminal"],true)==nil && selection(["terminal","terminal"])==nil)
        let saved=selection(keys)!
        precondition(saved.arguments==["switch",digest,"--revision","18"])
        func review(_ state:String,_ selected:[String]=[],_ replace:Bool=false)->WorldRecall.Review {
            let rows=keys.map{WorldRecall.Review.Row(key:$0,name:$0,status:$0=="terminal" ? state:"same",detail:"fixture")}
            return .init(digest:digest,rows:rows,selected:selected.isEmpty ? keys:selected,replace:replace,roles:nil)
        }
        let note=try saved.confirmation(review("ready"))
        precondition(note.contains("terminal") && note.contains("已就位") && note.contains("保留其他设置"))
        precondition((try? saved.confirmation(review("blocked")))==nil)
        precondition((try? saved.confirmation(review("ready",["desktop"])))==nil)
        precondition((try? saved.confirmation(review("ready",keys,true)))==nil)
        precondition(WorldScope.rows.count==9 && WorldScope.rows.filter(\.quick).map(\.id)==["desktop","bars"])
        print("PASS · full selection uses a separate revision, preflight and scope")
    }
    @MainActor static func main() throws {
        checkReturn()
        try checkRecall()
        let arguments=CommandLine.arguments
        let root=URL(fileURLWithPath:arguments[1])
        let out=URL(fileURLWithPath:arguments[2])
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let key="studio.scenepack.tests."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        defer{defaults.removePersistentDomain(forName:key)}
        checkSlots(defaults)
        let inventory=WorldInventory(defaults:defaults)
        let list=LakeCatalog(defaults:defaults).inventory()
        precondition(Set(list.map(\.id)).count == list.count && !list.isEmpty)
        print("Installed apps",list.count)
        let window=NSWindow(contentRect:NSRect(origin:.zero,size:WorldCanvas.artboard),
                            styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        let files=try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)
            .filter {FileManager.default.fileExists(atPath:$0.appendingPathComponent("verified.blockskin").path)}
        for folder in files.sorted(by:{$0.path < $1.path}) {
            let theme=try WorldTheme.read(folder,file:folder)
            inventory.update(list,theme:theme.id)
            let canvas=WorldCanvas(theme:theme,inventory:inventory,systemDark:true)
            window.contentView=canvas
            canvas.canApply=true
            canvas.canReview=true
            var launch=""
            canvas.onOpen={ app in launch=app.id }
            if let layout=theme.recipe?.layout {
                precondition(canvas.surface == .layout && canvas.custom.valid)
                precondition(canvas.custom.opened==layout.entry && canvas.custom.collection != nil)
                precondition(!canvas.custom.cells.isEmpty)
                func button(_ action:String)->WorldHit?{
                    canvas.custom.tiles.first{$0.node.action?.id==action}?.hit
                }
                precondition(button("workspace")==nil)
                precondition(launch.isEmpty)
                canvas.setLight(.day)
                try checkScene("layout")
                canvas.setLight(.night)
                try checkScene("layout-night")
                canvas.setLight(nil)
                if let preview=button("preview_phase"){
                    canvas.choose(preview)
                    precondition(canvas.phaseOverride != nil)
                    if let auto=button("follow_clock"){canvas.choose(auto);precondition(canvas.phaseOverride==nil)}
                }
                if let term=button("terminal"){
                    canvas.choose(term)
                    precondition(launch.lowercased()=="com.apple.terminal")
                    launch=""
                }
                guard let close=button("close") else{fatalError("no close")}
                canvas.choose(close)
                precondition(canvas.custom.opened==nil && canvas.liveControls[.app(0)]==nil)
                canvas.choose(.launch)
                precondition(launch.isEmpty)
                try checkScene("edge")
                if let open=button("open"){canvas.choose(open)}
                else{canvas.choose(.layoutHome)}
                precondition(canvas.custom.opened != nil)
                if canvas.custom.search != nil {
                    guard let search=canvas.subviews.first(where:{$0 is NSTextField && !$0.isHidden}) as? NSTextField else{fatalError("layout search")}
                    search.stringValue="访达"
                    canvas.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification,object:search))
                    try checkScene("filtered")
                    precondition(inventory.matches.count==1)
                    canvas.choose(.launch)
                    precondition(launch=="com.apple.finder")
                    canvas.clearSearch()
                }
                canvas.choose(.book)
                precondition(canvas.surface == .inventory && inventory.capacity==WorldInventory.pageSize)
                canvas.choose(.layout)
                precondition(canvas.custom.opened==layout.entry)
                canvas.choose(.book)
                launch=""
                print("PASS · layout",folder.lastPathComponent)
            }
            for phase in theme.phases {
                canvas.setLight(phase)
                if let recipe=theme.recipe {
                    if recipe.style("app-icons",phase).shape=="pixel" {
                        let tone=WorldGlyph.tones(theme.rendering(phase))
                        precondition(WorldContrast.ratio(tone.foreground,tone.background)>=4.5)
                        precondition(WorldContrast.ratio(tone.accent,tone.background)>=3)
                    }
                    if let pair=recipe.palettes,let scheme=pair[phase.dark ? "dark":"light"] {
                        let colors=recipe.colors(theme.skin,phase:phase)
                        precondition(colors.base==scheme.base && colors.ink==scheme.ink && colors.signal==scheme.signal)
                        var edit=theme.skin
                        edit.accent=edit.accent ^ 1
                        precondition(recipe.colors(edit,phase:phase).accent==edit.accent)
                    }
                    let time=recipe.phases[phase.rawValue]!.start.split(separator:":").map{Int($0)!}
                    precondition(recipe.phase(at:time[0]*60+time[1]) == phase)
                }
                for (key,r) in canvas.liveControls {
                    precondition(canvas.bounds.contains(r),"out of bounds: \(key)")
                    for (other,s) in canvas.liveControls where key != other {
                        precondition(!r.intersects(s),"overlap \(key) vs \(other)")
                    }
                }
                if !arguments.contains("--skip-images"){
                    canvas.layoutSubtreeIfNeeded()
                    guard let image=canvas.bitmapImageRepForCachingDisplay(in:canvas.bounds) else {fatalError("capture")}
                    canvas.cacheDisplay(in:canvas.bounds,to:image)
                    try image.representation(using:.png,properties:[:])!.write(
                        to:out.appendingPathComponent(folder.lastPathComponent+"-"+phase.rawValue+".png"))
                }
            }
            func checkScene(_ name:String,save:Bool=true)throws {
                canvas.layoutSubtreeIfNeeded()
                for (key,r) in canvas.liveControls{
                    precondition(canvas.bounds.insetBy(dx:-0.5,dy:-0.5).contains(canvas.rect(r)),"\(name) out of bounds: \(key)")
                    for (other,q) in canvas.liveControls where other != key {
                        precondition(!q.intersects(r),"\(name) overlap: \(other) vs \(key)")
                    }
                }
                if save && !arguments.contains("--skip-images"){
                    let image=canvas.bitmapImageRepForCachingDisplay(in:canvas.bounds)!
                    canvas.cacheDisplay(in:canvas.bounds,to:image)
                    try image.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(folder.lastPathComponent+"-"+name+".png"))
                }
            }
            func key(_ code:UInt16,_ text:String=""){
                let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                    windowNumber:window.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,
                    isARepeat:false,keyCode:code)!
                canvas.keyDown(with:event)
            }
            precondition(canvas.surface == .inventory)
            canvas.applied=true
            canvas.choose(.scene)
            for phase in theme.phases{
                canvas.setLight(phase)
                try checkScene("scene-"+phase.rawValue)
            }
            let zones=SceneZone.defaultZones(theme.skin)
            precondition(canvas.journey.landmarks.count==zones.count)
            canvas.partyInPanel=true
            precondition(canvas.position(.quick(0)).isEmpty)
            canvas.partyInPanel=false
            precondition(inventory.favorites.isEmpty || !canvas.position(.quick(0)).isEmpty)
            if let n=zones.firstIndex(where:{$0.action == .folder}){
                precondition(canvas.journey.landmarks[n].app?.id=="com.apple.finder")
                canvas.highlighted = .landmark(n)
                try checkScene("action")
                key(3,"f")
                precondition(launch=="com.apple.finder")
            }
            key(46,"m")
            precondition(canvas.surface == .atlas)
            try checkScene("atlas")
            for i in zones.indices{precondition(canvas.liveControls[.route(i)] != nil)}
            if let light=zones.firstIndex(where:{$0.action == .light}){
                let time=canvas.phase
                canvas.choose(.route(light))
                precondition(canvas.phase != time)
                canvas.setLight(time)
            }
            key(53)
            key(48,"\t")
            precondition(canvas.surface == .wheel && canvas.wheelIndex==0)
            try checkScene("wheel")
            key(124)
            precondition(canvas.wheelIndex==1)
            key(18,"1")
            precondition(launch==inventory.favorites.first?.id)
            key(48,"\t")
            key(4,"h")
            precondition(canvas.surface == .scenery && canvas.liveControls.count==1)
            key(53)
            precondition(canvas.surface == .scene)
            for dim in [NSSize(width:960,height:540),NSSize(width:1200,height:1100),NSSize(width:1920,height:800)] {
                window.setContentSize(dim)
                try checkScene("resize",save:false)
            }
            window.setContentSize(WorldCanvas.artboard)
            key(11,"b")
            precondition(canvas.surface == .menu && canvas.menuEntries.count==20)
            try checkScene("menu")
            key(53)
            precondition(canvas.surface == .scene)
            key(53)
            precondition(canvas.surface == .menu)
            canvas.choose(.settings)
            try checkScene("settings")
            let beforeScale=canvas.hudScale
            canvas.choose(.hud(.small))
            precondition(canvas.hudScale<beforeScale)
            canvas.choose(.hud(.compact))
            key(53)
            precondition(canvas.surface == .menu)
            canvas.choose(.profile)
            precondition(canvas.surface == .settings)
            key(53)
            canvas.availableComponents=WorldScope.rows.map(\.id)
            canvas.remembered=WorldRecall(key:String(repeating:"a",count:64),revision:17,
                components:canvas.availableComponents,selected:["desktop","terminal"],
                targets:[],replace:false,native:false,look:"light")
            canvas.choose(.scope)
            precondition(canvas.liveControls[.recall] != nil)
            try checkScene("scope")
            canvas.availableComponents=[]
            canvas.remembered=nil
            key(53)
            precondition(canvas.surface == .menu)
            canvas.choose(.book)
            precondition(canvas.surface == .inventory && canvas.returnToScene)
            key(53)
            precondition(canvas.surface == .menu)
            key(53)
            precondition(canvas.surface == .scene)
            let original=inventory.favoritesIDs
            let ready=inventory.apps.first{inventory.slot(of:$0.id)==nil}!
            launch=""
            key(48,"\t")
            canvas.choose(.quick(7))
            precondition(canvas.surface == .picker && canvas.picker?.slot==7)
            try checkScene("picker")
            canvas.restoreQuery(ready.id)
            canvas.sync()
            inventory.select(ready)
            key(36)
            precondition(launch.isEmpty && canvas.surface == .wheel && inventory.app(at:7)==ready)
            precondition(canvas.wheelIndex==7 && inventory.app(at:6)==nil)
            canvas.choose(.editWheel)
            canvas.choose(.quick(7))
            precondition(canvas.surface == .picker && inventory.selected==ready)
            canvas.choose(.clearSlot)
            precondition(inventory.favoritesIDs==original && canvas.surface == .wheel)
            canvas.choose(.quick(0))
            precondition(canvas.surface == .picker)
            key(53)
            precondition(launch.isEmpty && inventory.favoritesIDs==original && canvas.surface == .wheel)
            key(53)
            precondition(canvas.surface == .scene && !canvas.editingWheel)
            inventory.opensScene=true
            precondition(inventory.returnsToScene)
            inventory.returnsToScene=false
            precondition(!inventory.returnsToScene)
            let second=WorldCanvas(theme:theme,inventory:inventory,systemDark:true)
            precondition(second.surface == .scene)
            let alternateID="alternate-"+theme.id
            inventory.update(list,theme:alternateID)
            precondition(!inventory.opensScene && !inventory.returnsToScene)
            inventory.returnsToScene=true
            inventory.update(list,theme:theme.id)
            precondition(inventory.opensScene && !inventory.returnsToScene)
            inventory.opensScene=false
            inventory.update(list,theme:alternateID)
            precondition(!inventory.opensScene && inventory.returnsToScene)
            inventory.update(list,theme:theme.id)
            canvas.choose(.book)
            canvas.applied=false
            canvas.sync()
            launch=""
            let pos=canvas.rect(canvas.position(.app(0)))
            guard let button=canvas.subviews.first(where:{$0 is NSButton && $0.frame==pos}) as? NSButton else{
                fatalError("missing accessibility button")
            }
            button.performClick(nil)
            precondition(launch==inventory.selectedID)
            for dims in [NSSize(width:960,height:560),NSSize(width:1728,height:1080),NSSize(width:1920,height:950)]{
                window.setContentSize(dims)
                canvas.layoutSubtreeIfNeeded()
                for (key,r) in canvas.liveControls {
                    precondition(canvas.bounds.contains(canvas.rect(r)),"resize \(key)")
                }
            }
            window.setContentSize(WorldCanvas.artboard)
            inventory.find("not-a-local-app-789890")
            precondition(inventory.matches.isEmpty && inventory.pages == 1)
            canvas.sync()
            precondition(canvas.liveControls[.launch]==nil)
            inventory.find("finder")
            precondition(inventory.matches.contains{$0.id == "com.apple.finder"})
            inventory.find("访达")
            precondition(inventory.matches.contains{$0.id == "com.apple.finder"})
            inventory.find("")
            let before=inventory.favoritesIDs
            let first=inventory.selected!
            canvas.choose(.star)
            let after=inventory.favoritesIDs
            precondition(before != after)
            inventory.update(list,theme:theme.id)
            precondition(inventory.favoritesIDs == after)
            inventory.update(list,theme:"other")
            precondition(inventory.favoritesIDs == before)
            inventory.update(list,theme:theme.id)
            precondition(inventory.favoritesIDs == after)
            precondition(inventory.toggle(first))
            inventory.go(inventory.pages-1)
            precondition(inventory.visible.count>0 && inventory.selected == inventory.visible.first)
            canvas.choose(.group(.live))
            precondition(inventory.matches.allSatisfy{$0.isRunning})
            canvas.choose(.group(.favorite))
            precondition(inventory.matches == inventory.favorites)
            print("PASS",folder.lastPathComponent,theme.phases.count,"phase(s)")
        }
        precondition(!files.isEmpty)
        if let path=ProcessInfo.processInfo.environment["SCENEPACK_WORLD_ENGINE"] {
            let engine=WorldEngine(resources:URL(fileURLWithPath:path))
            precondition(engine.examples.count==4)
            for example in engine.examples{
                let theme=try engine.load(example)
                precondition(theme.recipe != nil && theme.supported && theme.digest?.count==64)
            }
            let theme=try engine.load(engine.examples[0])
            let browser=WorldWindow(theme:theme,engine:engine,defaults:defaults,allowSwitch:false)
            precondition(browser.canvas.theme.name==engine.examples[0].name)
            browser.canvas.choose(.nextWorld)
            let limit=Date().addingTimeInterval(10)
            while !browser.canvas.busy.isEmpty && Date()<limit {
                RunLoop.current.run(until:Date().addingTimeInterval(0.025))
            }
            precondition(browser.canvas.theme.name==engine.examples[1].name)
            browser.canvas.choose(.previousWorld)
            precondition(browser.canvas.theme.name==engine.examples[0].name)
            precondition(!browser.canvas.canApply && !browser.isVisible)
            print("PASS · built-in packages in the installed bridge and real next / previous buttons")
            if let probe=ProcessInfo.processInfo.environment["SCENEPACK_OPEN_PROBE"]{
                let path=URL(fileURLWithPath:probe)
                precondition(path.pathExtension=="app" && path.lastPathComponent=="SceneAppTest.app")
                let catalog=LakeCatalog(defaults:defaults)
                try catalog.add(path)
                let tester=WorldWindow(theme:theme,engine:nil,catalog:catalog,defaults:defaults,allowSwitch:false)
                tester.canvas.inventory.find("SceneAppTest")
                tester.canvas.sync()
                guard tester.canvas.inventory.matches.count==1,let chosen=tester.canvas.inventory.selected,
                      chosen.url.resolvingSymlinksInPath().path==path.resolvingSymlinksInPath().path,
                      chosen.id==Bundle(url:path)?.bundleIdentifier else{
                    throw Skin.Invalid("未识别测试应用。候选数 \(tester.canvas.inventory.matches.count) , 路径 \(tester.canvas.inventory.selected?.url.path ?? "none") / \(path.path)")
                }
                let location=tester.canvas.rect(tester.canvas.position(.app(0)))
                let cell=tester.canvas.subviews.first{$0 is NSButton && $0.frame==location} as! NSButton
                cell.performClick(nil)
                let marker=path.deletingLastPathComponent().appendingPathComponent("opened")
                let deadline=Date().addingTimeInterval(8)
                while !FileManager.default.fileExists(atPath:marker.path) && Date()<deadline {
                    RunLoop.current.run(until:Date().addingTimeInterval(0.03))
                }
                let value=try String(contentsOf:marker,encoding:.utf8)
                precondition(value=="ok")
                print("PASS · native button opened a disposable app through NSWorkspace")
            }
        }
    }
}
