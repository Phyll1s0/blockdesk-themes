import AppKit

/// Private pins stay intact when the user opts into mirroring native pins.
/// A running copy wins over the stored path when an app is moved.
final class LakeCatalog {
    private struct Pin: Codable {
        let id: String
        let url: URL
        let title: String
    }

    private static let key = "workshop.shelf.pins.v1"
    private let settings: UserDefaults
    private let workspace = NSWorkspace.shared
    private var pins: [Pin] = []
    private var nativePins:[Pin]?
    private static let names = [
        "com.openai.chat":"ChatGPT", "com.google.Chrome":"Chrome",
        "com.todesk.business.client":"ToDesk 企业主控", "com.tencent.WeWorkMac":"企业微信",
        "com.microsoft.VSCode":"VS Code", "com.apple.finder":"访达", "com.tencent.xinWeChat":"微信",
        "com.apple.clock":"时钟", "com.apple.Terminal":"终端", "com.apple.Notes":"备忘录", "com.apple.mail":"邮件",
        "com.apple.Music":"音乐", "com.apple.Photos":"照片", "com.apple.Preview":"预览",
        "com.apple.reminders":"提醒事项", "com.apple.freeform":"无边记",
        "com.apple.systempreferences":"系统设置", "com.apple.ScreenContinuity":"iPhone 镜像"
    ]

    init(defaults: UserDefaults = .standard) {
        settings = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? JSONDecoder().decode([Pin].self, from: data) {
            pins = stored
        } else {
            pins = initialPins()
        }
    }

    private func title(_ id: String, _ url: URL, _ fallback: String?) -> String {
        if let value = Self.names[id] { return value }
        let raw = fallback ?? FileManager.default.displayName(atPath: url.path)
        return raw.hasSuffix(".app") ? String(raw.dropLast(4)) : raw
    }

    private func identify(_ url: URL, name: String? = nil) -> Pin? {
        guard url.isFileURL else { return nil }
        let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
        guard canonical.pathExtension.lowercased() == "app",
              let bundle = Bundle(url: canonical), let exec = bundle.executableURL,
              FileManager.default.isExecutableFile(atPath: exec.path) else { return nil }
        let id = bundle.bundleIdentifier ?? "path:" + canonical.path
        guard id != Bundle.main.bundleIdentifier, id != "studio.blockdesk.workshop" else { return nil }
        return Pin(id: id, url: canonical, title: title(id, canonical, name))
    }

    private func resolved(_ id: String, url: URL?, name: String? = nil) -> Pin? {
        if let url = url, let pin = identify(url, name: name), (id.isEmpty || pin.id == id) {
            return pin
        }
        guard !id.isEmpty, !id.hasPrefix("path:"),
              let location = workspace.urlForApplication(withBundleIdentifier: id),
              let pin = identify(location, name: name), pin.id == id else { return nil }
        return pin
    }

    func mirror(_ tiles:[[String:Any]]?) {
        nativePins=tiles.map{initialPins(native:$0)}
    }
    func candidate(_ url:URL)throws->LakeApp {
        var target=url
        if url.isFileURL,(try? url.resourceValues(forKeys:[.isAliasFileKey]).isAliasFile)==true{
            target=try URL(resolvingAliasFileAt:url,options:[.withoutUI,.withoutMounting])
        }
        guard let pin=identify(target) else{
            throw NSError(domain:"LakeCatalog",code:1,userInfo:[NSLocalizedDescriptionKey:"请选择可运行的 Mac 应用程序。"])
        }
        return LakeApp(id:pin.id,title:pin.title,url:pin.url,isRunning:false,pinned:false,active:false)
    }
    private func initialPins(native:[[String:Any]]?=nil) -> [Pin] {
        let tiles = native ?? (UserDefaults.standard.persistentDomain(forName: "com.apple.dock")?["persistent-apps"] as? [[String:Any]] ?? [])
        var result = [Pin]()
        func include(_ id: String, url: URL? = nil, name: String? = nil) {
            guard !result.contains(where: { $0.id == id }),
                  let pin = resolved(id, url: url, name: name),
                  !result.contains(where: { $0.id == pin.id }) else { return }
            result.append(pin)
        }
        if native != nil {include("com.apple.finder")}
        else{for id in settings.stringArray(forKey:"PreferredApplications") ?? [] { include(id) }}
        for tile in tiles {
            guard let data = tile["tile-data"] as? [String: Any] else { continue }
            let locator = data["file-data"] as? [String: Any]
            let path = locator?["_CFURLString"] as? String
            include(data["bundle-identifier"] as? String ?? "", url: path.flatMap { URL(string: $0) },
                    name: data["file-label"] as? String)
        }
        include("com.apple.finder")
        if native==nil {for id in settings.stringArray(forKey:"AdditionalApplications") ?? [] { include(id) }}
        return result
    }

    private func record(_ process: NSRunningApplication) -> Pin? {
        guard !process.isTerminated, process.processIdentifier != getpid(),
              let url = process.bundleURL ?? process.executableURL else { return nil }
        let id = process.bundleIdentifier ?? "path:" + url.resolvingSymlinksInPath().path
        guard id != Bundle.main.bundleIdentifier, id != "studio.blockdesk.workshop" else { return nil }
        return Pin(id: id, url: url, title: title(id, url, process.localizedName))
    }

