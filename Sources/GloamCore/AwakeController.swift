import Combine
import Foundation

/// The state machine behind the menu bar item: the mode, the on/off state and when it
/// ends. The views only read it and call its methods; the app delegate forwards the
/// periodic tick and the system events (wake, power off, thermal change).
///
/// One mode at a time:
/// - Off: normal sleep.
/// - On: awake for the chosen duration (or until switched off), then back to Off.
/// - Schedule: awake while the schedule window runs, normal sleep outside it.
@MainActor
public final class AwakeController: ObservableObject {
    public enum Mode: String {
        case off, on, schedule
    }

    static let restoreFailedNote = "Normal sleep could not be restored. Run: sudo pmset -a disablesleep 0"

    @Published public private(set) var mode: Mode = .off {
        didSet { settings.mode = mode }
    }
    @Published public private(set) var isOn = false
    /// When the current awake period ends; nil while asleep or when it runs until switched off.
    @Published public private(set) var endsAt: Date?
    @Published public private(set) var sudoReady = true
    @Published public private(set) var note: String?
    /// Set after a battery stop in On or Schedule: the mode stays, and it turns back on
    /// as soon as the charger is connected (if the timer or window has not ended).
    @Published public private(set) var waitingForCharger = false
    @Published public private(set) var battery: Battery
    @Published public private(set) var thermal: ProcessInfo.ThermalState

    @Published public private(set) var selectedDuration: TimeInterval? {
        didSet { settings.duration = selectedDuration }
    }
    @Published public var batteryFloor: Int {
        didSet { settings.batteryFloor = batteryFloor }
    }
    @Published public var stopOnThermal: Bool {
        didSet { settings.stopOnThermal = stopOnThermal }
    }
    @Published public var schedule: ScheduleRule {
        didSet {
            settings.schedule = schedule
            // A changed window is a new window: let it apply right away.
            handledWindowStart = nil
            tick()
        }
    }

    private let power: PowerControlling
    private let notifier: Notifying
    private let presenter: AppPresenting
    private let settings: SettingsStore
    private let calendar: Calendar
    private let now: () -> Date
    private let thermalState: () -> ProcessInfo.ThermalState
    /// Set while the flag is on although the app is off, so the note can be cleared once it is gone.
    private var restoreFailed = false
    /// Start of the window already acted on. A window turns the Mac on once, so a safety
    /// turn-off (battery, heat) inside it is not undone until the next window.
    private var handledWindowStart: Date?
    /// End of the On period that a battery stop paused (nil = until switched off).
    private var pausedEnd: Date?

