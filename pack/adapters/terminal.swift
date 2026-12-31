// Terminal stores the URL bookmark inside an NSKeyedArchiver NSData object.
// Keep shell commands and fonts in the user's own preferences, never in a pack.
import AppKit
import ImageIO
import CryptoKit

typealias Row = [String: Any]
typealias Profiles = [String: Row]
let fm = FileManager.default
let domain = "com.apple.Terminal" as CFString
let user = kCFPreferencesCurrentUser, host = kCFPreferencesAnyHost
let settings = "Window Settings", bookmark = "BackgroundImageBookmark"
let selectors = ["Default Window Settings", "Startup Window Settings"]
let maxBytes = 32 * 1024 * 1024

struct Failure: Error {
    let message: String
    init(_ why: String) { message = why }
}
func check(_ ok: Bool, _ why: String) throws {
    if !ok { throw Failure(why) }
}
func same(_ a: Row, _ b: Row) -> Bool { NSDictionary(dictionary: a).isEqual(to: b) }
func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format:"%02x",$0) }.joined() }
func encode(_ row: Row) throws -> Data {
    // XML property lists give a stable key order, unlike binary property lists.
    try PropertyListSerialization.data(fromPropertyList: row, format: .xml, options: 0)
}
func loadPlist(_ path: URL) throws -> Row {
    guard let row = try PropertyListSerialization.propertyList(from: Data(contentsOf: path), format:nil) as? Row
    else { throw Failure("无法读取终端设置。") }
    return row
}
func png(_ url: URL) throws -> Data {
    let info = try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
    try check(url.isFileURL && info.isRegularFile == true && info.isSymbolicLink != true &&
              (info.fileSize ?? Int.max) <= maxBytes, "终端背景必须是 32 MiB 以内的本地图片。")
    let bytes = try Data(contentsOf:url)
    guard bytes.count <= maxBytes, let image = CGImageSourceCreateWithData(bytes as CFData,nil),
          (CGImageSourceGetType(image) as String?) == "public.png", CGImageSourceGetCount(image) == 1,
          let props = CGImageSourceCopyPropertiesAtIndex(image,0,nil) as? Row,
          let w = props["PixelWidth"] as? Int, let h = props["PixelHeight"] as? Int,
          (1...8192).contains(w), (1...8192).contains(h), w*h <= 32_000_000,
          CGImageSourceCreateImageAtIndex(image,0,nil) != nil
    else { throw Failure("终端背景需要可读取的静态 PNG。") }
    return bytes
}
func archive(_ object: NSObject) throws -> Data {
    try NSKeyedArchiver.archivedData(withRootObject:object, requiringSecureCoding:true)
}
func rgb(_ value:Int) -> NSColor {
    NSColor(srgbRed: CGFloat(value>>16)/255, green:CGFloat((value>>8)&255)/255,
            blue: CGFloat(value&255)/255, alpha:1)
}

struct Style {
    let bytes: Data
    let colors: [String:Int]
    init(_ args:[String]) throws {
        bytes = try png(URL(fileURLWithPath:args[0]))
        let values = try args.dropFirst().map { value -> Int in
            guard value.first == "#", value.count == 7, value.dropFirst().allSatisfy({$0.isHexDigit}),
                  let n = Int(value.dropFirst(),radix:16) else { throw Failure("终端颜色无效。") }
            return n
        }
        let fg=values[0], bg=values[1], cursor=values[2]
        var palette = [
            "Background":bg, "Text":fg, "TextBold":fg == 0xe0e8f4 ? 0xf2f7ff : fg,
            "Cursor":cursor, "Selection":0x28476e, "ANSIBlack":0x556379, "ANSIRed":0xd2b3dc,
            "ANSIGreen":0x86c9ca, "ANSIYellow":0xbccff2, "ANSIBlue":0x82aff9,
            "ANSIMagenta":0xb0abed, "ANSICyan":0x93d5f2, "ANSIWhite":0xd5deed,
            "ANSIBrightBlack":0x8193ad, "ANSIBrightRed":0xe7c6ec, "ANSIBrightGreen":0xaadeda,
            "ANSIBrightYellow":0xdce8ff, "ANSIBrightBlue":0xa5ceff, "ANSIBrightMagenta":0xd3c5fe,
            "ANSIBrightCyan":0xbce9ff, "ANSIBrightWhite":0xf4f9ff
        ]
        // A light background needs darker ANSI text and a lighter selection.
        if rgb(bg).brightnessComponent > 0.65 {
            palette["Selection"] = 0xb7d4f6
            for (key,value) in palette where key.hasPrefix("ANSI") {
                palette[key] = (value >> 1) & 0x7f7f7f
            }
        }
        colors=palette
    }

