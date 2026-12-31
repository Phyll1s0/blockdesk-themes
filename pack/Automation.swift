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
    let themeVideo:LockVideoSource?
    @StateObject private var library=LockLibrary()
    @ViewState private var openGallery=false
    @AppStorage(GateSettings.key) private var gateEnabled=false
    @AppStorage(InventoryArrival.key) private var inventoryMode=InventoryArrival.off.rawValue
    @ViewState private var gateError:String?
    @ViewState private var previewing=false
    @ViewState private var gateEditor:LockGallery.Clip?
    @ViewState private var gateMovie:URL?
    @ViewState private var packEntry:EntryChoice?
    @ViewState private var requestedAccess=false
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
        if let active{status=active ? "锁屏会显示姓名和头像。":"已隐藏姓名和头像。"}
        else{status="暂时读不到当前选项。可打开锁屏设置核对。"}
    }
    private func verify(){
        visibility()
        library.refresh()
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

    private func readGate(){
        gateError=nil
        gateMovie=nil;packEntry=nil
        do{
            if let choice=try EntryChoice.read(){
                packEntry=choice;gateMovie=try choice.file(verify:false);return
            }
        }catch{gateError=error.localizedDescription;return}
        guard let clip=library.snapshot?.current else{return}
        do{gateMovie=try GateClipStore.shared.find(clip.id,verify:false)}
        catch{gateError=error.localizedDescription}
    }
    private var gateHint:String{
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion{
            return "系统已开启「减弱动态效果」，开门动画暂时停用。"
        }
        if gateEnabled{
            switch motion{
            case "未运行":return "请回首页点「启动桌面」，下次解锁就能看到动画。"
            case DesktopMotion.disabled.rawValue:return "请在首页打开「动态效果」。"
            case DesktopMotion.paused.rawValue:return "请在桌面菜单里恢复景匣桌面。"
            case DesktopMotion.power.rawValue,DesktopMotion.heat.rawValue:return motion+"，开门动画暂时停用。"
            default:break
            }
        }
        if let choice=packEntry{
            if choice.atLogin{return login == .enabled ? "使用已导入的主题片段，登录和解锁后各播一次。":"主题片段在解锁后播放。开启登录自启动也能在登录后看到。"}
            return "使用已导入的主题片段，解锁后播放一次。"
        }
        if gateMovie != nil{return "解锁后播放这张锁屏的自选片段，随后回到桌面。"}
        return "使用内置开门动画，时长约 1.5 秒。"
    }
    private var gateRow:some View{
        HStack(spacing:14){
            Image(systemName:"door.left.hand.open").font(.system(size:16,weight:.medium))
                .foregroundStyle(accent).frame(width:25)
            VStack(alignment:.leading,spacing:4){
                Text("解锁开门").font(.system(size:13,weight:.semibold))
                if let gateError{
                    Text(gateError).foregroundStyle(.orange)
                }else{
                    Text(gateHint)
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }.font(.system(size:12))
            Spacer(minLength:4)
            if packEntry==nil,let clip=library.snapshot?.current {
                Button(gateMovie==nil ? "选视频":"编辑视频"){gateEditor=clip}
                    .accessibilityLabel(gateMovie==nil ? "选择解锁视频":"编辑解锁视频")
                    .help("为「"+clip.name+"」单独设置解锁时播放的片段")
                    .disabled(previewing || library.busy || library.reading)
            }
            Button("预览"){
                gateError=nil
                let screens=(NSApp.keyWindow?.screen ?? NSScreen.main).map{[$0]} ?? []
                let expected=gateMovie != nil
                previewing=true
                guard GatePlayback.shared.play(on:screens,finished:{success in
                    previewing=false
                    if !success || (expected && GatePlayback.shared.usedVideo != true){
                        gateError=expected ? "未能播放片段，请检查或更换视频。":"显示器没有显示动画，请重新预览。"
                    }
                }) else{
                    previewing=false
                    gateError="暂时无法预览，请检查显示器和「减弱动态效果」。"
                    return
                }
            }.accessibilityLabel("预览解锁开门").disabled(previewing)
            Toggle("解锁开门",isOn:$gateEnabled).toggleStyle(.switch).labelsHidden()
                .accessibilityLabel("解锁开门")
                .help("系统验证通过后播放。不会读取屏幕、密码或指纹。")
        }
    }
    private var galleryRow:some View{
        let info=library.snapshot
        let item=info?.current
        return HStack(spacing:16){
            ZStack{
                if let art=item?.image{
                    Image(nsImage:art).resizable().scaledToFill()
                }else{
                    LinearGradient(colors:[.blue.opacity(0.28),accent.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing)
                    Image(systemName:"lock.display").font(.title2).foregroundStyle(accent)
                }
            }.frame(width:105,height:64).clipped().clipShape(RoundedRectangle(cornerRadius:10))
            VStack(alignment:.leading,spacing:5){
                HStack(spacing:7){
                    Text("锁屏动画").font(.headline)
                    if library.reading || library.busy{ProgressView().controlSize(.mini)}
                    else if library.error==nil && info?.loaded==true{
                        Text("已加载").font(.caption).foregroundStyle(accent)
                    }
                }
                if let error=library.error{
                    Text(error).foregroundStyle(.orange).lineLimit(2).help(error)
                }else if let item{
                    Text(item.name+(info?.loaded==true ? "   ·   用原来的锁屏键查看":"   ·   等待系统加载")).lineLimit(1)
                    Text("空闲屏保  "+(info?.idle ?? "保留系统设置")).lineLimit(1).foregroundStyle(.secondary)
                }else{
                    Text("锁屏时播放，空闲计时保持原样。").foregroundStyle(.secondary)
                    Text("同步更换系统墙纸，无需管理员密码。").foregroundStyle(.secondary)
                }
            }.font(.system(size:12)).frame(maxWidth:.infinity,alignment:.leading)
            if let themeVideo,item==nil && library.error==nil && !library.reading {
                Button("用主题视频"){library.use(themeVideo)}.disabled(library.busy)
            }
            Button(library.error==nil ? (item==nil ? "选择…":"更换…"):"查看"){
                openGallery=true
            }.disabled(library.busy).accessibilityLabel("管理锁屏动画")
        }.padding(14).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:16))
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
        VStack(alignment:.leading,spacing:15){
            HStack{
                Text("自动化与锁屏").font(.system(size:21,weight:.semibold))
                Spacer();Button("完成"){dismiss()}.keyboardShortcut(.cancelAction).disabled(library.busy)
            }
            if LockGallery.supported{galleryRow}
            VStack(spacing:13){
                if LockGallery.supported || packEntry != nil{
                    gateRow.disabled(job != nil)
                    Divider()
                }
                loginRow.disabled(job != nil)
                Divider()
                HStack(spacing:12){
                    Image(systemName:"square.grid.2x2.fill").foregroundStyle(accent).frame(width:25)
                    VStack(alignment:.leading,spacing:3){
                        Text("自动展开应用图鉴").font(.system(size:13,weight:.semibold))
                        let wantsLogin=InventoryArrival(rawValue:inventoryMode)?.loginEnabled==true
                        Text(wantsLogin && login != .enabled ? "登录时展开需要打开上面的自动启动。" : "验证成功后显示。按 Esc 回到原来的窗口。")
                            .font(.system(size:12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("自动展开应用图鉴",selection:$inventoryMode){
                        ForEach(InventoryArrival.allCases,id:\.rawValue){ value in
                            Text(value.title).tag(value.rawValue)
                        }
                    }.labelsHidden().frame(width:162)
                }
                Divider()
                row("sparkles","桌面与 Dock","切换主题时自动载入上次的编辑。",motion)
            }.padding(.horizontal,8)
            VStack(alignment:.leading,spacing:10){
                HStack{
                    Label("锁屏姓名和头像",systemImage:"person.crop.circle").font(.headline)
                    Spacer()
                    Text(active==nil ? "待核对":active==true ? "显示中":"已隐藏")
                        .font(.caption).foregroundStyle(active==nil ? Color.secondary:accent)
                }
                Text(instructions).font(.system(size:12)).fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                if LockIdentity.supported{
                    HStack(spacing:10){
                        Button(active==false ? "恢复显示":"隐藏姓名和头像"){action(active==false)}
                        Button("核对状态"){perform(.inspect)}
                        Spacer()
                        Button("打开锁屏设置"){try? LockIdentity.open()}.buttonStyle(.link)
                    }.disabled(job != nil)
                    if requestedAccess{
                        HStack(spacing:8){
                            Text(trusted ? "已获得权限，可继续操作。":"授权后返回，或直接在锁屏设置中切换。")
                                .font(.caption).foregroundStyle(trusted ? accent:Color.secondary)
                            Spacer()
                            if !trusted{
                                Button("权限设置"){
                                    NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                                }.buttonStyle(.link)
                            }
                            Button("知道了"){requestedAccess=false}.buttonStyle(.link)
                        }
                    }
                    if active==nil || job != nil{
                        Text(status).font(.callout).foregroundStyle(.orange)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                }else{
                    Button("打开锁屏设置"){try? LockIdentity.open()}.buttonStyle(.link)
                }
            }.padding(15).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:16))
            row("globe","Chrome 外观","手动拖放无需授权。使用安装助手时再允许控制 Chrome。","按需授权")
                .padding(.horizontal,8)
        }.padding(24).frame(width:590).background(ink).preferredColorScheme(.dark).tint(accent)
        .interactiveDismissDisabled(library.busy)
        .sheet(isPresented:$openGallery,onDismiss:{library.refresh()}){LockLibraryView(library:library,source:themeVideo)}
        .sheet(item:$gateEditor){clip in
            GateEditor(wallpaper:clip,existing:gateMovie,changed:{readGate()})
        }
        .onChange(of:library.snapshot?.active,initial:true){_,_ in readGate()}
        .onChange(of:library.reading){_,reading in if !reading{readGate()}}
        .onAppear{verify()}.onDisappear{job?.cancel();GatePlayback.shared.stop()}
        .onReceive(DistributedNotificationCenter.default().publisher(for:GateLatch.lock)){_ in
            GatePlayback.shared.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            verify()
        }
        .alert(confirm==true ? "在锁屏上恢复显示姓名和头像？":"隐藏锁屏上的姓名和头像？",
               isPresented:Binding(get:{confirm != nil},set:{if !$0{confirm=nil}}),presenting:confirm){show in
            Button("取消",role:.cancel){}
            if trusted{
                Button(show ? "恢复显示":"隐藏"){requestedAccess=false;perform(show ? .show:.hide)}
            }else{
                Button("自己切换，不授权"){try? LockIdentity.open()}
                Button("请求系统授权"){
                    requestedAccess=true
                    trusted=LockIdentity.authorized(prompt:true)
                }
            }
        }message:{_ in
            Text(trusted
                ? "景匣会在「系统设置 → 锁屏」切换「显示用户名和照片」。这会影响所有用户。请只在系统弹窗中使用指纹或密码。"
                : "此项影响所有用户。你可以自己切换「显示用户名和照片」，也可以允许景匣控制「系统设置」。如果能选范围，请只选「系统设置」。完整的辅助功能权限能控制整台 Mac。")
        }
    }
}
