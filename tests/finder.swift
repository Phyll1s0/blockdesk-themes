import AppKit

@main struct FinderIntegration {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: temp) }
        let home = temp.appendingPathComponent("Home", isDirectory: true)
        let support = temp.appendingPathComponent("Support", isDirectory: true)
        func folder(_ name: String) -> URL { home.appendingPathComponent(name, isDirectory: true) }
        func make(_ name: String) throws { try fm.createDirectory(at: folder(name), withIntermediateDirectories: true) }
        func icon(_ name: String) -> Data? {
            try? Data(contentsOf: folder(name).appendingPathComponent("Icon\r/..namedfork/rsrc"))
        }
        func visible(_ name: String) throws -> [String] {
            try fm.contentsOfDirectory(at: folder(name), includingPropertiesForKeys: nil,
                                       options: .skipsHiddenFiles).map { $0.lastPathComponent }.sorted()
        }
        let names = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music"]
        for name in names + ["Other"] { try make(name) }
        let sentinel = Data("unchanged".utf8)
        let file = folder("Desktop").appendingPathComponent("Readme")
        try sentinel.write(to: file)
        let folders = FinderFolders(home: home, support: support)
        Skin.current = try Skin.read(URL(fileURLWithPath: "macos/Resources/Sixth.blockskin"))
        let first = try folders.sync(enabled: true)
        precondition(first == 6 && icon("Other") == nil)
        let before = names.compactMap(icon)
        precondition(before.count == 6 && Set(before).count == 6)
        let second = try folders.sync(enabled: true)
        precondition(second == 6 && before == names.compactMap(icon))
        for name in names {
            let list = try visible(name)
            precondition(list == (name == "Desktop" ? ["Readme"] : []))
        }

        // A fresh instance must be able to restore without the first process.
        let fresh = FinderFolders(home: home, support: support)
        let restored = try fresh.sync(enabled: false)
        precondition(restored == 6 && names.compactMap(icon).isEmpty)
        let remaining = try Data(contentsOf: file)
        precondition(remaining == sentinel)

        // Skip custom art, absent folders, a symlink, and an unexpected icon file.
        let custom = NSImage(named: NSImage.folderName)!
        precondition(NSWorkspace.shared.setIcon(custom, forFile: folder("Desktop").path, options: []))
        let personal = icon("Desktop")
        try fm.removeItem(at: folder("Movies"))
        try fm.removeItem(at: folder("Music"))
        try fm.createSymbolicLink(at: folder("Music"), withDestinationURL: folder("Other"))
        let unknown = folder("Downloads").appendingPathComponent("Icon\r")
        try sentinel.write(to: unknown)
        let partial = try fresh.sync(enabled: true)
        precondition(partial == 2 && icon("Desktop") == personal && icon("Other") == nil)
        precondition(!fm.fileExists(atPath: folder("Movies").path))
        let untouched = try Data(contentsOf: unknown)
        precondition(untouched == sentinel)
        let firstPicture = icon("Pictures")
        precondition(NSWorkspace.shared.setIcon(custom, forFile: folder("Documents").path, options: []))
        let changed = icon("Documents")
        Skin.current = Skin.orbit
        let updated = try fresh.sync(enabled: true)
        precondition(updated == 1 && icon("Pictures") != firstPicture)
        let last = try fresh.sync(enabled: false)
        precondition(last == 1 && icon("Pictures") == nil && icon("Documents") == changed && icon("Desktop") == personal)
        let final = try visible("")
        precondition(Set(final) == Set(names.filter { $0 != "Movies" } + ["Other"]))
        print("PASS · six Finder locations, invisible resources, repeat, restore, custom icons, symlinks and missing paths")
    }
}
