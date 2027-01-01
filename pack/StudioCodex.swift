import AppKit
import ApplicationServices
import Foundation
import CryptoKit

/// Only colors are portable. Copy the user's current type and editor preferences
/// into the desired code, and check both appearances before touching either one.
struct ThemeCode:Equatable{
    static let prefix="codex-theme-v1:"
    static let phases=["light","dark"]
    let text:String
    let phase:String
    private let payload:NSDictionary
    private let comparable:NSDictionary
    private static func color(_ v:Any?)->Bool{
        guard let s=v as? String else{return false}
        return s.count==7 && s.first=="#" && SceneColors.parse(s) != nil
    }
    private static func safeName(_ value:Any?)->Bool{
        if value is NSNull{return true}
        guard let s=value as? String,s.utf8.count<=100 else{return false}
        return s.rangeOfCharacter(from:.controlCharacters)==nil
    }
    init(_ raw:String,phase:String)throws{
        let bad=Failure("未识别到当前的 Codex 配色格式。请手动导入，原设置已保留。")
        guard raw.hasPrefix(Self.prefix),raw.utf8.count<=8192,Self.phases.contains(phase),
              let json=try? JSONSerialization.jsonObject(with:Data(raw.dropFirst(Self.prefix.count).utf8)) as? [String:Any],
              Set(json.keys)==["codeThemeId","variant","theme"],json["variant"] as? String==phase,
              Self.safeName(json["codeThemeId"]),let theme=json["theme"] as? [String:Any],
              Set(theme.keys).subtracting(["accentSource"])==["surface","accent","ink","semanticColors","fonts","contrast","opaqueWindows"],
              theme["accentSource"]==nil || (theme["accentSource"] as? String).map({["custom","chatgpt","system"].contains($0)})==true,
              ["surface","accent","ink"].allSatisfy({Self.color(theme[$0])}),
              let colors=theme["semanticColors"] as? [String:Any],Set(colors.keys)==["diffAdded","diffRemoved","skill"],
              colors.values.allSatisfy(Self.color),let fonts=theme["fonts"] as? [String:Any],
              Set(fonts.keys)==["ui","code"],fonts.values.allSatisfy(Self.safeName),
              let num=theme["contrast"] as? NSNumber,CFGetTypeID(num) != CFBooleanGetTypeID(),(0...100).contains(num.doubleValue),
              let opaque=theme["opaqueWindows"] as? NSNumber,CFGetTypeID(opaque)==CFBooleanGetTypeID()
        else{throw bad}
        // Codex normalizes hex case during import. Keep original bytes for
        // restore, while comparing the same RGB values case-insensitively.
        var normalized=json,palette=theme
        for k in ["surface","accent","ink"]{palette[k]=(theme[k] as? String)?.lowercased()}
        palette["semanticColors"]=colors.mapValues{($0 as! String).lowercased()}
        normalized["theme"]=palette
        text=raw;self.phase=phase;payload=normalized as NSDictionary
        // Codex resolves a linked accent again at import time. Its RGB can
        // change while the selected source stays the same. Keep the full code
        // for painting and restoration. Only compare this field for fixed colors.
        if let source=theme["accentSource"] as? String,["chatgpt","system"].contains(source) {
            palette.removeValue(forKey:"accent")
            normalized["theme"]=palette
        }
        comparable=normalized as NSDictionary
    }
    static func ==(_ lhs:Self,_ rhs:Self)->Bool{lhs.comparable==rhs.comparable}
    func painting(_ other:Self)throws->Self{
        guard phase==other.phase,var object=payload as? [String:Any],
              var theme=object["theme"] as? [String:Any],let colors=other.payload["theme"] as? [String:Any]
        else{throw Failure("浅色和深色的目标不一致，已停止。")}
        for key in ["surface","accent","ink","semanticColors"]{theme[key]=colors[key]}
        if theme["accentSource"] != nil{theme["accentSource"]="custom"}
        object["theme"]=theme
        let raw=try JSONSerialization.data(withJSONObject:object,options:[.sortedKeys,.withoutEscapingSlashes])
        return try Self(Self.prefix+String(decoding:raw,as:UTF8.self),phase:phase)
    }
}

