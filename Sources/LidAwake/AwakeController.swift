import AppKit
import ServiceManagement

/// Owns the on/off state, the safety checks and the schedule. The views only read it
/// and call its methods.
///
/// Two ways to keep the Mac awake, side by side:
/// - the switch (manual): on for a chosen duration, or until turned off;
/// - the schedule: on while any enabled window is running, off when it ends.
/// Turning the switch off inside a window skips the rest of that window.
final class AwakeController: ObservableObject {
    enum Source { case manual, schedule }

    /// What the popover shows at the top.
    enum Status {
        case awake(Source, until: Date?)
        case skipped(until: Date)
        case asleep(nextScheduled: Date?)
    }

    static let durations: [(label: String, seconds: TimeInterval?)] = [
        ("1h", 3600), ("2h", 7200), ("4h", 14400), ("8h", 28800), ("∞", nil),
    ]

    @Published private(set) var isOn = false
    /// When the current session ends; nil while off or when it runs until turned off.
    @Published private(set) var endsAt: Date?
    @Published private(set) var source: Source = .manual
    /// The window the user switched off by hand; the schedule leaves it alone.
    @Published private(set) var skippedWindow: DateInterval?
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
    @Published private(set) var scheduleEnabled: Bool {
        didSet { defaults.set(scheduleEnabled, forKey: Keys.scheduleEnabled) }
    }

    private enum Keys {
        static let duration = "duration"
        static let floor = "batteryFloor"
        static let thermal = "stopOnThermal"
        static let rules = "scheduleRules"
        static let scheduleEnabled = "scheduleEnabled"
    }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    /// Start of the schedule window already acted on, so each window turns the Mac on once.
    private var handledWindowStart: Date?

    init() {
        let savedDuration = defaults.double(forKey: Keys.duration)
        selectedDuration = savedDuration > 0 ? savedDuration : nil
        batteryFloor = defaults.object(forKey: Keys.floor) as? Int ?? 20
        stopOnThermal = defaults.object(forKey: Keys.thermal) as? Bool ?? true
        scheduleEnabled = defaults.object(forKey: Keys.scheduleEnabled) as? Bool ?? true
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

    // MARK: - Status

    var status: Status {
        if isOn {
            return .awake(source, until: endsAt)
        }
        if let skippedWindow, Date() < skippedWindow.end {
            return .skipped(until: skippedWindow.end)
        }
        return .asleep(nextScheduled: scheduleEnabled ? nextScheduledStart : nil)
    }

    /// The running schedule window, merged over overlapping rules (latest end wins).
    var currentWindow: DateInterval? {
        guard scheduleEnabled else { return nil }
        let now = Date()
        return rules.compactMap { $0.window(containing: now) }.max { $0.end < $1.end }
    }

    func isRunning(_ rule: ScheduleRule) -> Bool {
        scheduleEnabled && rule.window(containing: Date()) != nil
    }

    var nextScheduledStart: Date? {
        rules.compactMap { $0.nextStart(after: Date()) }.min()
    }

    // MARK: - Switch

    func switchOn() {
        skippedWindow = nil
        turnOn(until: selectedDuration.map { Date().addingTimeInterval($0) }, source: .manual)
    }

    func switchOff() {
        // Inside a window, switching off means: skip the rest of this window.
        if let window = currentWindow {
            skippedWindow = window
            handledWindowStart = window.start
        }
        turnOff(reason: nil)
    }

    func resumeSchedule() {
        skippedWindow = nil
        handledWindowStart = nil
        tick()
    }

    func setScheduleEnabled(_ enabled: Bool) {
        scheduleEnabled = enabled
        skippedWindow = nil
        handledWindowStart = nil
        if !enabled, isOn, source == .schedule {
            turnOff(reason: nil)
        }
        tick()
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
        if let skippedWindow, Date() >= skippedWindow.end {
            self.skippedWindow = nil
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
        guard let window = currentWindow else { return }
        if window.start == handledWindowStart {
            // Same window: only stretch a schedule session that would end before it.
            if isOn, source == .schedule, let endsAt, endsAt < window.end {
                self.endsAt = window.end
            }
            return
        }
        handledWindowStart = window.start
        if isOn {
            // Never shorten a manual session; hand one that ends earlier to the schedule.
            if let endsAt, endsAt < window.end {
                self.endsAt = window.end
                source = .schedule
            }
        } else {
            turnOn(until: window.end, source: .schedule)
        }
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

    static func dayTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE HH:mm")
        return formatter.string(from: date)
    }
}
