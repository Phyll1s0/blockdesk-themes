import AppKit

struct WorldSource {
    let name: String
    let url: URL?
    var digest: String?
    var current = false
    var bundled = false
    var worldID: String?
    var components:[String]=[]
    var version:String?
    var recall:WorldRecall?
    var includesBars:Bool{components.contains("bars")}
}

struct WorldEngine {
    struct Info: Decodable {
        struct Role: Decodable { let blocked: Bool }
        let name, digest: String
        let components: [String]
        let available: [String]?
        let roles: [Role]
    }
    private struct Stored: Decodable {
        struct Entry: Decodable {
            let key,name,version,look:String
            let components,selected,targets:[String]
            let updated:Int64
            let native,replace:Bool
            let workspace,asPack:Bool?
            let worldID:String?
        }
        let themes:[Entry]
    }
    struct Reply: Decodable {
        let error, message, transaction: String?
        let codexWarning,googleWarning:String?
        let complete:Bool?
    }
    let resources: URL
    static func bundled(_ bundle: Bundle = .main) -> WorldEngine? {
        guard let resources=bundle.resourceURL,
              FileManager.default.isExecutableFile(atPath:"/usr/bin/python3"),
              FileManager.default.fileExists(atPath:resources.appendingPathComponent("Engine/pack.py").path) else { return nil }
        return WorldEngine(resources:resources)
    }
    var examples:[WorldSource] {
        let names=[("Blockwild-Wayfarer-v4","方块原野 · 行者"), ("orbit-v4","轨道天文台"),
                   ("garden-v4","纸间花园"), ("atelier-v4","黄铜工坊"),
                   ("Starport","七号线 · 星港总站")]
        return names.compactMap { key,title in
            let url=resources.appendingPathComponent("Worlds/\(key).scenepack")
            return FileManager.default.fileExists(atPath:url.path) ? WorldSource(name:title,url:url,bundled:true) : nil
        }
    }

    private func execute<T:Decodable>(_ args:[String]) throws -> T {
        let engine=resources.appendingPathComponent("Engine/pack.py")
        let process=Process(), pipe=Pipe()
        process.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
        process.arguments=["-I","-B",engine.path]+args
        process.standardOutput=pipe
        process.standardError=FileHandle.nullDevice
        process.standardInput=FileHandle.nullDevice
        try process.run()
        let data=pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let decoder=JSONDecoder()
        if process.terminationStatus != 0 {
            let message=(try? decoder.decode(Reply.self,from:data))?.error
            throw Skin.Invalid(message ?? "景匣没能完成操作，请重新打开主题。")
        }
        return try decoder.decode(T.self,from:data)
    }

    func library() throws -> [WorldSource] {
        let list:Stored=try execute(["library","list"])
        let dir=FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Blockdesk Workshop/Themes")
        return list.themes.compactMap { item in
            let key=item.key
            guard item.components.contains("desktop"),key.utf8.count==64,key.allSatisfy({$0.isHexDigit}) else{return nil}
            let file=dir.appendingPathComponent(key+"/theme.scenepack")
            guard file.resolvingSymlinksInPath().path==file.path else{return nil}
            let recall=WorldRecall(key:key,revision:item.updated,components:item.components,selected:item.selected,
                                   targets:item.targets,replace:item.replace,native:item.native,look:item.look,workspace:item.workspace==true,asPack:item.asPack==true)
            return WorldSource(name:item.name,url:file,digest:key,worldID:item.worldID,components:item.components,
                               version:item.version,recall:recall)
        }
    }
    func load(_ source:WorldSource) throws -> WorldTheme {
        guard let url=source.url,url.isFileURL,url.pathExtension.lowercased()=="scenepack" else {
            throw Skin.Invalid("请选择本机的 .scenepack 文件。")
        }
        let fs=FileManager.default
        let dir=fs.temporaryDirectory.appendingPathComponent("SceneWorld-"+UUID().uuidString,isDirectory:true)
        try fs.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer{try? fs.removeItem(at:dir)}
        var args=["world",url.path,dir.path]
        if let expected=source.digest {args += ["--expect",expected]}
        let info:Info=try execute(args)
        return try WorldTheme.read(dir,name:source.bundled ? source.name:info.name,file:url,
                                   digest:info.digest,components:info.available ?? info.components,supported:!info.roles.contains{$0.blocked})
    }
    // The quick switch never authorizes files, other apps, a lock screen,
    // a login item or cleanup. A full import still goes through the importer.
    func activate(_ theme:WorldTheme) throws -> Reply {
        guard let file=theme.file,let digest=theme.digest,theme.supported else {
            throw Skin.Invalid("请先在景匣预览里检查这套主题。")
        }
        return try execute(["use-world",file.path,"--expect",digest])
    }
    func review(_ saved:WorldRecall) throws ->String{
        let pending:WorldRecall.Review=try execute(saved.arguments+["--dry-run"])
        return try saved.confirmation(pending)
    }
    func repeatSelection(_ saved:WorldRecall) throws -> Reply {
        try execute(saved.arguments)
    }
    func undo(_ token:String) throws -> Reply {
        try execute(["undo",token])
    }
}
