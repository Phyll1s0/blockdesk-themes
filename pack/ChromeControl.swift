import AppKit
import ApplicationServices
import Carbon.HIToolbox

private extension AXUIElement {
    func read(_ name:String) -> CFTypeRef? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self,name as CFString,&v) == .success else {return nil}
        return v
    }
    func element(_ name:String) -> AXUIElement? {
        guard let v=read(name),CFGetTypeID(v)==AXUIElementGetTypeID() else{return nil}
        return (v as! AXUIElement)
    }
    func text(_ key:String) -> String { (read(key) as? String) ?? "" }
    var role:String { text("AXRole") }
    var children:[AXUIElement] { read("AXChildren") as? [AXUIElement] ?? [] }
    var webURL:String {
        let value=read("AXURL")
        return (value as? URL)?.absoluteString ?? (value as? String) ?? ""
    }
    func installEvidence(id:String,themeWindow:AXUIElement?) -> ChromeInstallEvidence {
        var result=ChromeInstallEvidence()
        _=find(limit:240){ item in
            if item.role=="AXStaticText" {result.observe(item.text("AXValue"),id:id)}
            return result.hasNewTab && (themeWindow != nil || result.loaded)
        }
        // Chrome displays the theme confirmation in a native info bar,
        // outside the extensions web area.
        if let host=themeWindow,result.hasNewTab {
            _=host.find(limit:220){ item in
                if item.role=="AXStaticText" {result.observeTheme(item.text("AXValue"))}
                return result.installedTheme
            }
        }
        return result
    }
    // Never descend into other tabs' web content, nested frames or file lists.
    func find(limit:Int = 160, _ match:(AXUIElement) -> Bool) -> AXUIElement? {
        var queue=Array(children.prefix(limit))
        var i=0
        while i<queue.count && !Task.isCancelled {
            let node=queue[i];i+=1
            if match(node){return node}
            if queue.count < limit && !["AXWebArea","AXOutline","AXTable","AXBrowser","AXList"].contains(node.role){
                queue.append(contentsOf:node.children.prefix(limit-queue.count))
            }
        }
        return nil
    }
}