    func matches(_ row:Row) -> Bool {
        guard row["BackgroundImagePath"] == nil, let outer=row[bookmark] as? Data,
              outer.starts(with:Data("bplist".utf8)),
              let inner=try? NSKeyedUnarchiver.unarchivedObject(ofClass:NSData.self,from:outer) as Data?,
              inner.starts(with:Data("book".utf8)) else {return false}
        var stale=false
        guard let file=try? URL(resolvingBookmarkData:inner,options:[.withoutUI,.withoutMounting],
                                bookmarkDataIsStale:&stale), !stale, file.isFileURL,
              (try? png(file)) == bytes else{return false}
        for (key,value) in colors {
            guard let data=row[key+"Color"] as? Data,
                  let c=try? NSKeyedUnarchiver.unarchivedObject(ofClass:NSColor.self,from:data)?.usingColorSpace(.sRGB)
            else {return false}
            let actual=(Int((c.redComponent*255).rounded()) << 16) |
                (Int((c.greenComponent*255).rounded()) << 8) | Int((c.blueComponent*255).rounded())
            if actual != value || c.alphaComponent != 1 {return false}
        }
        return true
    }

    // Compare every inherited setting, including the user's shell command.
    // Only keys written by makeProfile may differ between two source styles.
    func canReuse(_ profile:Row, for base:Row) -> Bool {
        var written=Set(colors.keys.map{$0+"Color"})
        written.formUnion(["name","type","BackgroundImagePath",bookmark,"CursorType",
                           "BackgroundBlur","DisableANSIColor","UseBrightBold"])
        func inherited(_ row:Row)->Row {row.filter{!written.contains($0.key)}}
        return same(inherited(profile),inherited(base)) && matches(profile)
    }

    func makeProfile(_ base:Row, name:String, image:URL) throws -> Row {
        var row=base
        row["name"]=name
        row["type"]=settings
        row["BackgroundImagePath"]=nil
        row[bookmark]=try archive(NSMutableData(data:try image.bookmarkData()))
        for (key,value) in colors {row[key+"Color"]=try archive(rgb(value))}
        row["CursorType"]=0
        row["BackgroundBlur"]=0.0
        row["DisableANSIColor"]=false
        row["UseBrightBold"]=true
        try check(matches(row), "未能验证终端图片链接或颜色。")
        return row
    }
}

// A reused profile belongs to an earlier transaction. Undo may switch away
// from it but only its original transaction can remove it.
struct TerminalJournal {
    let id:String
    let old,selected,hashes:[String:String]
    let hadProfiles:Bool
    let owner:String
    var reused:Bool {owner != id}

    init(_ backup:URL, token:String) throws {
        let record=try loadPlist(backup.appendingPathComponent("terminal/Restore.plist"))
        guard let id=record["token"] as? String, UUID(uuidString:id) != nil,
              token.isEmpty || token == id,
              let old=record["old"] as? [String:String],Set(old.keys).isSubset(of:Set(selectors)),
              let hashes=record["added"] as? [String:String],
              let selected=record["selected"] as? [String:String],
              let had=record["hadProfiles"] as? Bool,
              Set(selected.keys)==Set(selectors),Set(selected.values)==Set(hashes.keys)
        else {throw Failure("终端备份与导入记录不匹配。")}
        let owner=record["owner"] as? String ?? id
        let prefix="景匣 · "+String(owner.prefix(8))
        guard UUID(uuidString:owner) != nil,record["owner"]==nil || record["owner"] is String,
              hashes.keys.allSatisfy({$0==prefix || $0==prefix+" · 启动"})
        else {throw Failure("终端备份中的配置名称无效。")}
        self.id=id;self.owner=owner;self.old=old;self.selected=selected
        self.hashes=hashes;self.hadProfiles=had
    }
}