struct ThemeRestore:Codable,Equatable{
    let original:String
    let applied:String
}
@MainActor protocol AppearanceButtons{
    func copy(_ phase:String)async throws->ThemeCode
    func apply(_ value:ThemeCode)async throws
}

@MainActor enum AppearanceTransaction{
    static let key="SceneCodexRestoreV1"
    private static let confirmed="SceneCodexVerifiedColorsV1"
    // A repeat selection can reuse a completed verification only. The restore
    // journal is written *before* pressing Import and is not evidence on its own.
    private static func fingerprint(_ desired:[String:String],_ prefs:UserDefaults)->Data?{
        guard Set(desired.keys)==Set(ThemeCode.phases), (try? saved(prefs)) != nil,
              ThemeCode.phases.allSatisfy({(try? ThemeCode(desired[$0] ?? "",phase:$0)) != nil}),
              var bytes=try? JSONSerialization.data(withJSONObject:desired,options:[.sortedKeys]) else{return nil}
        bytes.append(prefs.data(forKey:key) ?? Data())
        return Data(SHA256.hash(data:bytes))
    }
    static func matchesLastCheck(_ desired:[String:String],prefs:UserDefaults = .standard)->Bool{
        guard let previous=prefs.data(forKey:confirmed) else{return false}
        return previous==fingerprint(desired,prefs)
    }
    static func rememberCheck(_ desired:[String:String]?,prefs:UserDefaults = .standard){
        if let desired,let stamp=fingerprint(desired,prefs){prefs.set(stamp,forKey:confirmed)}
        else{prefs.removeObject(forKey:confirmed)}
        _=prefs.synchronize()
    }
    static func saved(_ prefs:UserDefaults = .standard)throws->[String:ThemeRestore]{
        guard prefs.object(forKey:key) != nil else{return [:]}
        guard let data=prefs.data(forKey:key),data.count<65536,
              let old=try? JSONDecoder().decode([String:ThemeRestore].self,from:data),
              !old.isEmpty,Set(old.keys).isSubset(of:ThemeCode.phases) else{throw Failure("原配色记录需要检查，已保留。")}
        for (phase,r) in old{
            _=try ThemeCode(r.original,phase:phase);_=try ThemeCode(r.applied,phase:phase)
        }
        return old
    }
    private static func persist(_ map:[String:ThemeRestore],_ prefs:UserDefaults)throws{
        if map.isEmpty{prefs.removeObject(forKey:key)}else{prefs.set(try JSONEncoder().encode(map),forKey:key)}
        guard prefs.synchronize(),try saved(prefs)==map else{throw Failure("无法核对原配色备份，已停止。")}
    }
    static func update(_ bridge:AppearanceButtons,desired:[String:String]?,prefs:UserDefaults = .standard)async throws->String{
        let old=try saved(prefs)
        if desired==nil && old.isEmpty{return "没有需要还原的 Codex 外观。"}
        if let desired,Set(desired.keys) != Set(ThemeCode.phases){throw Failure("缺少日夜配色。")}
        var todo=[(before:ThemeCode,after:ThemeCode)](),stored=old
        for phase in ThemeCode.phases{
            guard desired != nil || old[phase] != nil else{continue}
            let before=try await bridge.copy(phase)
            if let entry=old[phase]{
                let current=try ThemeCode(entry.applied,phase:phase)
                let original=try ThemeCode(entry.original,phase:phase)
                guard before==current || before==original else{
                    throw Failure("Codex 的外观后来改过，已保留。请在「应用连接」检查原配色。")
                }
            }
            let after:ThemeCode
            if let code=desired?[phase]{after=try before.painting(ThemeCode(code,phase:phase))}
            else if let entry=old[phase]{after=try ThemeCode(entry.original,phase:phase)}
            else{continue}
            if before != after{todo.append((before,after))}
            if desired==nil || (try? ThemeCode(old[phase]?.original ?? before.text,phase:phase))==after{
                stored[phase]=nil
            }else{stored[phase]=ThemeRestore(original:old[phase]?.original ?? before.text,applied:after.text)}
        }
        var pending=old,attempted=[(before:ThemeCode,after:ThemeCode)]()
        do{
            for item in todo{
                let phase=item.before.phase
                guard try await bridge.copy(phase)==item.before else{throw Failure("配色在核对期间发生变化。")}
                if desired != nil{pending[phase]=ThemeRestore(original:old[phase]?.original ?? item.before.text,applied:item.after.text)}
                try persist(pending,prefs)
                attempted.append(item)
                try await bridge.apply(item.after)
                guard try await bridge.copy(phase)==item.after else{throw Failure("未读回预期配色。")}
            }
            try persist(stored,prefs)
        }catch{
            var incomplete=false
            for item in attempted.reversed(){
                do{
                    let actual=try await bridge.copy(item.before.phase)
                    if actual==item.after{try await bridge.apply(item.before)}
                    guard try await bridge.copy(item.before.phase)==item.before else{throw Failure("更改未还原")}
                    pending[item.before.phase]=old[item.before.phase]
                }catch{incomplete=true}
            }
            try persist(incomplete ? pending:old,prefs)
            if incomplete{throw Failure("未能确认 Codex 还原结果，原色板已留在「应用连接」。请检查后重试。")}
            throw error
        }
        return desired==nil ? "已核对并还原 Codex 外观。":"已读回并核对 Codex 的浅色和深色配色。"
    }
}

