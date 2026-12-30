import AppKit
import ApplicationServices
import Foundation

/// Only colors are portable. Copy the user's current type and editor preferences
/// into the desired code, and check both appearances before touching either one.
struct ThemeCode:Equatable{
    static let prefix="codex-theme-v1:"
    static let phases=["light","dark"]
    let text:String
    let phase:String
    private let payload:NSDictionary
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
              Set(theme.keys)==["surface","accent","ink","semanticColors","fonts","contrast","opaqueWindows"],
              ["surface","accent","ink"].allSatisfy({Self.color(theme[$0])}),
              let colors=theme["semanticColors"] as? [String:Any],Set(colors.keys)==["diffAdded","diffRemoved","skill"],
              colors.values.allSatisfy(Self.color),let fonts=theme["fonts"] as? [String:Any],
              Set(fonts.keys)==["ui","code"],fonts.values.allSatisfy(Self.safeName),
              let num=theme["contrast"] as? NSNumber,CFGetTypeID(num) != CFBooleanGetTypeID(),(0...100).contains(num.doubleValue),
              let opaque=theme["opaqueWindows"] as? NSNumber,CFGetTypeID(opaque)==CFBooleanGetTypeID()
        else{throw bad}
        text=raw;self.phase=phase;payload=json as NSDictionary
    }
    static func ==(_ lhs:Self,_ rhs:Self)->Bool{lhs.payload==rhs.payload}
    func painting(_ other:Self)throws->Self{
        guard phase==other.phase,var object=payload as? [String:Any],
              var theme=object["theme"] as? [String:Any],let colors=other.payload["theme"] as? [String:Any]
        else{throw Failure("浅色和深色的目标不一致，已停止。")}
        for key in ["surface","accent","ink","semanticColors"]{theme[key]=colors[key]}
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

/// No keystrokes, generic text inputs or cross-application actions. The only
/// writable control is a recognized Import button in a paired appearance group.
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
    static func sync(_ desired:[String:String]?)async throws->String{
        guard trusted() else{throw Failure("请先允许景匣控制 Codex，或使用手动导入。")}
        let process=try await settings()
        let host=CodexAppearance(process)
        try await host.locate()
        try host.begin()
        defer{host.restoreClipboard()}
        return try await AppearanceTransaction.update(host,desired:desired)
    }
    private let app:NSRunningApplication
    private let ax:AXUIElement
    private var window:AXUIElement?
    private let board=NSPasteboard.general
    private var original:String?
    private var expected:Int = -1
    private let missing=Failure("未能确认两组外观按钮。请打开 Codex 的「设置 → 外观」后重试，或手动导入。")
    private let concurrent=Failure("剪贴板或前台窗口有变化，已停止。")
    private struct Pair {let copy,apply:AXUIElement}
    private init(_ app:NSRunningApplication){
        self.app=app;ax=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax,0.25)
    }
    private func begin()throws{
        let items=board.pasteboardItems ?? []
        let plain=NSPasteboard.PasteboardType.string
        let allowed=Set([plain.rawValue,"NSStringPboardType","public.utf16-external-plain-text"])
        expected=board.changeCount
        if !items.isEmpty{
            guard items.count==1,items[0].types.allSatisfy({allowed.contains($0.rawValue)}),
                  let s=items[0].string(forType:plain),s.utf8.count<=65536 else{
                throw Failure("当前剪贴板含图片、文件或私密内容。已保留剪贴板，稍后可重试。")
            }
            original=s
        }
        guard expected==board.changeCount else{throw concurrent}
    }
    private func restoreClipboard(){
        defer{original=nil}
        guard expected==board.changeCount else{return}
        board.clearContents()
        if let original{board.setString(original,forType:.string)}
    }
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
    private func locate()async throws{
        for _ in 0..<20{
            try await Task.sleep(nanoseconds:200_000_000)
            guard let host=front() else{continue}
            let buttons=walk(host,320,settings:false).filter{["AXButton","AXTab","AXLink","AXRadioButton"].contains(role($0))}
            let appearance=buttons.filter{["Appearance","外观","外觀"].contains(label($0))}
            guard appearance.count==1,buttons.contains(where:{["General","常规","通用","一般"].contains(label($0))}) else{continue}
            window=host
            if self.buttons(host) != nil{return}
            try press(appearance[0])
            for _ in 0..<12{
                try await Task.sleep(nanoseconds:200_000_000)
                guard let active=front() else{throw concurrent}
                if self.buttons(active) != nil{return}
            }
            throw missing
        }
        throw missing
    }
    func copy(_ phase:String)async throws->ThemeCode{
        guard let host=front(),let pair=buttons(host)?[phase],board.changeCount==expected else{throw missing}
        try press(pair.copy)
        for _ in 0..<30{
            try await Task.sleep(nanoseconds:60_000_000)
            guard front() != nil else{throw concurrent}
            let count=board.changeCount
            if count != expected,let raw=board.string(forType:.string){
                let code=try ThemeCode(raw,phase:phase)
                guard count==board.changeCount else{throw concurrent}
                expected=count;return code
            }
        }
        throw missing
    }
    func apply(_ value:ThemeCode)async throws{
        guard let host=front(),let pair=buttons(host)?[value.phase],board.changeCount==expected else{throw missing}
        board.clearContents()
        guard board.setString(value.text,forType:.string) else{throw concurrent}
        expected=board.changeCount
        guard front() != nil,board.changeCount==expected else{throw concurrent}
        try press(pair.apply)
        try await Task.sleep(nanoseconds:450_000_000)
    }
}