struct Store {
    // A fixture explicitly supplied by the self-test cannot access live preferences.
    let fixture: URL?
    func read() throws -> Row {
        if let fixture {return try loadPlist(fixture)}
        try check(CFPreferencesSynchronize(domain,user,host),"终端偏好设置不可读。")
        var result=Row()
        for key in selectors+[settings] {result[key]=CFPreferencesCopyValue(key as CFString,domain,user,host)}
        return result
    }
    func save(_ after:Row, previous:Row) throws {
        try check(same(try read(),previous),"终端设置刚有变化，请重新预览。")
        if let fixture {
            try encode(after).write(to:fixture,options:.atomic)
        } else {
            let absent=(selectors+[settings]).filter{after[$0]==nil}
            CFPreferencesSetMultiple(after as CFDictionary,absent as CFArray,domain,user,host)
        }
        try check(same(try read(),after),"终端未能保存设置，请检查本机恢复记录。")
    }
    func reusable(_ style:Style,_ candidates:[(URL,String)],ids:[String],profiles:Profiles) throws -> TerminalJournal? {
        for (folder,token) in candidates {
            let item=try TerminalJournal(folder,token:token)
            guard !item.reused,Set(ids).count==item.hashes.count else{continue}
            let valid=try zip(selectors,ids).allSatisfy { key,id in
                guard let name=item.selected[key],let profile=profiles[name],let base=profiles[id],
                      digest(try encode(profile))==item.hashes[name] else{return false}
                return style.canReuse(profile,for:base)
            }
            if valid {return item}
        }
        return nil
    }
    func prepare(_ style:Style, backup:URL?, candidates:[(URL,String)]=[]) throws -> Row {
        let before=try read()
        let profiles=before[settings] as? Profiles ?? [:]
        try check(before[settings]==nil || before[settings] is Profiles,
                  "当前终端设置无法识别，未做改动。")
        let ids=selectors.map{before[$0] as? String ?? before[selectors[0]] as? String ?? "Basic"}
        // Pausing an originally empty Terminal store unsets the selectors,
        // but preserves the user's reusable profiles. The implicit Basic
        // selector still means the system template, even in a nonempty store.
        var sources=profiles
        if profiles["Basic"]==nil && ids.contains("Basic") &&
            (profiles.isEmpty || (before[selectors[0]]==nil && before[selectors[1]]==nil)) {
            let fallback=URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app/Contents/Resources/Initial Settings/Basic.terminal")
            sources["Basic"]=try loadPlist(fallback)
        }
        for (key,id) in zip(selectors,ids) {
            try check((before[key]==nil || before[key] is String) && sources[id] != nil,
                      "当前终端配置缺失，请先在终端中确认默认和启动配置。")
        }
        if ids.allSatisfy({style.matches(profiles[$0] ?? [:])}) {
            return ["status":"same", "changed":false, "detail":"终端已在使用这张背景和配色。"]
        }
        guard let backup else {
            return ["status":"ready","detail":"为默认和启动窗口选择或创建独立配置，保留字体、命令及现有会话。"]
        }
        let previous=try reusable(style,candidates,ids:ids,profiles:sources)
        let folder=backup.appendingPathComponent("terminal",isDirectory:true)
        try fm.createDirectory(at:backup,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try check(!fm.fileExists(atPath:folder.path),"此操作已有终端备份，不能覆盖。")
        try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let image=folder.appendingPathComponent("Background.png")
        if previous==nil {try style.bytes.write(to:image,options:.withoutOverwriting)}
        let token=UUID().uuidString
        var after=before, updated=profiles
        var added=[String:String](), selected=[String:String](), aliases=[String:String]()
        for (key,id) in zip(selectors,ids) {
            if let old=previous {
                after[key]=old.selected[key]
                selected[key]=old.selected[key]
                added=old.hashes
                continue
            }
            if aliases[id]==nil {
                let name="景匣 · "+String(token.prefix(8))+(aliases.isEmpty ? "" : " · 启动")
                try check(updated[name]==nil,"终端中已有同名配置，未覆盖。")
                guard let base=sources[id] else{throw Failure("终端原配置缺失。")}
                let profile=try style.makeProfile(base,name:name,image:image)
                updated[name]=profile
                aliases[id]=name
                added[name]=digest(try encode(profile))
            }
            selected[key]=aliases[id]
            after[key]=aliases[id]
        }
        after[settings]=updated
        // Only selectors and profile fingerprints go in the private journal.
        var record:Row=["token":token,"old":before.filter{selectors.contains($0.key)},
                        "selected":selected, "added":added, "hadProfiles":before[settings] != nil]
        if let previous {record["owner"]=previous.id}
        let journal=folder.appendingPathComponent("Restore.plist")
        try encode(record).write(to:journal,options:.withoutOverwriting)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:journal.path)
        try check(same(try loadPlist(journal),record),"终端备份校验失败。")
        try save(after,previous:before)
        return ["status":"applied","changed":true,"token":token,
                "reused":previous != nil,
                "detail":previous==nil ? "终端设置已写入。新窗口使用新配置，现有会话保持不变。" :
                                         "已复用之前的终端配置。新开窗口即可查看。"]
    }

