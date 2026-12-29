import AppKit
@main struct FinderIntegration{
    static func main()throws{
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let fm=FileManager.default
        let temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? fm.removeItem(at:temp)}
        let root=temp.appendingPathComponent("方境 · 工作台")
        for name in ["项目","笔记","影像","声音","自定义"]{
            try fm.createDirectory(at:root.appendingPathComponent(name),withIntermediateDirectories:true)
        }
        let bench=FinderWorkbench(root:root,support:temp)
        Skin.current=try Skin.read(URL(fileURLWithPath:"Sixth.blockskin"))
        let a=try bench.sync(enabled:true)
        precondition(a==5 && !fm.fileExists(atPath:root.appendingPathComponent("自定义/Icon\r").path))
        let personal=root.appendingPathComponent("声音")
        precondition(NSWorkspace.shared.setIcon(NSImage(named:NSImage.folderName),forFile:personal.path,options:[]))
        Skin.current=Skin.orbit
        let b=try bench.sync(enabled:true)
        precondition(b==4)
        let c=try bench.sync(enabled:false)
        precondition(c==4 && fm.fileExists(atPath:personal.appendingPathComponent("Icon\r").path))
        print("PASS · temporary Finder folders, reskin, manual change and restore")
    }
}
