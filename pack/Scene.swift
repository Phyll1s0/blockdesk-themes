import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Foundation
// The standalone macOS 27 CLT SDK lacks the SwiftUI State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

private let fs=FileManager.default
let accent=Color(red:0.38,green:0.91,blue:0.78)
let ink=Color(red:0.053,green:0.072,blue:0.103)
private let panel=Color(red:0.085,green:0.108,blue:0.14)
private let engine=Bundle.main.resourceURL!.appendingPathComponent("Engine/pack.py")
private let kindNames=["desktop":"桌面与 Dock","finder":"访达","terminal":"终端","chrome":"Chrome","lock":"动态锁屏","apps":"应用配色"]
private let symbol=["desktop":"macwindow","finder":"folder","terminal":"terminal","chrome":"globe","lock":"lock.display","apps":"paintpalette"]
struct Item:Decodable,Identifiable {
    let key,name,status,detail:String
    let image,folder,designFile:String?
    let userSaver,nativeLock,start:Bool?
    let gallery:[String]?
    let size:Int
    var id:String{key}
    var label:String{
        if key=="chrome" && status=="same" {return folder==nil ? "素材匹配":"已生成"}
        if nativeLock==true && status=="same" {return "已选用"}
        if userSaver==true && status=="same" {return "已安装"}
        return ["ready":"可导入","same":"已就位","blocked":"不可用","manual":"需设置"][status] ?? status
    }
    var pictures:[String]{gallery ?? (image.map{[$0]} ?? [])}
}
struct Plan:Decodable{
    let name,version,id,digest,author,license:String
    let rows:[Item]
    let format:String?
    let style:AppStyles?
}
struct Recent:Decodable,Identifiable{let id,name,state:String;let keys:[String];let admin:Bool;let chromeKey,saverKey:String?;let nativeLock:Bool?}
struct ResultInfo:Decodable{
    let message,error,chromeKey,name:String?
    let targets:[String]?
    let folders,preserved:[String]?
    let items:[Recent]?
    let admin,complete,chrome:Bool?
    let checks:[OffStep]?
    let problems:[String]?
}
struct Failure:LocalizedError{let reason:String;init(_ s:String){reason=s};var errorDescription:String?{reason}}
func run(_ args:[String]) throws -> Data{
    let task=Process(),out=Pipe()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
    task.arguments=["-I","-B",engine.path]+args
    task.standardOutput=out;task.standardError=FileHandle.nullDevice
    try task.run()
    let raw=out.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    if task.terminationStatus != 0 {
        if let info=try? JSONDecoder().decode(ResultInfo.self,from:raw){
            if let error=info.error {throw Failure(error)}
            if info.complete != nil {return raw}
        }
        throw Failure("请检查 Mac 是否已安装命令行工具和 Python 3.9 或更高版本。")
    }
    return raw
}
private func quoted(_ s:String)->String{"'"+s.replacingOccurrences(of:"'",with:"'\\''")+"'"}
func fresh() throws ->URL{
    let dir=fs.temporaryDirectory.appendingPathComponent("Scene-"+UUID().uuidString,isDirectory:true)
    try fs.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    return dir
}

