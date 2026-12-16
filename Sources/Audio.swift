import CoreAudio
import Foundation

/// Thin wrappers over the CoreAudio HAL.
enum Audio {
    struct Process: Hashable {
        let pid: pid_t
        let bundleID: String
    }

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal)
        -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func ids(_ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var addr = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var result = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &result) == noErr else { return [] }
        return Array(result.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    /// Processes that currently have output running.
    static func playingProcesses() -> Set<Process> {
        var result = Set<Process>()
        for id in ids(kAudioHardwarePropertyProcessObjectList)
        where uint32(id, kAudioProcessPropertyIsRunningOutput) == 1 {
            let pid = pid_t(bitPattern: uint32(id, kAudioProcessPropertyPID) ?? 0)
            result.insert(Process(pid: pid, bundleID: string(id, kAudioProcessPropertyBundleID) ?? ""))
        }
        return result
    }

    private static func hasOutput(_ id: AudioObjectID) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }

    /// Bluetooth output device whose UID contains the given MAC address.
    static func outputDevice(mac: String) -> AudioObjectID? {
        let wanted = normalize(mac)
        return ids(kAudioHardwarePropertyDevices).first {
            hasOutput($0) && normalize(string($0, kAudioDevicePropertyDeviceUID) ?? "").contains(wanted)
        }
    }

    static func setDefaultOutput(_ device: AudioObjectID) -> Bool {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = device
        return AudioObjectSetPropertyData(system, &addr, 0, nil,
                                          UInt32(MemoryLayout<AudioObjectID>.size), &id) == noErr
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().filter { $0 != "-" && $0 != ":" }
    }
}
