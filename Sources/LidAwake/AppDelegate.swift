import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var tickTimer: Timer?

    /// When the current session ends; nil while off or when it runs until turned off.
    private var endsAt: Date?
    private var isOn = false
    private var sudoReady = true
    private var lastAutoOff: String?

    private let defaults = UserDefaults.standard
    private let floorKey = "batteryFloor"
    private let thermalKey = "stopOnThermal"
    private let floorChoices = [10, 20, 30, 40]
    private let durationChoices: [(String, TimeInterval?)] = [
        ("Until turned off", nil),
        ("1 hour", 3600),
        ("2 hours", 7200),
        ("4 hours", 14400),
        ("8 hours", 28800),
    ]

    private var batteryFloor: Int {
        get { defaults.object(forKey: floorKey) as? Int ?? 20 }
        set { defaults.set(newValue, forKey: floorKey) }
    }

    private var stopOnThermal: Bool {
        get { defaults.object(forKey: thermalKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: thermalKey) }
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        sudoReady = PowerControl.isRuleInstalled()

        // A leftover flag means the app quit or crashed while on: start from normal sleep.
        if PowerControl.isSleepDisabled() {
            sudoReady = PowerControl.setSleepDisabled(false)
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(thermalChanged),
            name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(powerOff),
            name: NSWorkspace.willPowerOffNotification, object: nil)

        tickTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.tick()
        }
        refreshIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if isOn || PowerControl.isSleepDisabled() {
            PowerControl.setSleepDisabled(false)
        }
    }

    @objc private func powerOff() {
        if isOn { turnOff(reason: nil) }
    }

    // MARK: - Switching

    private func turnOn(for duration: TimeInterval?) {
        let battery = PowerControl.battery()
        if battery.onBattery, let pct = battery.percent, pct <= batteryFloor {
            lastAutoOff = "Not turned on: battery \(pct)% ≤ \(batteryFloor)%"
            return
        }
        if stopOnThermal, isHot() {
            lastAutoOff = "Not turned on: Mac is too hot"
            return
        }
        if !PowerControl.setSleepDisabled(true) {
            // First use (or rule removed): ask for the password once, then retry.
            guard runSetup(), PowerControl.setSleepDisabled(true) else { return }
        }
        sudoReady = true
        isOn = true
        endsAt = duration.map { Date().addingTimeInterval($0) }
        lastAutoOff = nil
        refreshIcon()
    }

    private func turnOff(reason: String?) {
        PowerControl.setSleepDisabled(false)
        isOn = false
        endsAt = nil
        if let reason {
            let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
            lastAutoOff = "Turned off at \(time): \(reason)"
        }
        refreshIcon()
    }

    // MARK: - Safety checks

    private func tick() {
        // Follow the real flag, in case it was changed from a terminal.
        let actual = PowerControl.isSleepDisabled()
        if actual != isOn {
            isOn = actual
            if !actual { endsAt = nil }
            refreshIcon()
        }
        guard isOn else { return }

        if let endsAt, Date() >= endsAt {
            turnOff(reason: "timer ended")
            return
        }
        let battery = PowerControl.battery()
        if battery.onBattery, let pct = battery.percent, pct <= batteryFloor {
            turnOff(reason: "battery \(pct)%")
            return
        }
        if stopOnThermal, isHot() {
            turnOff(reason: "Mac too hot")
        }
    }

    @objc private func thermalChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOn, self.stopOnThermal, self.isHot() else { return }
            self.turnOff(reason: "Mac too hot")
        }
    }

    private func isHot() -> Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    // MARK: - UI

    private func refreshIcon() {
        guard let button = statusItem.button else { return }
        let name = isOn ? "cup.and.saucer.fill" : "cup.and.saucer"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: isOn ? "Awake" : "Normal sleep")
        image?.isTemplate = true
        button.image = image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !sudoReady {
            menu.addItem(item("⚠️ Set Up (asks for your password once)…", #selector(setupClicked)))
            menu.addItem(.separator())
        }

        if isOn {
            var title = "Awake — lid can be closed"
            if let endsAt {
                let time = DateFormatter.localizedString(from: endsAt, dateStyle: .none, timeStyle: .short)
                title += " (until \(time))"
            }
            menu.addItem(disabled(title))
            menu.addItem(item("Turn Off", #selector(offClicked), key: "o"))
        } else {
            menu.addItem(disabled("Normal sleep"))
            let onItem = NSMenuItem(title: "Keep Awake", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for (index, choice) in durationChoices.enumerated() {
                let entry = item(choice.0, #selector(onClicked(_:)))
                entry.tag = index
                sub.addItem(entry)
            }
            onItem.submenu = sub
            menu.addItem(onItem)
        }

        if let lastAutoOff {
            menu.addItem(disabled(lastAutoOff))
        }

        menu.addItem(.separator())
        let battery = PowerControl.battery()
        if let pct = battery.percent {
            menu.addItem(disabled("Battery \(pct)%" + (battery.onBattery ? "" : " (charging / on AC)")))
        }

        let floorItem = NSMenuItem(title: "Turn off below battery", action: nil, keyEquivalent: "")
        let floorMenu = NSMenu()
        for value in floorChoices {
            let entry = item("\(value)%", #selector(floorClicked(_:)))
            entry.tag = value
            entry.state = value == batteryFloor ? .on : .off
            floorMenu.addItem(entry)
        }
        floorItem.submenu = floorMenu
        menu.addItem(floorItem)

        let thermal = item("Turn off when Mac is hot", #selector(thermalClicked))
        thermal.state = stopOnThermal ? .on : .off
        menu.addItem(thermal)

        let login = item("Open at Login", #selector(loginClicked))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(item("Quit (restores normal sleep)", #selector(quitClicked), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        return entry
    }

    /// Installs the sudoers rule through the macOS password dialog. Returns true on success.
    @discardableResult
    private func runSetup() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        switch PowerControl.installSudoersRule() {
        case .installed:
            sudoReady = true
            return true
        case .cancelled:
            sudoReady = false
            return false
        case .failed(let message):
            sudoReady = false
            let alert = NSAlert()
            alert.messageText = "LidAwake could not be set up"
            alert.informativeText = message + "\n\nYou can also run scripts/install-sudoers.sh in Terminal."
            alert.runModal()
            return false
        }
    }

    @objc private func setupClicked() {
        runSetup()
    }

    // MARK: - Actions

    @objc private func onClicked(_ sender: NSMenuItem) {
        turnOn(for: durationChoices[sender.tag].1)
    }

    @objc private func offClicked() {
        turnOff(reason: nil)
    }

    @objc private func floorClicked(_ sender: NSMenuItem) {
        batteryFloor = sender.tag
    }

    @objc private func thermalClicked() {
        stopOnThermal.toggle()
    }

    @objc private func loginClicked() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func quitClicked() {
        NSApp.terminate(nil)
    }
}
