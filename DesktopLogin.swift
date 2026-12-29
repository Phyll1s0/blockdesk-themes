import Foundation
import ServiceManagement

/// The login item belongs to SceneDesktop.app, never the importer window.
/// Share the wire values with the panel. Only the desktop bundle may write.
enum DesktopLogin: String, Sendable {
    case notRegistered, notFound, requiresApproval, enabled

    var registered: Bool { self == .enabled || self == .requiresApproval }

    struct Problem: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func read() throws -> Self {
        switch SMAppService.mainApp.status {
        case .enabled: return .enabled
        case .notRegistered: return .notRegistered
        case .requiresApproval: return .requiresApproval
        case .notFound: return .notFound
        @unknown default: throw Problem(message: "无法识别系统登录项状态。")
        }
    }

    /// Set a target, not a blind toggle. A pending approval must never be
    /// discarded or resubmitted just because the panel was reopened.
    static func update(_ enable: Bool, status: () throws -> Self,
                       register: () throws -> Void, unregister: () throws -> Void) throws -> Self {
        let before = try status()
        if before.registered == enable { return before }
        do {
            if enable { try register() }
            else { try unregister() }
        } catch {
            // The system or another instance may already have made the change.
            let now = try status()
            if now.registered == enable { return now }
            throw Problem(message: "macOS 未能更新景匣桌面的登录项。"+error.localizedDescription)
        }
        let after = try status()
        guard after.registered == enable else {
            throw Problem(message: "macOS 尚未确认更改。请在「登录项与扩展」中核对。")
        }
        return after
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) throws -> Self {
        guard geteuid() != 0, Bundle.main.bundleIdentifier == "studio.blockdesk.workshop" else {
            throw Problem(message: "请以普通用户运行景匣内置的桌面组件。")
        }
        let service = SMAppService.mainApp
        return try update(enabled, status: read, register: { try service.register() },
                          unregister: { try service.unregister() })
    }
}
