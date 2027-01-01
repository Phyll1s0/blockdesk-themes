import AppKit
import ImageIO

// A world is visual data. A reference in a theme is only a key into images.
// It never names a file, application, URL, font file or executable.
enum WorldPhase: String, CaseIterable, Codable {
    case dawn, day, dusk, night
    var dark: Bool { self == .night || self == .dusk }
    var title: String {
        switch self { case .dawn: return "清晨"; case .day: return "白天"
        case .dusk: return "黄昏"; case .night: return "夜晚" }
    }
    var icon: String {
        switch self { case .dawn: return "sunrise.fill"; case .day: return "sun.max.fill"
        case .dusk: return "sunset.fill"; case .night: return "moon.stars.fill" }
    }
}

struct WorldStyle: Decodable {
    var shape, font, motion, layout: String?
    var radius, border, spacing, size: Int?
    var opacity: Double?
    var colors: [String:String]?

    func tint(_ name: String, skin: Skin, fallback: Int) -> Int {
        guard let value = colors?[name] else { return fallback }
        switch value {
        case "base": return skin.base
        case "surface": return skin.surface
        case "accent": return skin.accent
        case "signal": return skin.signal
        case "ink": return skin.ink
        default:
            guard value.utf8.count == 7, value.first == "#" else { return fallback }
            return Int(value.dropFirst(),radix:16) ?? fallback
        }
    }
}

final class WorldRecipe: Decodable {
    struct Part: Decodable {
        let style: WorldStyle
        let assets: [String:String]
    }
    struct Moment: Decodable {
        let start: String
        let parts: [String:Part]
    }
    let format, desktopID, id, name: String
    let start:String?
    let interface:WorldInterface?
    let phases: [String:Moment]
    private let images: [String:Data]
    let layout:WorldLayout?
    let palettes:[String:SceneColors]?
    private let cache = NSCache<NSString, NSImage>()
    private enum CodingKeys: CodingKey { case format, desktopID, id, name, phases, images, layout, palettes, start, interface }