@MainActor final class Model:ObservableObject{
    @Published var plan:Plan?
    @Published var active="desktop"
    @Published var frame=0
    @Published var selected=Set<String>()
    @Published var busy=""
    @Published var note=""
    @Published var error=""
    @Published var history:[Recent]=[]
    @Published var themes:[ThemeCard]=[]
    @Published var replace=false
    @Published var skipped=0
    @Published var report:ResultInfo?
    @Published var stylePage:StylePage?
    @Published var appChoices=Set<String>()
    @Published var appLook="dark"
    @Published var exported:URL?
    @Published var lastChrome:ChromeExport?
    private var draft:URL?
    func discardDraft(){if let draft{try? fs.removeItem(at:draft);self.draft=nil}}
    func resetNote(){report=nil;note="";exported=nil}
    func showStyles(_ page:StylePage = .apps){
        guard available,plan?.style != nil else{return}
        stylePage=page
    }
    func acceptColors(_ choice:Set<String>,look:String,copy:URL?,preview:Plan?,thumbs:URL?){
        if let copy,let preview,let thumbs{
            clearCache();discardDraft()
            current=copy;draft=copy.deletingLastPathComponent()
            plan=preview;cache=thumbs
            note="新配色在预览中，应用或收藏后保留。"
        }
        appChoices=choice;appLook=look
        if choice.isEmpty {selected.remove("apps")} else{selected.insert("apps")}
        if plan?.rows.contains(where:{$0.key=="apps"})==true {active="apps";frame=0}
        selected.formIntersection(ready)
    }
    var appNames:[String]{plan?.style?.targets.filter{appChoices.contains($0.key)}.map{$0.name} ?? []}
    @Published var revision=0
    private var refreshID=0
    @Published var editor:DesktopArt?
    @Published var assistant:ChromeExport?
    func editPreview(_ path:String) {
        guard let cache,busy.isEmpty,editor==nil,assistant==nil,
              path==cache.appendingPathComponent("verified.blockskin").path else{return}
        busy="正在打开编辑器"
        Task{
            defer{busy=""}
            do{editor=try await Task.detached{try DesktopArt(file:URL(fileURLWithPath:path))}.value}
            catch{self.error=error.localizedDescription}
        }
    }
    var chrome:ChromeExport? {
        if let plan {
            guard let folder=plan.rows.first(where:{$0.key=="chrome"})?.folder else{return nil}
            return ChromeExport(id:URL(fileURLWithPath:folder).lastPathComponent,name:plan.name)
        }
        if let lastChrome{return lastChrome}
        guard let recent=history.first(where:{$0.chromeKey != nil}),let key=recent.chromeKey else{return nil}
        return ChromeExport(id:key,name:recent.name)
    }
    var current:URL?
    var cache:URL?
    var item:Item?{plan?.rows.first{$0.id==active}}
    var total:Int{plan?.style?.bytes ?? plan?.rows.reduce(0){$0+$1.size} ?? 0}
    var ready:Set<String>{Set(plan?.rows.filter{["ready","same"].contains($0.status) && ($0.key != "apps" || !appChoices.isEmpty)}.map{$0.key} ?? [])}
    var stored:ThemeCard?{themes.first{$0.id==plan?.digest}}
    var replacing:Bool{replace && selected.contains("desktop")}
    var missing:String{
        let labels=["finder":"访达","terminal":"终端","lock":"锁屏","apps":"应用配色"]
        return ["finder","terminal","apps","lock"].filter{!selected.contains($0)}.compactMap{labels[$0]}.joined(separator:"、")
    }
    var available:Bool{
        busy.isEmpty && assistant==nil && editor==nil && stylePage==nil && NSApp.mainWindow?.attachedSheet==nil
    }
    func open(_ item:ThemeCard){
        guard let file=item.source else{error="找不到对应的主题副本。";return}
        load(file,card:item)
    }
    func activate(_ card:ThemeCard){
        guard available else{return}
        if !card.canActivate {open(card);return}
        execute(["switch",card.id,"--revision",String(card.updated)],admin:false)
    }
    func saveOnly(){
        guard available,let p=plan,let file=current else{return}
        execute(["library","add",file.path,"--expect",p.digest],admin:false)
    }
    func forget(_ card:ThemeCard){
        guard available else{return}
        let alert=NSAlert()
        alert.messageText="从主题库移除「"+card.name+"」？"
        alert.informativeText="只有主题库里的副本会移到废纸篓。保留原文件、编辑记录和正在使用的效果。"
        alert.addButton(withTitle:"取消")
        alert.addButton(withTitle:"移除副本").hasDestructiveAction=true
        if alert.runModal() == .alertSecondButtonReturn {
            execute(["library","remove",card.id,"--yes"],admin:false)
        }
    }
    func off(){
        guard available else{return}
        execute(["off"],admin:false)
    }
    func home(){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        clearCache();discardDraft();current=nil;plan=nil;selected=[];resetNote()
    }
    func sample(_ initial:String?=nil){
        guard let pack=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"scenepack") else{
            error="内置主题缺失，请检查安装。";return
        }
        load(pack,initial:initial,showStyle:initial=="apps")
    }
    func uninstall(themesOnly:Bool=false){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        let flags=themesOnly ? ["--themes-only"]:[]
        busy="正在核对安装记录"
        Task{
            do{
                let report=try await Task.detached{
                    try JSONDecoder().decode(ResultInfo.self,from:run(["uninstall","--dry-run"]+flags))
                }.value
                busy=""
                let alert=NSAlert()
                alert.alertStyle = .warning
                alert.messageText=themesOnly ? "还原并清理导入记录？":"还原主题并卸载景匣？"
                alert.informativeText=report.message ?? ""
                guard report.complete==true else{
                    alert.messageText="有项目需要先处理"
                    alert.addButton(withTitle:"好")
                    alert.runModal()
                    return
                }
                alert.addButton(withTitle:"取消")
                let yes=alert.addButton(withTitle:themesOnly ? "还原主题":"还原并卸载")
                yes.hasDestructiveAction=true
                if alert.runModal() == .alertSecondButtonReturn {
                    execute(["uninstall","--yes"]+flags,admin:report.admin == true)
                }
            }catch{busy="";self.error=error.localizedDescription}
        }
    }
    func choose(){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        let pane=NSOpenPanel()
        pane.title="选择景匣主题包"
        pane.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        pane.canChooseDirectories=false;pane.allowsMultipleSelection=false
        if pane.runModal() == .OK,let u=pane.url{load(u)}
    }
    func load(_ u:URL,keep:Bool=false,initial:String?=nil,card:ThemeCard?=nil,showStyle:Bool=false){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        guard u.pathExtension.lowercased()=="scenepack",u.isFileURL else{error="请选择本地 .scenepack 文件。";return}
        busy="正在核对素材和本机状态";error=""
        if !keep {resetNote()}
        Task{
            do{
                let tmp=try fresh()
                let p=try await Task.detached{
                    do{return try JSONDecoder().decode(Plan.self,from:run(["plan",u.path,"--thumbs",tmp.path]+LockGallery.flags))}
                    catch {try? fs.removeItem(at:tmp);throw error}
                }.value
                if let card,p.digest != card.key{
                    try? fs.removeItem(at:tmp)
                    throw Failure("主题库里的副本已改变，未应用。请重新打开原主题。")
                }
                let keepSelection=keep && plan?.digest==p.digest
                if current != u {discardDraft()}
                clearCache();cache=tmp;current=u;plan=p
                if !keepSelection{
                    let last=card ?? stored
                    appChoices=Set(last?.targets ?? []).intersection(p.style?.targets.filter{$0.installed}.map{$0.key} ?? [])
                    appLook=last?.look ?? (NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .aqua ? "light":"dark")
                }
                if !keep || item == nil {active=initial ?? p.rows.first?.id ?? "desktop"}
                if item==nil{active=p.rows.first?.id ?? "desktop"}
                frame=0
                if keepSelection{selected.formIntersection(ready)}
                else if let initial{selected=ready.intersection([initial]);replace=false}
                else if showStyle{selected=ready.intersection(["apps"]);replace=false}
                else if let last=card ?? stored,!last.selected.isEmpty{
                    selected=ready.intersection(last.selected)
                    replace=last.replace && selected.count==last.selected.count
                    if last.native != LockGallery.supported && selected.contains("lock"){
                        selected.remove("lock");replace=false
                    }
                    if selected.count != last.selected.count {note="有组件暂时不可用，已只勾选可用项。"}
                }else{
                    selected=ready.subtracting(["lock","chrome","apps"])
                    replace=selected.contains("desktop") && !p.rows.contains{$0.status=="blocked"}
                }
                if showStyle{stylePage = .apps}
            }catch{self.error=error.localizedDescription}
            busy="";refresh()
        }
    }
    func clearCache(){if let u=cache{try? fs.removeItem(at:u);cache=nil}}
    func refresh(){
        refreshID+=1
        let request=refreshID
        Task{
            do{
                let data=try await Task.detached{
                    let recent=try JSONDecoder().decode(ResultInfo.self,from:run(["history"])).items ?? []
                    let shelf=try JSONDecoder().decode(ThemeShelf.self,from:run(["library","list"]))
                    return (recent,shelf)
                }.value
                guard request==refreshID else{return}
                history=data.0;themes=data.1.themes;skipped=data.1.skipped
            }
            catch{if request==refreshID{self.error=error.localizedDescription}}
        }
    }
    func confirm(_ title:String,_ info:String,_ button:String)->Bool{
        let box=NSAlert();box.messageText=title;box.informativeText=info
        box.addButton(withTitle:button);box.addButton(withTitle:"取消")
        return box.runModal() == .alertFirstButtonReturn
    }
    func apply(){
        guard let p=plan,let file=current,!selected.isEmpty,selected.isSubset(of:ready) else{return}
        let keys=p.rows.filter{selected.contains($0.key)}.map{$0.key}
        let native=keys.contains("lock") && p.rows.contains{$0.key=="lock" && $0.nativeLock == true}
        let elevated = !native && p.rows.contains{$0.key=="lock" && keys.contains("lock") && $0.userSaver != true}
        var text="本次启用"+p.rows.filter{keys.contains($0.key)}.map{$0.name}.joined(separator:"、")+"。"
        if replacing && !missing.isEmpty{text+="\n\n同时停用旧主题的"+missing+"效果，保留文件。"}
        else if !replacing{text+="\n\n没选的项目保持原样。"}
        if stored==nil {text+="主题库会在本机保存副本（"+weight(total)+"）。"}
        if keys.contains("desktop") && p.rows.contains(where:{$0.key=="desktop" && $0.start==true}){
            text+="\n\n将启动景匣桌面，运行时默认隐藏系统 Dock。可在景匣首页停止并恢复。"
        }
        if elevated{text+="\n\n会备份并替换共享航拍「红杉国家公园日出」，影响本机使用它的账户。请只在系统终端的 Password 提示处授权。"}
        if native{text+="\n\n将为当前账户设置动态系统墙纸，锁屏时播放。保留独立屏保、空闲计时和密码设置。可以撤销。"}
        else if keys.contains("lock") && !elevated{text+="\n\n只为当前账户安装屏保，保留现有选择。可在系统设置中切换。"}
        if keys.contains("apps"){
            let names=appNames.joined(separator:"、")
            text+="\n\n应用配色 · "+names+"。只操作上述目标。"
            if appChoices.contains("focus") {text+="窗口描边随景匣桌面运行。"}
            if appChoices.contains(where:{["vscode","codium","cursor","antigravity","windsurf"].contains($0)}){text+="将向默认用户的 settings.json 添加配色，保留已有颜色。"}
            if replacing {text+="会收起其他应用的景匣配色。"}
        }
        if keys.contains("chrome"){text+="\n\n将生成 Chrome 文件。导入后可用安装助手逐项加载。"}
        guard confirm("应用「"+p.name+"」？",text,"应用") else{return}
        var args=["apply",file.path,"--expect",p.digest,"--remember"]
        if native{args.append("--native-lock")}
        if replacing{args.append("--replace")}
        if keys.contains("apps"){args+=["--look",appLook,"--targets"]+appChoices.sorted()}
        execute(args+["--only"]+keys,admin:elevated)
    }
    func undo(){
        guard let latest=history.first else{return}
        let admin=latest.admin
        var text=latest.keys.compactMap{$0=="lock" && !admin ? (latest.nativeLock==true ? "锁屏动画":"动态屏保"):kindNames[$0]}.joined(separator:"、")
        if admin{text+="\n恢复共享航拍时可能需要在系统终端授权。"}
        if latest.keys.contains("chrome"){text+="\n如果已加载 Chrome 组件，请先在浏览器移除。撤销会收回本地目录。"}
        guard confirm("撤销最近一次「"+latest.name+"」导入？",text,"撤销") else{return}
        execute(["undo",latest.id],admin:admin)
    }
    func execute(_ args:[String],admin:Bool){
        guard busy.isEmpty else{return}
        let removing=args.first=="uninstall"
        let stopping=args.first=="off"
        let applying=args.first=="switch" || args.first=="apply"
        let shelving=args.first=="library"
        busy=admin ? "请在终端完成系统授权":(stopping ? "正在恢复 Mac 原貌":(removing ? "正在恢复导入前的状态":(shelving ? "正在更新主题库":"正在应用并核对")))
        resetNote()
        Task{
            do{
                var raw:Data
                if admin{
                    let tmp=try fresh()
                    let response=tmp.appendingPathComponent("result.json")
                    let script=tmp.appendingPathComponent("景匣 · 锁屏授权.command")
                    let fields=["/usr/bin/python3","-I","-B",engine.path,"--result",response.path]+args
                    let content="#!/bin/bash\nexec "+fields.map(quoted).joined(separator:" ")+"\n"
                    try Data(content.utf8).write(to:script,options:.withoutOverwriting)
                    try fs.setAttributes([.posixPermissions:0o700],ofItemAtPath:script.path)
                    let cfg=NSWorkspace.OpenConfiguration()
                    _ = try await NSWorkspace.shared.open([script],withApplicationAt:URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app"),configuration:cfg)
                    for _ in 0..<720{
                        if fs.fileExists(atPath:response.path){break}
                        try await Task.sleep(nanoseconds:500_000_000)
                    }
                    guard fs.fileExists(atPath:response.path) else{throw Failure("暂未收到终端结果。请检查终端和导入记录，再决定是否重试。")}
                    raw=try Data(contentsOf:response)
                    try? fs.removeItem(at:tmp)
                }else{raw=try await Task.detached{try run(args)}.value}
                let status=try JSONDecoder().decode(ResultInfo.self,from:raw)
                if let e=status.error{throw Failure(e)}
                note=status.message ?? "已完成"
                if let id=status.chromeKey,let name=status.name {lastChrome=ChromeExport(id:id,name:name)}
                if removing || args.first=="undo"{lastChrome=nil}
                if let targets=status.targets,targets.contains("common") || targets.contains("obsidian"){
                    exported=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Blockdesk Workshop/AppColors")
                }
                if removing {
                    busy=""
                    let done=NSAlert()
                    let quit=status.complete==true && !args.contains("--themes-only")
                    done.messageText=status.complete==true ? (quit ? "卸载完成":"已还原主题"):"有项目需要检查"
                    done.informativeText=note
                    done.addButton(withTitle:quit ? "退出":"好")
                    done.runModal()
                    if quit{NSApp.terminate(nil);return}
                }
                if stopping || applying || shelving {
                    clearCache();discardDraft();current=nil;plan=nil;selected=[]
                    if stopping{
                        report=status
                        note=status.complete==true ? "已恢复 Mac 原貌，主题和编辑都保留。":"有设置需要检查，详情中可查看原因。"
                        if status.chrome==true {note+=" Chrome 请单独确认。"}
                    }else if status.complete==false{
                        self.error=note
                    }
                    busy="";revision+=1;refresh();return
                }
                busy="";refresh()
                if let u=current{load(u,keep:true)}
            }catch{busy="";self.error=error.localizedDescription;revision+=1;refresh()}
        }
    }
}
func weight(_ bytes:Int)->String{ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)}
struct Preview:View{
    @ObservedObject var m:Model
    let plan:Plan
    var body:some View{
        VStack(alignment:.leading,spacing:17){
            HStack{Button{m.home()}label:{Label("返回首页",systemImage:"chevron.left").font(.system(size:14,weight:.semibold)).foregroundStyle(accent)}.buttonStyle(.plain)
                Spacer()
                Button{m.showStyles(.share)}label:{Label("另存主题",systemImage:"square.and.arrow.up")}.buttonStyle(.plain).foregroundStyle(accent)
                if plan.format=="scene.pack/1"{
                    Button{m.showStyles()}label:{Label("添加应用配色",systemImage:"paintpalette")}.buttonStyle(.plain).foregroundStyle(accent)
                }else{
                    Text("·").foregroundStyle(.secondary)
                }
                Text("v"+plan.version).font(.system(size:10,weight:.medium,design:.monospaced)).tracking(1).foregroundStyle(.secondary)}
            Spacer(minLength:4)
            VStack(alignment:.leading,spacing:6){
                Text(plan.name).font(.system(size:31,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(([String(plan.rows.count)+" 个组件",weight(m.total)]+(plan.author.isEmpty ? []:[plan.author])+(plan.license=="local-only" ? ["仅供自用"]:[])).joined(separator:"   ·   ")).foregroundStyle(.secondary).lineLimit(1)
            }
            if let row=m.item{
                ZStack{
                    Color.black.opacity(0.45)
                    let index=(row.key=="finder" && row.pictures.count==1) ? 0:m.frame
                    if row.key=="apps",let style=plan.style{
                        PaletteCanvas(colors:style.colors,look:m.appLook,role:"general",border:m.appChoices.contains("focus"))
                    }else if row.pictures.indices.contains(index),let im=NSImage(contentsOfFile:row.pictures[index]){
                        if row.key=="finder"{
                            FinderPreview(image:im,night:m.frame==1).id(m.frame)
                        }else{
                            Image(nsImage:im).resizable().aspectRatio(contentMode:.fit)
                        }
                    }else{Image(systemName:symbol[row.key] ?? "photo").font(.largeTitle).foregroundStyle(.secondary)}
                }.aspectRatio(16/9,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.1)))
                HStack{
                    Text(row.name).font(.system(size:16,weight:.semibold))
                    if row.pictures.count>1 || row.key=="finder" && !row.pictures.isEmpty{
                        ForEach(0..<(row.key=="finder" ? 2:row.pictures.count),id:\.self){n in
                            Button{m.frame=n}label:{
                                Text(row.key=="finder" ? (n==0 ? "浅色":"深色") : row.key=="desktop" ? (n==0 ? "白天":"夜晚") : "\(n+1)")
                                    .font(.caption.bold()).frame(width:row.key=="chrome" ? 22:44,height:22)
                                    .background(m.frame==n ? accent.opacity(0.25):.white.opacity(0.08),in:Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                    Spacer();Text(weight(row.size)).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(row.detail).font(.system(size:13)).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).frame(minHeight:55,alignment:.topLeading)
                if row.key=="apps"{
                    HStack{
                        Button{m.showStyles()}label:{Label("配色与应用…",systemImage:"paintpalette.fill")}.buttonStyle(.link)
                        Text(m.appNames.joined(separator:"、")).lineLimit(1).foregroundStyle(.secondary)
                    }
                }
                if let design=row.designFile, row.key=="desktop"{
                    Button{m.editPreview(design)}label:{Label("编辑这套桌面",systemImage:"slider.horizontal.3")}.buttonStyle(.link)
                }
                if row.userSaver==true && row.folder != nil{
                    Button("打开墙纸设置，选择屏保"){
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
                    }.buttonStyle(.link)
                }
            }
            Spacer(minLength:0)
        }.padding(.horizontal,26).padding(.top,42).padding(.bottom,16).frame(width:516).background(LinearGradient(colors:[Color(red:0.09,green:0.16,blue:0.19),ink],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}
struct Content:View{
    @ObservedObject var m:Model
    @ViewState private var over=false
    private var rowHeight:CGFloat{(m.plan?.rows.count ?? 0)>5 ? 43:49}
    private func choice(_ row:Item)->some View{
        let flag=m.ready.contains(row.key)
        return HStack(spacing:12){
            Button{m.active=row.key;m.frame=0;if row.key=="apps" && row.status != "blocked"{m.showStyles()}}label:{
                HStack(spacing:12){
                    Image(systemName:symbol[row.key] ?? "photo").font(.system(size:17)).foregroundStyle(m.active==row.key ? accent:.secondary).frame(width:24)
                    Text(row.name).font(.system(size:14,weight:.medium))
                    Spacer()
                    Text(row.key=="apps" && row.status != "blocked" ? (m.appChoices.isEmpty ? "选应用…":"已选 "+String(m.appChoices.count)+" 项"):row.label).font(.system(size:12)).foregroundStyle(row.status=="same" ? accent:.white.opacity(0.55))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if row.key=="apps" && m.appChoices.isEmpty && row.status != "blocked"{
                Button{m.showStyles()}label:{Image(systemName:"chevron.right").frame(width:16)}.buttonStyle(.plain).accessibilityLabel("选择应用")
            }else if flag{
                Toggle("",isOn:Binding(get:{m.selected.contains(row.key)},set:{on in
                    if on {m.selected.insert(row.key)} else{m.selected.remove(row.key)}
                    m.active=row.key;m.frame=0
                })).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("导入"+row.name)
            }else{Image(systemName:row.status=="same" ? "checkmark.circle.fill":"info.circle").foregroundStyle(row.status=="same" ? accent:.secondary).frame(width:16)}
        }.padding(.horizontal,13).frame(height:rowHeight).background(RoundedRectangle(cornerRadius:10).fill(m.active==row.key ? accent.opacity(0.11):.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius:10).stroke(m.active==row.key ? accent.opacity(0.35):.clear))
        .help(row.detail)
    }
    var body:some View{
        ZStack{
            panel
            if let plan=m.plan{
                HStack(spacing:0){
                    Preview(m:m,plan:plan)
                    VStack(alignment:.leading,spacing:9){
                        HStack{
                            Text("选择组件").font(.title2.bold())
                            Spacer()
                            Button(m.selected==m.ready ? "清空":"全选可用"){m.selected=m.selected==m.ready ? []:m.ready}
                                .disabled(m.ready.isEmpty)
                            Divider().frame(height:13)
                            Button("换个包…"){m.choose()}
                        }.buttonStyle(.plain).foregroundStyle(accent).padding(.bottom,7)
                        ForEach(plan.rows){r in choice(r)}
                        if m.selected.contains("desktop"){
                            Picker("应用方式",selection:$m.replace){
                                Text("切换整套").tag(true)
                                Text("只改所选").tag(false)
                            }.labelsHidden().pickerStyle(.segmented).padding(.top,5)
                        }
                        VStack(alignment:.leading,spacing:5){
                            Text(m.replacing ? (m.missing.isEmpty ? "切换到新主题，保留旧主题的文件和编辑。":"会收起旧主题的"+m.missing+"效果。"):"没选的项目保持原样。")
                            if !m.note.isEmpty {
                                Text(m.note).foregroundStyle(.orange)
                            }else if m.selected.contains("lock") && LockGallery.supported{
                                Text("将同时更换这台 Mac 的系统墙纸。")
                            }else if m.selected.contains("chrome"){
                                Text("Chrome 只导出文件，需在浏览器启用。")
                            }else if m.stored==nil{
                                Text("应用时自动收藏。也可以先存到本机，稍后再用。")
                            }else{
                                Text("应用后会记住选择，下次可在首页直接启用。")
                            }
                        }.font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2)
                            .fixedSize(horizontal:false,vertical:true).padding(.top,4)
                        Spacer(minLength:4)
                        Divider().padding(.bottom,4)
                        HStack(spacing:13){
                            Button{if let f=m.current{m.load(f,keep:true,card:m.stored)}}label:{Image(systemName:"arrow.clockwise").font(.system(size:14))}.buttonStyle(.plain).help("重新检查")
                            if m.stored==nil {
                                Button{m.saveOnly()}label:{Label("只收藏",systemImage:"bookmark")}.buttonStyle(.plain).help("存一份本地副本，不改动你的 Mac")
                            }else if let chrome=m.chrome {
                                Button("安装到 Chrome"){m.assistant=chrome}.buttonStyle(.plain).foregroundStyle(accent)
                            }else{
                                Label("已收藏",systemImage:"bookmark.fill").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button{m.apply()}label:{
                                Text(m.selected.isEmpty ? "请选择组件":"应用所选  ·  \(m.selected.count)").font(.system(size:14,weight:.semibold)).frame(minWidth:133,minHeight:38)
                                .foregroundStyle(m.selected.isEmpty ? Color.secondary:ink).background(m.selected.isEmpty ? .white.opacity(0.07):accent,in:RoundedRectangle(cornerRadius:11))
                            }.buttonStyle(.plain).disabled(m.selected.isEmpty)
                        }
                    }.padding(.horizontal,26).padding(.top,43).padding(.bottom,24).frame(width:404)
                }
            }else{
                Landing(m:m)
            }

            if over{RoundedRectangle(cornerRadius:18).strokeBorder(accent,lineWidth:3).padding(8).allowsHitTesting(false)}
            if !m.busy.isEmpty{
                Color.black.opacity(0.55).contentShape(Rectangle()).onTapGesture{}
                HStack(spacing:14){ProgressView().controlSize(.small);Text(m.busy)}.padding(26).background(.ultraThickMaterial,in:RoundedRectangle(cornerRadius:18))
            }
        }.frame(width:920,height:600).environment(\.colorScheme,.dark).tint(accent)
        .sheet(item:$m.stylePage){page in
            if let plan=m.plan,let style=plan.style,let url=m.current{AppStudio(m:m,style:style,plan:plan,file:url,page:page)}
        }
        .sheet(item:$m.editor){DesktopInspector(art:$0)}
        .sheet(item:$m.assistant){ChromeAssistant(theme:$0)}
        .onDrop(of:[UTType.fileURL],isTargeted:$over){ providers in
            guard let first=providers.first else{return false}
            first.loadObject(ofClass:NSURL.self){ item,_ in
                if let url=item as? URL{DispatchQueue.main.async{m.load(url)}}
            };return true
        }.alert("景匣",isPresented:Binding(get:{!m.error.isEmpty},set:{if !$0{m.error=""}})){Button("好"){m.error=""}} message:{Text(m.error)}
    }
}
@MainActor final class AppDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate{
    let m=Model()
    var window:NSWindow!
    func applicationDidFinishLaunching(_ n:Notification){
        let main=NSMenu();let appMenu=NSMenu();let entry=NSMenuItem();entry.submenu=appMenu;main.addItem(entry)
        appMenu.addItem(withTitle:"打开主题包…",action:#selector(openFile),keyEquivalent:"o").target=self
        appMenu.addItem(withTitle:"预览潮汐电台",action:#selector(openSample),keyEquivalent:"").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"恢复 Mac 原貌",action:#selector(deactivate),keyEquivalent:"").target=self
        appMenu.addItem(withTitle:"清理主题导入记录…",action:#selector(resetThemes),keyEquivalent:"").target=self
        appMenu.addItem(withTitle:"卸载景匣…",action:#selector(removeApp),keyEquivalent:"").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"退出景匣",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=main
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:920,height:600),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="景匣";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isMovableByWindowBackground=true
        window.appearance=NSAppearance(named:.darkAqua);window.isReleasedWhenClosed=false;window.delegate=self
        let host=NSHostingView(rootView:Content(m:m))
        host.safeAreaRegions=[]
        host.sizingOptions=[]
        window.contentView=host
        window.setContentSize(NSSize(width:920,height:600))
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        m.refresh()
    }
    @objc func openSample(){m.sample()}
    @objc func deactivate(){m.off()}
    @objc func resetThemes(){m.uninstall(themesOnly:true)}
    @objc func removeApp(){m.uninstall()}
    @objc func openFile(){m.choose()}
    func application(_ application:NSApplication,open urls:[URL]){if let first=urls.first{m.load(first)};window?.makeKeyAndOrderFront(nil)}
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if !m.busy.isEmpty { NSSound.beep();return false }
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        m.busy.isEmpty && m.editor==nil && m.stylePage==nil ? .terminateNow:.terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ n:Notification){m.clearCache();m.discardDraft()}
}
MainActor.assumeIsolated {
let app=NSApplication.shared
let delegate=AppDelegate()
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
}
