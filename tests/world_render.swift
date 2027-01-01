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
        precondition(trip.quitDecision(terminated:true,hasWindow:false,idle:true,last:false) == .cancel)
        precondition(take(false,0) == .wait && take(false,3) == .wait)
        precondition(take(true,4) == .wait && take(false,4.1) == .wait)
        // The old window may outlive the activation notification by a frame.
        precondition(trip.quitDecision(terminated:false,hasWindow:false,idle:true,last:false) == .wait)
        precondition(trip.quitDecision(terminated:true,hasWindow:true,idle:true,last:false) == .wait)
        precondition(trip.quitDecision(terminated:true,hasWindow:nil,idle:true,last:false) == .wait)
        precondition(trip.quitDecision(terminated:true,hasWindow:false,idle:false,last:false) == .wait)
        precondition(trip.quitDecision(terminated:true,hasWindow:false,idle:true,last:true) == .resume)
        precondition(trip.quitDecision(terminated:false,hasWindow:false,idle:true,last:true) == .cancel)
        precondition(trip.quitDecision(terminated:true,hasWindow:nil,idle:true,last:true) == .cancel)
        precondition(trip.quitDecision(terminated:true,hasWindow:true,idle:true,last:true) == .cancel)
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
        model.seedWheel(from:"slots",to:"daybreak")
        model.update(list,theme:"daybreak",start:"scene")
        precondition(model.opensScene && model.favoritesIDs==saved)
        model.opensScene=false
        precondition(model.remove(at:7))
        model.seedWheel(from:"slots",to:"daybreak")
        model.update(list,theme:"daybreak",start:"scene")
        precondition(!model.opensScene && model.app(at:7)==nil)
        model.update(list,theme:"unrelated")
        precondition(!model.opensScene)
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
    static func checkOrder(_ defaults:UserDefaults){
        func app(_ id:String,_ title:String,_ live:Bool=false)->LakeApp{
            LakeApp(id:id,title:title,url:URL(fileURLWithPath:"/\(id).app"),isRunning:live,pinned:false,active:false)
        }
        let list=[app("tool.z","Zulu"),app("com.apple.mail","Mail",true),app("com.apple.terminal","Terminal"),
                  app("tool.10","Item 10",true),app("tool.2","Item 2"),app("tool.a","Zulu")]
        let slots=[list[2].id,"",list[0].id],theme="test.order"
        defaults.set(slots,forKey:"Inventory.Favorites."+theme)
        let m=WorldInventory(defaults:defaults)
        m.update(list,theme:theme)
        func check(_ ids:[Int]){
            precondition(m.matches.map(\.id)==ids.map{list[$0].id})
            precondition(m.page==0 && m.selectedID==m.matches.first?.id)
        }
        precondition(m.order == .wheel)
        check([2,0,3,1,4,5])
        m.arrange(.running);check([3,1,4,2,5,0])
        m.arrange(.category);check([2,1,4,3,5,0])
        m.arrange(.name);check([4,3,1,2,5,0])
        m.find("Item");check([4,3])
        m.arrange(.running);check([3,4])
        m.find("");m.choose(.favorite);check([2,0])
        m.choose(.live);check([3,1])
        m.update(list,theme:"other.order")
        precondition(m.order == .wheel && m.group == .all)
        let copy=WorldInventory(defaults:defaults)
        copy.update(Array(list.reversed()),theme:theme)
        precondition(copy.order == .running && copy.matches.map(\.id)==[3,1,4,2,5,0].map{list[$0].id})
        precondition(defaults.stringArray(forKey:copy.preferenceKey)==slots && copy.firstFour==[list[2],list[0]])
        print("PASS · natural names, sparse wheel, running and category sorts, filters and per-theme recall")
    }
    @MainActor static func checkAlbum(_ defaults:UserDefaults,apps:[LakeApp])throws{
        var skin=Skin.lake
        let bars=SceneBars(appIcons:"system")
        precondition(bars.valid && bars.portable==bars)
        precondition(!SceneBars(appIcons:"other").valid)
        precondition(bars.overlay(SceneBars(opacity:65)).appIcons=="system")
        precondition(bars.overlay(SceneBars(appIcons:"theme")).appIcons=="theme")
        skin.appearance.bars=bars
        precondition(SceneRail.renderer(skin) is SceneRail)
        // Exercise an illustrated theme even when every shipped example
        // supplies pixel frames or a custom layout.
        let style:[String:Any]=["style":["font":"serif","layout":"grid","spacing":12],"assets":[String:String]()]
        let phases=Dictionary(uniqueKeysWithValues:WorldPhase.allCases.enumerated().map{i,p in
            (p.rawValue,["start":String(format:"%02d:00",i*6),"parts":["launcher":style]] as [String:Any])
        })
        let data=try JSONSerialization.data(withJSONObject:[
            "format":"scene.world/1","desktopID":SceneRevision.key(for:skin),"name":"Sea",
            "id":String(repeating:"c",count:64),"phases":phases,"images":[String:String]()
        ])
        let recipe=try JSONDecoder().decode(WorldRecipe.self,from:data)
        let picture=NSImage(size:.init(width:1280,height:800),flipped:false){r in
            NSColor.systemTeal.setFill();r.fill();return true
        }
        let theme=WorldTheme(skin:skin,recipe:recipe,scene:picture)
        let model=WorldInventory(defaults:defaults)
        model.update(apps,theme:theme.id)
        let panel=WorldWindow(theme:theme,engine:nil,defaults:defaults,allowSwitch:false)
        precondition(panel.canvas.window?.collectionBehavior.contains(.stationary)==true)
        precondition(panel.canvas.window?.collectionBehavior.contains(.moveToActiveSpace)==true)
        let view=WorldCanvas(theme:theme,inventory:model,systemDark:false)
        let w=NSWindow(contentRect:.init(origin:.zero,size:WorldCanvas.artboard),styleMask:.borderless,backing:.buffered,defer:false)
        w.contentView=view
        view.canApply=true;view.canReview=true;view.applied=true
        var launches=0
        view.onOpen={_ in launches+=1}
        let saved=model.favoritesIDs
        for size in [NSSize(width:1024,height:768),NSSize(width:1470,height:956),NSSize(width:1920,height:1080)]{
            w.setContentSize(size)
            view.menuInset=33
            for page:WorldSurface in [.scene,.inventory,.wheel,.atlas,.menu]{
                view.enter(page)
                view.layoutSubtreeIfNeeded()
                if page == .inventory{
                    precondition(view.showsAlbum && model.capacity==40)
                    for order in WorldOrder.allCases {view.choose(.order(order));precondition(model.order==order)}
                    view.choose(.order(.wheel))
                }
                if page == .wheel{
                    for i in 0..<8{precondition(!view.position(.quick(i)).isEmpty)}
                    precondition(view.position(.wheelCenter).minY>view.position(.quick(4)).maxY)
                    precondition(!view.position(.companion(0)).isEmpty)
                }
                if page == .atlas{
                    precondition(view.mapArea.contains(view.journey.imageFrame.insetBy(dx:0.1,dy:0.1)))
                    for i in view.journey.landmarks.indices{
                        precondition(view.mapPanel.contains(view.position(.route(i))))
                    }
                }
                for (key,r) in view.liveControls{
                    precondition(view.usableBounds.insetBy(dx:-0.1,dy:-0.1).contains(view.rect(r)),"Safe area \(page) \(key)")
                    for (other,q) in view.liveControls where other != key{
                        precondition(!r.intersects(q),"Overlap \(page) \(key) \(other)")
                    }
                }
                if size.width==1470 {
                    let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                    view.cacheDisplay(in:view.bounds,to:bitmap)
                }
            }
        }
        view.enter(.wheel);view.choose(.editWheel);view.choose(.companion(0))
        precondition(view.surface == .picker && view.picker?.slot==0)
        view.back()
        precondition(model.favoritesIDs==saved && launches==0)
        print("PASS · illustrated album, native icons, wheel editing and map on 3 screens")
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
        func link(_ ids:[String],native:Bool=false,whole:Bool=false)->WorldRecall?{
            WorldRecall(key:digest,revision:18,components:keys+["lock","entry","items","chrome"],selected:ids,
                        targets:[],replace:whole,native:native,look:"dark",workspace:true)
        }
        precondition(link(["desktop"]) != nil && link(["terminal"])==nil)
        precondition(link(keys,native:true)==nil && link(keys,whole:true)==nil)
        for key in ["lock","entry","items","chrome"] {precondition(link(keys+[key])==nil)}
        func pack(_ ids:[String],native:Bool=false,whole:Bool=false)->WorldRecall?{
            WorldRecall(key:digest,revision:18,components:keys+["lock","entry","items","chrome"],selected:ids,
                        targets:[],replace:whole,native:native,look:"dark",asPack:true)
        }
        precondition(pack(["desktop"])?.immediate==true && pack(["terminal"])==nil)
        precondition(pack(keys+["entry","lock"],native:true)?.asPack==true)
        precondition(pack(keys+["lock"])==nil && pack(keys,whole:true)==nil && pack(keys,native:true)==nil)
        precondition(pack(keys+["items"])==nil && pack(keys+["chrome"])==nil)
        let saved=selection(keys)!
        precondition(saved.arguments==["switch",digest,"--revision","18"])
        func review(_ state:String,_ selected:[String]=[],_ replace:Bool=false)->WorldRecall.Review {
            let rows=keys.map{WorldRecall.Review.Row(key:$0,name:$0,status:$0=="terminal" ? state:"same",detail:"fixture")}
            return .init(digest:digest,rows:rows,selected:selected.isEmpty ? keys:selected,replace:replace,roles:nil)
        }
        var linked=review("ready")
        linked.workspace=true
        let check=try link(keys)!.confirmation(linked)
        precondition(check.contains("保留锁屏") && (try? saved.confirmation(linked))==nil)
        precondition((try? link(keys)!.confirmation(review("ready")))==nil)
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
        precondition(SceneWindowLevels.desktop.rawValue<SceneWindowLevels.restingScene.rawValue)
        precondition(SceneWindowLevels.restingScene.rawValue<NSWindow.Level.normal.rawValue)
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
        checkOrder(defaults)
        let inventory=WorldInventory(defaults:defaults)
        let list=LakeCatalog(defaults:defaults).inventory()
        precondition(Set(list.map(\.id)).count == list.count && !list.isEmpty)
        print("Installed apps",list.count)
        try checkAlbum(defaults,apps:list)
        let window=NSWindow(contentRect:NSRect(origin:.zero,size:WorldCanvas.artboard),
                            styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        let files=try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)
            .filter {FileManager.default.fileExists(atPath:$0.appendingPathComponent("verified.blockskin").path)}
        var checkedCombinations=false
        for folder in files.sorted(by:{$0.path < $1.path}) {
            let theme=try WorldTheme.read(folder,file:folder)
            inventory.update(list,theme:theme.id,start:theme.recipe?.start)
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
                    precondition(canvas.usableBounds.insetBy(dx:-0.5,dy:-0.5).contains(canvas.rect(r)),"\(name) out of bounds: \(key)")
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
            if let skin=theme.recipe?.interface {
                precondition(skin.channel=="07" && skin.transition(for:.switched)?.duration==1.15)
                precondition(skin.transition(for:.unlock)?.effect=="tuner")
                precondition(canvas.transit && canvas.broadcast && canvas.storage && canvas.surface == .scene)
                canvas.applied=true
                let savedSize=window.contentView!.bounds.size
                for size in [NSSize(width:1280,height:800),.init(width:1470,height:956),.init(width:1024,height:768),
                             .init(width:2560,height:1080),.init(width:900,height:1440)]{
                    window.setContentSize(size)
                    canvas.menuInset=33
                    canvas.enter(.scene)
                    try checkScene("transit",save:false)
                    key(53)
                    precondition(canvas.surface == .menu && canvas.stationRow.count==12 && canvas.channels.count==3)
                    try checkScene("channel",save:false)
                    for action in canvas.stationRow+canvas.channels{precondition(!canvas.position(action.hit).isEmpty)}
                    canvas.choose(.profile)
                    precondition(canvas.surface == .settings)
                    try checkScene("console",save:false)
                    key(125)
                    precondition(canvas.stationTab == .wheel && canvas.liveControls[.phase(nil)]==nil)
                    try checkScene("console-wheel",save:false)
                    let before=inventory.favoritesIDs
                    canvas.choose(.targetSlot(5))
                    precondition(canvas.surface == .picker && canvas.picker?.slot==5)
                    key(53)
                    precondition(canvas.surface == .settings && canvas.stationTab == .wheel && inventory.favoritesIDs==before)
                    key(125)
                    precondition(canvas.stationTab == .keys && canvas.liveControls[.targetSlot(0)]==nil)
                    try checkScene("console-keys",save:false)
                    canvas.choose(.consoleTab(.scene))
                    precondition(canvas.liveControls[.desktopHUD] != nil)
                    canvas.choose(.back)
                    precondition(canvas.surface == .menu)
                    key(53)
                    key(11,"b")
                    precondition(canvas.showsStorage && canvas.inventory.group == .all)
                    for order in WorldOrder.allCases {
                        canvas.choose(.order(order))
                        precondition(inventory.order==order && inventory.page==0)
                        try checkScene("storage",save:false)
                    }
                    canvas.choose(.scene)
                    key(48,"\t")
                    precondition(canvas.surface == .wheel)
                    try checkScene("segments",save:false)
                    canvas.choose(.editWheel)
                    precondition(canvas.surface == .picker && inventory.capacity==12 && canvas.step==4)
                    try checkScene("slot-editor",save:false)
                    key(53)
                    precondition(canvas.surface == .wheel)
                    for surface:WorldSurface in [.atlas,.scope]{
                        canvas.enter(surface)
                        try checkScene("line-"+surface.rawValue,save:false)
                    }
                }
                for i in 0..<8{
                    let angle=CGFloat(i)*CGFloat.pi/4
                    for delta:CGFloat in [-0.39,0,0.39]{
                        for radius:CGFloat in [79,125,203]{
                            let center=WorldCanvas.ringCenter
                            let point=NSPoint(x:center.x+sin(angle+delta)*radius,y:center.y-cos(angle+delta)*radius)
                            precondition(WorldCanvas.sector(point)==i)
                        }
                    }
                }
                precondition(WorldCanvas.sector(WorldCanvas.ringCenter)==nil && launch.isEmpty)
                window.setContentSize(savedSize)
                // Exercise exactly one full storage page and a partial page on
                // every Mac, even when the OS supplies very few applications.
                let fake=(0..<41).map { i in
                    LakeApp(id:"test.channel.\(i)",title:String(format:"App %02d",i),
                            url:URL(fileURLWithPath:"/Test-\(i).app"),isRunning:i%3==0,pinned:i<4,active:false)
                }
                inventory.update(fake,theme:theme.id+".navigation",start:"scene")
                canvas.enter(.scene)
                canvas.onDesktopHit={_ in fatalError("desktop activation during layout")}
                canvas.desktopBottomInset=88
                canvas.sync()
                try checkScene("desktop-dock",save:false)
                for i in 0..<4 {
                    let q=canvas.position(.quick(i))
                    precondition(!q.isEmpty && q.midY==canvas.position(.quick(0)).midY)
                    precondition(canvas.rect(q).maxY<=canvas.usableBounds.maxY-88)
                    if i>0{precondition(canvas.position(.quick(i-1)).maxX<q.minX)}
                }
                canvas.partyInPanel=true
                precondition((0..<4).allSatisfy{canvas.liveControls[.quick($0)]==nil})
                canvas.onDesktopHit=nil
                canvas.partyInPanel=false
                key(53)
                canvas.highlighted = .book
                key(124);precondition(canvas.highlighted == .settings)
                key(126);precondition(canvas.highlighted == .profile)
                key(126);precondition(canvas.highlighted == .editWheel)
                key(126);precondition(canvas.highlighted == .scope)
                key(126);precondition(canvas.highlighted == .settings)
                key(125);precondition(canvas.highlighted == .scope)
                key(125);precondition(canvas.highlighted == .editWheel)
                key(123);precondition(canvas.highlighted == .settings)
                key(36);precondition(canvas.surface == .settings)
                key(53);precondition(canvas.surface == .menu)
                key(53);key(11,"b")
                canvas.choose(.order(.name))
                precondition(canvas.showsStorage && inventory.capacity==36 && canvas.step==9)
                precondition(inventory.pages==2 && inventory.visible.count==36 && canvas.liveControls[.app(36)]==nil)
                precondition(canvas.position(.group(.all)).minX>canvas.position(.app(8)).maxX)
                try checkScene("full-storage",save:false)
                key(125);precondition(inventory.selectedID==fake[9].id)
                key(121);precondition(inventory.page==1 && inventory.visible.count==5)
                precondition(canvas.liveControls[.app(5)]==nil && canvas.liveControls[.nextPage]==nil)
                try checkScene("partial-storage",save:false)
                key(116);precondition(inventory.page==0)
                canvas.restoreQuery("App")
                canvas.sync()
                let editor=NSTextView(),field=NSTextField()
                precondition(canvas.control(field,textView:editor,doCommandBy:#selector(NSResponder.moveDown(_:))))
                precondition(inventory.selectedID==fake[9].id)
                precondition(canvas.control(field,textView:editor,doCommandBy:#selector(NSResponder.moveUp(_:))))
                precondition(inventory.selectedID==fake[0].id)
                canvas.restoreQuery("no matches")
                canvas.sync()
                precondition(inventory.matches.isEmpty && canvas.liveControls[.launch]==nil)
                try checkScene("empty-storage",save:false)
                key(53);precondition(inventory.query.isEmpty && canvas.showsStorage)
                key(53);precondition(canvas.surface == .scene)
                key(48,"\t")
                precondition(canvas.position(.wheelCenter).contains(WorldCanvas.ringCenter))
                precondition(canvas.liveControls[.book]==nil && canvas.liveControls[.atlas]==nil)
                key(123)
                precondition(canvas.wheelIndex==7 && inventory.app(at:7)==nil)
                precondition(canvas.subviews.contains{($0 as? NSButton)?.toolTip=="编辑第 8 格"})
                canvas.choose(.wheelCenter)
                precondition(canvas.surface == .picker && canvas.picker?.slot==7)
                let pick=inventory.visible[8]
                canvas.choose(.app(8))
                precondition(launch.isEmpty && canvas.surface == .wheel && canvas.wheelIndex==7)
                precondition(inventory.app(at:7)?.id==pick.id && inventory.app(at:0)?.id==fake[0].id)
                canvas.choose(.wheelCenter)
                precondition(launch==pick.id)
                launch=""
                let original=inventory.favoritesIDs
                canvas.choose(.editWheel)
                precondition(canvas.surface == .picker && canvas.picker?.slot==7)
                for i in 0..<8{
                    let button=canvas.position(.targetSlot(i))
                    precondition(SegmentPicker.sector(NSPoint(x:button.midX,y:button.midY))==i)
                    canvas.choose(.targetSlot(i))
                    precondition(canvas.picker?.slot==i && original==inventory.favoritesIDs)
                }
                canvas.restoreQuery("App 30")
                canvas.sync()
                let select=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[.command],timestamp:0,
                    windowNumber:window.windowNumber,context:nil,characters:"2",charactersIgnoringModifiers:"2",
                    isARepeat:false,keyCode:19)!
                precondition(canvas.performKeyEquivalent(with:select))
                precondition(canvas.picker?.slot==1 && inventory.query=="App 30" && inventory.selectedID==fake[30].id)
                try checkScene("change-slot-during-search",save:false)
                canvas.choose(.quick(0))
                key(53)
                precondition(launch.isEmpty && canvas.surface == .wheel && inventory.favoritesIDs==original)
                canvas.alternate(.quick(1))
                canvas.choose(.app(0))
                precondition(inventory.app(at:0)?.id==fake[1].id && inventory.app(at:1)?.id==fake[0].id)
                canvas.alternate(.quick(0))
                canvas.choose(.targetSlot(7))
                canvas.choose(.clearSlot)
                precondition(inventory.app(at:7)==nil && inventory.app(at:0)?.id==fake[1].id)
                canvas.enter(.menu)
                canvas.choose(.editWheel)
                precondition(canvas.surface == .picker && canvas.picker?.slot==4)
                key(53)
                precondition(canvas.surface == .menu && inventory.app(at:4)==nil)
                canvas.enter(.scene)
                var routed:WorldHit?
                canvas.onDesktopHit={routed=$0}
                canvas.alternate(.quick(2))
                precondition(routed == .targetSlot(2) && launch.isEmpty)
                canvas.onDesktopHit=nil
                canvas.enter(.wheel)
                canvas.choose(.editWheel)
                canvas.restoreQuery("App 12")
                canvas.show(theme)
                precondition(canvas.picker==nil && inventory.query.isEmpty && canvas.wheelIndex==nil)
                precondition(!canvas.editingWheel && canvas.liveControls[.targetSlot(0)]==nil)
                if !checkedCombinations {
                    // Each surface is optional. Exercise all combinations against
                    // one canvas to catch flags and hit targets leaking across packs.
                    let variants=["scene":"transit","menu":"broadcast","wheel":"segments","rail":"rack","inventory":"storage"]
                    let names=variants.keys.sorted()
                    var info=try JSONSerialization.jsonObject(with:Data(contentsOf:folder.appendingPathComponent("World.json"))) as! [String:Any]
                    info["images"]=[String:String]()
                    for flags in 0..<(1<<names.count) {
                        var enabled=[String:String]()
                        for (index,k) in names.enumerated() where flags & (1<<index) != 0{enabled[k]=variants[k]}
                        if enabled.isEmpty {info.removeValue(forKey:"interface")}else{info["interface"]=enabled}
                        let data=try JSONSerialization.data(withJSONObject:info)
                        let recipe=try JSONDecoder().decode(WorldRecipe.self,from:data)
                        try recipe.interface?.check()
                        canvas.show(WorldTheme(skin:theme.skin,recipe:recipe,scene:theme.scene))
                        for page:WorldSurface in [.scene,.menu,.settings,.inventory,.wheel,.atlas] {
                            canvas.enter(page)
                            try checkScene("optional-\(flags)-"+page.rawValue,save:false)
                            if page == .inventory{
                                precondition(canvas.showsStorage == (enabled["inventory"] != nil))
                                precondition((inventory.capacity==36)==canvas.showsStorage)
                            }
                            if page == .menu{precondition((canvas.liveControls[.editWheel] != nil) && canvas.broadcast==(enabled["menu"] != nil))}
                            if page == .wheel{
                                precondition(canvas.segments==(enabled["wheel"] != nil))
                                canvas.alternate(.quick(3))
                                precondition(canvas.picker?.slot==3 && (canvas.step==4)==canvas.segments)
                                try checkScene("optional-\(flags)-picker",save:false)
                                canvas.back()
                                precondition(canvas.surface == .wheel)
                            }
                        }
                    }
                    checkedCombinations=true
                    print("PASS · 32 independent channel component combinations, including bare fallback")
                }
                print("PASS · slot editor, search retention, cancel, swap, clear and pack reset")
                print("PASS · Dock clearance, filmstrip navigation, 9×4 paging, search and wheel add/launch")
                print("PASS · transit, broadcast, storage, 72 segment bearings and five display sizes")
                continue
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
            // A second display can sit to the left, with a Dock on its side
            // or bottom. Only the art extends under the system menu bar.
            let full=NSRect(x:-1470,y:120,width:1470,height:956)
            let safe=NSRect(x:-1400,y:170,width:1400,height:873)
            let frame=WorldJourney.panelFrame(frame:full,usable:safe)
            precondition(frame==NSRect(x:-1400,y:170,width:1400,height:906))
            window.setContentSize(frame.size)
            canvas.menuInset=frame.maxY-safe.maxY
            canvas.sync()
            precondition(abs(canvas.rect(canvas.paintBoard).minY)<0.001)
            precondition(abs(canvas.rect(canvas.visibleBoard).minY-33)<0.001)
            precondition(canvas.hitTest(canvas.convert(NSPoint(x:100,y:15),to:canvas.superview))==nil)
            for surface:WorldSurface in [.menu,.wheel,.settings,.atlas,.scene]{
                canvas.enter(surface)
                if surface == .menu{precondition(canvas.menuRect.minY==canvas.paintBoard.minY)}
                try checkScene("safe area",save:false)
            }
            canvas.inventory.choose(.live)
            key(11,"b")
            precondition(canvas.surface == .inventory && canvas.inventory.group == .all && canvas.returnToScene)
            for order in WorldOrder.allCases{
                precondition(!canvas.position(.order(order)).isEmpty)
                canvas.choose(.order(order))
                precondition(inventory.order==order && inventory.page==0)
                try checkScene("order",save:false)
            }
            canvas.choose(.order(.wheel))
            key(53)
            precondition(canvas.surface == .scene)
            canvas.menuInset=0
            window.setContentSize(WorldCanvas.artboard)
            canvas.sync()
            key(53)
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
            precondition(engine.examples.count==5)
            for example in engine.examples{
                let theme=try engine.load(example)
                precondition(theme.recipe != nil && theme.supported && theme.digest?.count==64)
                if example.url?.lastPathComponent=="Starport.scenepack"{
                    let design=theme.recipe?.interface
                    precondition(design?.channel=="07" && design?.inventory == .storage)
                    precondition(design?.transition(for:.unlock) != nil && design?.transition(for:.switched) != nil)
                    precondition(theme.components.count==5 && theme.phases.count==4)
                }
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
