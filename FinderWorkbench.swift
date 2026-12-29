import AppKit
import CryptoKit

/// Explicit, reversible Finder icons. Only adopt existing standard folders with
/// no custom icon. A nil icon restores each folder's native macOS artwork.
final class FinderFolders {
    private struct Identity: Codable, Equatable {
        let node: UInt64
        let device: UInt64
    }
    private struct Item: Codable {
        let folder: Identity
        let installed: Data
        let theme: Data
    }
    private let fm = FileManager.default
    private let home: URL
    private let state: URL
    private let names = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music"]

    init(home: URL, support: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) {
        self.home = home.standardizedFileURL
        self.state = support.appendingPathComponent("Blockdesk Workshop/FinderFolders.plist")
    }

    private func read() throws -> [String:Item] {
        if !fm.fileExists(atPath: state.path) { return [:] }
        return try PropertyListDecoder().decode([String:Item].self, from: Data(contentsOf: state))
    }

    private func save(_ items: [String:Item]) throws {
        try fm.createDirectory(at: state.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(items).write(to: state, options: .atomic)
    }

    private func identity(_ url: URL) -> Identity? {
        guard url.isFileURL, url.resolvingSymlinksInPath().path == url.path,
              let a = try? fm.attributesOfItem(atPath: url.path),
              a[.type] as? FileAttributeType == .typeDirectory,
              let node = a[.systemFileNumber] as? NSNumber, let device = a[.systemNumber] as? NSNumber
        else { return nil }
        return Identity(node: node.uint64Value, device: device.uint64Value)
    }

    private func unmodified(_ url: URL) -> Bool {
        // fileExists alone misses dangling symlinks. Treat every unknown icon
        // resource and every permissions failure as a reason to skip this folder.
        var file = stat()
        let path = url.appendingPathComponent("Icon\r").path
        guard lstat(path, &file) != 0, errno == ENOENT,
              let info = try? url.resourceValues(forKeys: [.customIconKey])
        else { return false }
        return info.customIcon == nil
    }

    // Fingerprint the ICNS payload, excluding the resource map's mutable fields.
    private func installedIcon(_ url: URL) -> Data? {
        let icon = url.appendingPathComponent("Icon\r")
        guard let a = try? fm.attributesOfItem(atPath: icon.path),
              a[.type] as? FileAttributeType == .typeRegular,
              let raw = try? Data(contentsOf: icon.appendingPathComponent("..namedfork/rsrc"), options: .mappedIfSafe),
              raw.count < 8*1024*1024, let range = raw.range(of: Data("icns".utf8)),
              range.upperBound+4 <= raw.count else { return nil }
        let n = raw[range.upperBound..<range.upperBound+4].reduce(0) { ($0 << 8) + Int($1) }
        guard n > 8, range.lowerBound+n <= raw.count else { return nil }
        return Data(SHA256.hash(data: raw[range.lowerBound..<range.lowerBound+n]))
    }

    private func icon(_ name: String) throws -> NSImage {
        let size = NSSize(width: 512, height: 512)
        let data = try artData(size: size) {
            NSGraphicsContext.current!.cgContext.scaleBy(x: 5.12, y: 5.12)
            drawFinderFolder(name: name, in: NSRect(x: 0, y: 0, width: 100, height: 100))
        }
        guard let img = NSImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        return img
    }

    /// Returns the number of themed folders on enable or restored folders on disable.
    @discardableResult func sync(enabled: Bool) throws -> Int {
        guard identity(home) != nil else { return 0 }
        var records = try read()
        let theme = Data(SHA256.hash(data: Skin.current.source))
        var count = 0
        var writable = false
        for name in names {
            let url = home.appendingPathComponent(name, isDirectory: true)
            guard let folder = identity(url) else { continue }
            let prior = records[name]
            if let prior = prior {
                guard prior.folder == folder, installedIcon(url) == prior.installed else {
                    // A replaced directory, manually removed icon or custom artwork is no longer ours.
                    if !enabled {
                        records[name] = nil
                        try save(records)
                    }
                    continue
                }
                if enabled && prior.theme == theme { count += 1; continue }
            } else {
                guard enabled && unmodified(url) else { continue }
            }
            let image = enabled ? try icon(name) : nil
            if !writable { try save(records); writable = true }
            guard identity(url) == folder,
                  prior.map({ installedIcon(url) == $0.installed }) ?? unmodified(url),
                  NSWorkspace.shared.setIcon(image, forFile: url.path, options: []),
                  identity(url) == folder else { continue }
            if enabled {
                guard let actual = installedIcon(url) else { throw CocoaError(.fileReadCorruptFile) }
                records[name] = Item(folder: folder, installed: actual, theme: theme)
            } else {
                guard installedIcon(url) == nil else { continue }
                records[name] = nil
            }
            try save(records)
            count += 1
        }
        return count
    }
}
