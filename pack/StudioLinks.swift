import AppKit
import SwiftUI

struct LocalConnection:Decodable{
    let active:Bool
    let codes:[String:String]?
    /// Called only by the local engine after it has released its import lock.
    /// Neither paths nor theme codes are accepted from process arguments.
    @MainActor static func afterCommit(_ action:String)async->[String:String]{
        let skip=["state":"skipped","message":""]
        let selected=action=="apply" || action=="repeat"
        guard selected || ["check","restore"].contains(action),
              selected ? CodexAppearance.following:CodexAppearance.hasBackup else{return skip}
        do{
            let colors=action=="restore" ? nil:try await read("codex").codes
            if selected && colors==nil{throw Failure("未找到所选的 Codex 配色。")}
            if colors != nil && !CodexAppearance.following{return skip}
            guard GateSession.current == .desktop else{throw Failure("请在解锁后打开「应用连接」同步 Codex。")}
            let reply=try await CodexAppearance.sync(colors,allowReuse:action=="repeat")
            if reply==CodexAppearance.unchanged{return ["state":"unchanged","message":reply]}
            return ["state":colors==nil ? "restored":"verified","message":reply]
        }catch{return ["state":"attention","message":error.localizedDescription]}
    }
    static func read(_ key:String)async throws->Self{
        try await Task.detached{try JSONDecoder().decode(Self.self,from:run(["connection",key]))}.value
    }
}
struct GoogleConnection:Decodable{
    let prepared,active,updated,updateAvailable:Bool
    let folder,version:String
    let newtab:Bool
    static let key="GoogleVerifiedVersionV2"
    var verified:Bool{prepared && !updateAvailable && UserDefaults.standard.string(forKey:Self.key)==version}
    static func read(prepare:Bool=false,newtab:Bool?=nil)async throws->Self{
        let mode=newtab.map{[$0 ? "--newtab":"--search-only"]} ?? []
        let state=try await Task.detached{try JSONDecoder().decode(Self.self,from:run(prepare ? ["google","--prepare"]+mode:["google"]))}.value
        let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Blockdesk Workshop/AppColors/Google",isDirectory:true)
        // Foundation and Python may present the same home as /var and /private/var.
        let prefix=FileManager.default.homeDirectoryForCurrentUser
        let suffix=String(root.path.dropFirst(prefix.path.count))
        let parent=String(state.folder.dropLast(suffix.count))
        var a=stat(),b=stat()
        guard state.folder.hasSuffix(suffix),parent.hasPrefix("/"),
              stat(parent,&a)==0,stat(prefix.path,&b)==0,a.st_dev==b.st_dev,a.st_ino==b.st_ino,
              root.resolvingSymlinksInPath().path==root.path else{throw Failure("Google 扩展文件夹需要检查。")}
        if state.updated || !state.prepared || state.updateAvailable{UserDefaults.standard.removeObject(forKey:key)}
        return state
    }
}

extension Model{
    /// An omitted target never triggers an external action. A previous opt-in only
    /// applies on explicit target selection or on restoring that exact component.
    func connect(_ status:ResultInfo,action:String,applying:Bool,stopping:Bool,options:PackChoices?=nil)async->String?{
        let apps=status.targets ?? []
        var alerts=[String]()
        if applying && apps.contains("google"){
            do{
                let google=try await GoogleConnection.read(prepare:true,newtab:options?.newTab==true ? true:nil)
                if google.updated { alerts.append("Google 配色同步扩展已更新，请在 Chrome 里重新加载一次，再打开新标签页。"); links=true }
                else if !google.verified{links=true}
                else if status.googleWarning==nil{
                    note=note.replacingOccurrences(of:"Google 搜索首次使用需在 Chrome 加载同步扩展。",with:"")
                    note+=google.newtab ? " Google 与新标签页的本地配置已更新。":" Google 的本地配色已更新。"
                }
            }catch{alerts.append(error.localizedDescription)}
        }
        let selected=applying && apps.contains("codex")
        let restore=CodexAppearance.hasBackup && (stopping || action=="undo" && status.restoredTargets?.contains("codex")==true
                    || applying && status.cleared?.contains("应用配色")==true && !selected)
        let connectNow=options?.codex==true && selected && !CodexAppearance.following
        if selected && !CodexAppearance.following && !connectNow{
            if status.workspace != true && status.asPack != true{links=true}
        }
        else if selected || restore {
            do{
                if connectNow && !CodexAppearance.trusted(true){throw Failure("请在系统提示中允许控制 Codex，然后在应用连接中同步。")}
                let pair=try await LocalConnection.read("codex")
                guard !selected || pair.codes != nil else{throw Failure("未找到所选的 Codex 配色。")}
                busy=restore ? "正在核对 Codex 原配色":"正在同步 Codex 外观"
                let answer=try await CodexAppearance.sync(pair.codes,allowReuse:selected && status.changed?.isEmpty==true)
                if connectNow{UserDefaults.standard.set(true,forKey:CodexAppearance.enabled)}
                note=note.replacingOccurrences(of:"已生成 Codex 日夜配色，需在景匣连接或手动导入。",with:"")+answer
            }catch{alerts.append(error.localizedDescription);links=true}
        }
        return alerts.isEmpty ? nil:alerts.joined(separator:"\n")
    }
}

