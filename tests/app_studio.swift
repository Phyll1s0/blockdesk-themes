// Joined with Scene.swift by app_studio.sh in the temporary test bundle.
func realpathMatches(_ a:String,_ b:String)->Bool{
    var x=stat(),y=stat()
    return stat(a,&x)==0 && stat(b,&y)==0 && x.st_ino==y.st_ino && x.st_dev==y.st_dev
}
@MainActor func capture<V:View>(_ view:V,_ w:Int,_ h:Int,_ label:String) throws {
    let host=NSHostingView(rootView:view.environment(\.colorScheme,.dark))
    let rect=NSRect(x:0,y:0,width:w,height:h)
    let win=NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
    win.appearance=NSAppearance(named:.darkAqua)
    win.isReleasedWhenClosed=false
    host.safeAreaRegions=[];host.sizingOptions=[]
    win.contentView=host;host.frame=rect
    func spin(_ secs:TimeInterval){
        let until=Date().addingTimeInterval(secs)
        while until>Date(){RunLoop.current.run(until:Date().addingTimeInterval(0.03))}
    }
    host.layoutSubtreeIfNeeded()
    spin(0.56)
    host.layoutSubtreeIfNeeded()
    let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
    host.cacheDisplay(in:host.bounds,to:rep)
    let bytes=rep.representation(using:.png,properties:[:])!
    try bytes.write(to:URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(label+".png"))
    print(label,host.fittingSize,host.bounds,bytes.count)
    win.contentView=nil;win.close()
}
MainActor.assumeIsolated {
    let app=NSApplication.shared
    app.setActivationPolicy(.prohibited)
    app.finishLaunching()
    let model=Model()
    do{
        let review=try JSONDecoder().decode(ResultInfo.self,from:Data(#"{"complete":true,"pending":25,"planned":["/Applications/景匣.app","/a/b/scene-pack","/other/target/wall-abc.png"],"chrome":true}"#.utf8))
        let copy=review.removalReview(themesOnly:false)
        precondition(review.removalIncludesApp && !review.removedApp && copy.contains("25 批") && copy.contains("创作 Skill") && !copy.contains("wall-abc") && copy.contains("保留"))
        let failed=try JSONDecoder().decode(ResultInfo.self,from:Data(#"{"complete":false,"problems":["20261230-120000-0000000000 桌面已编辑"]}"#.utf8))
        precondition(failed.removalIssues.contains("桌面已编辑") && !failed.removalIssues.contains("20261230"))
        let home=FileManager.default.homeDirectoryForCurrentUser
        let expected=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        guard realpathMatches(home.path,expected.path) else{
            print("Refusing to run outside test home",home.path,expected.path);exit(2)
        }
        guard let domain=ProcessInfo.processInfo.environment["SCENEPACK_STUDIO_DOMAIN"],
              domain.hasPrefix("studio.test.scenepack."),Bundle.main.bundleIdentifier==domain,
              Bundle(url:StudioBridge.contents.deletingLastPathComponent())?.bundleIdentifier==domain+".desktop" else{
            print("Refusing to write a non-test preference domain");exit(2)
        }
        let temp=try fresh()
        defer{try? FileManager.default.removeItem(at:temp)}
        let file=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"scenepack")!
        let planData=try run(["plan",file.path,"--thumbs",temp.path]+LockGallery.flags)
        let plan=try JSONDecoder().decode(Plan.self,from:planData)
        let styles=plan.style!
        precondition(plan.rows.count==9 && plan.format=="scene.pack/3")
        var color=styles.colors
        precondition(color.problem==nil && color.ratio("light","reading")>=4.5)
        let original=color.dark
        color.set("base","#111822","dark","editor")
        precondition(color.dark==original && color.values("dark","editor")["base"]=="#111822")
        color.set("ink","#111822","dark","editor")
        precondition(color.problem != nil)

        @MainActor func artwork(_ checked:Plan,_ title:String)throws{
            guard let image=checked.rows.first(where:{$0.key=="desktop"})?.designFile,
                  let bars=checked.rows.first(where:{$0.key=="bars"}),let options=bars.bars,let layers=bars.barImages else{throw Failure("缺少测试图案。")}
            for dark in [false,true]{
                try capture(BarSample(options:options,source:image,images:layers,night:dark),800,450,title+(dark ? "-night":"-day"))
            }
            try capture(BarSample(options:options,source:image,images:layers,night:true,inspecting:"hover",extraApps:9),800,450,title+"-full")
            try capture(BarSample(options:options,source:image,images:layers,night:false,inspecting:"plate",extraApps:4),800,450,title+"-plate")
            var replacements=layers
            replacements["app.com.openai.codex"]=layers["home"]
            try capture(BarSample(options:options,source:image,images:replacements,night:false,inspecting:"codex"),800,450,title+"-app")
        }
        try artwork(plan,"radio")
        if let privateFile=ProcessInfo.processInfo.environment["SCENEPACK_REFERENCE"]{
            let folder=try fresh()
            defer{try? FileManager.default.removeItem(at:folder)}
            let local=try JSONDecoder().decode(Plan.self,from:run(["plan",privateFile,"--thumbs",folder.path]+LockGallery.flags))
            try artwork(local,"local")
            try capture(FileArtEditor(m:model,plan:local,file:URL(fileURLWithPath:privateFile)),790,623,"local-files")
            try capture(BarEditor(m:model,plan:local,file:URL(fileURLWithPath:privateFile)),860,633,"local-editor")
        }
        try capture(Content(m:model),920,600,"home")
        var liveStatus=DesktopStatus(running:true,enabled:true,state:"播放中",appVersion:MacRelease.installed,
                                     appBuild:MacRelease.build,tuning:.init(),themeID:"",revision:"default")
        precondition(MacVersionPanel(status:liveStatus).desktop=="桌面已运行同一版本")
        try capture(MacVersionPanel(status:liveStatus).background(ink),285,208,"mac-version")
        liveStatus.appBuild="old"
        precondition(MacVersionPanel(status:liveStatus).desktop.contains("(old)"))
        liveStatus.appBuild=nil
        precondition(MacVersionPanel(status:liveStatus).desktop.contains("未知"))
        model.current=file;model.plan=plan;model.active="desktop";model.selected=["desktop","finder","terminal","bars"];model.replace=false
        precondition(plan.preset?.recommended==false && plan.preset?.targets.isEmpty==true)
        // A disposable host may not have a Finder session or an active
        // desktop. Exercise both preflight outcomes without touching either.
        var fixture=try JSONSerialization.jsonObject(with:planData) as! [String:Any]
        let rows=fixture["rows"] as! [[String:Any]]
        @MainActor func preview(_ blocked:Bool)throws -> Plan{
            fixture["rows"]=rows.map{ row in
                var entry=row
                if let key=row["key"] as? String,Model.linkable.contains(key){
                    entry["status"]=blocked && key=="terminal" ? "manual":"ready"
                }
                return entry
            }
            return try JSONDecoder().decode(Plan.self,from:JSONSerialization.data(withJSONObject:fixture))
        }
        let testSuite="test.pack."+UUID().uuidString
        let localPrefs=UserDefaults(suiteName:testSuite)!
        defer{localPrefs.removePersistentDomain(forName:testSuite)}
        let snap=fixture
        fixture["worldID"]=String(repeating:"b",count:64)
        fixture["rows"]=rows.filter{($0["key"] as? String) != "lock"}.map{ row in
            var item=row;item["status"]="ready";return item
        } + ["lock","entry","items","chrome"].map{ ["key":$0,"name":$0,"detail":"test","status":"ready","size":1,"nativeLock":$0=="lock"] as [String:Any] }
        let full=try JSONDecoder().decode(Plan.self,from:JSONSerialization.data(withJSONObject:fixture))
        fixture=snap
        let ready=Set(full.rows.map(\.key))
        let scope=PackChoices.selection(full,ready:ready)
        precondition(["desktop","lock","entry"].allSatisfy(scope.contains))
        precondition(scope.isDisjoint(with:["items","chrome"]))
        precondition(!PackChoices.canApply(full,keys:scope.union(["items"]),ready:ready,targets:[]))
        precondition(!PackChoices.canApply(full,keys:["desktop","apps"],ready:ready,targets:["invented"]))
        var settings=PackChoices.local(full.worldID!,inventory:localPrefs,prefs:localPrefs)
        precondition(settings.scene && settings.rail && !settings.autoStart && settings.setupArrival)
        settings.rail=false;settings.saveScene(localPrefs)
        precondition(localPrefs.bool(forKey:"Inventory.OpenScene."+full.worldID!))
        precondition(!PackChoices.local(full.worldID!,inventory:localPrefs,prefs:localPrefs).rail)
        precondition(localPrefs.object(forKey:InventoryArrival.key)==nil)
        precondition(localPrefs.object(forKey:CodexAppearance.enabled)==nil)
        model.plan=full;model.choosePack(full)
        precondition(model.asPack && !model.linking && !model.replacing)
        try capture(Content(m:model),920,600,"one-click")
        model.selectMode(.selected);model.selected=["desktop"];model.choices=nil
        model.plan=try preview(true)
        model.selectMode(.workspace)
        precondition(!model.linking && model.mode == .selected && model.note.contains("不可用"))
        model.note=""
        model.plan=try preview(false)
        model.selectMode(.workspace)
        precondition(model.linking && model.selected==["desktop","bars","finder","terminal"])
        precondition(model.followsManaged && model.missing.isEmpty && model.accessNote.contains("不改锁屏"))
        precondition(!model.linkSummary.contains("应用配色"))
        model.plan?.preset?.restoring=["apps"]
        precondition(!model.followsManaged && model.missing=="应用配色")
        model.plan?.preset=WorkspacePreset(selected:["desktop","bars","finder","terminal","apps"],
                                           targets:["vscode"],recommended:true,look:"light",start:"scene",restoring:[])
        model.selectMode(.workspace)
        precondition(model.followsManaged && model.appLook=="light")
        model.appLook="dark"
        precondition(model.linking && !model.followsManaged)
        model.plan=try preview(false)
        model.selectMode(.workspace)
        model.selected.insert("entry")
        precondition(!model.linking && !model.replace && model.mode == .selected)
        model.selectMode(.workspace)
        model.choose("desktop",false)
        precondition(!model.linking && model.mode == .selected && !model.selected.contains("bars"))
        model.plan=plan;model.selected=["desktop","finder","terminal","bars"]
        try capture(Content(m:model),920,600,"choose")
        let row=plan.rows.first{$0.key=="bars"}!
        precondition(row.barImages?.count==38 && row.bars?.valid==true)
        let rules=plan.rows.first{$0.key=="items"}!.rules!
        precondition(rules.count==8 && rules.allSatisfy{$0.image != nil})
        model.active="bars"
        try capture(Content(m:model),920,600,"bar-select")
        try capture(BarEditor(m:model,plan:plan,file:file),860,633,"bar-editor")
        model.frame=1
        try capture(Content(m:model),920,600,"bar-night")
        model.active="items";model.frame=0
        try capture(Content(m:model),920,600,"items")
        try capture(FileScopeEditor(m:model,file:file,digest:plan.digest,rules:rules),600,530,"files")
        try capture(FileArtEditor(m:model,plan:plan,file:file),790,623,"rule-editor")
        try capture(FileArtEditor(m:model,plan:plan,file:file,select:"text"),790,623,"text-editor")
        precondition(Set(FileArtDraft.types.map{$0.0})==Set(FileMark.symbols.keys))
        let initialRules=try FileArtDraft(plan.rows.first{$0.key=="items"})
        precondition(initialRules.rules.count==8 && initialRules["folder"].image != nil && initialRules.style=="paper")
        var copyRules=initialRules
        copyRules["text"].color="#387AC2"
        copyRules["book"].tag="读书"
        copyRules["audio"]=FileDecoration()
        copyRules["pdf"].color=nil
        copyRules["pdf"].image=copyRules["folder"].image
        let modified=try copyRules.makePreview(file,plan.digest)
        defer{try? FileManager.default.removeItem(at:modified.0.deletingLastPathComponent());try? FileManager.default.removeItem(at:modified.2)}
        let reloadedRules=try FileArtDraft(modified.1.rows.first{$0.key=="items"})
        precondition(modified.1.rows.count==plan.rows.count && copyRules==reloadedRules)
        let rawRules=temp.appendingPathComponent("rules")
        _=try run(["unpack",modified.0.path,rawRules.path])
        let spec=try String(contentsOf:rawRules.appendingPathComponent("finder/items.json"),encoding:.utf8)
        precondition(!spec.contains(home.path) && !spec.contains("source-icon-") && !spec.contains("audio"))
        let png=try Data(contentsOf:rawRules.appendingPathComponent("finder/icon-pdf.png"))
        precondition(png==initialRules["folder"].image)
        let stripped=try FileArtDraft().makePreview(modified.0,modified.1.digest)
        defer{try? FileManager.default.removeItem(at:stripped.0.deletingLastPathComponent());try? FileManager.default.removeItem(at:stripped.2)}
        precondition(!stripped.1.rows.contains{$0.key=="items"} && stripped.1.rows.count==plan.rows.count-1)
        for kind in FileMark.symbols.keys{
            for material in ["paper","glass"]{_ = try FileMark.draw(kind,lakeColor(0x306183),material)}
        }
        precondition(FileDecoration(tag:"a/b").problem != nil && FileDecoration(tag:"随笔").problem==nil)
        print("PASS · rule editor, 14 kinds, original PNG, portable tags, untouched components and removal")
        try capture(CreatorPanel(onCreated:{_ in}),738,558,"creator")
        model.active="entry"
        try capture(Content(m:model),920,600,"entry")
        try capture(AppLinks(),606,556,"connections")
        model.appChoices=["focus"]
        try capture(AppStudio(m:model,style:styles,plan:plan,file:file,page:.apps),887,627,"apps")
        model.appLook="light"
        try capture(AppStudio(m:model,style:styles,plan:plan,file:file,page:.share),887,627,"share")
        let source=URL(fileURLWithPath:plan.rows.first(where:{$0.key=="desktop"})!.designFile!)
        let art=try DesktopArt(file:source)
        let baseline=try StudioBridge.read(art)
        precondition(row.barTarget==art.id && row.activeDesktop != nil)
        var status=DesktopStatus.empty
        status.barLayers=38;status.expectedBarLayers=38
        precondition(status.layerSummary.contains("38 张"))
        status.barLayers=37
        precondition(status.layerSummary.contains("缺失 1 张"))
        let pending=try art.previewing(row.bars,images:row.barImages!)
        let pendingSkin=pending.previewSkin(baseline.design)
        precondition(pendingSkin.barImages.count==38 && pendingSkin.appearance.bars?.dockCap==70)
        try capture(DesktopInspector(art:pending,initial:baseline,page:.bars,editArtwork:{}),876,562,"inspector-bars")
        let draftPack=try DraftPack.create{url in try SceneExport.create(baseline.design,art:pending,url:url)}
        defer{try? FileManager.default.removeItem(at:draftPack.0.deletingLastPathComponent());try? FileManager.default.removeItem(at:draftPack.2)}
        let reloaded=draftPack.1.rows.first{$0.key=="bars"}!
        precondition(reloaded.barImages?.count==38 && reloaded.bars==row.bars)
        for (slot,path) in reloaded.barImages!{
            let content=try Data(contentsOf:URL(fileURLWithPath:path))
            precondition(content==pending.previewBytes[slot])
        }
        model.selected=["desktop","bars","finder"];model.replace=true
        model.choose("desktop",false)
        precondition(model.selected==["finder"] && !model.replace)
        model.choose("bars",true)
        precondition(model.selected==["finder","bars"] && model.accessNote.contains("当前桌面"))
        print("PASS · pre-install editor uses the intended artwork, lossless export and independent selection")
        precondition(baseline.revision=="default","Test preferences were not isolated")
        var edited=baseline.design
        edited.appearance.dockSize=62
        let updated=SceneRevision(id:baseline.id,revision:baseline.revision,design:edited)
        _=try StudioBridge.save(updated,art:art)
        let local=try StudioBridge.read(art)
        precondition(local.design==edited && local.revision != baseline.revision)
        // The real renderer must resolve verified layers on disk after a
        // process boundary. It must export actual PNG bytes, never local IDs.
        let applied=try JSONSerialization.jsonObject(with:run(["apply",file.path,"--only","bars","--expect",plan.digest])) as! [String:Any]
        let tx=applied["transaction"] as! String
        let live=try SceneRevision.decode(SceneRevision.self,StudioBridge.execute(["--design-read","active"]))
        precondition(SceneLayerStore.slot("app.org.example.writing-dark"))
        precondition(!SceneLayerStore.slot("app.org..any") && !SceneLayerStore.slot("app.a.b\n"))
        var skin=live.design.rendering(art.skin)
        precondition(skin.barImages.count==38 && skin.layer("home") != nil)
        let day=skin.layer("home")!
        skin.barNight=true
        precondition(skin.layer("home") != nil && skin.layer("home") !== day)
        precondition(skin.layer("selected") === skin.barImages["selected"])
        var portable=edited
        portable.appearance.bars=live.design.appearance.bars
        let newLayers=temp.appendingPathComponent("edits")
        try FileManager.default.createDirectory(at:newLayers,withIntermediateDirectories:false)
        let different=try art.previewing(SceneBars(iconScale:64),images:["home":row.barImages!["grid"]!,
                "app.com.example.chat":row.barImages!["home"]!])
        let specURL=try SceneExport.artwork(portable,art:different,in:newLayers,preferInstalled:true)!
        let combined=temp.appendingPathComponent("full-edits.scenepack")
        _=try run(["share",file.path,combined.path,"--mode","full","--bars",specURL.path,"--expect",plan.digest])
        let combinedArt=temp.appendingPathComponent("combined")
        _=try run(["unpack",combined.path,combinedArt.path])
        let preferred=try Data(contentsOf:combinedArt.appendingPathComponent("desktop/bar-home.png"))
        let custom=try Data(contentsOf:combinedArt.appendingPathComponent("desktop/bar-app.com.example.chat.png"))
        let current=try Data(contentsOf:URL(fileURLWithPath:row.barImages!["home"]!))
        precondition(preferred==current && custom==current)
        let shared=temp.appendingPathComponent("bar-export.scenepack")
        try SceneExport.create(portable,art:art,url:shared)
        let raw=temp.appendingPathComponent("exported")
        _=try run(["unpack",shared.path,raw.path])
        for (slot,path) in row.barImages!{
            let content=try Data(contentsOf:raw.appendingPathComponent("desktop/bar-"+slot+".png"))
            let original=try Data(contentsOf:URL(fileURLWithPath:path))
            precondition(content==original)
        }
        let barsJSON=try String(contentsOf:raw.appendingPathComponent("desktop/bars.json"),encoding:.utf8)
        precondition(!barsJSON.contains(tx) && !barsJSON.contains(home.path))
        _=try run(["undo",tx])
        let restoredState=try SceneRevision.decode(SceneRevision.self,StudioBridge.execute(["--design-read","active"]))
        precondition(restoredState.design.appearance.bars?.art==nil)
        print("PASS · layer lookup in native renderer, day/night fallback, exact portable PNG bytes and undo")
        let path=temp.appendingPathComponent("export.blockskin")
        try SceneExport.portable(local.design,art:art).write(to:path,options:.withoutOverwriting)
        let merged=temp.appendingPathComponent("merged.scenepack")
        _=try run(["share",file.path,merged.path,"--desktop-edits",path.path,
                   "--mode","lite","--sync-colors","--expect",plan.digest])
        let unpack=temp.appendingPathComponent("unpacked")
        _=try run(["unpack",merged.path,unpack.path])
        let restored=try DesktopArt(file:unpack.appendingPathComponent("desktop/scene.json"))
        precondition(SceneDesign(skin:restored.skin).appearance.dockSize==62)
        precondition(!FileManager.default.fileExists(atPath:unpack.appendingPathComponent("lock").path))
        let pocket=temp.appendingPathComponent("colors.scenepack")
        _=try run(["share",file.path,pocket.path,"--mode","colors"])
        _=try run(["library","add",pocket.path])
        let shelf=try JSONDecoder().decode(ThemeShelf.self,from:run(["library","list"]))
        precondition(shelf.themes.count==1 && shelf.themes.first?.swatches?.count==5)
        precondition(shelf.themes.first?.canActivate==false && shelf.themes.first?.hasCover==false)
        model.themes=shelf.themes;model.current=nil;model.plan=nil
        try capture(Content(m:model),920,600,"shelf")
        let off=try JSONDecoder().decode(ResultInfo.self,from:run(["off","--dry-run"]))
        try capture(OffDetails(report:off),498,off.chrome==true ? 534:422,"off")
        print("PASS · real previews, contrast, private shelf and per-theme edit round trip")
    }catch{print("Render error",error);exit(1)}
}
