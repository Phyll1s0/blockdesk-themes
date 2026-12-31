import AppKit
import Darwin

// The child owns two reversible preferences. Closing its pipe (including
// when the app crashes) restores it. The only persistent bookkeeping is an
// allowlisted restore marker in our domain, to recover after interrupted logout.
final class DockSession {
    private var process: Process?
    private var life: FileHandle?
    private var done: DispatchSemaphore?

    init() {}
    deinit { end() }

    private enum Reply: UInt8, LocalizedError {
        case ready = 1, unchanged, busy, managed, noDock, writeFailed, startFailed

        var errorDescription: String? {
            switch self {
            case .busy: return "另一个景匣桌面进程正在管理程序坞。"
            case .managed: return "程序坞偏好受管理或使用了单独的主机设置，已保留原样。"
            case .noDock: return "未能确认当前用户的系统程序坞，已跳过自动隐藏。"
            case .writeFailed: return "未能应用程序坞的自动隐藏设置。"
            default: return "程序坞还原助手未就绪，已取消本次切换。"
            }
        }
    }

    func begin() throws {
        if process?.isRunning == true { return }
        end()
        guard let binary = Bundle.main.executableURL else { throw Reply.startFailed }
        let child = Process(), lifetime = Pipe(), ack = Pipe()
        let stopped = DispatchSemaphore(value: 0)
        child.executableURL = binary
        child.arguments = ["--dock-guard"]
        child.standardInput = lifetime
        child.standardOutput = ack
        child.terminationHandler = { _ in stopped.signal() }
        try child.run()
        process = child
        life = lifetime.fileHandleForWriting
        done = stopped
        let reader = ack.fileHandleForReading
        defer { try? reader.close() }
        var fd = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var byte: UInt8 = 0
        guard Darwin.poll(&fd, 1, 4000) > 0, Darwin.read(fd.fd, &byte, 1) == 1,
              let reply = Reply(rawValue: byte) else {
            end()
            throw Reply.startFailed
        }
        if reply == .ready { return }
        end()
        if reply != .unchanged { throw reply }
    }

    func end() {
        guard process != nil else { return }
        try? life?.close()
        life = nil
        // Wait for a normal undo, but never block the UI indefinitely.
        let completed = done?.wait(timeout: .now() + 2) == .success
        done = nil
        process = nil
        // The helper might have been terminated independently. If its marker
        // is still present, recover under the same exclusive lock.
        if completed, !DockMarker.read().isEmpty, let lock = Self.ownLock() {
            defer { Darwin.close(lock) }
            Self.restore(DockMarker.read(), reload: true)
        }
    }

    static func describe() -> String {
        let current = DockPrefs.read()
        var parts = [String]()
        for field in DockKey.allCases {
            let text = current[field].explicit.map { String(describing:$0) } ?? "unset"
            parts.append(field.rawValue + "=" + text)
        }
        parts.append("effective=" + String(current[.hide].satisfied))
        parts.append("managed=" + String(DockKey.allCases.contains { current[$0].managed }))
        parts.append("systemDock=" + String(DockPrefs.dockPID() != nil))
        return parts.joined(separator:", ")
    }

    static var restorePending: Bool { !DockMarker.read().isEmpty }

    // Reuse the same per-user identity checks for explicit pin edits.
    static func dockProcess()->pid_t?{DockPrefs.dockPID()}
    static func reloadDock(_ pid:pid_t)->Bool{DockPrefs.reload(pid)}

    private static func executable(_ pid: pid_t) -> String? {
        guard pid > 1 else { return nil }
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
        return String(cString: path)
    }

