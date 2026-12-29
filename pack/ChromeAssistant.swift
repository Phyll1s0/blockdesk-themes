import AppKit
import SwiftUI
import ApplicationServices

private struct VerifiedExport: Decodable { let folder:String }

extension ChromeExport {
    func verified() async throws -> URL {
        let result=try await Task.detached{
            try JSONDecoder().decode(VerifiedExport.self,from:run(["chrome-verify",id]))
        }.value
        try Task.checkCancellation()
        let url=URL(fileURLWithPath:result.folder,isDirectory:true)
        guard url.lastPathComponent==id else{throw Failure("找不到这个主题的 Chrome 目录。")}
        return url
    }
}

struct ChromeAssistant:View {
    let theme:ChromeExport
    @Environment(\.dismiss) private var dismiss
    @ViewState private var source:URL?
    @ViewState private var status:[ChromePart:ChromeStatus]=[:]
    @ViewState private var job:Task<Void,Never>?
    @ViewState private var message="正在核验本地文件…"
    @ViewState private var warning=false
    @ViewState private var showPermission=false
    @ViewState private var requestedPermission=false
    @ViewState private var showInspect=false
    @ViewState private var trusted=ChromeControl.authorized()
    @AppStorage("autoHideChromeNewTabFooter") private var autoHide=true
    @ViewState private var footerTask:Task<Void,Never>?

