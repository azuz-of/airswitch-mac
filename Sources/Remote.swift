import AppKit

/// Receives the iPhone button press through Universal Clipboard, which works
/// over Bluetooth and peer-to-peer Wi-Fi, so no shared network is needed.
/// The shortcut copies "airswitch:<token>:<random number>:<command>", where the command is
/// "take" (bring the headset to the Mac) or "give" (let go of it). Without a command
/// the headset goes to whichever side does not have it.
final class Remote {
    /// Set by the system on content copied on another device. Nothing else is ever read.
    private static let remoteType = NSPasteboard.PasteboardType("com.apple.is-remote-clipboard")

    private let switcher: Switcher
    private let queue = DispatchQueue(label: "airswitch.clipboard")
    private var changeCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    /// The same clipboard can be announced again, so each press carries a new number.
    private var lastPress = ""

    init(switcher: Switcher) { self.switcher = switcher }

    private let token: String = {
        if let saved = UserDefaults.standard.string(forKey: "token") { return saved }
        let letters = Array("abcdefghjkmnpqrstuvwxyz23456789")
        let fresh = String((0..<20).map { _ in letters.randomElement()! })
        UserDefaults.standard.set(fresh, forKey: "token")
        return fresh
    }()

    func start() {
        timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func poll() {
        let board = NSPasteboard.general
        guard board.changeCount != changeCount else { return }
        changeCount = board.changeCount
        guard board.types?.contains(Self.remoteType) == true else { return }
        Log.write("clipboard received from another device")
        // Reading fetches the text from the iPhone and may take a moment.
        queue.async { [weak self] in
            let text = NSPasteboard.general.string(forType: .string)
            DispatchQueue.main.async { self?.handle(text) }
        }
    }

    private func handle(_ text: String?) {
        guard let text else { Log.write("could not read the clipboard"); return }
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
        guard (3...4).contains(parts.count), parts[0] == "airswitch", parts[1] == token, parts[2] != lastPress else { return }
        lastPress = parts[2]
        let command = parts.count == 4 ? parts[3] : (switcher.isConnected ? "give" : "take")
        Log.write("iPhone button: \(command == "take" ? "take" : "give")")
        if command != "take" {
            switcher.release()
        } else if !switcher.isConnected {
            take(attempts: 2)
        }
    }

    /// The headset answers only after the iPhone has turned its Bluetooth off.
    private func take(attempts: Int) {
        switcher.connect { [weak self] ok in
            if !ok, attempts > 1 { DispatchQueue.main.async { self?.take(attempts: attempts - 1) } }
        }
    }
}