    public init(
        power: PowerControlling,
        notifier: Notifying,
        presenter: AppPresenting,
        settings: SettingsStore,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        thermalState: @escaping () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState }
    ) {
        self.power = power
        self.notifier = notifier
        self.presenter = presenter
        self.settings = settings
        self.calendar = calendar
        self.now = now
        self.thermalState = thermalState
        battery = power.battery()
        thermal = thermalState()
        selectedDuration = settings.duration
        batteryFloor = settings.batteryFloor
        stopOnThermal = settings.stopOnThermal
        schedule = settings.schedule
    }

    public func start() {
        sudoReady = power.isRuleInstalled()
        // A leftover flag means the app quit or crashed while on: start from normal sleep.
        if power.isSleepDisabled() {
            restoreSleep()
        }
        // Only Schedule survives a restart; a manual On never comes back by itself.
        if settings.mode == .schedule {
            mode = .schedule
        }
        tick()
    }

    /// Restores normal sleep before the app quits.
    public func stop() {
        clearPause()
        turnOff()
    }

    public func systemWillPowerOff() {
        if isOn { turnOff() }
    }

    // MARK: - Mode

    public func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        note = nil
        clearPause()
        switch newMode {
        case .off:
            turnOff()
            mode = .off
        case .on:
            if turnOn(until: selectedDuration.map { now().addingTimeInterval($0) }) {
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
    }

    /// Picks the duration for On; while On, restarts the countdown from now.
    public func choose(duration: TimeInterval?) {
        selectedDuration = duration
        if mode == .on, isOn {
            endsAt = duration.map { now().addingTimeInterval($0) }
        }
    }

    public var nextWindowStart: Date? {
        schedule.nextStart(after: now(), calendar: calendar)
    }

    // MARK: - Switching

    private func turnOn(until end: Date?) -> Bool {
        refreshReadings()
        switch safetyStop {
        case .lowBattery(let percent):
            note = "Not turned on: on battery power at \(percent)% (limit \(batteryFloor)%)"
            return false
        case .hot:
            note = "Not turned on: Mac is too hot"
            return false
        case nil:
            break
        }
        if !isOn, !power.setSleepDisabled(true) {
            // First use (or rule removed): ask for the password once, then retry.
            guard setUp(), power.setSleepDisabled(true) else { return false }
        }
        isOn = true
        endsAt = end
        return true
    }

    /// Returns false when the flag is still set afterwards; the failure is already reported.
    @discardableResult
    private func turnOff() -> Bool {
        let restored = isOn || power.isSleepDisabled() ? restoreSleep() : true
        isOn = false
        endsAt = nil
        return restored
    }

    /// Clears the flag and reads it back, retrying before giving up: `pmset` can fail
    /// (sudo rule removed, command error), and the Mac must not stay awake unnoticed.
    @discardableResult
    private func restoreSleep() -> Bool {
        for _ in 0...Config.restoreSleepRetries {
            power.setSleepDisabled(false)
            if !power.isSleepDisabled() {
                if restoreFailed {
                    restoreFailed = false
                    note = nil
                }
                return true
            }
        }
        if !restoreFailed {
            notifier.notify(title: "Mac cannot sleep", body: Self.restoreFailedNote)
        }
        restoreFailed = true
        note = Self.restoreFailedNote
        return false
    }

    /// Ends an awake period by itself: On goes back to Off, Schedule waits for the next window.
    private func autoOff(_ reason: String) {
        if turnOff() {
            // Dated: the note stays until the next mode change, which can be days later.
            note = "Turned itself off on \(TimeFormat.dateTime(now())): \(reason)"
            notifier.notify(title: "\(Config.appName) turned off", body: "The Mac sleeps as usual again: \(reason).")
        }
        if mode == .on {
            mode = .off
        }
    }

    /// Battery stop: sleep as usual to save the charge, but keep the mode and come back on
    /// the charger (`resumeOnCharger`).
    private func pauseForBattery(percent: Int) {
        let end = endsAt
        guard turnOff() else {
            // Sleep could not be restored (already reported): no pause to come back from.
            if mode == .on { mode = .off }
            return
        }
        let reason = "on battery power, down to \(percent)%"
        waitingForCharger = true
        pausedEnd = end
        note = "Paused on \(TimeFormat.dateTime(now())): \(reason). Back on when the charger is connected."
        notifier.notify(
            title: "\(Config.appName) paused",
            body: "The Mac sleeps as usual until the charger is connected: \(reason).")
    }

    private func clearPause() {
        waitingForCharger = false
        pausedEnd = nil
    }

    /// After a battery stop: turns back on once the Mac runs on the charger again, for what is
    /// left of the timer or the schedule window.
    private func resumeOnCharger() {
        guard waitingForCharger, !isOn, !battery.onBattery else { return }
        let end: Date?
        switch mode {
        case .on:
            if let pausedEnd, now() >= pausedEnd {
                clearPause()
                mode = .off
                note = "Turned itself off on \(TimeFormat.dateTime(now())): time ran out while paused"
                return
            }
            end = pausedEnd
        case .schedule:
            guard let window = schedule.window(containing: now(), calendar: calendar) else {
                // The window ended while paused: the next one starts as usual.
                clearPause()
                note = nil
                return
            }
            handledWindowStart = window.start
            end = window.end
        case .off:
            clearPause()
            return
        }
        if turnOn(until: end) {
            clearPause()
            note = "Back on since \(TimeFormat.dateTime(now())): charger connected"
            notifier.notify(title: "\(Config.appName) back on", body: "The charger is connected, so the Mac stays awake again.")
        }
    }

    /// Installs the sudoers rule through the macOS password dialog.
    @discardableResult
    public func setUp() -> Bool {
        presenter.activate()
        switch power.installSudoersRule() {
        case .installed:
            sudoReady = true
            return true
        case .cancelled:
            sudoReady = false
            return false
        case .failed(let message):
            sudoReady = false
            presenter.showSetupFailure(message: message)
            return false
        }
    }

    // MARK: - Periodic checks

    public func tick() {
        refreshReadings()

        let flag = power.isSleepDisabled()
        if isOn, !flag {
            // Follow the real flag, in case it was cleared from a terminal.
            isOn = false
            endsAt = nil
            if mode == .on {
                mode = .off
            }
        } else if !isOn, flag {
            // Off, yet the Mac cannot sleep: a turn-off failed earlier. Keep trying.
            restoreSleep()
        }

        resumeOnCharger()

        // Before the schedule check, which would end a finished window without a word.
        if isOn, let endsAt, now() >= endsAt {
            autoOff(mode == .schedule ? "schedule ended" : "time is up")
            return
        }
        if mode == .schedule {
            applySchedule()
        }
        guard isOn else { return }

        switch safetyStop {
        case .lowBattery(let percent):
            pauseForBattery(percent: percent)
        case .hot:
            autoOff("Mac too hot")
        case nil:
            break
        }
    }

    private func applySchedule() {
        guard let window = schedule.window(containing: now(), calendar: calendar) else {
            if isOn { turnOff() }
            // A pause ends with its window: outside it the Mac sleeps as usual anyway.
            clearPause()
            return
        }
        guard window.start != handledWindowStart else { return }
        handledWindowStart = window.start
        if turnOn(until: window.end) {
            clearPause()
            note = nil
        }
    }

    private var safetyStop: StopReason? {
        SafetyPolicy.stopReason(
            battery: battery, thermal: thermal,
            batteryFloor: batteryFloor, stopOnThermal: stopOnThermal)
    }

    private func refreshReadings() {
        battery = power.battery()
        thermal = thermalState()
    }
}
