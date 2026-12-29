import AppKit
import CryptoKit

enum LakeItem: String, CaseIterable, Codable {
    case compass, mail, folder, book, camera, clock, gear, terminal, chest, desktop, applications, light, downloads, arcade, phone, radio, assistant
    static let belt:[LakeItem] = [.compass,.mail,.folder,.book,.camera,.clock,.gear]
    var name:String {
        switch self {
        case .compass: return "浏览器"
        case .mail: return "邮件"
        case .folder: return "访达"
        case .book: return "备忘录"
        case .camera: return "照片"
        case .clock: return "时钟"
        case .gear: return "系统设置"
        case .terminal: return "终端"
        case .chest: return "访达"
        case .desktop: return "桌面"
        case .applications: return "应用程序"
        case .light: return "系统外观"
        case .downloads: return "下载"
        case .arcade: return "云·绝区零"
        case .phone: return "企业微信"
        case .radio: return "音乐"
        case .assistant: return "ChatGPT"
        }
    }
    var bundleID:String? {
        switch self {
        case .compass:
            let defaultBrowser = NSWorkspace.shared.urlForApplication(toOpen:URL(string:"https://example.org")!)
            return defaultBrowser.flatMap{Bundle(url:$0)?.bundleIdentifier} ?? "com.apple.Safari"
        case .mail: return "com.apple.mail"
        case .book: return "com.apple.Notes"
        case .camera: return "com.apple.Photos"
        case .clock: return "com.apple.clock"
        case .gear: return "com.apple.systempreferences"
        case .terminal: return "com.apple.Terminal"
        case .arcade: return "com.miHoYo.cloudgames.Nap"
        case .phone: return "com.tencent.WeWorkMac"
        case .radio: return "com.apple.Music"
        case .assistant:
            let ws=NSWorkspace.shared
            if ws.urlForApplication(withBundleIdentifier:"com.openai.chat") != nil{return "com.openai.chat"}
            if let u=ws.urlForApplication(withBundleIdentifier:"com.openai.codex"),
               u.deletingPathExtension().lastPathComponent.lowercased()=="chatgpt"{return "com.openai.codex"}
            return "com.openai.chat"
        default: return nil
        }
    }
}

func lakeColor(_ value:Int, _ a:CGFloat = 1) -> NSColor {
    NSColor(srgbRed:CGFloat((value>>16)&255)/255, green:CGFloat((value>>8)&255)/255,
            blue:CGFloat(value&255)/255, alpha:a)
}
// The coordinates belong to this specific scene plate, in top-left image points.
struct LakePoint {
    var item: LakeItem
    var area: NSRect
    var title: String
    init(_ key:LakeItem, _ name:String, _ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat){
        item=key;title=name;area=NSRect(x:x,y:y,width:w,height:h)
    }
}
let woodTargets:[LakePoint]=[
    LakePoint(.folder,"访达",130,163,150,123),
    LakePoint(.chest,"打开木箱",114,306,165,98),
    LakePoint(.mail,"邮件",122,430,156,64),
    LakePoint(.terminal,"终端",15,495,191,139),
    LakePoint(.book,"备忘录",208,574,191,56),
    LakePoint(.light,"系统外观",308,459,84,114),
    LakePoint(.desktop,"桌面",54,666,161,73),
    LakePoint(.downloads,"下载",54,744,158,74)
]

let spaceTargets=[LakePoint(.compass,"浏览器",48,86,225,180),
    LakePoint(.chest,"访达",60,293,184,78),
    LakePoint(.terminal,"终端",48,393,263,130),
    LakePoint(.book,"备忘录",199,532,199,45),
    LakePoint(.light,"系统外观",355,395,116,133),
    LakePoint(.desktop,"桌面",42,611,289,78),
    LakePoint(.downloads,"下载",42,698,289,91),
    LakePoint(.mail,"邮件",1340,122,195,83)]

