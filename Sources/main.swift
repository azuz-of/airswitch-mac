import AppKit
import IOBluetooth

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let switcher = Switcher()
    private lazy var remote = Remote(switcher: switcher)
    private var item: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        switcher.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()
        switcher.start()
        remote.start()
        Log.write("AirSwitch started")
    }

    private func updateIcon() {
        let image = NSImage(systemSymbolName: "headphones", accessibilityDescription: "AirSwitch")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.appearsDisabled = !(switcher.enabled && switcher.state == .connected)
        item.button?.toolTip = "AirSwitch: \(switcher.state.rawValue)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "Status: \(switcher.state.rawValue)", action: nil, keyEquivalent: "")
        add(menu, "Connect when this Mac plays audio", #selector(toggle), on: switcher.enabled)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Headset:", action: nil, keyEquivalent: "")
        for device in Switcher.pairedHeadsets() {
            guard let address = device.addressString else { continue }
            let entry = add(menu, "\(device.name ?? "Unnamed")  (\(address.suffix(5)))", #selector(choose(_:)),
                            on: address == switcher.address)
            entry.representedObject = address
        }
        menu.addItem(.separator())
        add(menu, "Connect now", #selector(connect))
        add(menu, "Release", #selector(disconnect))
        add(menu, "Open log", #selector(openLog))
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, on: Bool = false) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.state = on ? .on : .off
        return entry
    }

    @objc private func toggle() { switcher.enabled.toggle() }
    @objc private func choose(_ sender: NSMenuItem) { switcher.address = sender.representedObject as? String }
    @objc private func connect() { switcher.connect() }
    @objc private func disconnect() { switcher.release() }
    @objc private func openLog() { NSWorkspace.shared.open(Log.url) }
}

if CommandLine.arguments.contains("--playing") {
    // Diagnostic: print the processes that have output running, then exit.
    for process in Audio.playingProcesses() { print(process.pid, process.bundleID) }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