    // Follow only journalled selector changes back to the user's own profiles.
    // Work from one snapshot. No profile (including its command) is rewritten.
    func pause(_ journals:[(URL,String)],dryRun:Bool) throws -> Row {
        let before=try read()
        let profiles=before[settings] as? Profiles ?? [:]
        var after=before
        var blocked=Set<String>()
        for (backup,token) in journals {
            let record=try TerminalJournal(backup,token:token)
            let old=record.old,selected=record.selected,added=record.hashes
            for k in selectors where !blocked.contains(k) {
                guard let current=after[k] as? String,current==selected[k] else {continue}
                if let profile=profiles[current],digest(try encode(profile)) != added[current] {
                    blocked.insert(k);continue
                }
                if let prior=old[k],profiles[prior]==nil {
                    blocked.insert(k);continue
                }
                after[k]=old[k]
            }
        }
        let changed = !same(before,after)
        if changed && !dryRun {
            if fixture != nil {try save(after,previous:before)}
            else {
                try check(same(try read(),before),"终端设置刚有变化，请重试。")
                let changes=after.filter{selectors.contains($0.key)}
                let absent=selectors.filter{after[$0]==nil}
                CFPreferencesSetMultiple(changes as CFDictionary,absent as CFArray,domain,user,host)
                try check(same(try read(),after),"终端未能确认原来的配置。")
            }
        }
        return ["status":blocked.isEmpty ? "ok":"attention","changed":changed,
                "detail":blocked.isEmpty ? "保留所有终端配置与现有窗口。" : "终端配置已编辑或原配置缺失，已保留相关选择。"]
    }
    func restore(_ backup:URL, token:String) throws -> Row {
        let record=try TerminalJournal(backup,token:token)
        let old=record.old,selected=record.selected,added=record.hashes,had=record.hadProfiles
        let before=try read()
        var after=before, profiles=before[settings] as? Profiles ?? [:]
        try check(before[settings]==nil || before[settings] is Profiles,"终端设置格式已变化。")
        var removable=Set<String>(), retained=false
        for (name,hash) in added {
            if let profile=profiles[name] {
                if digest(try encode(profile))==hash {removable.insert(name)}
                else {retained=true}
            }
        }
        for key in selectors {
            guard let current=before[key] as? String, current==selected[key] else{continue}
            if let previous=old[key], profiles[previous]==nil {retained=true;continue}
            guard removable.contains(current) || profiles[current]==nil else{continue}
            after[key]=old[key]
        }
        for key in selectors {
            if let current=after[key] as? String {removable.remove(current)}
        }
        if !record.reused {for name in removable {profiles[name]=nil}}
        after[settings] = had || !profiles.isEmpty ? profiles : nil
        if !same(after,before) {try save(after,previous:before)}
        return ["status":"restored","detail":retained ? "保留已编辑或缺少原配置的终端项目。" : "已恢复终端中仍由本次导入管理的项目。"]
    }
}

func respond(_ row:Row) {
    if let bytes=try? JSONSerialization.data(withJSONObject:row,options:[.withoutEscapingSlashes]) {
        FileHandle.standardOutput.write(bytes)
    }
}

