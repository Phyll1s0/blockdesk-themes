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
private let kindNames=["desktop":"桌面与 Dock","finder":"访达","terminal":"终端","chrome":"Chrome","lock":"动态锁屏"]
private let symbol=["desktop":"macwindow","finder":"folder","terminal":"terminal","chrome":"globe","lock":"lock.display"]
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
}
struct Recent:Decodable,Identifiable{let id,name,state:String;let keys:[String];let admin:Bool;let chromeKey,saverKey:String?;let nativeLock:Bool?}
struct ResultInfo:Decodable{
    let message,error:String?
    let folders,preserved:[String]?
    let items:[Recent]?
    let admin,complete,chrome:Bool?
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
            if args.first=="uninstall" && info.complete != nil {return raw}
        }
        throw Failure("请检查 Mac 是否已安装命令行工具和 Python 3.9 或更高版本。")
    }
    return raw
}
private func quoted(_ s:String)->String{"'"+s.replacingOccurrences(of:"'",with:"'\\''")+"'"}
private func fresh() throws ->URL{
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
        guard let recent=history.first(where:{$0.chromeKey != nil}),let key=recent.chromeKey else{return nil}
        return ChromeExport(id:key,name:recent.name)
    }
    var current:URL?
    var cache:URL?
    var item:Item?{plan?.rows.first{$0.id==active}}
    var total:Int{plan?.rows.reduce(0){$0+$1.size} ?? 0}
    var ready:Set<String>{Set(plan?.rows.filter{$0.status=="ready"}.map{$0.key} ?? [])}
    func home(){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        clearCache();current=nil;plan=nil;selected=[];note=""
    }
    func sample(_ initial:String?=nil){
        guard let pack=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"scenepack") else{
            error="内置主题缺失，请检查安装。";return
        }
        load(pack,initial:initial)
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
                alert.messageText=themesOnly ? "还原所有已导入的主题？":"还原主题并卸载景匣？"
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
    func load(_ u:URL,keep:Bool=false,initial:String?=nil){
        guard busy.isEmpty,assistant==nil,editor==nil,NSApp.mainWindow?.attachedSheet==nil else{return}
        guard u.pathExtension.lowercased()=="scenepack",u.isFileURL else{error="请选择本地 .scenepack 文件。";return}
        busy="正在核对素材和本机状态";error=""
        if !keep {note=""}
        Task{
            do{
                let tmp=try fresh()
                let p=try await Task.detached{
                    do{return try JSONDecoder().decode(Plan.self,from:run(["plan",u.path,"--thumbs",tmp.path]+LockGallery.flags))}
                    catch {try? fs.removeItem(at:tmp);throw error}
                }.value
                clearCache();cache=tmp;current=u;plan=p
                if !keep || item == nil {active=initial ?? p.rows.first?.id ?? "desktop"}
                frame=0
                if let initial{selected=ready.intersection([initial])}
                else{selected=ready.subtracting(["lock","chrome"])}
            }catch{self.error=error.localizedDescription}
            busy="";refresh()
        }
    }
    func clearCache(){if let u=cache{try? fs.removeItem(at:u);cache=nil}}
    func refresh(){
        Task{
            do{history=try await Task.detached{try JSONDecoder().decode(ResultInfo.self,from:run(["history"])).items ?? []}.value}
            catch{self.error=error.localizedDescription}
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
        var text=p.rows.filter{keys.contains($0.key)}.map{$0.name}.joined(separator:"、")
        if keys.contains("desktop") && p.rows.contains(where:{$0.key=="desktop" && $0.start==true}){
            text+="\n\n将启动景匣桌面，运行时默认隐藏系统 Dock。可在景匣首页停止并恢复。"
        }
        if elevated{text+="\n\n会备份并替换共享航拍「红杉国家公园日出」，影响本机使用它的账户。请只在系统终端的 Password 提示处授权。"}
        if native{text+="\n\n将为当前账户设置动态系统墙纸，锁屏时播放。保留独立屏保、空闲计时和密码设置。可以撤销。"}
        else if keys.contains("lock") && !elevated{text+="\n\n只为当前账户安装屏保，保留现有选择。可在系统设置中切换。"}
        if keys.contains("chrome"){text+="\n\n将生成 Chrome 文件。导入后可用安装助手逐项加载。"}
        guard confirm("导入「"+p.name+"」的 "+String(keys.count)+" 项？",text,"导入") else{return}
        execute(["apply",file.path,"--expect",p.digest]+(native ? ["--native-lock"]:[])+["--only"]+keys,admin:elevated)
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
        busy=admin ? "请在终端完成系统授权":(removing ? "正在恢复导入前的状态":"正在应用并核对");note=""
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
                if status.folders?.first != nil{active="chrome"}
                busy="";refresh()
                if let u=current{load(u,keep:true)}
            }catch{busy="";self.error=error.localizedDescription;refresh()}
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
                Text("主题版本   /   "+plan.version).font(.system(size:10,weight:.medium,design:.monospaced)).tracking(1).foregroundStyle(.secondary)}
            Spacer(minLength:4)
            VStack(alignment:.leading,spacing:6){
                Text(plan.name).font(.system(size:31,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(([String(plan.rows.count)+" 个组件",weight(m.total)]+(plan.author.isEmpty ? []:[plan.author])+(plan.license=="local-only" ? ["仅供自用"]:[])).joined(separator:"   ·   ")).foregroundStyle(.secondary).lineLimit(1)
            }
            if let row=m.item{
                ZStack{
                    Color.black.opacity(0.45)
                    let index=(row.key=="finder" && row.pictures.count==1) ? 0:m.frame
                    if row.pictures.indices.contains(index),let im=NSImage(contentsOfFile:row.pictures[index]){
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
    private func choice(_ row:Item)->some View{
        let flag=row.status=="ready"
        return HStack(spacing:12){
            Button{m.active=row.key;m.frame=0}label:{
                HStack(spacing:12){
                    Image(systemName:symbol[row.key] ?? "photo").font(.system(size:17)).foregroundStyle(m.active==row.key ? accent:.secondary).frame(width:24)
                    Text(row.name).font(.system(size:14,weight:.medium))
                    Spacer()
                    Text(row.label).font(.system(size:12)).foregroundStyle(row.status=="same" ? accent:.white.opacity(0.55))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if flag{
                Toggle("",isOn:Binding(get:{m.selected.contains(row.key)},set:{on in
                    if on {m.selected.insert(row.key)} else{m.selected.remove(row.key)}
                    m.active=row.key;m.frame=0
                })).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("导入"+row.name)
            }else{Image(systemName:row.status=="same" ? "checkmark.circle.fill":"info.circle").foregroundStyle(row.status=="same" ? accent:.secondary).frame(width:16)}
        }.padding(.horizontal,13).frame(height:53).background(RoundedRectangle(cornerRadius:10).fill(m.active==row.key ? accent.opacity(0.11):.white.opacity(0.035)))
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
                        HStack{Text("选择组件").font(.title2.bold());Spacer()
                            Button("换个包…"){m.choose()}.buttonStyle(.plain).foregroundStyle(accent)
                        }.padding(.bottom,11)
                        ForEach(plan.rows){r in choice(r)}
                        Spacer(minLength:5)
                        if !m.note.isEmpty{
                            ScrollView{Text(m.note).font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:45)
                        }else if m.ready.isEmpty{
                            Text(plan.rows.allSatisfy{$0.status=="same"} ? "素材已匹配，无需重复写入。":"点击组件查看配置说明。").font(.callout).foregroundStyle(.secondary)
                        }else{
                            Button(m.selected==m.ready ? "清空选择":"选择全部可用项"){m.selected=m.selected==m.ready ? []:m.ready}.buttonStyle(.plain).foregroundStyle(accent)
                        }
                        Divider().padding(.vertical,5)
                        HStack(spacing:14){
                            Button{m.undo()}label:{Image(systemName:"arrow.uturn.backward.circle").font(.title2)}.buttonStyle(.plain).disabled(m.history.isEmpty).help("撤销上次导入")
                            Button{if let f=m.current{m.load(f)}}label:{Image(systemName:"arrow.clockwise").font(.system(size:15))}.buttonStyle(.plain).help("重新检查")
                            if let chrome=m.chrome{Button("安装到 Chrome"){m.assistant=chrome}.buttonStyle(.plain).foregroundStyle(accent)}
                            Spacer()
                            Button{m.apply()}label:{
                                Text(m.ready.isEmpty ? "无需导入":"导入所选  ·  \(m.selected.count)").font(.system(size:14,weight:.semibold)).frame(minWidth:119,minHeight:36)
                                .foregroundStyle(m.selected.isEmpty ? Color.secondary:ink).background(m.selected.isEmpty ? .white.opacity(0.07):accent,in:RoundedRectangle(cornerRadius:10))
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
        appMenu.addItem(withTitle:"还原所有主题…",action:#selector(resetThemes),keyEquivalent:"").target=self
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
    @objc func resetThemes(){m.uninstall(themesOnly:true)}
    @objc func removeApp(){m.uninstall()}
    @objc func openFile(){m.choose()}
    func application(_ application:NSApplication,open urls:[URL]){if let first=urls.first{m.load(first)};window?.makeKeyAndOrderFront(nil)}
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if !m.busy.isEmpty { NSSound.beep();return false }
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        m.busy.isEmpty && m.editor==nil ? .terminateNow:.terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ n:Notification){m.clearCache()}
}
MainActor.assumeIsolated {
let app=NSApplication.shared
let delegate=AppDelegate()
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
}