struct AppLinks:View{
    @Environment(\.dismiss) private var dismiss
    @ViewState private var codex:LocalConnection?
    @ViewState private var google:GoogleConnection?
    @AppStorage("autoHideChromeNewTabFooter") private var autoHide=true
    @ViewState private var footerTask:Task<Void,Never>?
    @ViewState private var following=CodexAppearance.following
    @ViewState private var old=[String:ThemeRestore]()
    @ViewState private var work=false
    @ViewState private var note=""
    @ViewState private var warning=false
    @ViewState private var alert=false
    private func tell(_ s:String,_ bad:Bool=false){note=s;warning=bad}
    private func refresh()async{
        var errors=[String]()
        do{codex=try await LocalConnection.read("codex");old=try AppearanceTransaction.saved()}catch{errors.append(error.localizedDescription)}
        do{
            google=try await GoogleConnection.read()
        }catch{errors.append(error.localizedDescription)}
        if !errors.isEmpty{tell(errors.joined(separator:" "),true)}
    }
    private func attempt(_ job:@escaping @MainActor ()async throws->Void){
        guard !work else{return}
        work=true;tell("")
        Task{@MainActor in
            defer{work=false}
            do{try await job()}catch{tell(error.localizedDescription,true)}
            await refresh()
        }
    }
    private func sync(_ restore:Bool){
        attempt{
            guard CodexAppearance.trusted(true) else{
                throw Failure("请在 Mac 的系统提示中允许景匣控制 Codex，完成后再点一次。也可以在下方复制配色。")
            }
            let candidate=try await LocalConnection.read("codex")
            guard restore || candidate.active && candidate.codes != nil else{throw Failure("请先应用一套包含 Codex 配色的主题。")}
            let checked=try await CodexAppearance.sync(restore ? nil:candidate.codes)
            following = !restore
            UserDefaults.standard.set(following,forKey:CodexAppearance.enabled)
            tell(checked)
        }
    }
    private func copy(_ phase:String,_ original:Bool){
        guard let raw=original ? old[phase]?.original:codex?.codes?[phase],
              (try? ThemeCode(raw,phase:phase)) != nil else{tell("此项没有可复制的配色。",true);return}
        let board=NSPasteboard.general
        board.clearContents()
        if board.setString(raw,forType:.string){
            tell("已复制"+(phase=="dark" ? "深色":"浅色")+"配色。请在 Codex 设置的「外观」中点对应的「导入」。")
        }
    }
    private func followTab(_ install:ChromeControl.Install) {
        footerTask=Task { @MainActor in
            do {
                if let answer=try await install.finish(),!Task.isCancelled{tell(answer)}
            }catch{
                if !Task.isCancelled{tell("页脚没有自动隐藏。"+error.localizedDescription,true)}
            }
        }
    }
    private func chrome(_ action:String){
        footerTask?.cancel()
        attempt{
            if action=="tab"{
                let enabled=google?.newtab != true
                _=try await GoogleConnection.read(prepare:true,newtab:enabled)
                tell(enabled ? "已生成本地新标签页。首次请加载，已加载的扩展请重新加载并确认更改。":"已移除新标签页入口。在 Chrome 中重新加载一次即可。")
                return
            }
            if action != "reveal" && action != "open" && !ChromeControl.authorized(prompt:true){
                throw Failure("请在系统提示中允许景匣控制 Chrome，或用「打开目录」手动加载。")
            }
            let ready=try await GoogleConnection.read(prepare:true)
            let root=URL(fileURLWithPath:ready.folder,isDirectory:true)
            guard ready.prepared else{throw Failure("扩展文件尚未就绪。")}
            if action=="reveal"{
                NSWorkspace.shared.activateFileViewerSelecting([root])
                tell("将选中的 Google 文件夹拖进 Chrome 扩展程序页面。")
            }else if action=="open"{
                _=try await ChromeControl.open(.extensions)
                tell("在你要用的 Chrome 个人资料内，启用开发者模式并加载目录。")
            }else if action=="check"{
                let controller=try await ChromeControl.travel(.status)
                UserDefaults.standard.removeObject(forKey:GoogleConnection.key)
                let result=try await controller.inspectGoogle(root,version:ready.version)
                if result == .enabled{UserDefaults.standard.set(ready.version,forKey:GoogleConnection.key)}
                tell(result == .pending ? "当前加载的版本与本机不一致，请在 Chrome 重新加载扩展。":"当前 Chrome 个人资料中的同步扩展"+result.rawValue+"。",result != .enabled)
            }else{
                let controller=try await ChromeControl.travel(.extensions)
                let follow=autoHide && ready.newtab ? controller.observeSyncedTab(root):nil
                try await controller.prepare(root)
                tell("请在 Chrome 确认所选目录，按提示决定是否保留更改。")
                if let follow{followTab(follow)}
            }
        }
    }
    private var codexBlock:some View{
        VStack(alignment:.leading,spacing:13){
            HStack{
                Label("Codex",systemImage:"chevron.left.forwardslash.chevron.right").font(.title3.bold())
                Spacer()
                Text(following ? "已开启跟随":codex?.active==true ? "配色已生成":"未选择").foregroundStyle(.secondary)
            }
            Text("首次连接会打开外观设置，通过剪贴板备份并导入两套配色。仅操作配色按钮，保留字体。接下来切换主题时，选中 Codex 才会同步。")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack{
                Button(following ? "重新核对并同步":"连接并随主题切换"){sync(false)}
                    .buttonStyle(.borderedProminent).disabled(codex?.active != true)
                if !old.isEmpty{Button("恢复原配色"){sync(true)}}
                if following{
                    Button("暂停跟随"){following=false;UserDefaults.standard.removeObject(forKey:CodexAppearance.enabled);tell("已暂停自动同步，原配色备份保留。")}
                }
            }
            HStack{
                Button("打开设置"){attempt{_=try await CodexAppearance.settings()}}
                Button("复制浅色"){copy("light",false)}.disabled(codex?.codes==nil)
                Button("复制深色"){copy("dark",false)}.disabled(codex?.codes==nil)
                if !old.isEmpty{
                    Menu("备份"){
                        Button("复制原来浅色"){copy("light",true)}.disabled(old["light"]==nil)
                        Button("复制原来深色"){copy("dark",true)}.disabled(old["dark"]==nil)
                        Divider()
                        Button("保留手动外观，不再跟随…"){alert=true}
                    }.fixedSize()
                }
            }.buttonStyle(.link)
        }.padding(17).background(.white.opacity(0.045),in:RoundedRectangle(cornerRadius:13))
    }
    private var googleBlock:some View{
        VStack(alignment:.leading,spacing:13){
            HStack{
                Label("Google 搜索",systemImage:"magnifyingglass").font(.title3.bold())
                Spacer()
                Text(google?.verified==true ? "上次检查已启用":google?.active==true ? "尚未核实":"未选择配色").foregroundStyle(.secondary)
            }
            Text("首次在 Chrome 开发者模式加载一次。首页和搜索栏会自动换色。新标签页优先用包里的 Chrome 专图，没有时跟随桌面，提交搜索时才将关键词发给 Google。")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack{
                Button("协助加载"){chrome("prepare")}.buttonStyle(.borderedProminent)
                Button("打开扩展页"){chrome("open")}
                Button("打开目录"){chrome("reveal")}
                Button("检查启用状态"){chrome("check")}
            }.disabled(google?.active != true && google?.prepared != true)
            HStack{
                Toggle("新标签页跟随主题",isOn:Binding(get:{google?.newtab==true},set:{_ in chrome("tab")}))
                    .disabled(google==nil)
                Spacer()
                Text("更改后需在 Chrome 重新加载").font(.caption).foregroundStyle(.secondary)
            }
            if google?.newtab==true{
                Toggle("协助加载后自动隐藏新标签页底栏",isOn:$autoHide).toggleStyle(.checkbox)
                    .onChange(of:autoHide){_,on in if !on{footerTask?.cancel()}}
            }
        }.padding(17).background(.white.opacity(0.045),in:RoundedRectangle(cornerRadius:13))
    }
    var body:some View{
        VStack(alignment:.leading,spacing:15){
            HStack{
                Text("应用连接").font(.title2.bold())
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.defaultAction)
            }
            Text("先在主题的「应用配色」选择应用并应用。自动协助才会请求控制权限。").foregroundStyle(.secondary)
            codexBlock
            googleBlock
            HStack{
                if work{ProgressView().controlSize(.small)}
                Text(work ? "核对中，请保持目标窗口在前台…":note).foregroundStyle(warning ? Color.orange:accent).lineLimit(3)
            }.frame(minHeight:39,alignment:.topLeading)
        }.padding(24).frame(width:606).background(ink).tint(accent).environment(\.colorScheme,.dark)
            .disabled(work).interactiveDismissDisabled(work)
            .task{await refresh()}
            .onDisappear{footerTask?.cancel()}
            .alert("停止跟随并删除这份配色备份？",isPresented:$alert){
                Button("取消",role:.cancel){}
                Button("保留手动外观",role:.destructive){
                    for key in [CodexAppearance.enabled,AppearanceTransaction.key]{UserDefaults.standard.removeObject(forKey:key)}
                    AppearanceTransaction.rememberCheck(nil)
                    following=false;old=[:];tell("已停止跟随，保留当前外观。")
                }
            }message:{Text("适用于你已在 Codex 自己换过配色的情况。删除后不能再通过景匣恢复之前的配色。")}
    }
}
