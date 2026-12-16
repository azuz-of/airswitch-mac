import Foundation
import IOBluetooth

/// Takes the headset over when an app on this Mac starts playing.
final class Switcher: NSObject {
    enum State: String {
        case idle = "Not connected"
        case connecting = "Connecting…"
        case connected = "Connected"
        case failed = "Could not connect"
    }

    /// Output must last this long, so that short alert sounds do not trigger a switch.
    private let minPlayTime: TimeInterval = 1.0
    /// After losing the headset, apps restart their audio on the speakers.
    /// Without this pause the Mac would steal the headset straight back.
    private let cooldown: TimeInterval = 5.0
    private let ignored: Set<String> = ["com.apple.audio.SystemSoundServer-OSX", "systemsoundserverd"]

    private(set) var state: State = .idle { didSet { if state != oldValue { onChange?() } } }
    var onChange: (() -> Void)?

    private var timer: Timer?
    private var startedAt: [Audio.Process: Date] = [:]
    private var handled = Set<Audio.Process>()
    private var quietUntil = Date.distantPast
    private var waiters: [(Bool) -> Void] = []

    /// Off by default: a headset in use by the iPhone does not answer, so this only helps when it is free.
    var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "enabled"); onChange?() }
    }

    var address: String? {
        get { UserDefaults.standard.string(forKey: "address") }
        set { UserDefaults.standard.set(newValue, forKey: "address"); state = .idle; onChange?() }
    }

    private var device: IOBluetoothDevice? { address.flatMap { IOBluetoothDevice(addressString: $0) } }

    static func pairedHeadsets() -> [IOBluetoothDevice] {
        (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { $0.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) }
    }

    func start() {
        // Whatever is already playing at launch is not a reason to switch.
        handled = Audio.playingProcesses()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func tick() {
        let now = Date()
        updateConnectionState(now)

        let playing = Audio.playingProcesses().filter { !ignored.contains($0.bundleID) }
        startedAt = startedAt.filter { playing.contains($0.key) }
        handled.formIntersection(playing)

        if now < quietUntil {
            handled.formUnion(playing)
            return
        }
        for process in playing where !handled.contains(process) {
            let start = startedAt[process] ?? now
            startedAt[process] = start
            guard now.timeIntervalSince(start) >= minPlayTime else { continue }
            handled.insert(process)
            Log.write("playback started: \(process.bundleID) (pid \(process.pid))")
            if enabled, state != .connected, state != .connecting { connect() }
        }
    }

    private func updateConnectionState(_ now: Date) {
        guard let device, state != .connecting else { return }
        if device.isConnected() {
            if state != .connected { Log.write("headset connected") }
            state = .connected
        } else if state == .connected {
            Log.write("headset disconnected, waiting \(Int(cooldown)) s")
            quietUntil = max(quietUntil, now.addingTimeInterval(cooldown))
            state = .idle
        }
    }

    var isConnected: Bool { device?.isConnected() ?? false }

    /// `completion` gets true once audio is routed to the headset.
    func connect(completion: ((Bool) -> Void)? = nil) {
        if let completion { waiters.append(completion) }
        guard let device else { Log.write("no headset selected"); settle(false); return }
        if state == .connecting { return }
        if device.isConnected() { routeAudio(deadline: Date().addingTimeInterval(8)); return }
        state = .connecting
        Log.write("connecting: \(device.addressString ?? "?")")
        let result = device.openConnection(self)
        if result != kIOReturnSuccess { finish(result) }
    }

    private func settle(_ ok: Bool) {
        let pending = waiters
        waiters = []
        pending.forEach { $0(ok) }
    }

    @objc func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) { finish(status) }

    private func finish(_ status: IOReturn) {
        guard status == kIOReturnSuccess else {
            Log.write("connection failed, code 0x" + String(UInt32(bitPattern: status), radix: 16))
            state = .failed
            settle(false)
            return
        }
        Log.write("Bluetooth connected, waiting for the audio device")
        routeAudio(deadline: Date().addingTimeInterval(8))
    }

    /// The audio device shows up a moment after the Bluetooth link does.
    private func routeAudio(deadline: Date) {
        guard let address else { settle(false); return }
        if let output = Audio.outputDevice(mac: address) {
            let ok = Audio.setDefaultOutput(output)
            Log.write(ok ? "audio routed to the headset" : "could not change the audio output")
            state = ok ? .connected : .failed
            settle(ok)
        } else if Date() < deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.routeAudio(deadline: deadline)
            }
        } else {
            Log.write("the audio device did not appear")
            state = .failed
            settle(false)
        }
    }

    /// Lets go of the headset and leaves it alone long enough for the iPhone to take it.
    func release(completion: ((Bool) -> Void)? = nil) {
        quietUntil = Date().addingTimeInterval(20)
        guard let device, device.isConnected() else { completion?(true); return }
        Log.write("releasing, code \(device.closeConnection())")
        waitReleased(device, deadline: Date().addingTimeInterval(10), completion)
    }

    private func waitReleased(_ device: IOBluetoothDevice, deadline: Date, _ completion: ((Bool) -> Void)?) {
        if !device.isConnected() {
            Log.write("headset released")
            completion?(true)
        } else if Date() < deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.waitReleased(device, deadline: deadline, completion)
            }
        } else {
            Log.write("headset did not disconnect")
            completion?(false)
        }
    }
}

enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/AirSwitch.log")

    static func write(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        let line = "\(formatter.string(from: Date())) \(message)\n"
        FileHandle.standardError.write(Data(line.utf8))
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}
