import Foundation
import CryptoKit

struct ChromeExport: Identifiable {
    let id: String
    let name: String
}

enum ChromePart: String, CaseIterable, Identifiable {
    case theme, newtab, google = "google-site"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .theme: return "标签栏主题"
        case .newtab: return "新标签页"
        case .google: return "Google 外观"
        }
    }
    var icon: String {
        switch self {
        case .theme: return "macwindow"
        case .newtab: return "plus.rectangle.on.rectangle"
        case .google: return "magnifyingglass"
        }
    }
    var summary: String {
        switch self {
        case .theme: return "更换当前主题，调整标签栏和工具栏配色"
        case .newtab: return "替换新标签页，搜索时将关键词发给 Google"
        case .google: return "可选，需允许在 www.google.com 应用样式"
        }
    }
    func folder(in root: URL) -> URL { root.appendingPathComponent(rawValue, isDirectory:true) }
}

enum ChromePage: String {
    case extensions = "chrome://extensions/"
    case status = "chrome://extensions-internals/"
    case newTab = "chrome://newtab/"
    var url: URL { URL(string:rawValue)! }
}

enum ChromeFooter {
    static let footer="chrome://newtab-footer/"
    static let panel="chrome://customize-chrome-side-panel.top-chrome/"
    static let openNames=["Customize Chrome","自定义 Chrome","自訂 Chrome"]
    static let switchNames=["Show footer on new tab page","在“新标签页”页面上显示页脚","在新标签页上显示页脚","在新分頁中顯示頁尾"]
    static let manual="在 Chrome 新标签页右键点底栏，选择隐藏页脚。也可在「自定义 Chrome → 页脚」里关闭。"

    // A local unpacked extension without a manifest key has a path-based ID.
    // Only act if the active page is this export's own new-tab extension.
    static func extensionID(in root:URL) -> String {
        extensionID(for:ChromePart.newtab.folder(in:root))
    }
    static func extensionID(for folder:URL)->String {
        let path=folder.path
        let digest=SHA256.hash(data:Data(path.utf8))
        let letters=digest.prefix(16).flatMap{ [97+($0 >> 4),97+($0 & 15)] }
        return String(decoding:letters,as:UTF8.self)
    }
    static func page(in root:URL) -> String {
        "chrome-extension://"+extensionID(in:root)+"/index.html"
    }
    // The combined Google extension has a different location and entry file
    // from an exported static theme. Never accept a wildcard extension URL.
    static func syncedPage(in folder:URL) -> String {
        "chrome-extension://"+extensionID(for:folder)+"/tab.html"
    }
    static func checked(_ value:Any?) -> Bool? {
        let raw=(value as? NSNumber)?.stringValue ?? (value as? String)
        switch raw {
        case "1","true": return true
        case "0","false": return false
        default: return nil
        }
    }
}

// Only a fresh success signal can finish an installation. The file chooser
// also disappears on Cancel, and old toasts can survive the next drag.
struct ChromeInstallEvidence: Equatable {
    var hasNewTab=false
    var loaded=false
    var installedTheme=false

    mutating func observe(_ text:String, id:String) {
        if text.split(whereSeparator: { $0.isWhitespace || $0==":" || $0=="：" }).contains(Substring(id)) {
            hasNewTab=true
        }
        if ["Extension loaded","已加载扩展程序","扩展程序已加载","已載入擴充功能"].contains(text) {
            loaded=true
        }
        observeTheme(text)
    }
    mutating func observeTheme(_ text:String) {
        if text.contains("景匣 · 标签栏") &&
            ["Installed theme","已安装主题","已安裝主題","已安装背景主题"].contains(where:text.hasPrefix) {
            installedTheme=true
        }
    }
}

struct ChromeFooterTrigger {
    enum Source:Equatable {
        case assisted(ChromePart), drag(ChromePart), manager
    }
    let source:Source
    var watchesTheme:Bool { source != .assisted(.newtab) && source != .drag(.newtab) }
    private let alreadyPresent:Bool
    private var previous:ChromeInstallEvidence
    private var receivedLoad=false
    private var finished=false
    init?(_ source:Source, enabled:Bool, before:ChromeInstallEvidence) {
        guard enabled,source != .assisted(.google),source != .drag(.google) else{return nil}
        self.source=source
        previous=before
        alreadyPresent=before.hasNewTab
    }
    mutating func completed(_ current:ChromeInstallEvidence) -> Bool {
        guard !finished else{return false}
        defer{previous=current}
        if current.loaded && !previous.loaded {receivedLoad=true}
        let installedTheme=current.hasNewTab && current.installedTheme && !previous.installedTheme
        switch source {
        case .assisted(.newtab):
            finished=current.hasNewTab && (receivedLoad || !alreadyPresent)
        case .drag(.newtab):
            finished=current.hasNewTab && !alreadyPresent
        case .assisted(.theme),.drag(.theme):
            finished=installedTheme
        case .manager:
            // Turning developer mode on can reveal an existing ID. Require
            // an actual load notification as well on the general entry point.
            finished=installedTheme || (receivedLoad && current.hasNewTab && !alreadyPresent)
        default:break
        }
        return finished
    }
}

enum ChromeStatus: String {
    case enabled = "已启用", disabled = "已停用", stopped = "已停止", blocked = "已阻止"
    case notFound = "未检测到", unknown = "未核实", pending = "待确认"

    // Decode only the fields used to identify an unpacked component. Discard the
    // diagnostic page immediately. An unsupported registry is never a success.
    private struct Entry: Decodable {
        let location, path, type, registry_status: String
        let version:String?
    }
    static func extensionState(_ text:String,folder:URL,version:String?=nil)->ChromeStatus{
        guard text.utf8.count<=4_000_000,
              let rows=try? JSONDecoder().decode([Entry].self,from:Data(text.utf8)),!rows.isEmpty else{return .unknown}
        let hits=rows.filter{$0.path==folder.path}
        guard hits.count==1,let row=hits.first,row.location=="UNPACKED",row.type=="TYPE_EXTENSION" else{
            return hits.isEmpty ? .notFound:.unknown
        }
        if row.registry_status=="ENABLED",let version,row.version != version{return .pending}
        switch row.registry_status{
        case "ENABLED":return .enabled
        case "DISABLED":return .disabled
        case "TERMINATED":return .stopped
        case "BLOCKED","BLOCKLISTED":return .blocked
        default:return .unknown
        }
    }
    static func read(_ text: String, root: URL) -> [ChromePart:ChromeStatus]? {
        guard text.utf8.count <= 4_000_000,
              let rows = try? JSONDecoder().decode([Entry].self, from:Data(text.utf8)),
              !rows.isEmpty else { return nil }
        var result: [ChromePart:ChromeStatus] = [:]
        for part in ChromePart.allCases {
            let path = part.folder(in:root).path
            let hits = rows.filter { $0.path == path }
            guard hits.count == 1, let row = hits.first, row.location == "UNPACKED",
                  row.type == (part == .theme ? "TYPE_THEME" : "TYPE_EXTENSION") else {
                result[part] = hits.isEmpty ? .notFound : .unknown
                continue
            }
            switch row.registry_status {
            case "ENABLED": result[part] = .enabled
            case "DISABLED": result[part] = .disabled
            case "TERMINATED": result[part] = .stopped
            case "BLOCKED", "BLOCKLISTED": result[part] = .blocked
            default: result[part] = .unknown
            }
        }
        return result
    }
}
