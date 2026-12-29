import AppKit
import ServiceManagement

if DockSession.runHelperIfNeeded(){exit(0)}

let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let args=CommandLine.arguments
let fm=FileManager.default

func fail(_ text:String)->Never{
    fputs((text+"\n").cString(using:.utf8)!,stderr)
    exit(2)
}
let mode=args.dropFirst().first ?? ""
let preview=mode=="--preview"
if ["--theme","--check-skin","--apply-skin","--preview","--undo-theme"].contains(mode){
    do{
        let skin:Skin
        if mode=="--undo-theme"{
            guard args.count==2,let prev=SkinStore.get("Previous") else{throw Skin.Invalid("没有可还原的主题")}
            skin=prev
        }else{
            guard args.count==(preview ? 4:3) else{throw Skin.Invalid("请提供主题，预览时还需指定新的输出目录")}
            if args[2]=="lake" || args[2]=="orbit"{skin=args[2]=="lake" ? .lake:.orbit}
            else{skin=try Skin.read(URL(fileURLWithPath:args[2]))}
        }
        _ = try skin.picture()
        if preview {Skin.current=skin}
        else if mode=="--check-skin"{print("OK",skin.name);exit(0)}
        else{try SkinStore.choose(skin);print("Selected",skin.name);exit(0)}
    }catch{fail(error.localizedDescription)}
}else if mode != "--verify" && mode != "--icons"{
    Skin.current=SkinStore.get() ?? .lake
}
guard let picture=try? Skin.current.picture() else{fail("缺少工坊底图")}
func writeArt(_ file:URL, size:NSSize, paint:()->Void)throws {
    let w=Int(size.width),h=Int(size.height)
    guard let b=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
          let gc=NSGraphicsContext(bitmapImageRep:b) else{throw CocoaError(.fileWriteUnknown)}
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=gc;gc.imageInterpolation = .high
    gc.cgContext.clear(CGRect(origin:.zero,size:size));paint()
    gc.flushGraphics();NSGraphicsContext.restoreGraphicsState()
    guard let data=b.representation(using:.png,properties:[:]) else{throw CocoaError(.fileWriteUnknown)}
    try data.write(to:file,options:.withoutOverwriting)
}
// All testing/export modes are offline, independent of the running desktop.
if args.count==3 && args[1]=="--icons" {
    let folder=URL(fileURLWithPath:args[2])
    for v in [16,32,128,256,512]{for scale in [1,2]{
        let w=CGFloat(v*scale),sz=NSSize(width:w,height:w)
        let n="icon_\(v)x\(v)"+(scale==1 ? "":"@2x")+".png"
        try writeArt(folder.appendingPathComponent(n),size:sz){
            drawArtifact("chest",in:.init(origin:.zero,size:sz),phase:0,time:Date())
        }
    }}
    exit(0)
}
if preview || (args.count==3 && args[1]=="--verify") {
    let output=URL(fileURLWithPath:args.last!,isDirectory:true)
    guard !fm.fileExists(atPath:output.path) else{fail("请选择新的预览目录")}
    try fm.createDirectory(at:output,withIntermediateDirectories:false)
    let test=output.appendingPathComponent("试用工作台",isDirectory:true)
    for part in ["笔记","项目","影像","声音"]{try fm.createDirectory(at:test.appendingPathComponent(part),withIntermediateDirectories:true)}
    let case1=LakeCabinet(root:test,onClosed:{})
    try case1.renderPreview(test,to:output.appendingPathComponent("储物柜.png"))
    for size in [NSSize(width:1920,height:1080),NSSize(width:1470,height:956),NSSize(width:1280,height:720)]{
        let desktop=LakeWorld(size:size,picture:picture)
        let tools=LakeShelf(frame:.zero)
        // Previews use a fixed demonstration set. Never include the user's pins or activity.
        let demo=["com.apple.finder","com.apple.Safari","com.apple.mail","com.apple.Notes","com.apple.Terminal","com.apple.systempreferences","com.apple.Photos","com.apple.clock"]
        let list=demo.enumerated().map{ i,id -> LakeApp in
            let u=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) ?? Bundle.main.bundleURL
            return LakeApp(id:id,title:id,url:u,isRunning:[0,2].contains(i),pinned:true,active:false)
        }
        tools.configure(list,available:floor(size.width*0.88),requested:52,folded:false)
        precondition(tools.bounds.width<=size.width*0.88)
        precondition(tools.tools.prefix(4).map{$0.id}.prefix(min(4,list.count)).elementsEqual(list.prefix(4).map{$0.id}))
        for i in tools.tools.indices {
            let point=tools.slot(i)
            precondition(tools.index(NSPoint(x:point.midX,y:point.midY))==i)
        }
        for target in desktop.lakeTargets {
            let pt=NSPoint(x:desktop.plate.minX+target.area.midX*desktop.scale,y:desktop.plate.maxY-target.area.midY*desktop.scale)
            guard desktop.target(at:pt)==target.item else{fail("热点中心存在冲突 "+target.title)}
            if !desktop.bounds.contains(pt) || pt.y < 75 || pt.y > size.height-48{
                print("WARN",Int(size.width),"检查裁切或遮挡",target.title)
            }
        }
        tools.atHome=false
        func compose(_ name:String) throws{
            try writeArt(output.appendingPathComponent(name+".png"),size:size){
                desktop.draw(desktop.bounds)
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
            desktop.night=true;tools.hover(1);tools.step(0,instant:true);try compose("灯光")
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
    for key in LakeItem.belt+[.terminal]{
        let location=key.bundleID.flatMap{NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0)}
        print(key.name,key == .folder || location != nil ? "OK":"Missing")
    }
    print("PASS · 3 screen layouts, four shortcut click targets, dock sizes, folded controls, scene targets and cabinet rendering")
    exit(0)
}
if args.contains("--status"){
    let running=NSRunningApplication.runningApplications(withBundleIdentifier:"studio.blockdesk.workshop").filter{$0.processIdentifier != getpid()}
    print("Workshop instances",running.count,"active",running.first?.isActive ?? false)
    for screen in NSScreen.screens{print("Screen",screen.frame,"visible",screen.visibleFrame)}
    let service=SMAppService.mainApp.status
    print("Theme",Skin.current.name)
    print("Login",service == .enabled ? "enabled":service == .requiresApproval ? "requiresApproval":service == .notFound ? "notFound":"notRegistered")
    print(DockSession.describe())
    let list=LakeCatalog().list()
    print("Apps",list.count,"running",list.filter{$0.isRunning}.count,"pinned",list.filter{$0.pinned}.count)
    for a in list.prefix(4){print(a.title, a.id, a.url.path, a.isRunning ? "running":"available",a.active ? "front":"")}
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
