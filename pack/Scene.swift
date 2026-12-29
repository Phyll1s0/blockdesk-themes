import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Foundation

private let fs=FileManager.default
private let accent=Color(red:0.38,green:0.91,blue:0.78)
private let ink=Color(red:0.053,green:0.072,blue:0.103)
private let panel=Color(red:0.085,green:0.108,blue:0.14)
private let engine=Bundle.main.resourceURL!.appendingPathComponent("Engine/pack.py")
private let kindNames=["desktop":"桌面与 Dock","finder":"访达","terminal":"终端","chrome":"Chrome","lock":"动态锁屏"]
private let symbol=["desktop":"macwindow","finder":"folder","terminal":"terminal","chrome":"globe","lock":"lock.display"]
struct Item:Decodable,Identifiable {
    let key,name,status,detail:String
    let image,folder:String?
    let gallery:[String]?
    let size:Int
    var id:String{key}
    var label:String{if key=="chrome" && status=="same" {return folder==nil ? "素材匹配":"已导出"};return ["ready":"可导入","same":"已就位","blocked":"不可用","manual":"需设置"][status] ?? status}
    var pictures:[String]{gallery ?? (image.map{[$0]} ?? [])}
}
struct Plan:Decodable{
    let name,version,id,digest,author,license:String
    let rows:[Item]
}
struct Recent:Decodable,Identifiable{let id,name,state:String;let keys:[String]}
struct ResultInfo:Decodable{let message,error:String?;let folders:[String]?;let items:[Recent]?}
struct Failure:LocalizedError{let reason:String;init(_ s:String){reason=s};var errorDescription:String?{reason}}
private func run(_ args:[String]) throws -> Data{
    let task=Process(),out=Pipe()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
    task.arguments=["-I","-B",engine.path]+args
    task.standardOutput=out;task.standardError=FileHandle.nullDevice
    try task.run()
    let raw=out.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    if task.terminationStatus != 0 {
        if let error=(try? JSONDecoder().decode(ResultInfo.self,from:raw))?.error{throw Failure(error)}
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
    @Published var folder:String?
    var current:URL?
    var cache:URL?
    var item:Item?{plan?.rows.first{$0.id==active}}
    var total:Int{plan?.rows.reduce(0){$0+$1.size} ?? 0}
    var ready:Set<String>{Set(plan?.rows.filter{$0.status=="ready"}.map{$0.key} ?? [])}
    func choose(){
        guard busy.isEmpty else{return}
        let pane=NSOpenPanel()
        pane.title="选择景匣主题包"
        pane.allowedContentTypes=[UTType(filenameExtension:"scenepack") ?? .data]
        pane.canChooseDirectories=false;pane.allowsMultipleSelection=false
        if pane.runModal() == .OK,let u=pane.url{load(u)}
    }
    func load(_ u:URL,keep:Bool=false){
        guard busy.isEmpty else{return}
        guard u.pathExtension.lowercased()=="scenepack",u.isFileURL else{error="请选择本地 .scenepack 文件。";return}
        busy="正在核对素材和本机状态";error=""
        if !keep {note="";folder=nil}
        Task{
            do{
                let tmp=try fresh()
                let p=try await Task.detached{
                    do{return try JSONDecoder().decode(Plan.self,from:run(["plan",u.path,"--thumbs",tmp.path]))}
                    catch {try? fs.removeItem(at:tmp);throw error}
                }.value
                clearCache();cache=tmp;current=u;plan=p
                if !keep || item == nil {active=p.rows.first?.id ?? "desktop"}
                frame=0
                selected=ready.subtracting(["lock","chrome"])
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
        let elevated=keys.contains("lock")
        var text=keys.compactMap{kindNames[$0]}.joined(separator:"、")
        if elevated{text+="\n\n会备份并替换共享航拍「红杉国家公园日出」，影响本机使用它的账户。请只在系统终端的 Password 提示处授权。"}
        if keys.contains("chrome"){text+="\n\nChrome 会生成本地文件，需要你在浏览器中自行选择加载。"}
        guard confirm("导入「"+p.name+"」的 "+String(keys.count)+" 项？",text,"导入") else{return}
        execute(["apply",file.path,"--expect",p.digest,"--only"]+keys,admin:elevated)
    }
    func undo(){
        guard let latest=history.first else{return}
        let admin=latest.keys.contains("lock")
        let text=latest.keys.compactMap{kindNames[$0]}.joined(separator:"、")+(admin ? "\n恢复共享航拍时可能需要在系统终端授权。":"")
        guard confirm("撤销最近一次「"+latest.name+"」导入？",text,"撤销") else{return}
        execute(["undo",latest.id],admin:admin)
    }
    func execute(_ args:[String],admin:Bool){
        guard busy.isEmpty else{return}
        busy=admin ? "请在终端完成系统授权":"正在应用并核对";note="";folder=nil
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
                note=status.message ?? "已完成";folder=status.folders?.first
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
            HStack{Label("景匣",systemImage:"square.3.layers.3d").font(.system(size:16,weight:.semibold)).foregroundStyle(accent)
                Spacer()
                Text("SCENEPACK   /   "+plan.version).font(.system(size:10,weight:.medium,design:.monospaced)).tracking(1).foregroundStyle(.secondary)}
            Spacer(minLength:4)
            VStack(alignment:.leading,spacing:6){
                Text(plan.name).font(.system(size:31,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(([String(plan.rows.count)+" 个组件",weight(m.total)]+(plan.author.isEmpty ? []:[plan.author])+(plan.license=="local-only" ? ["仅供自用"]:[])).joined(separator:"   ·   ")).foregroundStyle(.secondary).lineLimit(1)
            }
            if let row=m.item{
                ZStack{
                    Color.black.opacity(0.45)
                    if row.pictures.indices.contains(m.frame),let im=NSImage(contentsOfFile:row.pictures[m.frame]){
                        Image(nsImage:im).resizable().aspectRatio(contentMode:.fit)
                    }else{Image(systemName:symbol[row.key] ?? "photo").font(.largeTitle).foregroundStyle(.secondary)}
                }.aspectRatio(16/9,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.1)))
                HStack{
                    Text(row.name).font(.system(size:16,weight:.semibold))
                    if row.pictures.count>1{
                        ForEach(0..<row.pictures.count,id:\.self){n in
                            Button{m.frame=n}label:{
                                Text(row.key=="desktop" ? (n==0 ? "白天":"夜晚") : "\(n+1)")
                                    .font(.caption.bold()).frame(width:row.key=="desktop" ? 44:22,height:22)
                                    .background(m.frame==n ? accent.opacity(0.25):.white.opacity(0.08),in:Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                    Spacer();Text(weight(row.size)).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(row.detail).font(.system(size:13)).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).frame(minHeight:55,alignment:.topLeading)
                if let f=row.folder{Button("查看浏览器文件"){NSWorkspace.shared.open(URL(fileURLWithPath:f))}.buttonStyle(.link)}
            }
            Spacer(minLength:0)
        }.padding(.horizontal,26).padding(.top,42).padding(.bottom,16).frame(width:418).background(LinearGradient(colors:[Color(red:0.09,green:0.16,blue:0.19),ink],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}
struct Content:View{
    @ObservedObject var m:Model
    @State private var over=false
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
                            Button("打开其他包…"){m.choose()}.buttonStyle(.plain).foregroundStyle(accent)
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
                            if let f=m.folder{Button("查看文件"){NSWorkspace.shared.open(URL(fileURLWithPath:f))}.buttonStyle(.link)}
                            Spacer()
                            Button{m.apply()}label:{
                                Text(m.ready.isEmpty ? "无需导入":"导入所选  ·  \(m.selected.count)").font(.system(size:14,weight:.semibold)).frame(minWidth:119,minHeight:36)
                                .foregroundStyle(m.selected.isEmpty ? Color.secondary:ink).background(m.selected.isEmpty ? .white.opacity(0.07):accent,in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain).disabled(m.selected.isEmpty)
                        }
                    }.padding(.horizontal,26).padding(.top,43).padding(.bottom,24).frame(width:386)
                }
            }else{
                VStack(spacing:19){
                    Image(systemName:"square.3.layers.3d").font(.system(size:64,weight:.light)).foregroundStyle(accent)
                    Text("景匣").font(.system(size:32,weight:.semibold))
                    Text("拖入 .scenepack 主题包，逐项预览和导入").foregroundStyle(.secondary)
                    Button("选择主题包…"){m.choose()}.controlSize(.large).buttonStyle(.borderedProminent).tint(accent).foregroundStyle(ink)
                    if !m.history.isEmpty{Button("撤销最近一次导入"){m.undo()}.buttonStyle(.link)}
                    if !m.note.isEmpty{Text(m.note).foregroundStyle(.secondary).frame(maxWidth:540)}
                }
            }
            if over{RoundedRectangle(cornerRadius:18).strokeBorder(accent,lineWidth:3).padding(8).allowsHitTesting(false)}
            if !m.busy.isEmpty{
                Color.black.opacity(0.55).contentShape(Rectangle()).onTapGesture{}
                HStack(spacing:14){ProgressView().controlSize(.small);Text(m.busy)}.padding(26).background(.ultraThickMaterial,in:RoundedRectangle(cornerRadius:18))
            }
        }.frame(width:804,height:524).environment(\.colorScheme,.dark).tint(accent)
        .onDrop(of:[UTType.fileURL],isTargeted:$over){ providers in
            guard let first=providers.first else{return false}
            first.loadItem(forTypeIdentifier:UTType.fileURL.identifier,options:nil){ item,_ in
                if let data=item as? Data,let url=URL(dataRepresentation:data,relativeTo:nil){DispatchQueue.main.async{m.load(url)}}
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
        appMenu.addItem(withTitle:"退出景匣",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=main
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:804,height:524),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="景匣";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isMovableByWindowBackground=true
        window.appearance=NSAppearance(named:.darkAqua);window.isReleasedWhenClosed=false;window.delegate=self
        let host=NSHostingView(rootView:Content(m:m))
        host.safeAreaRegions=[]
        host.sizingOptions=[]
        window.contentView=host
        window.setContentSize(NSSize(width:804,height:524))
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        m.refresh()
    }
    @objc func openFile(){m.choose()}
    func application(_ application:NSApplication,open urls:[URL]){if let first=urls.first{m.load(first)};window?.makeKeyAndOrderFront(nil)}
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if !m.busy.isEmpty { NSSound.beep();return false }
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        m.busy.isEmpty ? .terminateNow:.terminateCancel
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
