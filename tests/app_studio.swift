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
        let home=FileManager.default.homeDirectoryForCurrentUser
        let expected=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        guard realpathMatches(home.path,expected.path) else{
            print("Refusing to run outside test home",home.path,expected.path);exit(2)
        }
        let temp=try fresh()
        defer{try? FileManager.default.removeItem(at:temp)}
        let file=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"scenepack")!
        let plan=try JSONDecoder().decode(Plan.self,from:run(["plan",file.path,"--thumbs",temp.path]+LockGallery.flags))
        let styles=plan.style!
        precondition(plan.rows.count==6 && plan.format=="scene.pack/2")
        var color=styles.colors
        precondition(color.problem==nil && color.ratio("light","reading")>=4.5)
        let original=color.dark
        color.set("base","#111822","dark","editor")
        precondition(color.dark==original && color.values("dark","editor")["base"]=="#111822")
        color.set("ink","#111822","dark","editor")
        precondition(color.problem != nil)

        try capture(Content(m:model),920,600,"home")
        model.current=file;model.plan=plan;model.active="desktop";model.selected=["desktop","finder","terminal"];model.replace=true
        try capture(Content(m:model),920,600,"choose")
        model.appChoices=["focus"]
        try capture(AppStudio(m:model,style:styles,plan:plan,file:file,page:.apps),887,627,"apps")
        model.appLook="light"
        try capture(AppStudio(m:model,style:styles,plan:plan,file:file,page:.share),887,627,"share")
        let source=URL(fileURLWithPath:plan.rows.first(where:{$0.key=="desktop"})!.designFile!)
        let art=try DesktopArt(file:source)
        let baseline=try StudioBridge.read(art)
        var edited=baseline.design
        edited.appearance.dockSize=62
        let updated=SceneRevision(id:baseline.id,revision:baseline.revision,design:edited)
        _=try StudioBridge.save(updated,art:art)
        let local=try StudioBridge.read(art)
        precondition(local.design==edited && local.revision != baseline.revision)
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
