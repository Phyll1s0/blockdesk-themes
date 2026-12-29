import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement

// A theme cannot request or encode this change. Only a direct click in the
// global settings sheet can open the macOS control. No defaults writes,
// account images, authentication fields, coordinates or synthesized typing.
enum LockIdentity {
    static let bundleID="com.apple.systempreferences"
    static let target=URL(fileURLWithPath:"/System/Applications/System Settings.app")
    static let settings=URL(string:"x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension")!
    static let supported=ProcessInfo.processInfo.operatingSystemVersion.majorVersion==27
    // macOS 27's system switch is global. This key is only a readback hint
    // and may be absent. Never infer success from a missing value.
    static func recordedVisibility()->Bool?{
        guard supported else{return nil}
        let domain="com.apple.loginwindow" as CFString
        _=CFPreferencesSynchronize(domain,kCFPreferencesAnyUser,kCFPreferencesCurrentHost)
        guard let raw=CFPreferencesCopyValue("HideUserAvatarAndName" as CFString,domain,kCFPreferencesAnyUser,kCFPreferencesCurrentHost),
              CFGetTypeID(raw)==CFBooleanGetTypeID(), let hidden=raw as? Bool else{return nil}
        return !hidden
    }
    static let windowNames:Set<String>=["Lock Screen","锁屏","鎖定畫面"]
    static let names:Set<String>=["Show user name and photo","显示用户名和照片","顯示使用者名稱和照片"]
    enum Request{case inspect,hide,show}
    enum Decision:Equatable{case stop,press,verified(Bool)}
    struct Candidate {
        let role,title:String
        let enabled:Bool
        let value:Int?
    }
    static func decision(_ request:Request,window:String,sheet:Bool,items:[Candidate])->Decision{
        guard !sheet,windowNames.contains(window),items.count==1,
              let one=items.first,["AXSwitch","AXCheckBox"].contains(one.role),names.contains(one.title),
              one.enabled,let raw=one.value,[0,1].contains(raw) else{return .stop}
        let shown=raw==1
        if request == .inspect || shown==(request == .show){return .verified(shown)}
        return .press
    }
    static func authorized(prompt:Bool=false)->Bool{
        var options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt as Any]
        #if compiler(>=6.4)
        if #available(macOS 27.3, *){
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String]=bundleID
        }
        #endif
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    static func open()throws{
        guard NSWorkspace.shared.open(settings) else{throw Failure("请打开「系统设置 → 锁屏」。")}
    }
    private static func read(_ e:AXUIElement,_ key:String)->CFTypeRef?{
        var value:CFTypeRef?
        return AXUIElementCopyAttributeValue(e,key as CFString,&value) == .success ? value:nil
    }
    private static func label(_ e:AXUIElement,_ key:String)->String{
        (read(e,key) as? String)?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
    }
    private static func belongs(_ e:AXUIElement,_ pid:pid_t)->Bool{
        var owner:pid_t=0
        return AXUIElementGetPid(e,&owner) == .success && owner==pid
    }
    private static func children(_ e:AXUIElement)->[AXUIElement]{
        read(e,"AXChildren") as? [AXUIElement] ?? []
    }
    enum Check:Equatable{case missing,pending,verified(Bool),requested}
    private static func inspect(_ intent:Request,process:NSRunningApplication)throws->Check{
        guard !Task.isCancelled,process.bundleIdentifier==bundleID,process.isActive,!process.isTerminated,
              process.bundleURL?.resolvingSymlinksInPath()==target.resolvingSymlinksInPath() else{return .missing}
        let pid=process.processIdentifier,app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.35)
        guard let raw=read(app,"AXFocusedWindow"),CFGetTypeID(raw)==AXUIElementGetTypeID() else{return .missing}
        let window=raw as! AXUIElement
        guard belongs(window,pid) else{return .missing}
        if label(window,"AXRole")=="AXSheet" || children(window).contains(where:{label($0,"AXRole")=="AXSheet"}) {return .pending}
        let title=label(window,"AXTitle")
        guard windowNames.contains(title) else{return .missing}
        var queue=Array(children(window).prefix(100)),index=0
        var candidates=[AXUIElement](),fields=[Candidate]()
        while index<queue.count && !Task.isCancelled{
            let e=queue[index];index+=1
            let role=label(e,"AXRole")
            if role=="AXSheet"{return .pending}
            if role=="AXSwitch" || role=="AXCheckBox" {
                let exact=[label(e,"AXTitle"),label(e,"AXDescription")].first(where:names.contains)
                if let exact,belongs(e,pid){
                    fields.append(Candidate(role:role,title:exact,enabled:(read(e,"AXEnabled") as? NSNumber)?.boolValue == true,
                                             value:(read(e,"AXValue") as? NSNumber)?.intValue))
                    candidates.append(e)
                }
            }else if queue.count<100 && ["AXGroup","AXSplitGroup","AXScrollArea","AXUnknown"].contains(role){
                queue.append(contentsOf:children(e).prefix(100-queue.count))
            }
        }
        switch decision(intent,window:title,sheet:false,items:fields){
        case .stop:return .missing
        case .verified(let v):return .verified(v)
        case .press:
            // Re-read the exact switch just before one press. If a user has
            // moved on, abort rather than retrying a toggle blindly.
            guard !Task.isCancelled,process.isActive,let item=candidates.first,belongs(item,pid),
                  label(window,"AXTitle")==title,let active=read(app,"AXFocusedWindow"),CFEqual(active,window),
                  [label(item,"AXTitle"),label(item,"AXDescription")].contains(where:names.contains),
                  (read(item,"AXValue") as? NSNumber)?.intValue==fields[0].value,
                  AXUIElementPerformAction(item,kAXPressAction as CFString) == .success else{
                throw Failure("窗口内容有变化，请在系统设置中核对。")
            }
            return .requested
        }
    }
    static func perform(_ intent:Request) async throws->Check{
        guard supported,authorized() else{try open();return .missing}
        try open()
        var asked=false
        for attempt in 0..<22{
            try await Task.sleep(nanoseconds:180_000_000)
            guard let proc=NSRunningApplication.runningApplications(withBundleIdentifier:bundleID)
                .first(where:{$0.isActive}) else{if asked{return .pending};continue}
            let check=try inspect(asked ? .inspect:intent,process:proc)
            switch check{
            case .pending:return .pending
            case .missing:if asked{return .pending}
            case .verified(let value):
                if !asked || (value==(intent == .show) && attempt>1){return check}
            case .requested:asked=true
            }
        }
        return asked ? .pending:.missing
    }
}