struct ChromeControl {
    static let bundleID="com.google.Chrome"
    static func authorized(prompt:Bool=false) -> Bool {
        var options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt as Any]
        #if compiler(>=6.4)
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String]=bundleID
        }
        #endif
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    static func open(_ page:ChromePage) async throws -> NSRunningApplication {
        guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundleID) else{
            throw Failure("未找到 Google Chrome，请先安装 Chrome。")
        }
        let cfg=NSWorkspace.OpenConfiguration()
        cfg.activates=true
        return try await NSWorkspace.shared.open([page.url],withApplicationAt:url,configuration:cfg)
    }

    let pid:pid_t
    private let app:AXUIElement
    private init(_ process:NSRunningApplication) throws {
        guard Self.authorized(),process.bundleIdentifier==Self.bundleID,!process.isTerminated else{
            throw Failure("请在系统设置中允许景匣使用辅助功能，或使用拖放安装。")
        }
        pid=process.processIdentifier
        app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.8)
        // Ask Chromium to expose its accessibility tree, without changing TCC.
        AXUIElementSetAttributeValue(app,"AXManualAccessibility" as CFString,kCFBooleanTrue)
    }

    private var window:AXUIElement? {
        guard !Task.isCancelled, let front=NSWorkspace.shared.frontmostApplication,
              front.processIdentifier==pid, front.bundleIdentifier==Self.bundleID else{return nil}
        return app.element("AXFocusedWindow")
    }
    private func web(_ page:ChromePage) -> AXUIElement? {
        area(page.rawValue)
    }
    private func area(_ url:String) -> AXUIElement? {
        window?.find(limit:280){$0.role=="AXWebArea" && $0.webURL==url}
    }
    private func wait<T>(_ count:Int, _ probe:()->T?) async throws -> T? {
        for _ in 0..<count {
            try Task.checkCancellation()
            if let value=probe(){return value}
            try await Task.sleep(nanoseconds:180_000_000)
        }
        return nil
    }
    static func travel(_ page:ChromePage) async throws -> ChromeControl {
        try Task.checkCancellation()
        let control=try ChromeControl(try await open(page))
        guard try await control.wait(22,{control.web(page)}) != nil else{
            throw Failure("没有识别到 Chrome 的目标页面。请在目标窗口打开 "+page.rawValue+"，或使用拖放安装。")
        }
        return control
    }

    private func key(_ code:Int, flags:CGEventFlags, in panel:AXUIElement) throws {
        guard !Task.isCancelled, activePanel()==panel,
              let source=CGEventSource(stateID:.privateState),
              let down=CGEvent(keyboardEventSource:source,virtualKey:CGKeyCode(code),keyDown:true),
              let up=CGEvent(keyboardEventSource:source,virtualKey:CGKeyCode(code),keyDown:false)
        else{throw Failure("Chrome 目录窗口已切换，已停止。")}
        // macOS may route Open Panel through an XPC service. PID-directed
        // events can be ignored there. Restrict the foreground route to these
        // two gestures and re-check the exact sheet just before posting.
        var owner:pid_t=0
        guard AXUIElementGetPid(panel,&owner) == .success,
              owner==pid || NSRunningApplication(processIdentifier:owner)?.bundleIdentifier=="com.apple.appkit.xpc.openAndSavePanelService",
              activePanel()==panel else {throw Failure("无法确认 Chrome 文件夹窗口的归属，已停止。")}
        let opening=code==kVK_ANSI_G && flags==[.maskCommand,.maskShift] && chooser()==panel
        let locating=code==kVK_Return && flags.isEmpty && pathField()?.0==panel
        guard opening || locating,activePanel()==panel,!Task.isCancelled else{
            throw Failure("Chrome 目录窗口已切换，已停止。")
        }
        down.flags=flags; up.flags=flags
        down.post(tap:.cghidEventTap); up.post(tap:.cghidEventTap)
    }
    private func activePanel() -> AXUIElement? {
        guard let w=window else{return nil}
        // Go To Folder is a *second* sheet on top of the open panel.
        if let sheet=w.children.first(where:{$0.role=="AXSheet"}){
            return sheet.children.first(where:{$0.role=="AXSheet"}) ?? sheet
        }
        if w.role=="AXSheet" || ["AXDialog","AXSystemDialog"].contains(w.text("AXSubrole")) {return w}
        return nil
    }
    private func chooser() -> AXUIElement? {
        guard let panel=activePanel(),panel.text("AXIdentifier")=="open-panel",
              panel.find(limit:90,{ $0.text("AXIdentifier")=="OKButton" }) != nil,
              let focus=app.element("AXFocusedUIElement"),
              !["AXWebArea","AXTextField","AXSearchField"].contains(focus.role)
        else{return nil}
        return panel
    }
    private func pathField() -> (AXUIElement, AXUIElement)? {
        guard let go=activePanel(), go.text("AXIdentifier")=="GoToWindow",
              let field=go.find(limit:20,{$0.text("AXIdentifier")=="PathTextField"}),
              (app.element("AXFocusedUIElement")==field || field.read("AXFocused") as? Bool == true),
              ["AXTextField","AXComboBox"].contains(field.role),
              field.text("AXIdentifier")=="PathTextField" else{return nil}
        return (go,field)
    }

    // One explicit request per component. Never change Developer mode, accept
    // website permissions, or press the final Choose/Install button.
    func prepare(_ folder:URL) async throws {
        guard let page=web(.extensions),activePanel()==nil else{throw Failure("请先关闭 Chrome 对话框，再重试。")}
        let switches=["Developer mode","开发者模式","開發人員模式","開發者模式"]
        let buttons=["Load unpacked","加载已解压的扩展程序","載入未封裝項目","載入未封裝的擴充功能"]
        func titled(_ e:AXUIElement, _ names:[String])->Bool {
            names.contains(e.text("AXTitle")) || names.contains(e.text("AXDescription"))
        }
        // Some Chromium builds expose a permanently empty AXValue on the
        // switch. In that case only the visible, enabled, on-screen loader
        // itself establishes readiness. Never change developer mode.
        func bounds(_ item:AXUIElement)->CGRect?{
            guard let p=item.read("AXPosition"),let s=item.read("AXSize"),
                  CFGetTypeID(p)==AXValueGetTypeID(),CFGetTypeID(s)==AXValueGetTypeID() else{return nil}
            var origin=CGPoint.zero,size=CGSize.zero
            guard AXValueGetValue(p as! AXValue,.cgPoint,&origin),
                  AXValueGetValue(s as! AXValue,.cgSize,&size),size.width>0,size.height>0 else{return nil}
            return CGRect(origin:origin,size:size)
        }
        guard let load=try await wait(10, { () -> AXUIElement? in
            guard web(.extensions)==page,
                  let dev=page.find({["AXCheckBox","AXSwitch","AXButton"].contains($0.role) && titled($0,switches)}),
                  let load=page.find({$0.role=="AXButton" && titled($0,buttons)}),
                  load.read("AXEnabled") as? Bool==true,load.read("AXHidden") as? Bool != true else{return nil}
            if let state=ChromeFooter.checked(dev.read("AXValue")){return state ? load:nil}
            guard dev.text("AXSubrole")=="AXSwitch",dev.read("AXValue") as? String=="",
                  let viewport=bounds(page),let button=bounds(load),viewport.contains(button),
                  button.width>24,button.height>12 else{return nil}
            return load
        }) else {
            throw Failure("请确认当前 Chrome 个人资料并手动打开「开发者模式」，再点一次「协助加载」。若已开启，可直接拖入文件夹。")
        }
        let failed=Failure("未能打开「加载已解压的扩展程序」。请手动加载或拖入目录。")
        guard load.read("AXEnabled") as? Bool==true,web(.extensions)==page,activePanel()==nil else{throw failed}
        // A successful AXPress does not always open the chooser in Chromium.
        // Use the visible loader only if the hit test resolves to the very same
        // AX button. A new modal, tab, overlap or moved target cancels the click.
        _=AXUIElementPerformAction(load,kAXPressAction as CFString)
        if try await wait(10,{activePanel()})==nil{
            guard web(.extensions)==page,activePanel()==nil,let region=bounds(load),
                  bounds(page)?.contains(region)==true else{throw failed}
            let hit=CGPoint(x:region.midX,y:region.midY)
            var found:AXUIElement?
            let system=AXUIElementCreateSystemWide()
            guard AXUIElementCopyElementAtPosition(system,Float(hit.x),Float(hit.y),&found) == .success,
                  let found,found==load || found.element("AXParent")==load,
                  let source=CGEventSource(stateID:.privateState),
                  let down=CGEvent(mouseEventSource:source,mouseType:.leftMouseDown,mouseCursorPosition:hit,mouseButton:.left),
                  let up=CGEvent(mouseEventSource:source,mouseType:.leftMouseUp,mouseCursorPosition:hit,mouseButton:.left),
                  !Task.isCancelled,web(.extensions)==page,activePanel()==nil,bounds(load)==region,
                  load.read("AXEnabled") as? Bool==true else{throw failed}
            for event in [down,up]{event.setIntegerValueField(.mouseEventClickState,value:1)}
            down.post(tap:.cghidEventTap);up.post(tap:.cghidEventTap)
        }
        // NSOpenPanel first appears under the browser, then becomes the focused
        // sheet. Wait until the same sheet is stable and accepts keyboard input.
        var last:AXUIElement?
        var stable=0
        guard let panel=try await wait(28,{ () -> AXUIElement? in
            guard let current=chooser() else{stable=0;last=nil;return nil}
            stable = current==last ? stable+1:1
            last=current
            return stable>=4 ? current:nil
        }) else{throw Failure("未识别到稳定的目录选择框。请用「复制路径」手动定位。")}
        try key(kVK_ANSI_G,flags:[.maskCommand,.maskShift],in:panel)
        guard let (go,field)=try await wait(18,{pathField()}) else{
            throw Failure("未能打开「前往文件夹」。请在选择框按 ⇧⌘G，再粘贴组件路径。")
        }
        guard pathField()?.1==field,
              AXUIElementSetAttributeValue(field,kAXValueAttribute as CFString,folder.path as CFString) == .success else{
            throw Failure("已打开「前往文件夹」，请用「复制路径」手动填入。")
        }
        // Enter only dismisses Go To Folder. The outer file chooser stays open.
        // The completion table can legitimately be empty after an AX value
        // change. Verify the typed path and the directory on disk instead.
        try await Task.sleep(nanoseconds:180_000_000)
        let exact=[folder.path,folder.path+"/"]
        guard folder.isFileURL,folder.resolvingSymlinksInPath().path==folder.path,
              FileManager.default.isReadableFile(atPath:folder.appendingPathComponent("manifest.json").path),
              pathField()?.1==field,exact.contains(field.text("AXValue")),activePanel()==go else{
            throw Failure("请手动核对目录，按回车前往，再点「选择」。")
        }
        try key(kVK_Return,flags:[],in:go)
        guard try await wait(16,{ () -> AXUIElement? in
            guard let outer=chooser(),outer==panel else{return nil}
            return outer.find(limit:160){item in
                item.role=="AXPopUpButton" && item.text("AXIdentifier")=="where popup"
                    && item.text("AXValue")==folder.lastPathComponent
            }
        }) != nil else{throw Failure("请核对选择框中的文件夹，选择 "+folder.lastPathComponent+"。")}
    }
    static func hideFooter(root:URL) async throws -> String {
        try Task.checkCancellation()
        let control=try ChromeControl(try await open(.newTab))
        return try await control.hideOnCurrentTab(ChromeFooter.page(in:root))
    }

    struct Install {
        fileprivate let chrome:ChromeControl
        fileprivate let host,page:AXUIElement
        fileprivate let id,expected:String
        fileprivate let trigger:ChromeFooterTrigger

        // The actual user action (Select or drop) happens after prepare().
        // Never use the disappearance of a sheet as an installation receipt.
        func finish() async throws -> String? {
            var latch=trigger
            let drag:Bool
            if case .drag = latch.source {drag=true}else{drag=false}
            let deadline=ContinuousClock.now.advanced(by:.seconds(drag ? 25:90))
            var returnedAt:ContinuousClock.Instant?
            var hadFocus=false
            var seenChooser=latch.source != .manager
            while ContinuousClock.now<deadline {
                try await Task.sleep(nanoseconds:330_000_000)
                guard let current=chrome.window else{
                    if drag && !hadFocus {continue}
                    return nil
                }
                hadFocus=true
                if let sheet=chrome.activePanel() {
                    if sheet.text("AXIdentifier")=="open-panel" {seenChooser=true}
                    continue
                }
                guard current==host,chrome.web(.extensions)==page else{return nil}
                guard seenChooser else{continue}
                if returnedAt==nil {returnedAt=ContinuousClock.now}
                let evidence=page.installEvidence(id:id,themeWindow:latch.watchesTheme ? host:nil)
                if latch.completed(evidence) {
                    try Task.checkCancellation()
                    guard chrome.window==host,chrome.web(.extensions)==page,chrome.activePanel()==nil,
                          let button=host.find(limit:280,{ element in
                              guard element.role=="AXButton" else{return false}
                              let titles=["New Tab","New tab","新建标签页","新标签页","新增分頁"]
                              return titles.contains(element.text("AXTitle")) || titles.contains(element.text("AXDescription"))
                          }),chrome.window==host,chrome.web(.extensions)==page,
                          AXUIElementPerformAction(button,kAXPressAction as CFString) == .success
                    else{throw Failure("未能在同一窗口打开新标签页。"+ChromeFooter.manual)}
                    return try await chrome.hideOnCurrentTab(expected,host:host)
                }
                if !drag,let t=returnedAt,ContinuousClock.now>t.advanced(by:.seconds(5)){return nil}
            }
            return nil
        }
    }

    func observeInstall(_ source:ChromeFooterTrigger.Source, root:URL, enabled:Bool) -> Install? {
        // On drag start ScenePack still has focus. Snapshot only the intended
        // extensions manager, before the destination can process the drop.
        let drag:Bool
        if case .drag = source {drag=true}else{drag=false}
        guard enabled,let host=drag ? app.element("AXMainWindow"):window,
              let page=host.find(limit:280,{$0.role=="AXWebArea" && $0.webURL==ChromePage.extensions.rawValue}),
              let trigger=ChromeFooterTrigger(source,enabled:enabled,before:page.installEvidence(
                  id:ChromeFooter.extensionID(in:root),themeWindow:host))
        else{return nil}
        return Install(chrome:self,host:host,page:page,id:ChromeFooter.extensionID(in:root),
                       expected:ChromeFooter.page(in:root),trigger:trigger)
    }
    func observeSyncedTab(_ folder:URL) -> Install? {
        guard let host=window,let page=web(.extensions),activePanel()==nil else{return nil}
        let id=ChromeFooter.extensionID(for:folder)
        guard let trigger=ChromeFooterTrigger(.assisted(.newtab),enabled:true,
               before:page.installEvidence(id:id,themeWindow:nil)) else{return nil}
        return Install(chrome:self,host:host,page:page,id:id,expected:ChromeFooter.syncedPage(in:folder),trigger:trigger)
    }
    static func dragInstall(_ part:ChromePart, root:URL) -> Install? {
        guard authorized(),let process=NSRunningApplication.runningApplications(withBundleIdentifier:bundleID).first,
              let chrome=try? ChromeControl(process) else{return nil}
        return chrome.observeInstall(.drag(part),root:root,enabled:true)
    }
    static func managerInstall(_ process:NSRunningApplication,root:URL) async throws -> Install? {
        guard let chrome=try? ChromeControl(process) else{return nil}
        return try await chrome.wait(12,{chrome.observeInstall(.manager,root:root,enabled:true)})
    }

    // Operate only on Chrome's own footer and customization panel, never on
    // controls from the extension's HTML. An unknown value must not be toggled.
    private func hideOnCurrentTab(_ expected:String,host:AXUIElement?=nil) async throws -> String {
        // Chrome may ask the user whether to keep the new-tab override. Give
        // them time to decide. Never accept, dismiss or otherwise drive it.
        let deadline=ContinuousClock.now.advanced(by:.seconds(host==nil ? 6:60))
        var stable=0
        var candidate:AXUIElement?
        while ContinuousClock.now<deadline {
            try Task.checkCancellation()
            let current=window,panel=activePanel()
            if let host,current != host,panel==nil {
                // Some Chrome builds expose the keep/restore prompt as a
                // separate floating window instead of a sheet.
                guard let current,current.find(limit:24,{ node in
                    let names=["Keep it","保留现状","保留更改","保留變更"]
                    return node.role=="AXButton" &&
                        (names.contains(node.text("AXTitle")) || names.contains(node.text("AXDescription")))
                }) != nil else{break}
                try await Task.sleep(nanoseconds:350_000_000)
                continue
            }
            let tab=panel==nil ? area(expected):nil
            stable = tab != nil && tab==candidate ? stable+1:0
            candidate=tab
            if stable>=3{break}
            if let host,current==host,web(.extensions)==nil,tab==nil,panel==nil,
               host.find(limit:260,{$0.role=="AXWebArea" && $0.webURL=="chrome://new-tab-page/"}) != nil{break}
            try await Task.sleep(nanoseconds:220_000_000)
        }
        guard stable>=3,let tab=candidate,host==nil || window==host else{
            throw Failure("没有识别到这套主题的新标签页，请确认已启用新标签页组件。")
        }
        let manual=Failure(ChromeFooter.manual)
        func control(_ root:AXUIElement,_ names:[String]) -> AXUIElement? {
            root.find{el in
                ["AXButton","AXCheckBox","AXSwitch"].contains(el.role) &&
                (names.contains(el.text("AXTitle")) || names.contains(el.text("AXDescription")))
            }
        }
        func current() -> Bool {(host==nil || window==host) && area(expected)==tab && activePanel()==nil}
        func footerSwitch() -> AXUIElement? {
            guard current(),let panel=area(ChromeFooter.panel) else{return nil}
            return control(panel,ChromeFooter.switchNames)
        }
        let alreadyOpen=area(ChromeFooter.panel) != nil
        if !alreadyOpen {
            guard let foot=try await wait(9,{area(ChromeFooter.footer)}) else{
                guard current() else{throw manual}
                return "当前没有检测到页脚，未改动设置。"
            }
            guard let button=control(foot,ChromeFooter.openNames),current(),
                  area(ChromeFooter.footer)==foot,
                  AXUIElementPerformAction(button,kAXPressAction as CFString) == .success else{throw manual}
        }
        guard let toggle=try await wait(18,{footerSwitch()}),
              let visible=ChromeFooter.checked(toggle.read("AXValue")) else{throw manual}
        if visible {
            guard toggle.read("AXEnabled") as? Bool == true,footerSwitch()==toggle,
                  ChromeFooter.checked(toggle.read("AXValue"))==true,
                  AXUIElementPerformAction(toggle,kAXPressAction as CFString) == .success,
                  try await wait(14,{ () -> Bool? in
                      guard let item=footerSwitch(),ChromeFooter.checked(item.read("AXValue"))==false else{return nil}
                      return true
                  }) == true else {throw manual}
        }
        if !alreadyOpen,current(),area(ChromeFooter.panel) != nil,let w=window,
           let close=control(w,["Close side panel","关闭侧边栏","关闭侧边面板","關閉側邊欄"]),current(){
            AXUIElementPerformAction(close,kAXPressAction as CFString)
        }
        return visible ? "已关闭 Chrome 的页脚开关。按 ⌘T 查看效果。":"Chrome 的页脚开关已经关闭。"
    }

    func inspectGoogle(_ folder:URL,version:String?=nil)async throws->ChromeStatus{
        let result=try await wait(10,{() -> ChromeStatus? in
            guard let area=web(.status) else{return nil}
            var text=""
            _=area.find(limit:100){item in
                if item.role=="AXStaticText"{text+=item.text("AXValue")}
                return text.utf8.count>4_000_000
            }
            guard web(.status)==area else{return nil}
            let state=ChromeStatus.extensionState(text,folder:folder,version:version)
            return state == .unknown ? nil:state
        })
        return result ?? .unknown
    }

    func inspect(root:URL) async throws -> [ChromePart:ChromeStatus] {
        guard let result=try await wait(10,{ () -> [ChromePart:ChromeStatus]? in
            guard let area=web(.status) else{return nil}
            var json=""
            _=area.find(limit:100){ item in
                if item.role=="AXStaticText" {json += item.text("AXValue")}
                return json.utf8.count>4_000_000
            }
            guard web(.status)==area else{return nil}
            return ChromeStatus.read(json,root:root)
        }) else{throw Failure("无法从 Chrome 的诊断页确认状态，请在浏览器中检查。")}
        return result
    }
}
