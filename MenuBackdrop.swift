import AppKit
import ImageIO
import CryptoKit

/// Optional per-display wallpaper bridge. Call on the main thread.
/// A different URL can mean a different Space or a user change. Never follow it.
final class MenuBackdrop {
    private let workspace = NSWorkspace.shared
    private let files = FileManager.default
    private let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Blockdesk Workshop/MenuBackdrop", isDirectory: true)
    private var confirmations: [String: DispatchWorkItem] = [:]

    private struct Asset: Codable, Equatable {
        let token: UUID
        let digest: Data
    }

    private struct Record: Codable, Equatable {
        let original: URL
        let options: Data
        var active: Asset?
        var pending: Asset?
        // Both keys are absent in the original main-display journal.
        var displayID: String?
        var restoring: Bool?
    }

    private enum Failure: LocalizedError {
        case unavailable, changed, unsupported, missing
        var errorDescription: String? {
            switch self {
            case .unavailable: return "暂时无法确认显示器或壁纸设置。"
            case .changed: return "壁纸、显示器或桌面空间已变化，已保留当前壁纸。"
            case .unsupported: return "仅支持本地单张 PNG 或 JPEG 静态壁纸，已保留原壁纸。"
            case .missing: return "找不到可用的原壁纸文件，已保留当前设置。"
            }
        }
    }