    // Lock a stable, private path across updates and duplicate app copies.
    // The tiny, empty file is in the user's temporary directory; the lock
    // itself disappears immediately when its owner exits.
    private static func ownLock() -> Int32? {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("studio.blockdesk.workshop.dock.lock").path
        let fd = Darwin.open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        var s = stat()
        guard fstat(fd, &s) == 0, (s.st_mode & S_IFMT) == S_IFREG, s.st_uid == getuid(),
              s.st_nlink == 1, flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            Darwin.close(fd)
            return nil
        }
        return fd
    }

    private static func restore(_ original: DockMarker, reload: Bool, previousPID: pid_t? = nil) {
        guard !original.isEmpty else { return }
        let current = DockPrefs.read()
        guard current.synchronized else { return } // Keep the marker for a retry.
        // Restore independently: for example, a new delay set by the user must
        // survive even if the original autohide value still needs restoring.
        let restore = original.retained(by:current)
        guard !restore.isEmpty else { _ = DockMarker.store(.init()); return }
        guard DockPrefs.write(restore) else {
            NSLog("Lake Workshop: failed to synchronize Dock preferences on restore")
            return
        }
        _ = DockMarker.store(.init())
        if reload {
            // Refresh Launch Services after the previous instance exited.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
            if let pid = DockPrefs.dockPID(), pid != previousPID {
                _ = DockPrefs.reload(pid)
            }
        }
    }

    // Call at the top of main.swift, before NSApplication.shared or any UI.
    static func runHelperIfNeeded() -> Bool {
        guard CommandLine.arguments.dropFirst().first == "--dock-guard" else { return false }
        var input = stat(), output = stat()
        let parent = getppid()
        guard CommandLine.arguments.count == 2, getuid() == geteuid(), getuid() != 0,
              DockPrefs.sameUser(parent),
              let binary = executable(getpid()), binary == executable(parent),
              fstat(STDIN_FILENO, &input) == 0, (input.st_mode & S_IFMT) == S_IFIFO,
              fstat(STDOUT_FILENO, &output) == 0, (output.st_mode & S_IFMT) == S_IFIFO else { return true }
        // If the parent goes away before our acknowledgment, write must fail
        // normally instead of terminating us before the defer can run.
        guard fcntl(STDOUT_FILENO, F_SETNOSIGPIPE, 1) == 0 else { return true }
        func reply(_ state: Reply) -> Bool {
            var b = state.rawValue
            return Darwin.write(STDOUT_FILENO, &b, 1) == 1
        }
        guard let lock = ownLock() else { _ = reply(.busy); return true }
        defer { Darwin.close(lock) }
        // A login item can start before the system Dock is known to Launch Services.
        var target = DockPrefs.dockPID()
        for _ in 0..<20 where target == nil && getppid() == parent {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.10))
            target = DockPrefs.dockPID()
        }
        guard getppid() == parent else { return true }
        let old = DockPrefs.read()
        guard old.synchronized else { _ = reply(.writeFailed); return true }
        // Each key has separate ownership. A pre-existing true autohide is
        // never changed, even if its delay is currently at the system default.
        let pending = DockMarker.read()
        var owned = pending.retained(by:old)
        var reloadOnExit = !owned.isEmpty
        var replacedPID: pid_t?
        defer { restore(owned, reload: reloadOnExit, previousPID: replacedPID) }
        var updates = DockMarker()
        for key in DockKey.allCases where !old[key].satisfied {
            guard !old[key].managed, let original = DockValue(key, old[key].explicit) else {
                _ = reply(.managed); return true
            }
            owned.values[key] = original
            updates.values[key] = .number(key.target)
        }
        if owned.isEmpty {
            if !pending.isEmpty { _ = DockMarker.store(.init()) }
            _ = reply(.unchanged)
            return true
        }
        guard let pid = target, getppid() == parent else { _ = reply(.noDock); return true }
        // Persist the original values before touching Dock. Also translates
        // WorkshopDockRestoreV1 when recovering from a 0.4 logout.
        guard DockMarker.store(owned) else { _ = reply(.writeFailed); return true }
        if !updates.isEmpty {
            guard DockPrefs.write(updates) else { _ = reply(.writeFailed); return true }
            let verified = DockPrefs.read()
            guard verified.synchronized, DockKey.allCases.allSatisfy({verified[$0].satisfied}) else {
                _ = reply(.writeFailed); return true
            }
            guard DockPrefs.reload(pid) else { _ = reply(.noDock); return true }
            replacedPID = pid
            reloadOnExit = true
        }
        guard reply(.ready) else { return true }
        var inputPoll = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        while true {
            let n = Darwin.poll(&inputPoll, 1, 2000)
            if n < 0 && errno == EINTR { continue }
            if n != 0 { break } // EOF, hangup, error or explicit end.
            // Relinquish ownership as soon as a manual change is observed.
            if getppid() != parent { break }
            let check = autoreleasepool { DockPrefs.read() }
            if check.synchronized {
                let stillOurs = owned.retained(by: check)
                if stillOurs.values.count < owned.values.count {
                    owned = stillOurs
                    _ = DockMarker.store(owned)
                    if owned.isEmpty { break }
                }
            }
        }
        return true
    }
}

// The native Dock is still available via system controls. A long reveal
// interval keeps an ordinary trip to the bottom edge from summoning two docks.
private enum DockKey: String, CaseIterable {
    case hide = "autohide", delay = "autohide-delay"
    var target: NSNumber { self == .hide ? NSNumber(value:true) : NSNumber(value:86_400.0) }

    func matches(_ value:Any?) -> Bool {
        guard let n = value as? NSNumber else { return false }
        return self == .hide ? n.boolValue : n.doubleValue == target.doubleValue
    }
}

// Never copy arbitrary keys or objects from the restore marker into Dock.
// Keeping the original NSNumber preserves integral versus real values.
private enum DockValue {
    case absent, number(NSNumber)
    init?(_ field:DockKey, _ value:Any?) {
        guard let raw = value else { self = .absent; return }
        guard let n = raw as? NSNumber, n.doubleValue.isFinite else { return nil }
        switch field {
        case .hide: guard n.doubleValue == 0 else { return nil }
        case .delay: guard CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        }
        self = .number(n)
    }
}

