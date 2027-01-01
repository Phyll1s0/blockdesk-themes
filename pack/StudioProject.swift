import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The executable is always the bundled helper. Even pre-import editing passes
// only the verified copy produced in our private preview directory.
enum StudioBridge {
    private final class DiagnosticBuffer:@unchecked Sendable{var text=""}
    static let contents=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/SceneDesktop.app/Contents")
    static func execute(_ arguments:[String],input:Data?=nil)throws->Data {
        let task=Process(),pipe=Pipe(),stdin=Pipe(),errors=Pipe()
        task.executableURL=contents.appendingPathComponent("MacOS/Workshop")
        task.arguments=arguments
        task.standardOutput=pipe;task.standardError=errors
        task.standardInput=input==nil ? FileHandle.nullDevice:stdin
        try task.run()
        // A local signing warning on stderr must never be decoded as JSON.
        let drained=DispatchGroup()
        let diagnostics=DiagnosticBuffer()
        drained.enter()
        DispatchQueue.global().async{
            diagnostics.text=String(decoding:errors.fileHandleForReading.readDataToEndOfFile().suffix(500),as:UTF8.self)
            drained.leave()
        }
        if let data=input{
            defer{try? stdin.fileHandleForWriting.close()}
            try stdin.fileHandleForWriting.write(contentsOf:data)
        }
        let result=pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit();drained.wait()
        guard task.terminationStatus==0 else{
            let error=String(diagnostics.text.split(separator:"\n").last ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            throw Failure(error.isEmpty ? "无法联系内置桌面组件，请确认景匣已完整安装。":error)
        }
        return result
    }
    static func login(_ target:Bool?=nil, run:([String])throws->Data = {try execute($0)})throws->DesktopLogin{
        if let target {
            _=try run(["--login-set",target ? "on":"off"])
        }
        // A second process must agree before the switch reports success.
        let raw=try run(["--login-state"])
        guard let result=DesktopLogin(rawValue:String(decoding:raw,as:UTF8.self)
            .trimmingCharacters(in:.whitespacesAndNewlines)) else{
            throw Failure("无法读取景匣桌面的登录项状态。")
        }
        if let target, result.registered != target{
            throw Failure("登录项状态已变化，请重新核对。")
        }
        return result
    }
    static func read(_ art:DesktopArt)throws->SceneRevision {
        let data=try execute(["--design-read",art.source])
        let snapshot=try SceneRevision.decode(SceneRevision.self,data)
        guard snapshot.id==art.id else{throw Failure("主题已切换，请返回首页重新编辑。")}
        _=try snapshot.design.validated(for:art.skin)
        return snapshot
    }
    static func save(_ revision:SceneRevision,art:DesktopArt)throws->SceneRevision{
        guard revision.id==art.id else{throw Failure("主题已经切换，未覆盖设置。")}
        _=try revision.design.validated(for:art.skin)
        let data=try execute(["--design-write",art.source],input:JSONEncoder().encode(revision))
        let result=try SceneRevision.decode(SceneRevision.self,data)
        guard result.id==revision.id && result.design==revision.design else{throw Failure("设置已写入，但未能核对结果。")}
        return result
    }
}

struct DesktopStatus:Decodable {
    let running,enabled:Bool
    let state:String
    var appVersion,appBuild:String?
    let tuning:DesktopMotion.Tuning
    let themeID:String
    var worldID:String?
    let revision:String
    var barLayers,expectedBarLayers:Int?
    var headerMode:String?
    var layerSummary:String{
        guard let count=barLayers,let total=expectedBarLayers,total>0 else{return ""}
        if count<total{return "   ·   图案缺失 "+String(total-count)+" 张"}
        return "   ·   "+String(count)+" 张上下栏图案"
    }
    static let empty=Self(running:false,enabled:true,state:"正在查看",tuning:.init(),themeID:"",revision:"default")
    static func command(_ action:String?=nil,themeID:String="") throws -> Self {
        if let action{
            let guardID=action=="--motion-on" || action=="--motion-off"
            _=try StudioBridge.execute(guardID && !themeID.isEmpty ? [action,themeID]:[action])
        }
        func probe()throws->Self{
            try JSONDecoder().decode(Self.self,from:StudioBridge.execute(["--motion-status"]))
        }
        var result=try probe()
        for _ in 0..<2 where result.state=="等待响应" && !Task.isCancelled {result=try probe()}
        return result
    }
}

struct DesktopArt:Identifiable {
    let id:String
    let skin:Skin
    let day:NSImage
    let source:String
    // Verified images awaiting import have no persistent journal ID. Keep their
    // exact bytes in memory for preview/export and out of user preferences.
    private(set) var previewBytes=[String:Data]()
    private var previewImages=[String:NSImage]()
    private(set) var previewBars:SceneBars?
    var illustrated:Set<String>{Set(previewBytes.keys)}
    func previewing(_ options:SceneBars?,images:[String:String])throws -> Self{
        guard SceneLayerStore.accepts(images.keys),options?.art==nil else{throw Failure("图案名称异常。")}
        var value=self
        value.previewBars=options?.portable
        for (slot,path) in images{
            let url=URL(fileURLWithPath:path)
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink==false,(info.fileSize ?? 4194305)<=4194304 else{
                throw Failure("图案已变动，请重新打开主题。")
            }
            let bytes=try Data(contentsOf:url)
            guard let image=SceneLayerStore.decode(bytes) else{throw Failure("无法读取主题中的上下栏图案。")}
            value.previewBytes[slot]=bytes;value.previewImages[slot]=image
        }
        return value
    }
    func previewSkin(_ design:SceneDesign)->Skin{
        var skin=design.rendering(self.skin)
        skin.barImages.merge(previewImages){_,new in new}
        if let previewBars{skin.appearance.bars=(skin.appearance.bars ?? SceneBars()).overlay(previewBars)}
        return skin
    }
    var name:String{skin.name}
    var night:NSImage?{skin.nightImage}
    var installed:Bool{source=="active"}
    init(skin:Skin,source:String)throws{
        self.skin=skin;self.source=source
        id=SceneRevision.key(for:skin)
        if let im=skin.customImage{day=im}
        else if let im=NSImage(contentsOf:StudioBridge.contents.appendingPathComponent("Resources/"+(skin.modern ? "Orbit.png":"Workshop.png"))){
            day=im
        }else{throw Failure("找不到这套桌面的底图。")}
    }
    init(file:URL)throws{try self.init(skin:Skin.read(file),source:file.path)}
    static let sample:Self?={
        guard let file=Bundle.main.url(forResource:"Tidal-Radio",withExtension:"blockskin") else{return nil}
        return try? Self(file:file)
    }()
    static func read()throws->Self{
        guard SkinStore.hasSelection else{
            guard let sample else{throw Failure("内置示例不完整，请打开自己的主题包或重新安装景匣。")}
            return sample
        }
        if let skin=SkinStore.get(){return try Self(skin:skin,source:"active")}
        let url=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Blockdesk Workshop/Skins/Active.blockskin")
        if let info=try? url.resourceValues(forKeys:[.fileSizeKey,.isSymbolicLinkKey,.isRegularFileKey]),
           info.fileSize==4,info.isSymbolicLink==false,info.isRegularFile==true,
           (try? Data(contentsOf:url))==Data("tape".utf8) {
            let local=StudioBridge.contents.appendingPathComponent("Resources/Sixth.blockskin")
            return try Self(skin:Skin.read(local),source:"active")
        }
        throw Failure("无法读取当前桌面，请重新选择主题。")
    }
}

// A desktop-only copy never contains system paths, login preferences, extension
// code or the rest of the user's installation. The original pack stays intact.
enum SceneExport {
    static func portable(_ design:SceneDesign,art:DesktopArt)throws->Data{
        _=try design.validated(for:art.skin)
        let colors=design.colors
        struct Zone:Encodable{let action:LakeItem;let rect:[CGFloat]}
        struct Recipe:Encodable{
            let format="blockdesk.skin/1"
            let name,scene,material:String
            let png,nightPng:String?
            let appearance:SceneAppearance
            let palette:[String:String]
            let hotspots:[Zone]
        }
        let source=try? JSONSerialization.jsonObject(with:art.skin.source) as? [String:Any]
        var day=source?["png"] as? String
        if !art.skin.modern{
            let png=StudioBridge.contents.appendingPathComponent("Resources/Workshop.png")
            day=try Data(contentsOf:png).base64EncodedString()
        }
        let palette=["base":colors.base,"surface":colors.surface,"accent":colors.accent,
                     "signal":colors.signal,"ink":colors.ink].mapValues(SceneColors.hex)
        let zones=design.zones.map{Zone(action:$0.action,rect:[$0.x,$0.y,$0.w,$0.h])}
        var appearance=design.appearance
        appearance.bars=appearance.bars?.portable
        let recipe=Recipe(name:art.name,scene:day==nil ? "orbit":"embedded",material:design.tape ? "tape":"alloy",
                          png:day,nightPng:source?["nightPng"] as? String,appearance:appearance,
                          palette:palette,hotspots:zones)
        // JSONEncoder's shortest round-tripping doubles keep shared edges
        // exact when both the Python and Swift readers validate the result.
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys,.withoutEscapingSlashes]
        let data=try encoder.encode(recipe)
        _=try Skin.parse(data)
        return data
    }
    // The desktop editor previews incoming layers over local defaults. When
    // explicitly exporting local edits, use the saved version of matching slots.
    static func artwork(_ design:SceneDesign,art:DesktopArt,in root:URL,preferInstalled:Bool=false)throws->URL?{
        let installed=design.appearance.bars ?? SceneBars()
        let bars=preferInstalled ? (art.previewBars ?? SceneBars()).overlay(installed):installed.overlay(art.previewBars)
        if bars != SceneBars() || !art.previewBytes.isEmpty{
            let json=root.appendingPathComponent("bars.json")
            var recipe=[String:Any]()
            if let portable=bars.portable{
                recipe=try JSONSerialization.jsonObject(with:JSONEncoder().encode(portable)) as? [String:Any] ?? [:]
            }
            var originals=art.previewBytes
            if let installed=bars.art{
                guard bars.valid else{throw Failure("图案记录异常。")}
                for (slot,ref) in installed where preferInstalled || originals[slot]==nil{originals[slot]=try SceneLayerStore.bytes(ref)}
            }
            if !originals.isEmpty{
                guard SceneLayerStore.accepts(originals.keys) else{throw Failure("单独指定的应用图标超过 24 张。")}
                recipe["art"]=originals.keys.sorted()
                for (slot,data) in originals{
                    try data.write(to:root.appendingPathComponent("bar-"+slot+".png"),options:.withoutOverwriting)
                }
            }
            try JSONSerialization.data(withJSONObject:recipe,options:.sortedKeys).write(to:json,options:.withoutOverwriting)
            return json
        }
        return nil
    }
    static func create(_ design:SceneDesign,art:DesktopArt,url:URL)throws{
        let fs=FileManager.default
        guard url.isFileURL,url.pathExtension=="scenepack",!fs.fileExists(atPath:url.path) else{
            throw Failure("请选择新的 .scenepack 文件名，原包会保留。")
        }
        let root=fs.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fs.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer{try? fs.removeItem(at:root)}
        let desktop=root.appendingPathComponent("scene.blockskin")
        var portableDesign=design
        var args=["create",url.path,"--id","desktop-"+art.id.prefix(16),"--name",art.name,
                  "--license","local-only","--desktop",desktop.path]
        if let json=try artwork(design,art:art,in:root){
            args+=["--bars",json.path];portableDesign.appearance.bars=nil
        }
        try portable(portableDesign,art:art).write(to:desktop,options:.withoutOverwriting)
        _=try run(args)
    }
}

// One history entry per gesture. Continuous slider and drag changes are
// coalesced while the preview remains live.
struct SceneDraft {
    private(set) var value:SceneDesign
    private(set) var previous:[SceneDesign]=[]
    private(set) var following:[SceneDesign]=[]
    private var origin:SceneDesign?
    init(_ design:SceneDesign){value=design}
    var canUndo:Bool{!previous.isEmpty}
    var canRedo:Bool{!following.isEmpty}
    mutating func begin(){if origin==nil{origin=value}}
    mutating func replace(_ design:SceneDesign){
        guard design != value else{return}
        if origin==nil{record(value)}
        value=design
    }
    private mutating func record(_ design:SceneDesign){
        previous.append(design)
        if previous.count>60{previous.removeFirst()}
        following.removeAll()
    }
    mutating func finish(){
        if let start=origin,start != value{record(start)}
        origin=nil
    }
    mutating func undo(){
        finish()
        guard let entry=previous.popLast() else{return}
        following.append(value);value=entry
    }
    mutating func redo(){
        finish()
        guard let entry=following.popLast() else{return}
        previous.append(value);value=entry
    }
}
