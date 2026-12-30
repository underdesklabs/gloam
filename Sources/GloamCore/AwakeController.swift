import Combine
import Foundation

/// The state machine behind the menu bar item: the mode, the on/off state and when it
/// ends. The views only read it and call its methods; the app delegate forwards the
/// periodic tick and the system events (wake, display change, power off, thermal change).
///
/// One mode at a time:
/// - Off: normal sleep.
/// - On: awake for the chosen duration (or until switched off), then back to Off.
/// - Schedule: awake while the schedule window runs, normal sleep outside it.
///
/// Automatic stops (low battery, heat, away) pause instead of switching the mode off:
/// normal sleep is restored, and the previous mode resumes automatically once safe.
@MainActor
public final class AwakeController: ObservableObject {
    public enum Mode: String {
        case off, on, schedule
    }

    public enum PauseReason: Equatable, Sendable {
        case lowBattery(percent: Int)
        case hot
        case away

        var isLowBattery: Bool {
            if case .lowBattery = self { return true }
            return false
        }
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
    /// Set after an automatic pause (low battery, heat, or away): the mode stays selected
    /// and resumes automatically once the blocker clears and the Mac is awake.
    @Published public private(set) var pauseReason: PauseReason?
    @Published public private(set) var battery: Battery
    @Published public private(set) var thermal: ProcessInfo.ThermalState
    @Published public private(set) var hasExternalDisplay: Bool
    @Published public private(set) var lidClosed: Bool

    /// Convenience alias: true whenever an automatic pause is active.
    public var isPaused: Bool { pauseReason != nil && !isOn }