    static func read(_ url: URL, skin: Skin) throws -> WorldRecipe {
        let data = try WorldTheme.data(url, max: 44 * 1024 * 1024)
        let result = try JSONDecoder().decode(WorldRecipe.self,from:data)
        let starts = WorldPhase.allCases.compactMap { result.phases[$0.rawValue]?.start }
        guard result.format == "scene.world/1", result.desktopID == SceneRevision.key(for:skin),
              result.id.utf8.count == 64, result.id.allSatisfy({ $0.isHexDigit }),
              result.start == nil || result.start == "scene" || result.start == "inventory",
              result.name.count <= 36, result.phases.count == 4, starts.count == 4,
              starts == Set(starts).sorted(), starts.allSatisfy({ $0.range(of:#"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"#,options:.regularExpression) != nil }),
              result.images.count <= 64, result.images.values.allSatisfy({ $0.count <= 8 * 1024 * 1024 }) else {
            throw Skin.Invalid("图鉴和桌面不匹配，请重新打开主题包。")
        }
        if let interface=result.interface {try interface.check()}
        if let palettes=result.palettes {
            guard Set(palettes.keys)==Set(["original","light","dark"]),palettes.values.allSatisfy({$0.valid}) else{
                throw Skin.Invalid("这套主题的日夜配色不完整。")
            }
        }
        if let layout=result.layout {try layout.check(images:Set(result.images.keys))}
        result.cache.totalCostLimit = 80*1024*1024
        return result
    }

    static func active(for skin: Skin) -> WorldRecipe? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Blockdesk Workshop/Skins/World.json")
        return try? read(url,skin:skin)
    }

    func phase(at minutes: Int) -> WorldPhase {
        let value = String(format:"%02d:%02d",minutes/60,minutes%60)
        return WorldPhase.allCases.last { (phases[$0.rawValue]?.start ?? "99:99") <= value } ?? .night
    }
    func phase(at date: Date = Date()) -> WorldPhase {
        let parts = Calendar.current.dateComponents([.hour,.minute],from:date)
        return phase(at:(parts.hour ?? 0)*60 + (parts.minute ?? 0))
    }

    func style(_ key: String, _ phase: WorldPhase) -> WorldStyle {
        phases[phase.rawValue]?.parts[key]?.style ?? WorldStyle()
    }
    func image(_ key: String, _ slot: String, _ phase: WorldPhase) -> NSImage? {
        guard let ref = phases[phase.rawValue]?.parts[key]?.assets[slot] else { return nil }
        return image(resource:ref)
    }
    func image(resource ref:String) -> NSImage? {
        if let cached = cache.object(forKey:ref as NSString) { return cached }
        guard let bytes = images[ref], let image = WorldTheme.png(bytes,limit:8_000_000) else { return nil }
        cache.setObject(image,forKey:ref as NSString,cost:Int(image.size.width * image.size.height * 4))
        return image
    }
    func colors(_ source:Skin,phase:WorldPhase)->Skin {
        guard let original=palettes?["original"],let chosen=palettes?[phase.dark ? "dark":"light"] else{return source}
        var copy=source
        // Preserve each manually edited color when the clock changes.
        if copy.base==original.base{copy.base=chosen.base}
        if copy.surface==original.surface{copy.surface=chosen.surface}
        if copy.accent==original.accent{copy.accent=chosen.accent}
        if copy.signal==original.signal{copy.signal=chosen.signal}
        if copy.ink==original.ink{copy.ink=chosen.ink}
        return copy
    }
    func paint(_ source: Skin, phase: WorldPhase) -> Skin {
        let original=colors(source,phase:phase)
        var skin = original
        skin.barNight = phase.dark
        let style = self.style("desktop",phase)
        skin.base = style.tint("background",skin:original,fallback:original.base)
        skin.ink = style.tint("foreground",skin:original,fallback:original.ink)
        skin.accent = style.tint("accent",skin:original,fallback:original.accent)
        skin.signal = style.tint("indicator",skin:original,fallback:original.signal)
        skin.surface = self.style("launcher",phase).tint("background",skin:original,fallback:original.surface)
        for (slot, image) in [
            ("dock", image("dock","frame",phase) ?? image("dock","background",phase)),
            ("mark", image("panel","icon",phase)),
            ("grid", image("launcher","icon",phase))
        ] {
            // The portrait of the guide belongs to the profile, not the
            // Dock launcher when the author supplies distinct artwork.
            if slot=="grid" && skin.layer("grid") != nil && skin.appearance.bars?.appIcons=="system"{continue}
            if let image { skin.barImages[slot + (phase.dark ? "-dark" : "")] = image }
        }
        if self.style("app-icons",phase).shape=="pixel" {
            var tones:(background:Int,foreground:Int,accent:Int)?
            for (key,pattern) in WorldGlyph.patterns where skin.layer(key)==nil {
                let id="glyph-\(phase.rawValue)-\(key)-\(skin.accent)-\(skin.ink)-\(skin.surface)-\(skin.base)-\(skin.signal)" as NSString
                let glyph:NSImage
                if let cached=cache.object(forKey:id){glyph=cached}
                else{
                    let colors=tones ?? WorldGlyph.tones(skin)
                    tones=colors
                    glyph=WorldGlyph.render(pattern,skin:skin,tones:colors)
                    cache.setObject(glyph,forKey:id,cost:92*92*4)
                }
                skin.barImages[key+(phase.dark ? "-dark":"")]=glyph
            }
        }
        return skin
    }
}

struct WorldTheme {
    let skin: Skin
    let recipe: WorldRecipe?
    let id: String
    let name: String
    let file: URL?
    let digest: String?
    let components: [String]
    let supported: Bool
    let scene: NSImage
    let desktopID: String
    init(skin: Skin, recipe: WorldRecipe?, scene: NSImage, name: String? = nil, file: URL? = nil,
         digest: String? = nil, components: [String] = [], supported: Bool = true) {
        self.skin=skin
        self.recipe=recipe
        self.scene=scene
        self.name=name ?? recipe?.name ?? skin.name
        self.desktopID=SceneRevision.key(for:skin)
        self.id=recipe?.id ?? desktopID
        self.file=file
        self.digest=digest
        self.components=components
        self.supported=supported
    }
    var phases: [WorldPhase] { recipe == nil ? [.day,.night] : WorldPhase.allCases }
    func automaticPhase(systemDark: Bool, at date: Date = Date()) -> WorldPhase {
        switch skin.appearance.tuning.look {
        case .day: return .day
        case .night: return .night
        case .auto: return recipe?.phase(at:date) ?? (systemDark ? .night:.day)
        }
    }
    func picture(_ phase: WorldPhase) -> NSImage {
        recipe?.image("desktop","background",phase) ?? (phase.dark ? skin.nightImage:nil) ?? scene
    }
    func rendering(_ phase: WorldPhase) -> Skin {
        var base = recipe?.paint(skin,phase:phase) ?? skin
        base.barNight = phase.dark
        return base
    }

    static func data(_ file: URL, max: Int) throws -> Data {
        let info = try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard file.isFileURL, info.isRegularFile == true, info.isSymbolicLink != true,
              let length=info.fileSize, length > 0, length <= max else {
            throw Skin.Invalid("预览文件无效或过大。")
        }
        return try Data(contentsOf:file)
    }

    static func png(_ bytes: Data, limit: Int) -> NSImage? {
        guard bytes.starts(with:[137,80,78,71,13,10,26,10]),
              let src=CGImageSourceCreateWithData(bytes as CFData,nil), CGImageSourceGetCount(src)==1,
              let info=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w=info[kCGImagePropertyPixelWidth] as? Int, let h=info[kCGImagePropertyPixelHeight] as? Int,
              (1...8192).contains(w), (1...8192).contains(h), w*h<=limit,
              let decoded=CGImageSourceCreateImageAtIndex(src,0,nil) else { return nil }
        return NSImage(cgImage:decoded,size:NSSize(width:w,height:h))
    }

    /// Read a private directory written by the checked "world" command.
    static func read(_ dir: URL, name: String? = nil, file: URL? = nil, digest: String? = nil,
                     components: [String] = [], supported: Bool = true) throws -> WorldTheme {
        var skin = try Skin.read(dir.appendingPathComponent("verified.blockskin"))
        let fs=FileManager.default
        let bars = dir.appendingPathComponent("bars.json")
        if fs.fileExists(atPath:bars.path) {
            let data=try self.data(bars,max:4096)
            guard var json=try JSONSerialization.jsonObject(with:data) as? [String:Any] else {
                throw Skin.Invalid("上下栏设置无效。")
            }
            let slots=(json.removeValue(forKey:"art") as? [String]) ?? []
            let settings=try JSONDecoder().decode(SceneBars.self,from:JSONSerialization.data(withJSONObject:json))
            guard settings.valid, SceneLayerStore.accepts(slots) else { throw Skin.Invalid("上下栏图层无效。") }
            skin.appearance.bars=(skin.appearance.bars ?? SceneBars()).overlay(settings)
            for slot in slots {
                let url=dir.appendingPathComponent("bar-"+slot+".png")
                let bytes=try self.data(url,max:4*1024*1024)
                guard let image=png(bytes,limit:8_000_000) else { throw Skin.Invalid("图鉴素材损坏。") }
                skin.barImages[slot]=image
            }
        }
        let recipeURL = dir.appendingPathComponent("World.json")
        let recipe = fs.fileExists(atPath:recipeURL.path) ? try WorldRecipe.read(recipeURL,skin:skin) : nil
        return WorldTheme(skin:skin,recipe:recipe,scene:try skin.picture(),name:name,file:file,
                          digest:digest,components:components,supported:supported)
    }
}
