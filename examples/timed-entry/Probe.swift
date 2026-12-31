// Standalone experiment. No notifications, panels, login items or wallpaper writes.
import Foundation
import Metal

private enum Slot: Int, CaseIterable {
    case day, dusk, night
    var name: String { ["白天", "黄昏", "夜晚"][rawValue] }

    // Match the three-clip version of examples/fontaine/screensaver/Sky.m.
    static func at(_ minute: Int) -> Slot {
        switch minute {
        case 360..<960: return .day
        case 960..<1140: return .dusk
        default: return .night
        }
    }
}

private struct Cycle {
    private var gate = GateLatch()
    private var prepared: Slot?

    mutating func lock(at minute: Int) {
        // In a live integration the active wallpaper ID would take precedence.
        guard !gate.armed else { return }
        _ = gate.observe(GateLatch.lock, session: .locked, enabled: true)
        prepared = Slot.at(minute)
    }

    mutating func unlock(session: GateSession) -> Slot? {
        defer { prepared = nil }
        guard gate.observe(GateLatch.unlock, session: session, enabled: true) else { return nil }
        return prepared
    }
}

@main
struct Probe {
    static func main() async {
        do {
            let files = CommandLine.arguments.dropFirst().map {
                URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath()
            }
            guard files.count == 3 else { throw GateClipError("请依次传入白天、黄昏和夜晚的无声短片。") }
            guard let device = MTLCreateSystemDefaultDevice() else { throw GateClipError("需要 Metal 设备。") }
            for slot in Slot.allCases {
                let url = files[slot.rawValue]
                let reader = try await GateReader(url)
                var count = 0
                while reader.next() != nil { count += 1 }
                let film = try await GateFilm(url: url, device: device)
                guard count > 0, film.opening != nil, film.frame(at: 0).texture.width > 0 else {
                    throw GateClipError(slot.name + "没有可预备的首帧。")
                }
                print("\(slot.name) · \(count) 帧 · Metal 首帧就绪")
            }

            var cycle = Cycle()
            precondition(cycle.unlock(session: .desktop) == nil)
            for (minute, expected) in [(359, Slot.night), (360, .day), (959, .day),
                                       (960, .dusk), (1139, .dusk), (1140, .night),
                                       (1439, .night), (0, .night)] {
                cycle.lock(at: minute)
                precondition(cycle.unlock(session: .desktop) == expected)
                precondition(cycle.unlock(session: .desktop) == nil)
                print(String(format: "%02d:%02d", minute / 60, minute % 60), expected.name)
            }

            // A repeated lock notification after the boundary must not swap out
            // the first frame. Start using the new slot on the next real lock.
            cycle.lock(at: 1139)
            cycle.lock(at: 1141)
            precondition(cycle.unlock(session: .desktop) == .dusk)
            cycle.lock(at: 1141)
            precondition(cycle.unlock(session: .desktop) == .night)
            cycle.lock(at: 1141)
            precondition(cycle.unlock(session: .locked) == nil)
            precondition(cycle.unlock(session: .desktop) == nil)
            precondition(LoginArrival.action(isLogin: true, allowed: true, session: .locked, retries: 0) == .skip)
            precondition(LoginArrival.action(isLogin: true, allowed: true, session: .desktop, retries: 0) == .play)
            print("PASS · 单次解锁、跨时段保持原片、重复事件及登录验证")
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
}