// Editor and desktop agree on a single coordinate system: a normalized, top-left
// origin on the uncropped image. Screen fitting only happens at the last step.
struct SceneZone: Codable, Equatable {
    var action:LakeItem
    var x,y,w,h:CGFloat
    var box:CGRect{ CGRect(x:x,y:y,width:w,height:h) }
    init(_ item:LakeItem, _ box:CGRect){
        action=item;x=box.origin.x;y=box.origin.y;w=box.width;h=box.height
    }
    var point:LakePoint { LakePoint(action,action.name,x,y,w,h) }
    var valid:Bool{
        [x,y,w,h].allSatisfy{$0.isFinite && (0...1).contains($0)} &&
        w>=0.01 && h>=0.01 && x+w<=1.000001 && y+h<=1.000001
    }
    func overlaps(_ other:SceneZone)->Bool{
        let area=box.intersection(other.box)
        return area.width>0 && area.height>0
    }
    enum Handle:CaseIterable {case move,nw,ne,sw,se}
    func dragged(_ handle:Handle,by delta:CGSize)->Self{
        var value=self
        let left=(handle == .nw || handle == .sw),top=(handle == .nw || handle == .ne)
        if handle == .move {
            value.x=max(0,min(1-w,x+delta.width))
            value.y=max(0,min(1-h,y+delta.height))
        } else {
            if left{
                value.x=max(0,min(x+w-0.01,x+delta.width))
                value.w=max(0.01,x+w-value.x)
            }else{value.w=min(1-x,max(0.01,w+delta.width))}
            if top{
                value.y=max(0,min(y+h-0.01,y+delta.height))
                value.h=max(0.01,y+h-value.y)
            }else{value.h=min(1-y,max(0.01,h+delta.height))}
        }
        return value
    }
    static func defaultZones(_ skin:Skin)->[SceneZone]{
        if let zones=skin.targets{return zones.map{SceneZone($0.item,$0.area)}}
        let size=skin.modern ? CGSize(width:1672,height:941):CGSize(width:1585,height:992)
        return (skin.modern ? spaceTargets:woodTargets).map{zone in
            let r=zone.area
            return SceneZone(zone.item,CGRect(x:r.minX/size.width,y:r.minY/size.height,
                width:r.width/size.width,height:r.height/size.height))
        }
    }
}

extension LakeItem {
    var label:String{
        switch self {
        case .light:return "日夜切换"
        case .chest:return "宝箱 · 访达"
        default:return name
        }
    }
    var icon:String{
        switch self {
        case .compass:return "safari.fill"
        case .mail:return "envelope.fill"
        case .folder:return "folder.fill"
        case .book:return "note.text"
        case .camera:return "camera.fill"
        case .clock:return "clock.fill"
        case .gear:return "gearshape.fill"
        case .terminal:return "terminal.fill"
        case .chest:return "shippingbox.fill"
        case .desktop:return "desktopcomputer"
        case .applications:return "square.grid.2x2.fill"
        case .light:return "sun.max.fill"
        case .downloads:return "arrow.down.circle.fill"
        case .arcade:return "gamecontroller.fill"
        case .phone:return "bubble.left.and.bubble.right.fill"
        case .radio:return "music.note"
        case .assistant:return "sparkles"
        }
    }
}

struct SceneColors: Codable, Equatable {
    var base,surface,accent,signal,ink:Int
    static let colors:[(label:String,field:WritableKeyPath<SceneColors,Int>)]=[
        ("底色",\.base),("面板",\.surface),("强调",\.accent),("灯光",\.signal),("文字",\.ink)]
    static func hex(_ value:Int)->String{String(format:"#%06X",value)}
    static func parse(_ text:String)->Int?{
        let code=text.hasPrefix("#") ? String(text.dropFirst()):text
        guard code.utf8.count==6,code.allSatisfy({$0.isHexDigit}) else{return nil}
        return Int(code,radix:16)
    }
    var valid:Bool{Self.colors.allSatisfy{(0...0xFFFFFF).contains(self[keyPath:$0.field])}}
    var contrast:Double {
        func luma(_ value:Int)->Double{
            func channel(_ shift:Int)->Double{
                let v=Double(value >> shift & 255)/255
                return v<0.04045 ? v/12.92:pow((v+0.055)/1.055,2.4)
            }
            return 0.2126*channel(16)+0.7152*channel(8)+0.0722*channel(0)
        }
        let a=luma(ink),b=luma(surface)
        return (max(a,b)+0.05)/(min(a,b)+0.05)
    }
}

// Only visual defaults travel in a file. Permissions, login behavior, Apple
// events and the user's local choice of system versus desktop light never do.
struct SceneAppearance: Codable, Equatable {
    var enabled=true
    var tuning=DesktopMotion.Tuning()
    var dockSize=0
    var valid:Bool{tuning.valid && [0,42,52,62,72].contains(dockSize)}
}