    private func identifier(_ screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              CGDisplayMirrorsDisplay(number.uint32Value) == kCGNullDirectDisplay,
              let id = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, id) as String
    }

    // Display indices, frames and the primary display can all change at runtime.
    private func connected(_ display: String) -> NSScreen? {
        let matches = NSScreen.screens.filter { identifier($0) == display }
        return matches.count == 1 ? matches.first : nil
    }

    private func folder(_ display: String) -> URL {
        root.appendingPathComponent(display, isDirectory: true)
    }

    private func journal(_ display: String) -> URL {
        folder(display).appendingPathComponent("Restore.plist")
    }

    private func load(_ display: String) throws -> Record {
        let record = try PropertyListDecoder().decode(Record.self, from: Data(contentsOf: journal(display)))
        guard record.displayID == nil || record.displayID == display else { throw Failure.changed }
        return record
    }

    private func save(_ record: Record, for display: String) throws {
        try PropertyListEncoder().encode(record).write(to: journal(display), options: .atomic)
    }

    func hasRecord(_ screen: NSScreen) -> Bool {
        guard let display = identifier(screen) else { return false }
        return files.fileExists(atPath: journal(display).path)
    }

    func owns(_ screen: NSScreen) -> Bool {
        guard let display = identifier(screen), let live = connected(display),
              let record = try? load(display), let current = workspace.desktopImageURL(for: live)
        else { return false }
        return owner(current, record: record, in: folder(display)) != nil
    }

    private func isStatic(_ url: URL) -> Bool {
        guard url.isFileURL, ["png", "jpg", "jpeg"].contains(url.pathExtension.lowercased()),
              let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .volumeIsLocalKey]),
              info.isRegularFile == true, info.isSymbolicLink == false, info.volumeIsLocal == true,
              files.isReadableFile(atPath: url.path),
              let image = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(image) == 1,
              let kind = CGImageSourceGetType(image) else { return false }
        return ["public.jpeg", "public.png"].contains(kind as String)
    }

    private typealias Options = [NSWorkspace.DesktopImageOptionKey: Any]
    private func unpack(_ data: Data) throws -> Options {
        let classes: [AnyClass] = [NSDictionary.self, NSString.self, NSNumber.self, NSColor.self, NSColorSpace.self, NSData.self]
        guard let values = try NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: data) as? [String: Any]
        else { throw Failure.unavailable }
        return Dictionary(uniqueKeysWithValues: values.map { (NSWorkspace.DesktopImageOptionKey(rawValue: $0.key), $0.value) })
    }

    private func picture(_ asset: Asset, in folder: URL) -> URL {
        folder.appendingPathComponent(asset.token.uuidString + ".png")
    }

    private func owner(_ url: URL, record: Record, in folder: URL) -> Asset? {
        guard let asset = [record.active, record.pending].compactMap({ $0 }).first(where: {
            picture($0, in: folder).standardizedFileURL == url.standardizedFileURL
        }), matches(asset, in: folder) else { return nil }
        return asset
    }

    private func matches(_ asset: Asset, in folder: URL) -> Bool {
        let url = picture(asset, in: folder)
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              info.isRegularFile == true, info.isSymbolicLink == false,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return Data(SHA256.hash(data: data)) == asset.digest
    }

    private func retire(_ asset: Asset?, in folder: URL) {
        guard let asset = asset, !NSScreen.screens.isEmpty else { return }
        let url = picture(asset, in: folder)
        for display in NSScreen.screens {
            guard let current = workspace.desktopImageURL(for: display),
                  current.standardizedFileURL != url.standardizedFileURL else { return }
        }
        if matches(asset, in: folder) { try? files.removeItem(at: url) }
    }

    // A delayed callback is valid only for this precise transaction. Never
    // overwrite a later request, a manual edit or another display's settings.
    private func schedule(_ display: String, record: Record, attempt: Int,
                          _ action: @escaping (MenuBackdrop) throws -> Void) {
        let delays = [0.16, 0.45, 1.0]
        guard delays.indices.contains(attempt) else { return }
        confirmations.removeValue(forKey: display)?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.confirmations[display] = nil
            guard (try? self.load(display)) == record else { return }
            do { try action(self) }
            catch { NSLog("Blockdesk backdrop confirmation: %@", error.localizedDescription) }
        }
        confirmations[display] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt], execute: work)
    }

    // AppKit may briefly report the old URL after accepting a change. Only
    // promote pending -> active or remove a restore journal on positive readback.
    private func confirm(_ display: String, record: Record, attempt: Int = 0) throws {
        guard let live = connected(display), let current = workspace.desktopImageURL(for: live),
              try load(display) == record else { return }
        let directory = folder(display)
        let restoring = record.restoring == true
        let target = restoring ? record.original : record.pending.map { picture($0, in: directory) }
        guard let target else { return }
        guard target.standardizedFileURL == current.standardizedFileURL else {
            schedule(display, record: record, attempt: attempt) {
                try $0.confirm(display, record: record, attempt: attempt + 1)
            }
            return
        }
        if restoring {
            try files.removeItem(at: journal(display))
            retire(record.active, in: directory)
            retire(record.pending, in: directory)
        } else {
            guard let pending = record.pending, matches(pending, in: directory) else { throw Failure.changed }
            var committed = record
            committed.active = pending
            committed.pending = nil
            try save(committed, for: display)
            retire(record.active, in: directory)
        }
    }

    func present(_ png: Data, on screen: NSScreen) throws {
        guard let display = identifier(screen), let live = connected(display),
              let current = workspace.desktopImageURL(for: live),
              let source = CGImageSourceCreateWithData(png as CFData, nil),
              CGImageSourceGetType(source) as String? == "public.png", CGImageSourceGetCount(source) == 1
        else { throw Failure.unavailable }
        let directory = folder(display)
        let digest = Data(SHA256.hash(data: png))
        var record: Record
        if hasRecord(live) {
            record = try load(display)
            if record.restoring == true && current.standardizedFileURL == record.original.standardizedFileURL {
                try confirm(display, record: record)
                guard !hasRecord(live) else { throw Failure.changed }
                return try present(png, on: live)
            }
            guard let active = owner(current, record: record, in: directory) else { throw Failure.changed }
            guard isStatic(record.original) else { throw Failure.missing }
            _ = try unpack(record.options)
            if let pending = record.pending, pending != active {
                // A second refresh while a switch is pending must not lose
                // the URL macOS may still be applying.
                try confirm(display, record: record)
                if pending.digest == digest { return }
                throw Failure.changed
            }
            record.active = active
            record.pending = nil
            record.displayID = display
            record.restoring = nil
            if active.digest == digest {
                confirmations.removeValue(forKey: display)?.cancel()
                if try load(display) != record { try save(record, for: display) }
                return
            }
        } else {
            guard isStatic(current), !current.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/"),
                  let options = workspace.desktopImageOptions(for: live) else { throw Failure.unsupported }
            let values = Dictionary(uniqueKeysWithValues: options.map { ($0.key.rawValue, $0.value) })
            let data = try NSKeyedArchiver.archivedData(withRootObject: values, requiringSecureCoding: true)
            _ = try unpack(data)
            record = Record(original: current, options: data, displayID: display)
        }
        try files.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let token = Asset(token: UUID(), digest: digest)
        let next = picture(token, in: directory)
        try png.write(to: next, options: .withoutOverwriting)
        let previous = record
        record.pending = token
        do { try save(record, for: display) }
        catch { retire(token, in: directory); throw error }
        confirmations.removeValue(forKey: display)?.cancel()
        func discardUnappliedToken() throws {
            guard (try? load(display)) == record else { return }
            if previous.active == nil { try files.removeItem(at: journal(display)) }
            else { try save(previous, for: display) }
            retire(token, in: directory)
        }
        guard let target = connected(display),
              workspace.desktopImageURL(for: target)?.standardizedFileURL == current.standardizedFileURL
        else {
            // This request has not been submitted to AppKit. Undo only its
            // journal entry, never the screen change which interrupted it.
            try discardUnappliedToken()
            throw Failure.changed
        }
        do {
            try workspace.setDesktopImageURL(next, for: target, options: [:])
        } catch {
            // An explicit rejection with the old URL still in place can be
            // rolled back. Keep the journal in every ambiguous case.
            if let check = connected(display),
               workspace.desktopImageURL(for: check)?.standardizedFileURL == current.standardizedFileURL {
                try discardUnappliedToken()
            }
            throw error
        }
        try confirm(display, record: record)
    }

    func restore() {
        // Disconnected displays retain their journals for a later reconnect.
        for screen in NSScreen.screens { restore(on: screen) }
    }

    func restore(on screen: NSScreen) {
        guard let display = identifier(screen), hasRecord(screen) else { return }
        confirmations.removeValue(forKey: display)?.cancel()
        do { try restore(display, attempt: 0) }
        catch { NSLog("Blockdesk backdrop restore: %@", error.localizedDescription) }
    }

    private func restore(_ display: String, attempt: Int) throws {
        guard let live = connected(display), let current = workspace.desktopImageURL(for: live) else { return }
        var record = try load(display)
        if current.standardizedFileURL == record.original.standardizedFileURL {
            if record.restoring == true {
                try confirm(display, record: record)
            } else if record.pending != nil {
                // Pause can race the first application of a new wallpaper.
                // Retry only while the original or our own image is showing.
                schedule(display, record: record, attempt: attempt) {
                    try $0.restore(display, attempt: attempt + 1)
                }
            }
            return
        }
        guard owner(current, record: record, in: folder(display)) != nil else { return }
        guard isStatic(record.original) else { throw Failure.missing }
        let options = try unpack(record.options)
        record.displayID = display
        record.restoring = true
        try save(record, for: display)
        guard let target = connected(display),
              workspace.desktopImageURL(for: target)?.standardizedFileURL == current.standardizedFileURL else { return }
        try workspace.setDesktopImageURL(record.original, for: target, options: options)
        try confirm(display, record: record)
    }
}
