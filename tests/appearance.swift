import AppKit

// Compilation verifies the locally installed System Events dictionary.
// Never execute the script or request permission in a test.
@main struct AppearanceChecks {
    static func main(){
        precondition(SystemAppearance.title(dark:false,preview:false)=="切换到系统深色")
        precondition(SystemAppearance.title(dark:true,preview:false)=="切换到系统浅色")
        precondition(SystemAppearance.title(dark:false,preview:true)=="预览夜晚")
        precondition(SystemAppearance.title(dark:true,preview:true)=="预览白天")
        var error:NSDictionary?
        let script=NSAppleScript(source:SystemAppearance.source)!
        precondition(script.compileAndReturnError(&error),String(describing:error))
        print("PASS · Appearance labels and System Events script compilation (no execution)")
    }
}
