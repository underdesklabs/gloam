import AppKit
import ServiceManagement

/// Owns the on/off state, the safety checks and the schedule. The views only read it
/// and call its methods.
final class AwakeController: ObservableObject {
    enum Source { case manual, schedule }

    static let durations: [(label: String, seconds: TimeInterval?)] = [
        ("1h", 3600), ("2h", 7200), ("4h", 14400), ("8h", 28800), ("∞", nil),
    ]

    @Published private(set) var isOn = false
    /// When the current session ends; nil while off or when it runs until turned off.
    @Published private(set) var endsAt: Date?
    @Published private(set) var source: Source = .manual
    @Published private(set) var sudoReady = true
    @Published private(set) var note: String?
    @Published private(set) var battery = PowerControl.battery()
    @Published private(set) var thermal = ProcessInfo.processInfo.thermalState

    @Published var selectedDuration: TimeInterval? {
        didSet { defaults.set(selectedDuration ?? 0, forKey: Keys.duration) }
    }
    @Published var batteryFloor: Int {
        didSet { defaults.set(batteryFloor, forKey: Keys.floor) }
    }
    @Published var stopOnThermal: Bool {
        didSet { defaults.set(stopOnThermal, forKey: Keys.thermal) }
    }
    @Published var rules: [ScheduleRule] {
        didSet {
            if let data = try? JSONEncoder().encode(rules) {
                defaults.set(data, forKey: Keys.rules)
            }
            tick()
        }
    }

    private enum Keys {
        static let duration = "duration"
        static let floor = "batteryFloor"
        static let thermal = "stopOnThermal"
        static let rules = "scheduleRules"
    }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    /// Start of the schedule window already acted on, so a window turns the Mac on once:
    /// turning off by hand inside a window keeps it off until the next window.
    private var handledWindowStart: Date?

    init() {
        let savedDuration = defaults.double(forKey: Keys.duration)
        selectedDuration = savedDuration > 0 ? savedDuration : nil
        batteryFloor = defaults.object(forKey: Keys.floor) as? Int ?? 20
        stopOnThermal = defaults.object(forKey: Keys.thermal) as? Bool ?? true
        if let data = defaults.data(forKey: Keys.rules),
           let saved = try? JSONDecoder().decode([ScheduleRule].self, from: data) {
            rules = saved
        } else {
            rules = []
        }
    }

    func start() {
        sudoReady = PowerControl.isRuleInstalled()
        // A leftover flag means the app quit or crashed while on: start from normal sleep.
        if PowerControl.isSleepDisabled() {
            PowerControl.setSleepDisabled(false)
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(thermalChanged),
            name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake),
                              name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(willPowerOff),
                              name: NSWorkspace.willPowerOffNotification, object: nil)

        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.tick()
        }
        tick()
    }

    func stop() {
        if isOn || PowerControl.isSleepDisabled() {
            PowerControl.setSleepDisabled(false)
        }
    }

    // MARK: - Switching

    /// Turns on for the selected duration, or moves the end of a running session.
    func switchOn() {
        turnOn(until: selectedDuration.map { Date().addingTimeInterval($0) }, source: .manual)
    }

    func choose(duration: TimeInterval?) {
        selectedDuration = duration
        if isOn { switchOn() }
    }

    func switchOff() {
        turnOff(reason: nil)
    }

    @discardableResult
    private func turnOn(until end: Date?, source newSource: Source) -> Bool {
        refreshReadings()
        if battery.onBattery, let pct = battery.percent, pct <= batteryFloor {
            note = "Not turned on: battery \(pct)% ≤ \(batteryFloor)%"
            return false
        }
        if stopOnThermal, isHot {
            note = "Not turned on: Mac is too hot"
            return false
        }
        if !isOn, !PowerControl.setSleepDisabled(true) {
            // First use (or rule removed): ask for the password once, then retry.
            guard setUp(), PowerControl.setSleepDisabled(true) else { return false }
        }
        isOn = true
        endsAt = end
        source = newSource
        note = nil
        return true
    }

    private func turnOff(reason: String?) {
        PowerControl.setSleepDisabled(false)
        isOn = false
        endsAt = nil
        source = .manual
        if let reason {
            note = "Turned off at \(Self.time(Date())): \(reason)"
        }
    }

    /// Installs the sudoers rule through the macOS password dialog.
    @discardableResult
    func setUp() -> Bool {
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

    // MARK: - Periodic checks

    func tick() {
        refreshReadings()

        // Follow the real flag, in case it was changed from a terminal.
        let actual = PowerControl.isSleepDisabled()
        if actual != isOn {
            isOn = actual
            if !actual {
                endsAt = nil
                source = .manual
            }
        }

        applySchedule()
        guard isOn else { return }

        if let endsAt, Date() >= endsAt {
            turnOff(reason: source == .schedule ? "schedule ended" : "timer ended")
            return
        }
        if battery.onBattery, let pct = battery.percent, pct <= batteryFloor {
            turnOff(reason: "battery \(pct)%")
            return
        }
        if stopOnThermal, isHot {
            turnOff(reason: "Mac too hot")
        }
    }

    private func applySchedule() {
        let now = Date()
        // Among overlapping windows, the one ending last wins.
        guard let window = rules.compactMap({ $0.window(containing: now) }).max(by: { $0.end < $1.end }) else {
            return
        }
        if window.start == handledWindowStart {
            // Same window: only stretch a session that would end before it.
            if isOn, source == .schedule, let endsAt, endsAt < window.end {
                self.endsAt = window.end
            }
            return
        }
        handledWindowStart = window.start
        if isOn {
            // Never shorten a manual session; extend one that ends earlier than the window.
            if let endsAt, endsAt < window.end {
                self.endsAt = window.end
                source = .schedule
            }
        } else {
            turnOn(until: window.end, source: .schedule)
        }
    }

    var nextScheduledStart: Date? {
        rules.compactMap { $0.nextStart(after: Date()) }.min()
    }

    private func refreshReadings() {
        battery = PowerControl.battery()
        thermal = ProcessInfo.processInfo.thermalState
    }

    var isHot: Bool {
        thermal == .serious || thermal == .critical
    }

    @objc private func thermalChanged() {
        DispatchQueue.main.async { [weak self] in self?.tick() }
    }

    @objc private func didWake() {
        tick()
    }

    @objc private func willPowerOff() {
        if isOn { turnOff(reason: nil) }
    }

    // MARK: - Login item

    var openAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        objectWillChange.send()
    }

    static func time(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }
}