// The self-test works exclusively on a new synthetic preferences file.
func selftest(_ image:String,_ parent:String) throws {
    let root=URL(fileURLWithPath:parent,isDirectory:true).appendingPathComponent(UUID().uuidString,isDirectory:true)
    try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    defer {try? fm.removeItem(at:root)}
    let style=try Style([image,"#f7edc3","#091221","#94ecca"])
    let prefs=root.appendingPathComponent("test.plist")
    let store=Store(fixture:prefs)
    let a:Row=["name":"A","Font":Data([9,4,1]),"CommandString":"synthetic-test-only"]
    let b:Row=["name":"B","Font":Data([1,2,3]),"rowCount":38]
    let before:Row=[selectors[0]:"A",selectors[1]:"B",settings:["A":a,"B":b],"unrelated":"value"]
    try encode(before).write(to:prefs)
    let one=root.appendingPathComponent("first")
    try check(try store.prepare(style,backup:nil)["status"] as? String=="ready","Plan failed")
    try check(same(try store.read(),before),"Plan wrote preferences")
    let receipt=try store.prepare(style,backup:one)
    let id=receipt["token"] as! String
    let after=try store.read()
    let installed=after[settings] as! Profiles
    let first=after[selectors[0]] as! String
    let second=after[selectors[1]] as! String
    try check(first != second && installed.count==4 && style.matches(installed[first]!) && style.matches(installed[second]!),"Colors or background")
    try check(same(installed["A"]!,a) && same(installed["B"]!,b),"Existing profile changed")
    try check(installed[first]?["Font"] as? Data == Data([9,4,1]) &&
              installed[first]?["CommandString"] as? String=="synthetic-test-only" &&
              installed[second]?["rowCount"] as? Int==38,"Local settings lost")
    try check(try store.prepare(style,backup:one)["status"] as? String=="same","Applied twice")
    let metadata=try Data(contentsOf:one.appendingPathComponent("terminal/Restore.plist"))
    try check(metadata.range(of:Data("synthetic-test-only".utf8))==nil,"Sensitive fields in receipt")
    var mismatch=false
    do{_ = try store.restore(one,token:"wrong")}catch{mismatch=true}
    try check(try mismatch && same(after,store.read()),"Invalid receipt accepted")
    let stack=root.appendingPathComponent("stack")
    let other=try Style([image,"#ABABAB","#090E1A","#009900"])
    let latest=try store.prepare(other,backup:stack)
    let chain=[(stack,latest["token"] as! String),(one,id)]
    let both=try store.read()
    let again=root.appendingPathComponent("again")
    let recycled=try store.prepare(style,backup:again,candidates:chain)
    let replayed=try store.read()
    try check(recycled["reused"] as? Bool==true && replayed[selectors[0]] as? String==first &&
              replayed[selectors[1]] as? String==second && same(replayed[settings] as! Row,both[settings] as! Row) &&
              !fm.fileExists(atPath:again.appendingPathComponent("terminal/Background.png").path),
              "Switching A to B to A must reuse unchanged profiles and artwork")
    let replayToken=recycled["token"] as! String
    _=try store.pause([(again,replayToken)]+chain,dryRun:false)
    let home=try store.read()
    try check(home[selectors[0]] as? String=="A" && home[selectors[1]] as? String=="B","Reused profile pause")
    try encode(replayed).write(to:prefs,options:.atomic)
    _=try store.restore(again,token:replayToken)
    try check(same(try store.read(),both),"Undo removed borrowed profile")
    var changed=both
    var modified=both[settings] as! Profiles
    let defaultName=both[selectors[0]] as! String
    modified[defaultName]?["CommandString"]="new-synthetic-command"
    changed[settings]=modified
    try encode(changed).write(to:prefs,options:.atomic)
    let variant=root.appendingPathComponent("variant")
    let fresh=try store.prepare(style,backup:variant,candidates:chain)
    let held=try store.read()
    let selectedName=held[selectors[0]] as! String
    try check(fresh["reused"] as? Bool==false &&
              (held[settings] as! Profiles)[selectedName]?["CommandString"] as? String=="new-synthetic-command",
              "Must never reuse a different local shell command")
    try encode(both).write(to:prefs,options:.atomic)
    let inspection=try store.pause(chain,dryRun:true)
    try check(try inspection["changed"] as? Bool==true && same(try store.read(),both),"Preview changed Terminal")
    _=try store.pause(chain,dryRun:false)
    let paused=try store.read()
    try check(paused[selectors[0]] as? String=="A" && paused[selectors[1]] as? String=="B","Nested profile restore")
    try check(same(paused[settings] as! Row,both[settings] as! Row),"Pause must retain every profile")
    try check(try store.pause(chain,dryRun:false)["changed"] as? Bool==false,"Pause must be idempotent")
    try encode(after).write(to:prefs,options:.atomic)
    _ = try store.restore(one,token:id)
    _ = try store.restore(one,token:id)
    try check(same(try store.read(),before),"Round trip failed")
    let two=root.appendingPathComponent("second")
    _ = try store.prepare(style,backup:two)
    var edited=try store.read()
    var profiles=edited[settings] as! Profiles
    let active=edited[selectors[1]] as! String
    profiles[active]?["rowCount"]=41
    edited[selectors[0]]="B"
    edited[settings]=profiles
    try encode(edited).write(to:prefs)
    try check(try store.pause([(two,try loadPlist(two.appendingPathComponent("terminal/Restore.plist"))["token"] as! String)],dryRun:false)["status"] as? String=="attention","Changed profile not reported")
    try check(same(try store.read(),edited),"Changed selectors must survive pause")
    _ = try store.restore(two,token:"")
    let kept=try store.read()
    let keptProfiles=kept[settings] as! Profiles
    try check(kept[selectors[0]] as? String=="B" && kept[selectors[1]] as? String==active &&
              keptProfiles[active]?["rowCount"] as? Int==41 && keptProfiles.count==3,"User edit lost")
    try encode([:]).write(to:prefs)
    let three=root.appendingPathComponent("third")
    let clean=try store.prepare(style,backup:three)
    let initial=try store.read()
    try check((initial[settings] as? Profiles)?.count==1,"Initialization failed")
    let cleanID=clean["token"] as! String
    _=try store.pause([(three,cleanID)],dryRun:false)
    let resume=root.appendingPathComponent("resume")
    let restored=try store.prepare(style,backup:resume,candidates:[(three,cleanID)])
    try check(try restored["reused"] as? Bool==true && same(store.read(),initial),"Resume implicit Basic")
    _ = try store.restore(three,token:"")
    try check((try store.read()).isEmpty,"Empty defaults not restored")
    respond(["status":"passed","detail":"fixture-only plan, import, bookmark, A/B/A reuse, conflict, pause, restore"])
}

