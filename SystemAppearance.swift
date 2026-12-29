import AppKit

/// Only an explicit user action may ask System Events to set Appearance.
/// No theme data is ever evaluated as AppleScript.
enum SystemAppearance {
    static var isDark:Bool {
        NSApp.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua
    }

    static func title(dark:Bool, preview:Bool) -> String {
        if preview {return dark ? "预览白天":"预览夜晚"}
        return dark ? "切换到系统浅色":"切换到系统深色"
    }

    static let source = """
    tell application "System Events"
        tell appearance preferences
            set dark mode to not dark mode
            return dark mode
        end tell
    end tell
    """
    struct Failure:LocalizedError {
        let errorDescription:String?
        init(_ message:String){errorDescription=message}
    }
    static func toggle() throws -> Bool {
        guard let script=NSAppleScript(source:source) else{throw Failure("系统外观切换不可用。")}
        var error:NSDictionary?
        let result=script.executeAndReturnError(&error)
        if let error=error {
            let n=(error[NSAppleScript.errorNumber] as? NSNumber)?.intValue
            if n == -1743 || n == -1744 {
                throw Failure("没有自动化权限。可在「系统设置 → 隐私与安全性 → 自动化」中允许湖畔工坊控制“系统事件”，或从控制中心手动切换外观。")
            }
            throw Failure("macOS 未确认外观更改。请在「系统设置 → 外观」检查当前模式。")
        }
        return result.booleanValue
    }
}
