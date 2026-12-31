import AppKit
import ImageIO

/// A portable, data-only paint recipe. Hotspot actions are a closed enum.
/// Images are embedded in the file. No path, command or URL is resolved.
struct Skin {
    static let changed=Notification.Name("studio.blockdesk.workshop.skin-changed")
    struct Invalid:LocalizedError {
        let reason:String
        init(_ s:String){reason=s}
        var errorDescription:String?{reason}
    }
    let name:String,scene:String
    var base:Int,surface:Int,accent:Int,signal:Int,ink:Int
    let customImage:NSImage?
    var targets:[LakePoint]?
    let source:Data
    var tape=false
    var nightImage:NSImage? = nil
    var appearance=SceneAppearance()
    var localLight=false
    var barImages:[String:NSImage]=[:]
    var barNight=false
    func layer(_ name:String)->NSImage?{
        if barNight,let dark=barImages[name+"-dark"]{return dark}
        return barImages[name]
    }
    static let sixth:Skin? = {
        guard let u=Bundle.main.url(forResource:"Sixth",withExtension:"blockskin") else{return nil}
        return try? Skin.read(u)
    }()
    var modern:Bool{scene != "lake"}
    // Both the desktop and the scene use the same source coordinates. A
    // phase variant may differ from the base image by a pixel or two.
    func desktopSource(_ size:NSSize)->NSSize {
        modern ? (scene=="embedded" ? size:NSSize(width:1672,height:941)):NSSize(width:1585,height:992)
    }
    func desktopPlate(_ source:NSSize,in bounds:NSRect)->NSRect {
        guard source.width>0,source.height>0 else{return bounds}
        let cover=max(bounds.width/source.width,bounds.height/source.height)
        // Preserve the left-hand console of the original orbital panorama.
        let scale=scene=="orbit" ? min(cover,bounds.width/1552):cover
        return NSRect(x:bounds.minX,y:bounds.midY-source.height*scale/2,
                      width:source.width*scale,height:source.height*scale)
    }
    static let lake=Skin(name:"湖畔小屋",scene:"lake",base:0x241408,surface:0x52301c,accent:0xffda95,signal:0x75fad0,ink:0xfff9df,customImage:nil,targets:nil,source:Data("lake".utf8))
    static let orbit=Skin(name:"轨道空间站",scene:"orbit",base:0x071421,surface:0x142B41,accent:0x52E9FF,signal:0xA397FF,ink:0xE3FAFF,customImage:nil,targets:nil,source:Data("orbit".utf8))
    static var current=lake
    func picture() throws -> NSImage{
        if let image=customImage{return image}
        guard let url=Bundle.main.url(forResource:modern ? "Orbit":"Workshop",withExtension:"png"),
              let image=NSImage(contentsOf:url) else{throw Invalid("应用缺少内置底图")}
        return image
    }
    private static let limit=16*1024*1024
    static func read(_ url:URL)throws -> Skin{
        let attr=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard (try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true,attr.isRegularFile==true,(attr.fileSize ?? limit+1) <= limit else{throw Invalid("主题需为不超过 16 MiB 的普通文件")}
        return try parse(Data(contentsOf:url))
    }
    static func parse(_ data:Data)throws -> Skin {
        guard data.count<=limit,let json=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(json.keys).isSubset(of:["format","name","scene","palette","png","nightPng","hotspots","material","appearance"]),
              json["material"] == nil || json["material"] as? String == "alloy" || json["material"] as? String == "tape",
              json["format"] as? String == "blockdesk.skin/1",
              let name=json["name"] as? String, !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,name.count<=36,
              name.rangeOfCharacter(from:.controlCharacters)==nil,
              let scene=json["scene"] as? String, ["orbit","embedded"].contains(scene),
              let colors=json["palette"] as? [String:String],colors.count==5 else{
            throw Invalid("请检查主题版本、字段、名称、底图和五个颜色值")
        }
        func color(_ key:String)throws -> Int{
            guard let hex=colors[key],hex.count==7,hex.first=="#",hex.dropFirst().allSatisfy({$0.isHexDigit}),
                  let n=Int(hex.dropFirst(),radix:16) else{throw Invalid("颜色 "+key+" 需要 #RRGGBB")}
            return n
        }
        var zones:[LakePoint]?
        if let raw=json["hotspots"] {
            guard let list=raw as? [[String:Any]],(1...16).contains(list.count) else{throw Invalid("请提供 1 至 16 个可点区域")}
            var result=[LakePoint]()
            for item in list {
                guard Set(item.keys)==["action","rect"],let key=item["action"] as? String,
                      let action=LakeItem(rawValue:key),let coords=item["rect"] as? [NSNumber],
                      coords.count==4,coords.allSatisfy({CFGetTypeID($0) != CFBooleanGetTypeID() && (0...1).contains($0.doubleValue)}) else{
                    throw Invalid("可点区域只接受预设动作与四个归一化坐标")
                }
                let v=coords.map{CGFloat(truncating:$0)}
                let rect=NSRect(x:v[0],y:v[1],width:v[2],height:v[3])
                guard rect.width>=0.01,rect.height>=0.01,rect.maxX<=1.000001,rect.maxY<=1.000001,
                      !result.contains(where:{$0.area.intersection(rect).width>0 && $0.area.intersection(rect).height>0}) else{throw Invalid("可点区域太小、越界或彼此重叠")}
                result.append(LakePoint(action,action.name,v[0],v[1],v[2],v[3]))
            }
            zones=result
        }
        func decodeImage(_ key:String)throws -> NSImage{
            guard let raw=json[key] as? String,let bytes=Data(base64Encoded:raw),
                  bytes.starts(with:[137,80,78,71,13,10,26,10]),
                  let src=CGImageSourceCreateWithData(bytes as CFData,nil),CGImageSourceGetCount(src)==1,
                  let info=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                  let w=info[kCGImagePropertyPixelWidth] as? Int,let h=info[kCGImagePropertyPixelHeight] as? Int,
                  (640...6144).contains(w),(360...4096).contains(h),w>=h,w<=3*h,w*h<=16_000_000,
                  let decoded=CGImageSourceCreateImageAtIndex(src,0,nil) else{throw Invalid("自定义场景需要热点和一张尺寸合适的横向 PNG")}
            return NSImage(cgImage:decoded,size:NSSize(width:w,height:h))
        }
        var image:NSImage?,nightImage:NSImage?
        if scene=="embedded"{
            guard let targets=zones else{throw Invalid("自定义场景缺少热点")}
            let day=try decodeImage("png")
            image=day
            if json["nightPng"] != nil{
                let night=try decodeImage("nightPng")
                guard targets.contains(where:{$0.item == .light}),night.size==day.size,
                      (json["png"] as? String) != (json["nightPng"] as? String) else{
                    throw Invalid("日夜切换需要两张尺寸相同、内容不同的 PNG 和 light 热点")
                }
                nightImage=night
            }
        }else if json["png"] != nil || json["nightPng"] != nil {throw Invalid("自带底图请使用 embedded 模式")}
        let appearance:SceneAppearance
        if let raw=json["appearance"] {
            guard let value=try? SceneRevision.decode(SceneAppearance.self,JSONSerialization.data(withJSONObject:raw,options:.fragmentsAllowed)),value.valid,value.bars?.art==nil else{
                throw Invalid("桌面参数无效，请检查外观、动效和 Dock 大小。")
            }
            appearance=value
        }else{appearance=SceneAppearance()}
        return try Skin(name:name,scene:scene,base:color("base"),surface:color("surface"),accent:color("accent"),signal:color("signal"),ink:color("ink"),customImage:image,targets:zones,source:data,tape:json["material"] as? String == "tape",nightImage:nightImage,appearance:appearance)
    }
}

/// Expose only the already validated local selection to the running app.
/// Notifications never carry an application path or any theme contents.
enum SkinStore {
    private static let root=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        .appendingPathComponent("Blockdesk Workshop/Skins",isDirectory:true)
    private static func file(_ key:String)->URL{root.appendingPathComponent(key+".blockskin")}
    static var hasSelection:Bool{FileManager.default.fileExists(atPath:file("Active").path)}
    static func get(_ key:String="Active")->Skin?{
        let url=file(key)
        guard FileManager.default.fileExists(atPath:url.path),(try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink)==false else{return nil}
        if let n=try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize,n<=5,let data=try? Data(contentsOf:url){
            if data==Data("tape".utf8){return Skin.sixth}
            if data==Skin.orbit.source{return .orbit}
            if data==Skin.lake.source{return .lake}
        }
        return try? Skin.read(url)
    }
    static func choose(_ skin:Skin)throws{
        _ = try skin.picture()
        let old=get() ?? .lake
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        if old.source != skin.source {
            func token(_ s:Skin)->Data{
                s.tape && s.source==Skin.sixth?.source ? Data("tape".utf8) : s.source
            }
            try token(old).write(to:file("Previous"),options:.atomic)
            let data=token(skin)
            if data.count>5 {try data.write(to:file("Custom"),options:.atomic)}
            try data.write(to:file("Active"),options:.atomic)
        }
        DistributedNotificationCenter.default().postNotificationName(Skin.changed,object:nil,userInfo:nil,deliverImmediately:true)
    }
}