do {
    let args=Array(CommandLine.arguments.dropFirst())
    let store=Store(fixture:nil)
    if args.count==3 && args[0]=="selftest" {
        try selftest(args[1],args[2])
    } else if (args.count==5 && args[0]=="plan") || (args.count>=6 && args.count%2==0 && args[0]=="apply") {
        let style=try Style(Array(args[1...4]))
        let candidates=stride(from:6,to:args.count,by:2).map{(URL(fileURLWithPath:args[$0],isDirectory:true),args[$0+1])}
        respond(try store.prepare(style,backup:args[0]=="plan" ? nil : URL(fileURLWithPath:args[5],isDirectory:true),
                                  candidates:candidates))
    } else if args.count>=3 && args.count%2==1 && ["pause","inspect-pause"].contains(args[0]) {
        let journals=stride(from:1,to:args.count,by:2).map{(URL(fileURLWithPath:args[$0],isDirectory:true),args[$0+1])}
        respond(try store.pause(journals,dryRun:args[0]=="inspect-pause"))
    } else if args.count==3 && args[0]=="undo" {
        respond(try store.restore(URL(fileURLWithPath:args[1],isDirectory:true),token:args[2]))
    } else {
        throw Failure("终端适配器参数无效。")
    }
} catch {
    respond(["status":"blocked","detail":(error as? Failure)?.message ?? "未完成终端配置，请检查图片和本机备份。"])
    exit(1)
}