/// Support both paired theme buttons and the newer single-variant editor.
/// Enter a color code only in the exact app-owned theme dialog opened here.
/// No global keystrokes, general-purpose text fields or configuration writes.
@MainActor final class CodexAppearance:AppearanceButtons{
    static let identifier="com.openai.codex"
    static let enabled="SceneCodexFollowV1"
    static var following:Bool{UserDefaults.standard.bool(forKey:enabled)}
    static var hasBackup:Bool{UserDefaults.standard.object(forKey:AppearanceTransaction.key) != nil}
    static func trusted(_ prompt:Bool=false)->Bool{
        var options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt as Any]
        #if compiler(>=6.4)
        if #available(macOS 27.3, *){options[kAXTrustedCheckOptionTargetBundleIdentifier as String]=identifier}
        #endif
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    static func settings()async throws->NSRunningApplication{
        guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:identifier),
              Bundle(url:url)?.bundleIdentifier==identifier else{throw Failure("没找到 Codex 桌面应用。")}
        let config=NSWorkspace.OpenConfiguration()
        config.activates=true
        let app=try await NSWorkspace.shared.open([URL(string:"codex://settings")!],withApplicationAt:url,configuration:config)
        guard app.bundleIdentifier==identifier else{throw Failure("请在 Codex 里打开设置的「外观」。")}
        return app
    }
    static let unchanged="Codex 配色与上次核对一致，未重新打开外观设置。"
    static func sync(_ desired:[String:String]?,allowReuse:Bool=false)async throws->String{
        // Serialize the settings dialog across the manager, desktop and CLI
        // without creating a lock file that could be left behind on uninstall.
        let folder=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Blockdesk Workshop")
        let fd=open(folder.path,O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else{throw Failure("找不到景匣的本地记录，未更改 Codex。")}
        defer{close(fd)}
        guard flock(fd,LOCK_EX | LOCK_NB)==0 else{throw Failure("另一项 Codex 外观同步正在进行，请稍后重试。")}
        defer{flock(fd,LOCK_UN)}
        if allowReuse,let desired,AppearanceTransaction.matchesLastCheck(desired){return unchanged}
        AppearanceTransaction.rememberCheck(nil)
        let reply=try await withEditor{buttons in try await AppearanceTransaction.update(buttons,desired:desired)}
        AppearanceTransaction.rememberCheck(desired)
        return reply
    }
    static func withEditor<T>(_ work:(CodexAppearance)async throws->T)async throws->T{
        guard trusted() else{throw Failure("请先允许景匣控制 Codex，或使用手动导入。")}
        let workspace=NSWorkspace.shared
        let previous=workspace.frontmostApplication
        let process=try await settings()
        let host=CodexAppearance(process)
        defer{
            if host.enhanced{AXUIElementSetAttributeValue(host.ax,"AXEnhancedUserInterface" as CFString,kCFBooleanFalse)}
            if let previous,previous.processIdentifier != process.processIdentifier,
               workspace.frontmostApplication?.processIdentifier==process.processIdentifier{
                _=previous.activate()
            }
        }
        host.enteredSettings=true
        let result:T
        do{
            try await host.locate()
            try host.begin()
            defer{host.restoreClipboard()}
            result=try await work(host)
        }catch{
            try await host.leave()
            throw error
        }
        try await host.leave()
        return result
    }
    private let app:NSRunningApplication
    private let ax:AXUIElement
    private var window:AXUIElement?
    private let board=NSPasteboard.general
    private var original:NSPasteboardItem?
    private var expected:Int = -1
    private let missing=Failure("未能确认两组外观按钮。请打开 Codex 的「设置 → 外观」后重试，或手动导入。")
    private let concurrent=Failure("剪贴板或前台窗口有变化，已停止。")
    private struct Pair {let copy,apply:AXUIElement}
    private var originalMode:String?
    private var selectedMode:String?
    private var enhanced=false
    private var enteredSettings=false
    private var dialogOnly=false
    private var trustedColors=[String:ThemeCode]()
    private init(_ app:NSRunningApplication){
        self.app=app;ax=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax,0.32)
        // Electron exposes its accessibility tree on demand, as Chrome does.
        if AXUIElementSetAttributeValue(ax,"AXManualAccessibility" as CFString,kCFBooleanTrue) != .success,
           value(ax,"AXEnhancedUserInterface") as? Bool == false {
            enhanced=AXUIElementSetAttributeValue(ax,"AXEnhancedUserInterface" as CFString,kCFBooleanTrue) == .success
        }
    }
    private func begin()throws{
        let count=board.changeCount
        do{original=try Self.snapshot(board)}
        catch{
            // A newer editor includes its current code as the empty import
            // field's example. Never take it as a first backup. Only use this
            // path when both phases were already verified with Copy Theme.
            let old=try AppearanceTransaction.saved()
            guard originalMode != nil,old.count==ThemeCode.phases.count else{throw error}
            for (key,record) in old{trustedColors[key]=try ThemeCode(record.applied,phase:key)}
            dialogOnly=true
        }
        guard count==board.changeCount else{throw concurrent}
        expected=count;initialCount=count
    }
    // Keep every accepted representation in memory only, including Chromium's
    // source metadata. A file, password-manager marker or unknown type cancels.
    static func snapshot(_ board:NSPasteboard)throws->NSPasteboardItem?{
        let items=board.pasteboardItems ?? []
        guard !items.isEmpty else{return nil}
        let allowed=Set([NSPasteboard.PasteboardType.string.rawValue,"NSStringPboardType",
                         "public.utf16-external-plain-text","public.html","Apple HTML pasteboard type",
                         "org.chromium.internal.source-rfh-token","org.chromium.source-url"])
        let skip=Failure("剪贴板中有图片、文件或受保护内容。已保留剪贴板，稍后可重试。")
        guard items.count==1,items[0].types.contains(.string),
              items[0].types.allSatisfy({allowed.contains($0.rawValue)}) else{throw skip}
        let clone=NSPasteboardItem()
        var left=2*1024*1024
        for type in items[0].types{
            guard let data=items[0].data(forType:type),data.count<=left,clone.setData(data,forType:type) else{throw skip}
            left-=data.count
        }
        return clone
    }
    private func restoreClipboard(){
        defer{original=nil}
        guard expected==board.changeCount,board.changeCount != initialCount else{return}
        board.clearContents()
        if let original{board.writeObjects([original])}
    }
    private var initialCount = -1
    private func value(_ e:AXUIElement,_ key:String)->CFTypeRef?{
        var raw:CFTypeRef?
        guard AXUIElementCopyAttributeValue(e,key as CFString,&raw) == .success else{return nil}
        return raw
    }
    private func children(_ e:AXUIElement)->[AXUIElement]{
        (value(e,"AXChildren") as? [AXUIElement]) ?? []
    }
    private func role(_ e:AXUIElement)->String{value(e,"AXRole") as? String ?? ""}
    private func label(_ e:AXUIElement)->String{
        let r=role(e)
        guard ["AXButton","AXRadioButton","AXLink","AXStaticText","AXHeading","AXTab"].contains(r) else{return ""}
        for key in r=="AXStaticText" ? ["AXValue","AXTitle"]:["AXTitle","AXDescription"]{
            if let text=value(e,key) as? String,!text.isEmpty,text.utf8.count<90{return text.trimmingCharacters(in:.whitespacesAndNewlines)}
        }
        return ""
    }
    private func front()->AXUIElement?{
        guard !Task.isCancelled,!app.isTerminated,app.bundleIdentifier==Self.identifier,
              NSWorkspace.shared.frontmostApplication?.processIdentifier==app.processIdentifier,
              let v=value(ax,"AXFocusedWindow"),CFGetTypeID(v)==AXUIElementGetTypeID() else{return nil}
        let visible=v as! AXUIElement
        guard window==nil || window==visible,role(visible)=="AXWindow",value(visible,"AXSheets")==nil || (value(visible,"AXSheets") as? [AXUIElement])?.isEmpty==true else{return nil}
        return visible
    }
    private func walk(_ start:AXUIElement,_ count:Int,settings:Bool)->[AXUIElement]{
        var out=[start],n=0
        while n<out.count && n<count && !Task.isCancelled{
            let item=out[n],r=role(item)
            n+=1
            if ["AXTextArea","AXTextField","AXSecureTextField","AXDocument","AXTable","AXOutline","AXSheet","AXDialog","AXMenu","AXComboBox","AXPopUpButton","AXStaticText","AXButton"].contains(r){continue}
            if r=="AXWebArea" {
                guard let url=(value(item,"AXURL") as? URL) ?? (value(item,"AXURL") as? String).flatMap(URL.init(string:)),
                      ["app","codex","file"].contains(url.scheme ?? "") else{continue}
            }
            if !settings && r=="AXList"{continue}
            out+=children(item).prefix(max(0,count-out.count))
        }
        return out
    }
    private func press(_ e:AXUIElement)throws{
        var owner:pid_t=0
        guard front() != nil,AXUIElementGetPid(e,&owner) == .success,owner==app.processIdentifier,
              value(e,"AXEnabled") as? Bool==true,AXUIElementPerformAction(e,kAXPressAction as CFString) == .success else{throw concurrent}
    }
    private func buttons(_ host:AXUIElement)->[String:Pair]?{
        let nodes=walk(host,620,settings:true)
        var result=[String:Pair]()
        for phase in ThemeCode.phases{
            let names=phase=="light" ? ["Light theme","浅色主题","淺色主題","浅色外观"]:["Dark theme","深色主题","深色主題","深色外观"]
            let matches=nodes.filter{["AXStaticText","AXHeading"].contains(role($0)) && names.contains(label($0))}
            guard let title=matches.first,matches.count==1 else{return nil}
            var parent=title
            for _ in 0..<5{
                guard let raw=value(parent,"AXParent"),CFGetTypeID(raw)==AXUIElementGetTypeID() else{return nil}
                parent=raw as! AXUIElement
                let candidates=walk(parent,100,settings:true).filter{role($0)=="AXButton"}
                let copy=candidates.filter{["Copy theme","复制主题","複製主題"].contains(label($0))}
                let apply=candidates.filter{["Import","Import theme","导入","导入主题","匯入","匯入主題"].contains(label($0))}
                if copy.count==1,apply.count==1{result[phase]=Pair(copy:copy[0],apply:apply[0]);break}
            }
        }
        guard let a=result["light"],let b=result["dark"],a.copy != b.copy,a.apply != b.apply else{return nil}
        return result
    }

    private func parent(_ item:AXUIElement)->AXUIElement?{
        guard let ref=value(item,"AXParent"),CFGetTypeID(ref)==AXUIElementGetTypeID() else{return nil}
        return (ref as! AXUIElement)
    }
    private struct Editor {
        let pair:Pair
        let phase,mode:String
        let choices:[String:AXUIElement]
    }
    private func editor(_ host:AXUIElement)->Editor?{
        let nodes=walk(host,620,settings:true)
        guard nodes.contains(where:{role($0)=="AXHeading" && ["Appearance","外观","外觀"].contains(label($0))}) else{return nil}
        let modes=["light":["Light","浅色","淺色"],"dark":["Dark","深色"],"system":["System","系统","系統","跟随系统","跟隨系統"]]
        let radios=nodes.filter{role($0)=="AXRadioButton"}
        var choices=[String:AXUIElement](),active=[String](),container:AXUIElement?
        for (key,names) in modes{
            let matches=radios.filter{names.contains(label($0))}
            guard matches.count==1,let radio=matches.first,let outer=parent(radio).flatMap(parent),
                  container==nil || container==outer,let on=value(radio,"AXValue") as? Bool else{return nil}
            choices[key]=radio
            container=outer
            if on{active.append(key)}
        }
        guard active.count==1,let mode=active.first else{return nil}
        for phase in ThemeCode.phases {
            let copyTitles=phase=="light" ? ["Copy Light theme","复制浅色主题","複製淺色主題"]:["Copy Dark theme","复制深色主题","複製深色主題"]
            let titles=phase=="light" ? ["Import Light theme","导入浅色主题","匯入淺色主題"]:["Import Dark theme","导入深色主题","匯入深色主題"]
            let buttons=nodes.filter{role($0)=="AXButton" && copyTitles.contains(label($0))}
            guard buttons.count==1,let copy=buttons.first,let group=parent(copy) else{continue}
            let siblings=children(group)
            let imports=siblings.filter{role($0)=="AXPopUpButton" && titles.contains(value($0,"AXTitle") as? String ?? "")}
            guard imports.count==1,let open=imports.first,
                  siblings.contains(where:{role($0)=="AXHeading" && ["Theme","主题","主題"].contains(label($0))}),
                  mode=="system" || mode==phase else{return nil}
            return Editor(pair:.init(copy:copy,apply:open),phase:phase,mode:mode,choices:choices)
        }
        return nil
    }
    /// Only move the variant selection if the UI has not changed since our
    /// previous action. Restore the original System/Light/Dark choice on exit.
    private func controls(_ phase:String)async throws->Pair{
        guard let root=front(),ThemeCode.phases.contains(phase),board.changeCount==expected else{throw concurrent}
        if originalMode==nil,let pair=buttons(root)?[phase]{return pair}
        guard let now=editor(root),selectedMode==now.mode else{throw concurrent}
        if now.phase==phase{return now.pair}
        guard let target=now.choices[phase] else{throw missing}
        try press(target)
        selectedMode=phase
        for _ in 0..<18{
            try await Task.sleep(nanoseconds:85_000_000)
            guard let root=front(),board.changeCount==expected else{throw concurrent}
            if let next=editor(root),next.phase==phase,next.mode==phase{return next.pair}
        }
        throw missing
    }

    private struct ImportDialog{
        let field,submit,cancel:AXUIElement
        let sample:ThemeCode
    }
    private func importDialog(_ window:AXUIElement,phase:String)->ImportDialog?{
        let nodes=walk(window,140,settings:true)
        let dialogs=nodes.filter{role($0)=="AXGroup" && (value($0,"AXSubrole") as? String)=="AXApplicationDialog"}
        guard dialogs.count==1,let dialog=dialogs.first else{return nil}
        let members=walk(dialog,45,settings:true)
        let inputs=members.filter{["AXTextField","AXSecureTextField","AXTextArea","AXComboBox"].contains(role($0))}
        let imports=members.filter{role($0)=="AXButton" && ["Import theme","导入主题","匯入主題"].contains(label($0))}
        let cancels=members.filter{role($0)=="AXButton" && ["Cancel","取消"].contains(label($0))}
        guard inputs.count==1,let field=inputs.first,role(field)=="AXTextField",
              (value(field,"AXSubrole") as? String) != "AXSecureTextField",
              let sample=value(field,"AXPlaceholderValue") as? String,
              let current=try? ThemeCode(sample,phase:phase),
              imports.count==1,let submit=imports.first,cancels.count==1,let cancel=cancels.first
        else{return nil}
        return .init(field:field,submit:submit,cancel:cancel,sample:current)
    }
    private func readCurrent(_ phase:String,button:AXUIElement)async throws->ThemeCode{
        guard let root=front(),editor(root)?.pair.apply==button,board.changeCount==expected else{throw concurrent}
        try press(button)
        for _ in 0..<18{
            try await Task.sleep(nanoseconds:75_000_000)
            guard let window=front(),board.changeCount==expected else{throw concurrent}
            guard let dialog=importDialog(window,phase:phase) else{continue}
            guard value(dialog.field,"AXValue") as? String=="" else{throw concurrent}
            try press(dialog.cancel)
            for _ in 0..<18{
                try await Task.sleep(nanoseconds:70_000_000)
                guard let window=front(),board.changeCount==expected else{throw concurrent}
                if editor(window)?.phase==phase{
                    if let known=trustedColors.removeValue(forKey:phase),known != dialog.sample{
                        throw Failure("无法核对当前配色。已保留剪贴板和 Codex 设置，请复制普通文字后重试。")
                    }
                    return dialog.sample
                }
            }
            break
        }
        throw missing
    }
    private func importCode(_ code:ThemeCode,button:AXUIElement)async throws{
        guard let root=front(),editor(root)?.pair.apply==button,board.changeCount==expected else{throw concurrent}
        try press(button)
        var pending:ImportDialog?
        defer{
            if let item=pending,let host=front(),let active=importDialog(host,phase:code.phase),
               active.cancel==item.cancel,let text=value(active.field,"AXValue") as? String,
               text.isEmpty || text==code.text{try? press(active.cancel)}
        }
        for _ in 0..<18 {
            try await Task.sleep(nanoseconds:80_000_000)
            guard let host=front(),board.changeCount==expected else{throw concurrent}
            if let dialog=importDialog(host,phase:code.phase){pending=dialog;break}
        }
        guard let dialog=pending,value(dialog.field,"AXFocused") as? Bool==true,
              (value(dialog.field,"AXValue") as? String)=="",
              AXUIElementSetAttributeValue(dialog.field,"AXValue" as CFString,code.text as CFString) == .success
        else{throw Failure("没能核对 Codex 的主题导入框，已停止。")}
        for _ in 0..<16 {
            try await Task.sleep(nanoseconds:85_000_000)
            guard let host=front(),board.changeCount==expected,
                  let current=importDialog(host,phase:code.phase),current.submit==dialog.submit,
                  current.field==dialog.field,value(current.field,"AXValue") as? String==code.text else{throw concurrent}
            if value(current.submit,"AXEnabled") as? Bool==true{
                try press(current.submit)
                for _ in 0..<18{
                    try await Task.sleep(nanoseconds:100_000_000)
                    guard let window=front() else{throw concurrent}
                    if editor(window)?.phase==code.phase{pending=nil;return}
                }
                throw missing
            }
        }
        throw Failure("Codex 没有接受这份外观，请检查主题格式。")
    }
    private func ready(_ root:AXUIElement)->Bool{
        if let modern=editor(root){
            originalMode=modern.mode;selectedMode=modern.mode
            return true
        }
        return buttons(root) != nil
    }
    private func leave() async throws{
        if let mode=originalMode,selectedMode != mode{
            guard let window=front(),let active=editor(window),active.mode==selectedMode,
                  let restore=active.choices[mode] else{
                throw Failure("Codex 窗口已切换，请检查原来的明暗模式。")
            }
            try press(restore)
            for _ in 0..<15{
                try await Task.sleep(nanoseconds:90_000_000)
                if let w=front(),editor(w)?.mode==mode{selectedMode=mode;break}
            }
            guard selectedMode==mode else{throw Failure("请在 Codex 中核对原来的明暗模式。")}
        }
        guard enteredSettings,let root=front() else{return}
        let links=walk(root,340,settings:true).compactMap{ item -> AXUIElement? in
            guard role(item)=="AXStaticText",["Back to app","返回应用","返回 App","返回應用程式"].contains(label(item)),
                  let link=parent(item),role(link)=="AXLink" else{return nil}
            return link
        }
        if links.count==1{try? press(links[0])}
    }

    private func locate()async throws{
        for _ in 0..<20{
            try await Task.sleep(nanoseconds:200_000_000)
            guard let host=front() else{continue}
            let buttons=walk(host,320,settings:false).filter{["AXButton","AXTab","AXLink","AXRadioButton"].contains(role($0))}
            let appearance=buttons.filter{["Appearance","外观","外觀"].contains(label($0))}
            guard appearance.count==1,buttons.contains(where:{["General","常规","通用","一般"].contains(label($0))}) else{continue}
            window=host
            if ready(host){return}
            try press(appearance[0])
            for _ in 0..<12{
                try await Task.sleep(nanoseconds:200_000_000)
                guard let active=front() else{throw concurrent}
                if ready(active){return}
            }
            throw missing
        }
        throw missing
    }
    func copy(_ phase:String)async throws->ThemeCode{
        let pair=try await controls(phase)
        guard front() != nil,board.changeCount==expected else{throw concurrent}
        if dialogOnly{return try await readCurrent(phase,button:pair.apply)}
        try press(pair.copy)
        for _ in 0..<30{
            try await Task.sleep(nanoseconds:60_000_000)
            guard front() != nil else{throw concurrent}
            let count=board.changeCount
            if count != expected,let raw=board.string(forType:.string){
                guard count==board.changeCount,raw.hasPrefix(ThemeCode.prefix) else{throw concurrent}
                expected=count
                return try ThemeCode(raw,phase:phase)
            }
        }
        throw missing
    }
    func apply(_ value:ThemeCode)async throws{
        let pair=try await controls(value.phase)
        if originalMode != nil {
            try await importCode(value,button:pair.apply)
            return
        }
        guard front() != nil,board.changeCount==expected else{throw concurrent}
        board.clearContents()
        guard board.setString(value.text,forType:.string) else{throw concurrent}
        expected=board.changeCount
        guard front() != nil,board.changeCount==expected else{throw concurrent}
        try press(pair.apply)
        try await Task.sleep(nanoseconds:450_000_000)
    }
}