struct AutomationPanel:View {
    @Environment(\.dismiss) private var dismiss
    @ViewState private var job:Task<Void,Never>?
    @ViewState private var status="可先查看系统开关，或按需隐藏和恢复。"
    @ViewState private var active:Bool?
    @ViewState private var motion="正在检查"
    @ViewState private var login:DesktopLogin?
    @ViewState private var loginBusy=false
    @ViewState private var loginError:String?
    @ViewState private var trusted=false
    @ViewState private var confirm:Bool?
    private var instructions:String{
        LockIdentity.supported ? "macOS 会一起隐藏姓名和头像。密码、Touch ID 和用户列表保持原样，FileVault 开机画面另由系统管理。":"当前版本没有经过验证的独立开关。请在系统设置中查看可用选项。"
    }
    private func visibility(){
        trusted=LockIdentity.authorized()
        guard job==nil else{return}
        active=LockIdentity.recordedVisibility()
        if let active{status=active ? "系统设置显示，锁屏会显示姓名和头像。":"已隐藏。锁屏上的姓名和头像已关闭。"}
        else{status="暂时读不到当前选项。可打开锁屏设置核对。"}
    }
    private func verify(){
        visibility()
        updateLogin()
        Task{@MainActor in
            if let state=try? await Task.detached(operation:{try DesktopStatus.command()}).value{motion=state.state}
        }
    }
    private func updateLogin(_ target:Bool?=nil){
        guard !loginBusy else{return}
        loginBusy=true
        loginError=nil
        Task{@MainActor in
            defer{loginBusy=false}
            do{
                login=try await Task.detached{try StudioBridge.login(target)}.value
            }catch{
                login=nil
                loginError=error.localizedDescription
            }
        }
    }
    private var loginRow:some View{
        HStack(spacing:14){
            Image(systemName:"power").font(.system(size:16,weight:.medium)).foregroundStyle(accent).frame(width:25)
            VStack(alignment:.leading,spacing:4){
                Text("登录后自动启动").font(.system(size:13,weight:.semibold))
                if let loginError{
                    Text(loginError).foregroundStyle(.orange).lineLimit(2).help(loginError)
                }else if login == .requiresApproval{
                    Text("等待 macOS 确认。请在登录项中允许景匣桌面。").foregroundStyle(.orange)
                }else{
                    Text("登录 Mac 后启动上次使用的桌面和 Dock，不打开管理窗口。")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }.font(.system(size:12))
            Spacer(minLength:4)
            if loginBusy{
                ProgressView().controlSize(.small).accessibilityLabel("正在核对登录项")
            }else if login == .requiresApproval{
                Button("取消申请"){updateLogin(false)}.buttonStyle(.link)
                Button("去确认"){SMAppService.openSystemSettingsLoginItems()}
            }else if let login{
                Toggle("登录后自动启动",isOn:Binding(get:{login == .enabled},set:{updateLogin($0)}))
                    .labelsHidden().toggleStyle(.switch)
                    .accessibilityLabel("登录后自动启动")
                    .help("只影响下次登录，当前桌面保持运行状态")
            }else if loginError != nil{
                Button("重试"){updateLogin()}
                Button("登录项设置"){SMAppService.openSystemSettingsLoginItems()}
            }
        }
    }
    private func perform(_ action:LockIdentity.Request){
        guard job==nil else{return}
        if action == .inspect,LockIdentity.recordedVisibility() != nil {visibility();return}
        status="正在打开系统的锁屏设置…";active=nil
        job=Task{@MainActor in
            defer{job=nil}
            do{
                let result=try await LockIdentity.perform(action)
                guard !Task.isCancelled else{return}
                switch result{
                case .missing:
                    status=action == .inspect ? "请在「系统设置 → 锁屏」查看「显示用户名和照片」。":
                        "请在锁屏设置中手动切换「显示用户名和照片」。英文为 Show user name and photo。"
                case .verified(let shown):
                    active=shown;status=shown ? "已核对，姓名和头像显示中。":"已核对，姓名和头像已隐藏。"
                case .pending,.requested:
                    status="请在系统弹窗中完成验证。返回后点「核对状态」。"
                }
            }catch{if !Task.isCancelled{status=error.localizedDescription}}
        }
    }
    private func action(_ show:Bool){
        confirm=show
    }
    private func row(_ icon:String,_ title:String,_ detail:String,_ badge:String)->some View{
        HStack(spacing:14){
            Image(systemName:icon).font(.system(size:16,weight:.medium)).foregroundStyle(accent).frame(width:25)
            VStack(alignment:.leading,spacing:4){
                Text(title).font(.system(size:13,weight:.semibold))
                Text(detail).font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Spacer()
            Text(badge).font(.caption).foregroundStyle(.secondary)
        }
    }
    var body:some View{
        VStack(alignment:.leading,spacing:19){
            HStack{
                Text("自动化与锁屏").font(.system(size:21,weight:.semibold))
                Spacer();Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            VStack(alignment:.leading,spacing:13){
                HStack{
                    Label("锁屏姓名和头像",systemImage:"person.crop.circle").font(.headline)
                    Spacer()
                    Text("系统设置").font(.caption).foregroundStyle(accent).padding(.horizontal,9).padding(.vertical,4).background(accent.opacity(0.1),in:Capsule())
                }
                Text(instructions).fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                if LockIdentity.supported{
                    HStack(spacing:10){
                        Button("隐藏姓名和头像"){action(false)}.disabled(active==false)
                        Button("恢复显示"){action(true)}.disabled(active==true)
                        Spacer()
                        Button("核对状态"){perform(.inspect)}
                    }.disabled(job != nil)
                    Text(status).font(.callout).foregroundStyle(active==nil ? Color.secondary:accent)
                        .fixedSize(horizontal:false,vertical:true)
                }
                HStack{
                    Button("打开锁屏设置"){try? LockIdentity.open()}.buttonStyle(.link)
                    Spacer()
                    if LockIdentity.supported && !trusted{
                        Button("可选 · 允许景匣协助操作"){
                            trusted=LockIdentity.authorized(prompt:true)
                            status="只需控制「系统设置」。如不想授权，直接在系统里操作即可。"
                        }.buttonStyle(.link)
                    }
                }
            }.padding(18).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:16))
            VStack(spacing:15){
                row("sparkles","桌面与 Dock","导入桌面后自动启动。切换主题时自动读取它自己的编辑记录。",motion)
                Divider()
                loginRow.disabled(job != nil)
                Divider()
                row("globe","Chrome 外观","安装助手单独使用浏览器控制权限。开发者模式和扩展权限需自己确认。","需确认")
                Divider()
                row("play.rectangle","动态屏保","景匣安装视频后，请在系统设置中选用。","需选择")
            }.padding(.horizontal,8)
        }.padding(24).frame(width:590).background(ink).preferredColorScheme(.dark).tint(accent)
        .onAppear{verify()}.onDisappear{job?.cancel()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            verify()
        }
        .alert(confirm==true ? "在锁屏上恢复显示姓名和头像？":"隐藏锁屏上的姓名和头像？",
               isPresented:Binding(get:{confirm != nil},set:{if !$0{confirm=nil}}),presenting:confirm){show in
            Button("取消",role:.cancel){}
            Button(show ? "恢复显示":"隐藏"){perform(show ? .show:.hide)}
        }message:{_ in
            Text("此开关会影响这台 Mac 上的所有用户。景匣会打开「系统设置 → 锁屏」。已授权时会尝试切换「显示用户名和照片」，否则请手动点开关。只在系统弹窗中使用指纹或密码。")
        }
    }
}
