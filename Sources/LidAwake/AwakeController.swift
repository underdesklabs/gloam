import AppKit
import ServiceManagement

/// Owns the mode, the on/off state, the safety checks and the schedule. The views only
/// read it and call its methods.
///
/// One mode at a time:
/// - Off: normal sleep.
/// - On: awake for the chosen duration (or until switched off), then back to Off.
/// - Schedule: awake while the schedule window runs, normal sleep outside it.
final class AwakeController: ObservableObject {
    enum Mode: String {
        case off, on, schedule
    }

    static let durations: [(label: String, seconds: TimeInterval?)] = [
        ("1h", 3600), ("2h", 7200), ("4h", 14400), ("8h", 28800), ("∞", nil),
    ]

    @Published private(set) var mode: Mode = .off
    @Published private(set) var isOn = false
    /// When the current awake period ends; nil while asleep or when it runs until switched off.
    @Published private(set) var endsAt: Date?
    @Published private(set) var sudoReady = true
    @Published private(set) var note: String?
    @Published private(set) var battery = PowerControl.battery()
    @Published private(set) var thermal = ProcessInfo.processInfo.thermalState

    @Published private(set) var selectedDuration: TimeInterval? {
        didSet { defaults.set(selectedDuration ?? 0, forKey: Keys.duration) }
    }
    @Published var batteryFloor: Int {
        didSet { defaults.set(batteryFloor, forKey: Keys.floor) }
    }
    @Published var stopOnThermal: Bool {
        didSet { defaults.set(stopOnThermal, forKey: Keys.thermal) }
    }
    @Published var schedule: ScheduleRule {
        didSet {
            if let data = try? JSONEncoder().encode(schedule) {
                defaults.set(data, forKey: Keys.schedule)
            }
            // A changed window is a new window: let it apply right away.
            handledWindowStart = nil
            tick()
        }
    }

    private enum Keys {
        static let duration = "duration"
        static let floor = "batteryFloor"
        static let thermal = "stopOnThermal"
        static let schedule = "schedule"
        static let mode = "mode"
    }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    /// Start of the window already acted on. A window turns the Mac on once, so a safety
    /// turn-off (battery, heat) inside it is not undone until the next window.
    private var handledWindowStart: Date?

    init() {
        let savedDuration = defaults.double(forKey: Keys.duration)
        selectedDuration = savedDuration > 0 ? savedDuration : 3600
        batteryFloor = defaults.object(forKey: Keys.floor) as? Int ?? 20
        stopOnThermal = defaults.object(forKey: Keys.thermal) as? Bool ?? true
        if let data = defaults.data(forKey: Keys.schedule),
           let saved = try? JSONDecoder().decode(ScheduleRule.self, from: data) {
            schedule = saved
        } else {
            schedule = ScheduleRule()
        }
    }

    func start() {
        sudoReady = PowerControl.isRuleInstalled()
        // A leftover flag means the app quit or crashed while on: start from normal sleep.
        if PowerControl.isSleepDisabled() {
            PowerControl.setSleepDisabled(false)
        }
        // Only Schedule survives a restart; a manual On never comes back by itself.
        if defaults.string(forKey: Keys.mode) == Mode.schedule.rawValue {
            mode = .schedule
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

    // MARK: - Mode

    func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        note = nil
        switch newMode {
        case .off:
            turnOff()
            mode = .off
        case .on:
            if turnOn(until: selectedDuration.map { Date().addingTimeInterval($0) }) {
                mode = .on
            } else {
                // Refused (battery, heat, no permission): stay where we were.
                objectWillChange.send()
            }
        case .schedule:
            mode = .schedule
            handledWindowStart = nil
            if isOn { turnOff() }
            tick()
        }
        defaults.set(mode.rawValue, forKey: Keys.mode)
    }

    /// Picks the duration for On; while On, restarts the countdown from now.
    func choose(duration: TimeInterval?) {
        selectedDuration = duration
        if mode == .on, isOn {
            endsAt = duration.map { Date().addingTimeInterval($0) }
        }
    }

    var currentWindow: DateInterval? {
        schedule.window(containing: Date())
    }

    var nextWindowStart: Date? {
        schedule.nextStart(after: Date())
    }

    // MARK: - Switching

    @discardableResult
    private func turnOn(until end: Date?) -> Bool {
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
        return true
    }

    private func turnOff() {
        if isOn || PowerControl.isSleepDisabled() {
            PowerControl.setSleepDisabled(false)
        }
        isOn = false
        endsAt = nil
    }

    /// Ends an awake period by itself: On goes back to Off, Schedule waits for the next window.
    private func autoOff(_ reason: String) {
        turnOff()
        note = "Turned off at \(Self.time(Date())): \(reason)"
        if mode == .on {
            mode = .off
            defaults.set(mode.rawValue, forKey: Keys.mode)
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

        // Follow the real flag, in case it was cleared from a terminal.
        if isOn, !PowerControl.isSleepDisabled() {
            isOn = false
            endsAt = nil
            if mode == .on {
                mode = .off
                defaults.set(mode.rawValue, forKey: Keys.mode)
            }
        }

        if mode == .schedule {
            applySchedule()
        }
        guard isOn else { return }

        if let endsAt, Date() >= endsAt {
            autoOff(mode == .schedule ? "schedule ended" : "time is up")
            return
        }
        if battery.onBattery, let pct = battery.percent, pct <= batteryFloor {
            autoOff("battery \(pct)%")
            return
        }
        if stopOnThermal, isHot {
            autoOff("Mac too hot")
        }
    }

    private func applySchedule() {
        guard let window = currentWindow else {
            if isOn { turnOff() }
            return
        }
        guard window.start != handledWindowStart else { return }
        handledWindowStart = window.start
        if turnOn(until: window.end) {
            note = nil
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
        if isOn { turnOff() }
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