    private func report(_ text:String, error:Bool=false) {
        message=text;warning=error
    }
    private func start(_ text:String, _ action:@escaping @MainActor (URL) async throws -> Void) {
        guard job==nil else{return}
        footerTask?.cancel()
        report(text)
        job=Task { @MainActor in
            defer{job=nil}
            do {
                let root:URL
                do{root=try await theme.verified()}catch{source=nil;throw error}
                source=root
                try await action(root)
            }catch is CancellationError{report("已停止，Chrome 中打开的窗口由你处理。")}
            catch{report(error.localizedDescription,error:true)}
        }
    }
    private func verify(){
        start("正在核验本地文件…"){_ in
            report("拖放无需系统授权。用「协助加载」可自动填写目录，最后由你点击「选择」。")
        }
    }
    private func copy(_ text:String){
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text,forType:.string)
    }
    private func load(_ part:ChromePart) {
        trusted=ChromeControl.authorized()
        guard trusted else{showPermission=true;return}
        start("正在打开 Chrome 扩展页并定位 "+part.rawValue+"…"){root in
            let chrome=try await ChromeControl.travel(.extensions)
            let fresh=try await theme.verified()
            guard fresh==root else{throw Failure("目录已变化，请重新打开助手。")}
            let install=chrome.observeInstall(.assisted(part),root:root,enabled:autoHide && part != .google)
            do {try await chrome.prepare(part.folder(in:root))}
            catch {
                // The user may finish selecting the folder even if the native
                // path field did not accept automation.
                if let install,!Task.isCancelled {follow(install)}
                throw error
            }
            try Task.checkCancellation()
            status[part] = .pending
            report("已发送目录。请核对所选文件夹为 "+part.rawValue+"，再点击「选择」。按 Chrome 提示决定是否保留。")
            if let install{follow(install)}
        }
    }
    private func follow(_ install:ChromeControl.Install) {
        footerTask?.cancel()
        footerTask=Task { @MainActor in
            do {
                guard let result=try await install.finish(),!Task.isCancelled else{return}
                status[.newtab] = .enabled
                report(result)
            }catch{
                if !Task.isCancelled{report("自动隐藏页脚未完成。"+error.localizedDescription,error:true)}
            }
        }
    }
    private func dragProvider(_ part:ChromePart,root:URL) -> NSItemProvider {
        footerTask?.cancel()
        if autoHide,part != .google,let install=ChromeControl.dragInstall(part,root:root){
            follow(install)
        }
        return NSItemProvider(object:part.folder(in:root) as NSURL)
    }
    private func inspect(){
        status=[:]
        start("正在核对当前 Chrome 窗口的扩展状态…"){root in
            let chrome=try await ChromeControl.travel(.status)
            status=try await chrome.inspect(root:root)
            report("状态来自刚打开的 Chrome 诊断页，仅反映该窗口当时的个人资料。更换窗口或配置后请重新检测。")
            if NSWorkspace.shared.frontmostApplication?.processIdentifier==chrome.pid{NSApp.activate()}
        }
    }
    private func hideFooter(){
        trusted=ChromeControl.authorized()
        guard trusted else{
            report("自动隐藏需要允许景匣控制 Chrome。"+ChromeFooter.manual)
            return
        }
        start("正在检查这套主题的新标签页和 Chrome 页脚…"){root in
            let result=try await ChromeControl.hideFooter(root:root)
            report(result)
        }
    }
    private func component(_ part:ChromePart, _ root:URL) -> some View {
        let folder=part.folder(in:root)
        let state=status[part] ?? .unknown
        return HStack(spacing:12){
            HStack(spacing:12){
                Image(systemName:part.icon).font(.system(size:18)).foregroundStyle(accent)
                    .frame(width:36,height:36).background(accent.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
                VStack(alignment:.leading,spacing:4){
                    HStack(spacing:8){
                        Text(part.title).font(.system(size:14,weight:.semibold))
                        Text(part.rawValue+"/").font(.system(size:11,design:.monospaced)).foregroundStyle(.secondary)
                    }
                    Text(part.summary).foregroundStyle(.secondary).font(.system(size:12))
                }
                Spacer(minLength:0)
            }.contentShape(Rectangle()).onDrag{dragProvider(part,root:root)}
             .help("将这个文件夹拖到已开启开发者模式的 Chrome 扩展页")
            Text(state.rawValue).font(.caption).foregroundStyle(state == .enabled ? accent:.secondary)
            Button("协助加载"){load(part)}.help("请求辅助功能权限后，自动打开目录选择框并定位")
                .accessibilityLabel("协助加载"+part.title)
            Menu{
                Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([folder])}
                Button("复制路径"){
                    copy(folder.path)
                    report("已复制 "+part.rawValue+" 目录。在 Chrome 的目录选择框按 ⇧⌘G，粘贴路径，按回车后点「选择」。")
                }
            }label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel(part.title+"的文件操作")
        }.padding(.horizontal,14).frame(height:66)
            .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:11))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                VStack(alignment:.leading,spacing:5){
                    Text("安装到 Chrome").font(.system(size:23,weight:.semibold))
                    Text(theme.name+(source==nil ? "":"   ·   3 个本地目录已核验")).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if job != nil {ProgressView().controlSize(.small)}
                Button(job == nil ? "完成":"停止"){
                    if let job { job.cancel() } else { dismiss() }
                }.keyboardShortcut(.cancelAction)
            }
            if let source {
                HStack(spacing:12) {
                    Button("打开扩展页"){
                        start("正在请求 Chrome 打开扩展页…"){root in
                            let process=try await ChromeControl.open(.extensions)
                            if autoHide,let install=try await ChromeControl.managerInstall(process,root:root){
                                follow(install)
                                report("请在此窗口完成加载，保留景匣安装窗口。新标签页生效后会自动检查页脚。")
                            }else{
                                report("请在目标窗口开启「开发者模式」。如果没有跳转，请复制地址并在 Chrome 地址栏中打开。")
                            }
                        }
                    }.buttonStyle(.plain).fontWeight(.semibold).padding(.horizontal,12)
                        .frame(height:28).foregroundStyle(ink).background(accent,in:RoundedRectangle(cornerRadius:7))
                    Button("复制地址"){
                        copy(ChromePage.extensions.rawValue)
                        report("已复制 chrome://extensions/，请粘贴到目标 Chrome 窗口的地址栏并按回车。")
                    }.help(ChromePage.extensions.rawValue)
                    Spacer()
                    Button("在访达中显示"){NSWorkspace.shared.open(source)}.buttonStyle(.link)
                }.disabled(job != nil)
                Text("在目标 Chrome 窗口开启「开发者模式」，再逐项拖入下方文件夹，或点「协助加载」。")
                    .font(.system(size:13))
                VStack(spacing:7){
                    ForEach(ChromePart.allCases){part in component(part,source)}
                }.disabled(job != nil)
                HStack(spacing:10){
                    Toggle("安装后自动隐藏页脚",isOn:$autoHide).toggleStyle(.checkbox)
                        .disabled(job != nil)
                        .onChange(of:autoHide){_,on in if !on{footerTask?.cancel()}}
                    Text(trusted ? "仅在这套主题的新标签页生效后执行":"需允许景匣控制 Chrome")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
            }else if job==nil{
                Button("重新核验"){verify()}
            }
            Text(message).foregroundStyle(warning ? Color.orange:Color.secondary)
                .fixedSize(horizontal:false,vertical:true).lineSpacing(2).frame(minHeight:34,alignment:.topLeading)
                .textSelection(.enabled)
            if source != nil {
                Divider()
                HStack(spacing:10){
                    Image(systemName:trusted ? "checkmark.circle":"hand.raised").foregroundStyle(accent)
                    Text(trusted ? "辅助功能已授权":"自动操作需要辅助功能权限").foregroundStyle(.secondary)
                    if !trusted{Button("如何授权"){showPermission=true}.buttonStyle(.link)}
                    Spacer()
                    Button("隐藏页脚"){hideFooter()}
                        .help("在当前 Chrome 个人资料关闭新标签页底部的扩展名称和自定义栏")
                    Button("检测启用状态…"){
                        trusted=ChromeControl.authorized()
                        if trusted{showInspect=true}else{showPermission=true}
                    }
                }.disabled(job != nil)
            }
        }.padding(24).frame(width:650)
        .background(LinearGradient(colors:[Color(red:0.085,green:0.14,blue:0.17),ink],startPoint:.topLeading,endPoint:.bottomTrailing))
        .environment(\.colorScheme,.dark).tint(accent)
        .onAppear{verify()}
        .onDisappear{job?.cancel();footerTask?.cancel()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in trusted=ChromeControl.authorized()}
        .alert("允许景匣操作 Chrome？",isPresented:$showPermission){
            Button(requestedPermission ? "打开辅助功能设置":"请求系统授权"){
                if requestedPermission {
                    NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }else{
                    requestedPermission=true
                    trusted=ChromeControl.authorized(prompt:true)
                    if !trusted{report("请在系统设置里允许景匣控制 Google Chrome，再返回重试。若没有弹窗，请再点「如何授权」。")}
                }
            }
            Button("暂不授权",role:.cancel){}
        }message:{
            Text("只在信任景匣时开启。macOS 27.3 可在系统设置中点「＋」选择景匣，建议只允许控制 Google Chrome。较早系统的辅助功能授权可控制整台 Mac。授权后返回重试，或不授权直接拖放。")
        }
        .alert("检测当前 Chrome 个人资料？",isPresented:$showInspect){
            Button("打开诊断页并检测"){inspect()}
            Button("取消",role:.cancel){}
        }message:{
            Text("景匣将通过辅助功能读取 Chrome 扩展诊断页。该页含其他扩展信息，仅在本机内存中匹配这三个目录，不保存或上传页面内容。")
        }
    }
}
