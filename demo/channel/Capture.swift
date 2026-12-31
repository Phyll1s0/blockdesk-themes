import AppKit

/// Render the shipping canvas off-screen. Fixtures intentionally omit user
/// directories, app usage, shelf entries, account names and application paths.
@main @MainActor
struct ChannelCapture {
    struct Target: Codable {
        let to: String
        let bounds: [Int]
    }

    static func catalog() -> [LakeApp] {
        let source = [
            ("Music","音乐"), ("Photos","照片"), ("Maps","地图"), ("Mail","邮件"),
            ("Utilities/Terminal","终端"), ("Notes","备忘录"), ("Calendar","日历"), ("Books","图书"),
            ("Clock","时钟"), ("Messages","信息"), ("Calculator","计算器"), ("Preview","预览"),
            ("Weather","天气"), ("Contacts","通讯录"), ("Reminders","提醒事项"), ("Freeform","无边记"),
            ("Podcasts","播客"), ("VoiceMemos","语音备忘录"), ("Home","家庭"), ("App Store","App Store"),
            ("Utilities/Activity Monitor","活动监视器"), ("Shortcuts","快捷指令"), ("TV","视频"),
            ("QuickTime Player","QuickTime"), ("Dictionary","词典"), ("TextEdit","文本编辑"),
            ("Utilities/Disk Utility","磁盘工具"), ("Utilities/Console","控制台"), ("Automator","自动操作"),
            ("Stickies","便笺"), ("Font Book","字体册"), ("System Settings","系统设置"),
            ("Photo Booth","照片亭"), ("FaceTime","FaceTime"), ("Utilities/Grapher","绘图器"),
            ("Image Capture","图像捕捉"), ("Utilities/Screenshot","截屏"), ("Stocks","股市"),
            ("Chess","国际象棋"), ("Utilities/Script Editor","脚本编辑器")
        ]
        return source.enumerated().compactMap { index, entry in
            let url = URL(fileURLWithPath:"/System/Applications/\(entry.0).app")
            guard let id=Bundle(url:url)?.bundleIdentifier, id.lowercased().hasPrefix("com.apple.") else{return nil}
            return LakeApp(id:id, title:entry.1, url:url, isRunning:[0,2,4].contains(index), pinned:index<8, active:index==0)
        }
    }

    static func main() throws {
        let args=CommandLine.arguments
        guard args.count==3 else{exit(2)}
        NSApplication.shared.setActivationPolicy(.prohibited)
        let root=URL(fileURLWithPath:args[1]), out=URL(fileURLWithPath:args[2])
        let info=try JSONDecoder().decode(WorldEngine.Info.self,from:Data(contentsOf:root.appendingPathComponent("info.json")))
        let theme=try WorldTheme.read(root.appendingPathComponent("profile"),name:info.name,components:info.available ?? info.components)
        let suite="studio.scenepack.demo."+UUID().uuidString
        let prefs=UserDefaults(suiteName:suite)!
        defer {prefs.removePersistentDomain(forName:suite)}
        let fixture=catalog()
        precondition(fixture.count>=24)
        prefs.set(Data("[]".utf8),forKey:"workshop.shelf.pins.v1")
        prefs.set(Array(fixture.prefix(8).map(\.id)),forKey:"Inventory.Favorites."+theme.id)
        prefs.set(true,forKey:"Inventory.OpenScene."+theme.id)
        let controller=WorldWindow(theme:theme,engine:nil,catalog:LakeCatalog(defaults:prefs),
                                   defaults:prefs,allowSwitch:false,prepared:fixture)
        NSWorkspace.shared.notificationCenter.removeObserver(controller)
        NotificationCenter.default.removeObserver(controller)
        let c=controller.canvas, w=c.window!
        c.onOpen={_ in preconditionFailure("No launches in preview")}
        c.onChoose=nil
        c.onClose=nil
        c.canReview=true
        c.applied=true
        w.setFrame(NSRect(x:0,y:0,width:1440,height:810),display:false)
        w.makeFirstResponder(c)
        let allowed=Set(fixture.map(\.id))
        var links=[String:[Target]]()
        func action(_ key:WorldHit)->String? {
            switch key {
            case .book,.search: return "inventory"
            case .scene,.back: return "scene"
            case .close: return c.surface == .scene ? nil:"scene"
            case .wheel,.editWheel: return "wheel"
            case .menu: return c.surface == .menu ? "scene":"menu"
            case .atlas: return "atlas"
            case .previousWorld,.nextWorld,.themes: return "swap"
            case .phase(let phase): return phase?.rawValue
            case .landmark(let i),.route(let i):
                guard c.journey.landmarks.indices.contains(i) else{return nil}
                switch c.journey.landmarks[i].item {
                case .sceneMenu:return "menu"
                case .applications:return "inventory"
                case .light:return "light"
                default:return nil
                }
            default:return nil
            }
        }
        func shoot(_ expected:WorldSurface)throws {
            precondition(c.surface==expected)
            precondition(Set(c.inventory.apps.map(\.id))==allowed)
            let name=c.phase.rawValue+"-"+expected.rawValue
            c.layoutSubtreeIfNeeded()
            guard let rep=c.bitmapImageRepForCachingDisplay(in:c.bounds) else{exit(3)}
            c.cacheDisplay(in:c.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(name+".png"),options:.withoutOverwriting)
            links[name]=c.liveControls.compactMap { key,value in
                guard let to=action(key), to != expected.rawValue else{return nil}
                let r=c.rect(value).intersection(c.bounds)
                guard !r.isNull,!r.isEmpty else{return nil}
                return Target(to:to, bounds:[r.minX,r.minY,r.width,r.height].map{Int($0.rounded())})
            }.sorted{$0.bounds.lexicographicallyPrecedes($1.bounds)}
        }
        func press(_ code:UInt16,_ text:String) {
            w.sendEvent(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                windowNumber:w.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,
                isARepeat:false,keyCode:code)!)
        }
        for phase in WorldPhase.allCases {
            try autoreleasepool {
                c.setLight(phase)
                c.enter(.scene)
                try shoot(.scene)
                for (code,text,target) in [(53,"\u{1b}",WorldSurface.menu),(11,"b",.inventory),(48,"\t",.wheel),(46,"m",.atlas)] {
                    c.enter(.scene)
                    w.makeFirstResponder(c)
                    press(UInt16(code),text)
                    try shoot(target)
                    press(53,"\u{1b}")
                }
            }
        }
        let encoder=JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(links).write(to:out.appendingPathComponent("links.json"),options:.withoutOverwriting)
        print("Rendered",links.count,"views with",fixture.count,"system app fixtures")
    }
}
