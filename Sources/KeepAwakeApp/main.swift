import AppKit
import KeepAwakeCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    let awake = Awake()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    var ownsSocket = false
    var terminateSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try startServer()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Keep Awake could not start"
            alert.informativeText = "The control socket failed: \(error.localizedDescription)"
            alert.runModal()
            exit(1)
        }
        signal(SIGTERM, SIG_IGN)
        terminateSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminateSignal?.setEventHandler { NSApp.terminate(nil) }
        terminateSignal?.resume()

        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        awake.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        awake.turnOff()
        if ownsSocket { unlink(socketPath) }
    }

    // MARK: Socket

    func startServer() throws {
        try FileManager.default.createDirectory(atPath: supportDirectory, withIntermediateDirectories: true)
        guard chmod(supportDirectory, 0o700) == 0 else { throw posixError() }
        // Held until the process ends, so only one instance can own the socket.
        let lock = open(supportDirectory + "/lock", O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK | O_CLOEXEC, 0o600)
        if lock < 0 && errno == EWOULDBLOCK { exit(0) }
        guard lock >= 0 else { throw posixError() }
        let listener = try listenSocket()
        ownsSocket = true
        Thread.detachNewThread { [awake] in
            while true {
                let client = accept(listener, nil, nil)
                guard client >= 0 else {
                    usleep(100_000)
                    continue
                }
                // shortcut: one client at a time, a silent client delays others by 2 s; use a queue if that matters.
                setTimeout(client, seconds: 2)
                if let line = try? readLine(from: client) {
                    let reply: Reply
                    do {
                        let request = try Request.decode(line)
                        reply = DispatchQueue.main.sync { awake.handle(request) }
                    } catch {
                        reply = Reply(error: "bad request: \(error)")
                    }
                    if let data = try? encodeLine(reply) { try? writeAll(data, to: client) }
                }
                close(client)
            }
        }
    }

    // MARK: Menu bar

    var stateText: String {
        guard awake.isOn else { return "Keep Awake is off" }
        guard let expires = awake.expires else { return "Keep Awake is on" }
        let sameDay = Calendar.current.isDateInToday(expires)
        return "Keep Awake is on until "
            + expires.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened)
    }

    func updateIcon() {
        let image = NSImage(systemSymbolName: awake.isOn ? "cup.and.saucer.fill" : "moon.zzz",
                            accessibilityDescription: stateText)
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = stateText
        item.button?.setAccessibilityLabel(stateText)
    }

    @objc func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            // Attached only while open, otherwise a left click would open it too.
            item.menu = makeMenu()
            item.button?.performClick(nil)
            item.menu = nil
        } else if awake.isOn {
            awake.turnOff()
        } else {
            turnOn(seconds: nil)
        }
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: stateText, action: nil, keyEquivalent: "")
        menu.addItem(.separator())

        let durations = NSMenu()
        for (title, minutes) in [("30 minutes", 30), ("1 hour", 60), ("2 hours", 120), ("4 hours", 240)] {
            let entry = durations.addItem(withTitle: title, action: #selector(keepAwakeFor), keyEquivalent: "")
            entry.target = self
            entry.tag = minutes * 60
        }
        menu.addItem(withTitle: "Keep awake for", action: nil, keyEquivalent: "").submenu = durations

        let login = menu.addItem(withTitle: "Launch at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Keep Awake", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    @objc func keepAwakeFor(_ sender: NSMenuItem) { turnOn(seconds: sender.tag) }

    func turnOn(seconds: Int?) {
        do { try awake.turnOn(seconds: seconds) } catch { show("Keep Awake could not turn on", "\(error)") }
    }

    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            show("Launch at login could not be changed", error.localizedDescription)
        }
    }

    func show(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

signal(SIGPIPE, SIG_IGN)

// Used by scripts/uninstall.sh: only the app itself can remove its login item.
if CommandLine.arguments.contains("--unregister-login-item") {
    try? SMAppService.mainApp.unregister()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