struct SceneDesign: Codable, Equatable {
    var zones:[SceneZone]
    var colors:SceneColors
    var tape:Bool
    var appearance:SceneAppearance
    var localLight:Bool
    init(skin:Skin){
        zones=SceneZone.defaultZones(skin)
        colors=SceneColors(base:skin.base,surface:skin.surface,accent:skin.accent,signal:skin.signal,ink:skin.ink)
        tape=skin.tape;appearance=skin.appearance
        localLight=true
    }
    var conflicts:Set<Int>{
        var hits=Set<Int>()
        for i in zones.indices {
            for j in 0..<i where zones[i].overlaps(zones[j]) {hits.insert(i);hits.insert(j)}
        }
        return hits
    }
    func issue(night:Bool)->String?{
        guard (1...16).contains(zones.count) else{return "请保留 1 到 16 个热点。"}
        guard zones.allSatisfy({$0.valid}) else{return "热点需要留在画面里，宽高至少为 1%。"}
        if !conflicts.isEmpty{return "热点重叠了，请移开标红的区域。"}
        if night && !zones.contains(where:{$0.action == .light}){return "双图桌面需要保留一个日夜切换热点。"}
        guard colors.valid,appearance.valid else{return "请检查颜色、Dock 大小和动态参数。"}
        return nil
    }
    func validated(for skin:Skin)throws->Self{
        if let reason=issue(night:skin.nightImage != nil){throw Skin.Invalid(reason)}
        return self
    }
    /// Find free space without moving the user's other objects.
    func vacant(item:LakeItem)->SceneZone?{
        guard zones.count<16 else{return nil}
        for dim in [CGSize(width:0.105,height:0.125), CGSize(width:0.06,height:0.08), CGSize(width:0.03,height:0.045)] {
            var best:SceneZone?,distance:CGFloat=2
            let xs=[CGFloat(0),0.5-dim.width/2,1-dim.width]+zones.flatMap{[$0.box.minX-dim.width-0.012,$0.box.maxX+0.012]}
            let ys=[CGFloat(0),0.5-dim.height/2,1-dim.height]+zones.flatMap{[$0.box.minY-dim.height-0.012,$0.box.maxY+0.012]}
            for x in xs {
                for y in ys{
                    let z=SceneZone(item,.init(origin:.init(x:x,y:y),size:dim))
                    let d=hypot(z.box.midX-0.5,z.box.midY-0.5)
                    if d<distance && z.valid && !zones.contains(where:z.overlaps){best=z;distance=d}
                }
            }
            if let best{return best}
        }
        return nil
    }
    func rendering(_ base:Skin)->Skin{
        var copy=base
        copy.targets=zones.map(\.point)
        copy.base=colors.base;copy.surface=colors.surface
        copy.accent=colors.accent;copy.signal=colors.signal;copy.ink=colors.ink
        copy.tape=tape
        copy.appearance=appearance
        copy.localLight=localLight
        return copy
    }
    func changesRendering(comparedWith other:Self)->Bool{
        zones != other.zones || colors != other.colors || tape != other.tape
    }
}

struct SceneRevision:Codable,Equatable{
    let id:String
    let revision:String
    var design:SceneDesign
    static func key(for skin:Skin)->String{
        SHA256.hash(data:skin.source).map{String(format:"%02x",$0)}.joined()
    }
    static func decode<T:Codable>(_ type:T.Type,_ data:Data)throws->T{
        guard data.count<=16384 else{throw Skin.Invalid("桌面设置过大。")}
        let obj=try JSONDecoder().decode(type,from:data)
        let encoded=try JSONEncoder().encode(obj)
        guard let before=try JSONSerialization.jsonObject(with:data) as? NSDictionary,
              let after=try JSONSerialization.jsonObject(with:encoded) as? NSDictionary,
              before==after, data.filter({$0==58}).count == encoded.filter({$0==58}).count else{
            throw Skin.Invalid("桌面设置字段不匹配。")
        }
        return obj
    }
}

struct SceneViewport {
    let size:CGSize
    let plate:CGRect
    init(image:CGSize,screen:CGSize,orbit:Bool){
        size=screen
        let fill=max(screen.width/image.width,screen.height/image.height)
        let k=orbit ? min(fill,screen.width/1552):fill
        plate=CGRect(x:0,y:(screen.height-image.height*k)/2,width:image.width*k,height:image.height*k)
    }
    var visible:CGRect{
        CGRect(x:0,y:max(0,-plate.minY/plate.height),width:min(1,size.width/plate.width),height:min(1,size.height/plate.height))
    }
    func mapped(_ rect:CGRect)->CGRect {
        CGRect(x:plate.minX+rect.minX*plate.width,y:plate.minY+rect.minY*plate.height,
               width:rect.width*plate.width,height:rect.height*plate.height)
    }
}