    @Published public private(set) var selectedDuration: TimeInterval? {
        didSet { settings.duration = selectedDuration }
    }
    @Published public var batteryFloor: Int {
        didSet {
            settings.batteryFloor = batteryFloor
            tick()
        }
    }
    @Published public var stopOnThermal: Bool {
        didSet {
            settings.stopOnThermal = stopOnThermal
            tick()
        }
    }
    @Published public var requireCharger: Bool {
        didSet {
            settings.requireCharger = requireCharger
            awaySince = nil
            tick()
        }
    }
    @Published public var requireExternalDisplay: Bool {
        didSet {
            settings.requireExternalDisplay = requireExternalDisplay
            awaySince = nil
            tick()
        }
    }
    @Published public var schedule: ScheduleRule {
        didSet {
            settings.schedule = schedule
            // A changed window is a new window: let it apply right away.
            handledWindowStart = nil
            awayOverride = false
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
    /// Start of the window already acted on.
    private var handledWindowStart: Date?
    /// End of the On or Schedule period that a pause suspended (nil = until switched off).
    private var pausedEnd: Date?
    /// When the away condition first became true while awake; used for the grace period.
    private var awaySince: Date?
    /// Ignores auto-pause for the current session (set by "Resume anyway" or manual On while away).
    private var awayOverride = false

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
        hasExternalDisplay = power.hasExternalDisplay()
        lidClosed = power.isLidClosed()
        selectedDuration = settings.duration
        batteryFloor = settings.batteryFloor
        stopOnThermal = settings.stopOnThermal
        requireCharger = settings.requireCharger
        requireExternalDisplay = settings.requireExternalDisplay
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
        awayOverride = false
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
        awayOverride = false
        switch newMode {
        case .off:
            turnOff()
            mode = .off
        case .on:
            refreshReadings()
            // Clicking On explicitly while away overrides auto-pause for this session.
            let wasAway = isCurrentlyAway
            if turnOn(until: selectedDuration.map { now().addingTimeInterval($0) }) {
                awayOverride = wasAway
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

    /// Ignores auto-pause for the current session and turns back on right away.
    public func resumeAnyway() {
        guard pauseReason == .away, !isOn else { return }
        guard let end = resumeEnd() else { return }
        if turnOn(until: end) {
            clearPause()
            awayOverride = true
            note = "Kept awake for this session (auto-pause ignored)."
        }
    }

    public var nextWindowStart: Date? {
        schedule.nextStart(after: now(), calendar: calendar)
    }

    /// Human-readable description of what brings the Mac back from an away pause.
    public var awayHint: String {
        switch (requireCharger, requireExternalDisplay) {
        case (true, true): return "charger or external display is connected"
        case (true, false): return "charger is connected"
        case (false, true): return "external display is connected"
        case (false, false): return "auto-pause is turned off"
        }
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
        awaySince = nil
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
        awayOverride = false
        if turnOff() {
            // Dated: the note stays until the next mode change, which can be days later.
            note = "Turned itself off on \(TimeFormat.dateTime(now())): \(reason)"
            notifier.notify(title: "\(Config.appName) turned off", body: "The Mac sleeps as usual again: \(reason).")
        }
        if mode == .on {
            mode = .off
        }
    }

    /// Automatic stop: sleep as usual, keep the mode, and come back when safe (`tryResume`).
    private func pause(for reason: PauseReason) {
        let end = endsAt
        guard turnOff() else {
            // Sleep could not be restored (already reported): no pause to come back from.
            if mode == .on { mode = .off }
            return
        }
        pauseReason = reason
        pausedEnd = end
        let stamp = TimeFormat.dateTime(now())
        switch reason {
        case .lowBattery(let percent):
            let detail = "on battery power, down to \(percent)%"
            note = "Paused on \(stamp): \(detail). Back on when the charger is connected."
            notifier.notify(
                title: "\(Config.appName) paused",
                body: "The Mac sleeps as usual until the charger is connected: \(detail).")
        case .hot:
            note = "Paused on \(stamp): Mac too hot. Back on when it cools down."
            notifier.notify(
                title: "\(Config.appName) paused",
                body: "The Mac sleeps as usual until it cools down: Mac too hot.")
        case .away:
            note = "Paused on \(stamp): away. Back on when \(awayHint)."
            notifier.notify(
                title: "\(Config.appName) paused",
                body: "The Mac sleeps as usual while away. Back on when \(awayHint).")
        }
    }

    private func clearPause() {
        pauseReason = nil
        pausedEnd = nil
        awaySince = nil
    }

    /// Returns the end date to resume with, or nil if the timer or window ended while paused.
    private func resumeEnd() -> Date?? {
        switch mode {
        case .on:
            if let pausedEnd, now() >= pausedEnd {
                clearPause()
                awayOverride = false
                mode = .off
                note = "Turned itself off on \(TimeFormat.dateTime(now())): time ran out while paused"
                return nil
            }
            return .some(pausedEnd)
        case .schedule:
            guard let window = schedule.window(containing: now(), calendar: calendar) else {
                // The window ended while paused: the next one starts as usual.
                clearPause()
                awayOverride = false
                note = nil
                return nil
            }
            handledWindowStart = window.start
            return .some(window.end)
        case .off:
            clearPause()
            return nil
        }
    }

    /// After an automatic pause: turns back on once every active blocker has cleared,
    /// for what is left of the timer or the schedule window.
    private func tryResume() {
        guard let reason = pauseReason, !isOn else { return }
        let batteryOK = reason.isLowBattery
            ? (!battery.onBattery || batteryFloor == Config.batteryFloorNever)
            : (safetyStop.map { if case .lowBattery = $0 { return false }; return true } ?? true)
        let thermalOK = reason == .hot
            ? (!stopOnThermal || SafetyPolicy.isCoolEnoughToResume(thermal))
            : (safetyStop != .hot)
        let awayOK = awayOverride || !isCurrentlyAway
        guard batteryOK && thermalOK && awayOK else { return }

        guard let end = resumeEnd() else { return }
        let resumedBecause = resumeDescription(for: reason)
        if turnOn(until: end) {
            clearPause()
            note = "Back on since \(TimeFormat.dateTime(now())): \(resumedBecause)"
            notifier.notify(title: "\(Config.appName) back on", body: "The Mac stays awake again: \(resumedBecause).")
        }
    }

    private func resumeDescription(for reason: PauseReason) -> String {
        switch reason {
        case .lowBattery:
            return !battery.onBattery ? "charger connected" : "battery limit turned off"
        case .hot:
            return stopOnThermal ? "Mac cooled down" : "heat pause turned off"
        case .away:
            if requireCharger && !battery.onBattery { return "charger connected" }
            if requireExternalDisplay && hasExternalDisplay { return "external display connected" }
            return "auto-pause turned off"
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
            awaySince = nil
            awayOverride = false
            if mode == .on {
                mode = .off
            }
        } else if !isOn, flag {
            // Off, yet the Mac cannot sleep: a turn-off failed earlier. Keep trying.
            restoreSleep()
        }

        tryResume()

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
            pause(for: .lowBattery(percent: percent))
        case .hot:
            pause(for: .hot)
        case nil:
            checkAway()
        }
    }

    private func checkAway() {
        guard isCurrentlyAway, !awayOverride else {
            awaySince = nil
            return
        }
        let start = awaySince ?? now()
        awaySince = start
        let grace = SafetyPolicy.awayGracePeriod(lidClosed: lidClosed)
        if now().timeIntervalSince(start) >= grace {
            pause(for: .away)
        }
    }

    private func applySchedule() {
        guard let window = schedule.window(containing: now(), calendar: calendar) else {
            if isOn { turnOff() }
            // A pause ends with its window: outside it the Mac sleeps as usual anyway.
            clearPause()
            awayOverride = false
            return
        }
        guard window.start != handledWindowStart else { return }
        handledWindowStart = window.start
        awayOverride = false
        awaySince = nil

        // If the window starts while a safety/away condition blocks it, stay paused and
        // resume automatically once it clears inside this window (no notification spam).
        let stamp = TimeFormat.dateTime(now())
        if let stop = safetyStop {
            pausedEnd = window.end
            switch stop {
            case .lowBattery(let percent):
                pauseReason = .lowBattery(percent: percent)
                note = "Paused on \(stamp): on battery power, down to \(percent)%. Back on when the charger is connected."
            case .hot:
                pauseReason = .hot
                note = "Paused on \(stamp): Mac too hot. Back on when it cools down."
            }
            return
        }
        if isCurrentlyAway {
            pausedEnd = window.end
            pauseReason = .away
            note = "Paused on \(stamp): away. Back on when \(awayHint)."
            return
        }
        if turnOn(until: window.end) {
            clearPause()
            note = nil
        }
    }

    private var isCurrentlyAway: Bool {
        SafetyPolicy.isAway(
            signals: DeskSignals(
                onBattery: battery.onBattery,
                hasExternalDisplay: hasExternalDisplay,
                lidClosed: lidClosed
            ),
            requireCharger: requireCharger,
            requireExternalDisplay: requireExternalDisplay
        )
    }

    private var safetyStop: StopReason? {
        SafetyPolicy.stopReason(
            battery: battery, thermal: thermal,
            batteryFloor: batteryFloor, stopOnThermal: stopOnThermal)
    }

    private func refreshReadings() {
        battery = power.battery()
        thermal = thermalState()
        hasExternalDisplay = power.hasExternalDisplay()
        lidClosed = power.isLidClosed()
    }
}
