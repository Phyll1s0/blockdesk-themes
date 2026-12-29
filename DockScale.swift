import AppKit

/// Read the user's system size without touching Dock preferences. The
/// reference 85 pt inset yields a 64 pt tile,
/// 6 pt of padding on each side, 3 pt for the bezel and 6 pt to the screen edge.
struct DockScale {
    static let presets=[42,52,62,72]
    let followsSystem:Bool
    let points:CGFloat
    init(manual:Int,system:Double?){
        followsSystem = !Self.presets.contains(manual)
        if followsSystem {
            let tile=system.flatMap{$0.isFinite && $0>0 ? $0:nil} ?? 64
            points=CGFloat(min(128,max(16,tile.rounded())))
        }else{points=CGFloat(manual)}
    }
    static func current()->DockScale{
        let value=CFPreferencesCopyAppValue("tilesize" as CFString,"com.apple.dock" as CFString) as? NSNumber
        return DockScale(manual:UserDefaults.standard.integer(forKey:"DockSize"),system:value?.doubleValue)
    }
    static func available(_ width:CGFloat,system:Bool)->CGFloat{
        // Preserve all shortcuts at normal scale on the built-in 1470 pt display.
        min(width-28,max(730,round(width*(system ? 0.94:0.88))))
    }
}