    func list() -> [LakeApp] {
        var live = [String: Pin](), regular = [String]()
        let front = workspace.frontmostApplication.flatMap(record)?.id
        for process in workspace.runningApplications {
            guard let app = record(process) else { continue }
            if process.activationPolicy == .regular && !regular.contains(app.id) { regular.append(app.id) }
            if live[app.id] == nil || process.isActive { live[app.id] = app }
        }
        var result = [LakeApp](), seen = Set<String>()
        for pin in nativePins ?? pins {
            let app = live[pin.id]
            var url = app?.url ?? pin.url
            if app == nil && !FileManager.default.fileExists(atPath: url.path) {
                guard let relocated = resolved(pin.id, url: nil) else { continue }
                url = relocated.url
            }
            guard seen.insert(pin.id).inserted else { continue }
            result.append(LakeApp(id: pin.id, title: pin.title, url: url, isRunning: app != nil,
                                  pinned: true, active: pin.id == front))
        }
        for id in regular {
            guard seen.insert(id).inserted, let app = live[id] else { continue }
            result.append(LakeApp(id: id, title: app.title, url: app.url, isRunning: true,
                                  pinned: false, active: id == front))
        }
        return result
    }

    /// Build a shallow local inventory. Never scan arbitrary user folders or
    /// accept a launch target from an imported theme. Moved, running and
    /// pinned apps can supplement the standard Applications folders.
    func inventory() -> [LakeApp] {
        let live = list()
        var result = [String:LakeApp]()
        let fs = FileManager.default
        func include(_ url: URL) {
            guard let item = identify(url), result[item.id] == nil else { return }
            let state = live.first { $0.id == item.id }
            result[item.id] = LakeApp(id:item.id,title:item.title,url:item.url,
                                     isRunning:state?.isRunning ?? false,pinned:state?.pinned ?? false,
                                     active:state?.active ?? false)
        }
        func browse(_ dir: URL, nested: Bool) {
            let keys: [URLResourceKey] = [.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey]
            guard let files = try? fs.contentsOfDirectory(at:dir, includingPropertiesForKeys:keys,
                                                          options:.skipsHiddenFiles) else { return }
            for file in files {
                if file.pathExtension.lowercased() == "app" { include(file); continue }
                guard !nested, let attrs = try? file.resourceValues(forKeys:Set(keys)),
                      attrs.isDirectory == true, attrs.isPackage != true,
                      attrs.isSymbolicLink != true else { continue }
                browse(file,nested:true)
            }
        }
        for app in live { include(app.url) }
        for dir in [URL(fileURLWithPath:"/Applications"),URL(fileURLWithPath:"/System/Applications"),
                    fs.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] {
            browse(dir,nested:false)
        }
        for id in ["com.apple.finder","com.apple.Safari","com.openai.codex"] {
            if result[id] == nil, let url=workspace.urlForApplication(withBundleIdentifier:id) { include(url) }
        }
        return Array(result.values)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(pins) { settings.set(data, forKey: Self.key) }
    }

    func pin(_ app: LakeApp) {
        guard !pins.contains(where: { $0.id == app.id }),
              let p = identify(app.url, name: app.title), p.id == app.id else { return }
        pins.append(p)
        save()
    }

    func unpin(_ app: LakeApp) {
        pins.removeAll { $0.id == app.id }
        save()
    }

    func move(_ app: LakeApp, by delta: Int) {
        guard let index = pins.firstIndex(where: { $0.id == app.id }) else { return }
        let dest = min(pins.count - 1, max(0, index + delta))
        guard dest != index else { return }
        let pin = pins.remove(at: index)
        pins.insert(pin, at: dest)
        save()
    }

    func reset() {
        settings.removeObject(forKey: Self.key)
        pins = initialPins()
    }

    func add(_ url: URL) throws {
        let app=try candidate(url)
        let pin=Pin(id:app.id,url:app.url,title:app.title)
        if let index = pins.firstIndex(where: { $0.id == pin.id }) { pins[index] = pin }
        else { pins.append(pin) }
        save()
    }

    func running(_ app: LakeApp) -> [NSRunningApplication] {
        workspace.runningApplications.filter { record($0)?.id == app.id }.sorted {
            if $0.isActive != $1.isActive { return $0.isActive }
            return $0.bundleURL == app.url && $1.bundleURL != app.url
        }
    }

    func launch(_ app: LakeApp, onFailure: @escaping (String) -> Void) {
        let process = running(app).first
        if let process = process, process.isHidden { process.unhide() }
        // Sending a normal reopen also asks the app to present a minimized
        // window. Never execute bare binaries, scripts or arbitrary arguments.
        guard let pin = resolved(app.id, url: process?.bundleURL ?? app.url) else {
            if process?.activate(options: []) != true {
                onFailure("无法找到“" + app.title + "”，请在工具栏中重新选择应用。")
            }
            return
        }
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        options.createsNewApplicationInstance = false
        options.allowsRunningApplicationSubstitution = true
        workspace.openApplication(at: pin.url, configuration: options) { _, error in
            guard let error = error else { return }
            DispatchQueue.main.async {
                if process?.activate(options: []) != true { onFailure(error.localizedDescription) }
            }
        }
    }
}
