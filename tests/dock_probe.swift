import AppKit

/// Windowless, disposable regular application. In the "Cancel" variant
/// simulate a user refusing the save dialog instead of editing real files.
@main final class DockProbe:NSObject,NSApplicationDelegate {
    let root=Bundle.main.bundleURL.deletingLastPathComponent()
    let name=Bundle.main.bundleURL.deletingPathExtension().lastPathComponent
    var leaving=false
    func mark(_ key:String){
        FileManager.default.createFile(atPath:root.appendingPathComponent(name+key).path,contents:Data())
    }
    func applicationDidFinishLaunching(_ note:Notification){
        mark(".started")
        let timeout=ProcessInfo.processInfo.systemUptime+25
        Timer.scheduledTimer(withTimeInterval:0.07,repeats:true){[self] _ in
            if ProcessInfo.processInfo.systemUptime>timeout ||
                FileManager.default.fileExists(atPath:root.appendingPathComponent(name+".done").path) {
                leaving=true
                NSApp.terminate(nil)
            }
        }
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if leaving{return .terminateNow}
        mark(".requested")
        if name=="Cancel"{return .terminateCancel}
        if name=="Delayed"{
            DispatchQueue.main.asyncAfter(deadline:.now()+0.8){sender.reply(toApplicationShouldTerminate:true)}
            return .terminateLater
        }
        return .terminateNow
    }
    static func main(){
        let app=NSApplication.shared
        let delegate=DockProbe()
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