private struct DockSnapshot {
    struct Status {
        var explicit: Any?
        var satisfied: Bool
        var managed: Bool
    }
    var synchronized: Bool
    var keys = [DockKey:Status]()
    subscript(_ key:DockKey) -> Status { keys[key]! }
}

private struct DockMarker {
    var values = [DockKey:DockValue]()
    var isEmpty:Bool { values.isEmpty }
    func retained(by snapshot: DockSnapshot) -> DockMarker {
        DockMarker(values:values.filter { key, _ in
            let state = snapshot[key]
            return !state.managed && state.satisfied && key.matches(state.explicit)
        })
    }
    static func read() -> DockMarker {
        var marker = DockMarker()
        let (map,legacy) = DockStorage.read()
        if let map = map {
            for field in DockKey.allCases {
                guard let raw = map[field.rawValue] else { continue }
                if raw as? String == "absent" { marker.values[field] = .absent }
                else { marker.values[field] = DockValue(field,raw) }
            }
        } else {
            switch legacy {
            case "absent": marker.values[.hide] = .absent
            case "disabled": marker.values[.hide] = .number(NSNumber(value:false))
            case "numericZero": marker.values[.hide] = .number(NSNumber(value:0))
            default: break
            }
        }
        return marker
    }
    static func store(_ marker:DockMarker) -> Bool {
        var map = [String:Any]()
        for (field,value) in marker.values {
            switch value {
            case .absent: map[field.rawValue] = "absent"
            case .number(let n): map[field.rawValue] = n
            }
        }
        return DockStorage.store(map)
    }
}

// Isolated I/O for the two domains. Tests replace both of these adapters.
private enum DockStorage {
    private static let marker = "WorkshopDockRestoreV2"
    private static let legacy = "WorkshopDockRestoreV1"
    private static let own = kCFPreferencesCurrentApplication
    static func read() -> ([String:Any]?, String?) {
        guard CFPreferencesSynchronize(own,kCFPreferencesCurrentUser,kCFPreferencesAnyHost) else { return (nil,nil) }
        let current = CFPreferencesCopyValue(marker as CFString,own,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
        let previous = CFPreferencesCopyValue(legacy as CFString,own,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
        return (current as? [String:Any], previous as? String)
    }
    static func store(_ map:[String:Any]) -> Bool {
        let remove = map.isEmpty ? [legacy,marker] : [legacy]
        let changes:[String:Any] = map.isEmpty ? [:] : [marker:map]
        CFPreferencesSetMultiple(changes as CFDictionary,remove as CFArray,own,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
        return CFPreferencesSynchronize(own,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
    }
}

private enum DockPrefs {
    static let domain = "com.apple.dock" as CFString
    static func read() -> DockSnapshot {
        var result = DockSnapshot(synchronized:CFPreferencesAppSynchronize(domain))
        for field in DockKey.allCases {
            let key = field.rawValue as CFString
            let explicit = CFPreferencesCopyValue(key,domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
            let local = CFPreferencesCopyValue(key,domain,kCFPreferencesCurrentUser,kCFPreferencesCurrentHost)
            let actual = CFPreferencesCopyAppValue(key,domain)
            let managed = !result.synchronized || local != nil || CFPreferencesAppValueIsForced(key,domain)
            result.keys[field] = .init(explicit:explicit,satisfied:field.matches(actual),managed:managed)
        }
        return result
    }

    static func write(_ marker:DockMarker) -> Bool {
        var changes = [String:Any](), remove = [String]()
        for (field,value) in marker.values {
            switch value {
            case .absent: remove.append(field.rawValue)
            case .number(let n): changes[field.rawValue] = n
            }
        }
        CFPreferencesSetMultiple(changes as CFDictionary,remove as CFArray,domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
        return CFPreferencesSynchronize(domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
    }

    static func sameUser(_ pid: pid_t) -> Bool {
        guard pid > 1 else { return false }
        var info = proc_bsdinfo()
        let bytes = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, bytes) == bytes,
              info.pbi_uid == getuid(), info.pbi_ruid == getuid() else { return false }
        return true
    }

    private static func verified(_ pid: pid_t) -> Bool {
        guard sameUser(pid) else { return false }
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return false }
        return String(cString: path) == "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock"
    }

    static func dockPID() -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            .map(\.processIdentifier).first(where: verified)
    }

    static func reload(_ pid: pid_t) -> Bool {
        // No global process matching. Only the same user's verified system Dock
        // can receive a normal termination request. macOS relaunches it.
        verified(pid) && Darwin.kill(pid, SIGTERM) == 0
    }
}
