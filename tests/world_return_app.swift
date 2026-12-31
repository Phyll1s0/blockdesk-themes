import AppKit

/// Disposable process used by world_return.sh. Only these windows are ever
/// closed or minimized. No Apple Events or synthesized keyboard input.
@main struct ProbeApp {
    @MainActor static func main(){
        let app=NSApplication.shared
        let bundle=Bundle.main.bundleURL
        let root=bundle.deletingLastPathComponent()
        let kind=bundle.deletingPathExtension().lastPathComponent
        let screen=NSScreen.main!.visibleFrame
        var windows=[NSWindow]()
        func mark(_ suffix:String) {
            FileManager.default.createFile(atPath:root.appendingPathComponent(kind+suffix).path,contents:Data())
        }
        for i in 0..<(kind=="Other" || kind=="Quick" ? 1:2) {
            let offset=CGFloat(i)*28
            let panel=NSWindow(contentRect:NSRect(x:screen.maxX-340-offset,y:screen.minY+70+offset,width:258,height:110),
                               styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            panel.isReleasedWhenClosed=false
            panel.title="景匣 · 返回测试 \(i+1)"
            panel.makeKeyAndOrderFront(nil)
            windows.append(panel)
        }
        DispatchQueue.main.async{
            windows.last?.makeKeyAndOrderFront(nil)
            NSApp.activate()
            mark(".started")
        }
        func later(_ t:TimeInterval,_ action:@escaping @MainActor ()->Void){
            DispatchQueue.main.asyncAfter(deadline:.now()+t){action()}
        }
        if kind=="Quick" {
            later(0.29){windows[0].close();mark(".last")}
        }else if kind != "Other" {
            later(0.7){windows[1].close();mark(".one")}
            later(2.1){
                if kind=="Switch" {
                    NSWorkspace.shared.openApplication(at:root.appendingPathComponent("Other.app"),
                        configuration:NSWorkspace.OpenConfiguration()){_,_ in}
                }else if kind=="Minimize"{windows[0].miniaturize(nil)}
                else{windows[0].close()}
                mark(".last")
                if kind=="Quit" {NSApp.terminate(nil)}
            }
            if kind=="Switch" {later(2.85){windows[0].close()}}
        }
        // Remain running after the last window, as an editor or browser would.
        let expiry=ProcessInfo.processInfo.systemUptime+10
        Timer.scheduledTimer(withTimeInterval:0.1,repeats:true){_ in
            if ProcessInfo.processInfo.systemUptime>expiry ||
                FileManager.default.fileExists(atPath:root.appendingPathComponent(kind+".done").path) {
                NSApp.terminate(nil)
            }
        }
        withExtendedLifetime(windows){app.run()}
    }
}
