import AppKit

/// Just one native status item. The system owns its position, hit testing and menu.
enum NativeMark {
    static func caption(_ s:Skin)->String{
        if s.source==Skin.lake.source{return "湖畔"}
        if s.source==Skin.orbit.source{return "空间站"}
        if s.source==Skin.sixth?.source{return "六分街"}
        return String(s.name.prefix(4))
    }
    static func badge(_ source:Skin)->NSImage{
        let image=NSImage(size:NSSize(width:18,height:18),flipped:false){rect in
            HeaderArt.emblem(in:rect,skin:source)
            return true
        }
        image.isTemplate=false
        image.accessibilityDescription=source.name+" · 景匣菜单"
        return image
    }
}

final class NativeMenuStyle {
    private var lastSkin:Data?
    private var lastRevision:String?
    private var lastNight:Bool?
    private(set) var showsBadge=false
    func sync(_ status:NSStatusItem,enabled:Bool){
        let s=Skin.current
        let visible=enabled && (s.layer("mark") != nil || s.appearance.bars?.mark != "none")
        let revision=LiveDesign.snapshot.revision
        guard let button=status.button,
              lastSkin != s.source || lastRevision != revision || lastNight != s.barNight || showsBadge != visible else{return}
        lastSkin=s.source;lastRevision=revision;lastNight=s.barNight;showsBadge=visible
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.image=visible ? NativeMark.badge(s):NSImage(systemSymbolName:"house.fill",accessibilityDescription:"景匣桌面")
        button.toolTip=s.name+" · 点此进入景匣桌面或更换主题"
        button.setAccessibilityLabel(s.name+" · 景匣菜单")
    }
}
