import AppKit
import IOKit.ps
import SystemConfiguration
import CoreWLAN
import CoreAudio
import AudioToolbox

struct LiveStatus {
    var battery: Int?
    var charging = false
    var pluggedIn = false
    var wifi: Bool?
    var online = false
    var viaWifi = false
    var volume: Int?
    var muted = false
    var canAdjustVolume = false

    static func read() -> LiveStatus {
        var status = LiveStatus()
        status.readPower()

        // Wi-Fi power is independent of the current route. This is a local
        // SystemConfiguration snapshot, not an Internet or captive portal test.
        let interface = CWWiFiClient.shared().interface()
        status.wifi = interface?.powerOn()
        let routed = [kSCEntNetIPv4, kSCEntNetIPv6].contains { family in
            let key = SCDynamicStoreKeyCreateNetworkGlobalEntity(nil, kSCDynamicStoreDomainState, family)
            guard let state = SCDynamicStoreCopyValue(nil, key) as? [String: Any],
                  let primary = state[kSCDynamicStorePropNetPrimaryInterface as String] as? String else { return false }
            status.viaWifi = primary == interface?.interfaceName
            return true
        }

        status.online = routed
        if let output = Output.current() {
            if let gain = output.gain() {
                status.volume = Int((gain.value * 100).rounded())
                status.canAdjustVolume = gain.writable
            }
            status.muted = (output.mute() ?? 0) != 0
        }
        return status
    }

    private mutating func readPower() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return }
        if let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {
            pluggedIn = (source as String) == kIOPSACPowerValue
        }
        guard let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for item in list {
            guard let data = IOPSGetPowerSourceDescription(info,item)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  data[kIOPSIsPresentKey] as? Bool != false else { continue }
            charging = data[kIOPSIsChargingKey] as? Bool ?? false
            if let state = data[kIOPSPowerSourceStateKey] as? String {
                pluggedIn = state == kIOPSACPowerValue || charging
            }
            if let level = data[kIOPSCurrentCapacityKey] as? Int, level >= 0,
               let capacity = data[kIOPSMaxCapacityKey] as? Int, capacity > 0 {
                battery = Int((Double(min(level, capacity)) * 100 / Double(capacity)).rounded())
            }
            break
        }
    }

    // Resolve the current default output on every action. A stale menu snapshot
    // must not send a change to a previously connected speaker or headset.
    static func changeVolume(by delta: Int) -> Bool {
        guard let output = Output.current(), let gain = output.gain(), gain.writable else { return false }
        var value = max(0, min(1, gain.value + Float32(delta) / 100))
        return output.write(gain.selector, &value)
    }

    static func toggleMute() -> Bool {
        guard let output = Output.current(), let previous = output.mute(),
              output.writable(kAudioDevicePropertyMute) else { return false }
        var value: UInt32 = previous == 0 ? 1 : 0
        return output.write(kAudioDevicePropertyMute, &value)
    }

    private struct Output {
        let id: AudioDeviceID

        static func current() -> Output? {
            var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var id = AudioDeviceID(kAudioObjectUnknown)
            var count = UInt32(MemoryLayout<AudioDeviceID>.size)
            guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                            0, nil, &count, &id) == noErr,
                  count == MemoryLayout<AudioDeviceID>.size, id != kAudioObjectUnknown else { return nil }
            return Output(id: id)
        }

        private func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
                                       mElement: kAudioObjectPropertyElementMain)
        }

        func writable(_ selector: AudioObjectPropertySelector) -> Bool {
            var key = address(selector)
            var flag = DarwinBoolean(false)
            return AudioObjectIsPropertySettable(id, &key, &flag) == noErr && flag.boolValue
        }

        private func read<T>(_ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
            var key = address(selector)
            guard AudioObjectHasProperty(id, &key) else { return false }
            return withUnsafeMutableBytes(of: &value) { storage in
                var count = UInt32(storage.count)
                return AudioObjectGetPropertyData(id, &key, 0, nil, &count, storage.baseAddress!) == noErr
                    && count == storage.count
            }
        }

        func write<T>(_ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
            var key = address(selector)
            return withUnsafeBytes(of: &value) { storage in
                AudioObjectSetPropertyData(id, &key, 0, nil, UInt32(storage.count), storage.baseAddress!) == noErr
            }
        }

        func gain() -> (selector: AudioObjectPropertySelector, value: Float32, writable: Bool)? {
            // Core Audio's virtual main volume also covers channel-only devices
            // and preserves their balance. Fall back to a true main scalar.
            var fixed: (AudioObjectPropertySelector, Float32, Bool)?
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar] {
                var level: Float32 = 0
                guard read(selector, &level), level.isFinite, (0...1).contains(level) else { continue }
                if writable(selector) { return (selector, level, true) }
                fixed = (selector, level, false)
            }
            return fixed
        }

        func mute() -> UInt32? {
            var value: UInt32 = 0
            return read(kAudioDevicePropertyMute, &value) ? value : nil
        }
    }
}
