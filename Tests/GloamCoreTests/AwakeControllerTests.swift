import Foundation
import Testing
@testable import GloamCore

/// Everything a controller under test talks to, plus helpers to build one.
@MainActor
final class Harness {
    let power = FakePower()
    let notifier = FakeNotifier()
    let presenter = FakePresenter()
    let defaults = makeTestDefaults()
    let calendar = GloamCoreTests.calendar("Europe/Berlin")
    let clock: TestClock
    var thermal = ProcessInfo.ThermalState.nominal

    /// Wednesday 2026-06-10 10:00, inside the default Mon–Fri 08:00–18:00 window.
    init() {
        clock = TestClock(calendar.date(2026, 6, 10, 10))
        // Most tests want a countdown; a fresh install runs until switched off.
        SettingsStore(defaults: defaults).duration = 3600
    }

    func makeController() -> AwakeController {
        AwakeController(
            power: power,
            notifier: notifier,
            presenter: presenter,
            settings: SettingsStore(defaults: defaults),
            calendar: calendar,
            now: { [clock] in clock.now },
            thermalState: { [unowned self] in self.thermal }
        )
    }

    func startedController() -> AwakeController {
        let controller = makeController()
        controller.start()
        return controller
    }

    func onBattery(_ percent: Int) {
        power.batteryReading = Battery(percent: percent, onBattery: true)
    }
}

@MainActor
struct AwakeControllerOnModeTests {
    let h = Harness()

    @Test func turnsOnForTheSelectedDuration() {
        let controller = h.startedController()
        controller.setMode(.on)
        #expect(controller.mode == .on)
        #expect(controller.isOn)
        #expect(h.power.flag)
        #expect(controller.endsAt == h.clock.now.addingTimeInterval(3600))
    }

    @Test func timerEndGoesBackToOff() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.clock.advance(minutes: 59)
        controller.tick()
        #expect(controller.isOn)

        h.clock.advance(minutes: 1)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .off)
        #expect(!h.power.flag)
        #expect(controller.note?.hasSuffix("time is up") == true)
    }

    @Test func freshInstallRunsUntilSwitchedOff() {
        h.defaults.removeObject(forKey: "duration")
        let controller = h.startedController()
        controller.setMode(.on)
        #expect(controller.isOn)
        #expect(controller.selectedDuration == nil)
        #expect(controller.endsAt == nil)
    }

    @Test func unlimitedDurationNeverEnds() {
        let controller = h.startedController()
        controller.choose(duration: nil)
        controller.setMode(.on)
        h.clock.advance(minutes: 24 * 60)
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.endsAt == nil)
    }

    @Test func choosingADurationWhileOnRestartsTheCountdown() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.clock.advance(minutes: 30)
        controller.choose(duration: 7200)
        #expect(controller.endsAt == h.clock.now.addingTimeInterval(7200))
    }

    @Test func lowBatteryPausesAndKeepsTheMode() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.onBattery(20)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .on)
        #expect(controller.pauseReason == .lowBattery(percent: 20))
        #expect(controller.isPaused)
        #expect(!h.power.flag)
        #expect(controller.note == "Paused on \(TimeFormat.dateTime(h.clock.now)): on battery power, down to 20%. Back on when the charger is connected.")
    }

    @Test func chargerResumesForWhatIsLeftOfTheTimer() {
        let controller = h.startedController()
        controller.setMode(.on)
        let end = h.clock.now.addingTimeInterval(3600)
        h.clock.advance(minutes: 10)
        h.onBattery(20)
        controller.tick()

        h.clock.advance(minutes: 20)
        h.onBattery(15)
        controller.tick()
        #expect(!controller.isOn)  // still on battery

        h.power.batteryReading = Battery(percent: 16, onBattery: false)
        controller.tick()
        #expect(controller.isOn)
        #expect(h.power.flag)
        #expect(controller.mode == .on)
        #expect(controller.pauseReason == nil)
        #expect(!controller.isPaused)
        #expect(controller.endsAt == end)
        #expect(controller.note?.hasSuffix("charger connected") == true)
    }

    @Test func chargerResumesUntilSwitchedOff() {
        h.defaults.removeObject(forKey: "duration")
        let controller = h.startedController()
        controller.setMode(.on)
        h.onBattery(10)
        controller.tick()
        h.clock.advance(minutes: 600)
        h.power.batteryReading = Battery(percent: 5, onBattery: false)
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.endsAt == nil)
    }

    @Test func timerEndingWhilePausedGoesToOff() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.onBattery(20)
        controller.tick()
        h.clock.advance(minutes: 61)
        h.power.batteryReading = Battery(percent: 18, onBattery: false)
        controller.tick()
        #expect(!controller.isOn)
        #expect(!h.power.flag)
        #expect(controller.mode == .off)
        #expect(controller.pauseReason == nil)
        #expect(controller.note?.hasSuffix("time ran out while paused") == true)
    }

    @Test func switchingOffCancelsThePause() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.onBattery(20)
        controller.tick()
        controller.setMode(.off)
        #expect(controller.pauseReason == nil)
        h.power.batteryReading = Battery(percent: 20, onBattery: false)
        controller.tick()
        #expect(!controller.isOn)
        #expect(!h.power.flag)
    }

    @Test func heatPausesAndResumesWhenNominal() {
        let controller = h.startedController()
        controller.setMode(.on)
        let end = h.clock.now.addingTimeInterval(3600)
        h.thermal = .critical
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .on)
        #expect(controller.pauseReason == .hot)
        #expect(controller.isPaused)
        #expect(!h.power.flag)

        // Stay paused at .fair to avoid oscillating around the limit.
        h.thermal = .fair
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .hot)

        // Resume once back to .nominal.
        h.thermal = .nominal
        controller.tick()
        #expect(controller.isOn)
        #expect(h.power.flag)
        #expect(controller.pauseReason == nil)
        #expect(controller.endsAt == end)
        #expect(controller.note?.hasSuffix("Mac cooled down") == true)
    }

    @Test func batteryFloorNeverKeepsItOn() {
        let controller = h.startedController()
        controller.batteryFloor = Config.batteryFloorNever
        controller.setMode(.on)
        h.onBattery(3)
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.mode == .on)
        #expect(controller.note == nil)
    }

    @Test func heatPausesWithNote() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.thermal = .serious
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .hot)
        #expect(controller.note?.contains("Mac too hot") == true)
    }

    @Test func heatIsIgnoredWhenTheToggleIsOff() {
        let controller = h.startedController()
        controller.stopOnThermal = false
        controller.setMode(.on)
        h.thermal = .critical
        controller.tick()
        #expect(controller.isOn)
    }

    @Test func switchingOffRestoresSleep() {
        let controller = h.startedController()
        controller.setMode(.on)
        controller.setMode(.off)
        #expect(!controller.isOn)
        #expect(!h.power.flag)
        #expect(controller.note == nil)
    }

    @Test func flagClearedFromATerminalIsFollowed() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.flag = false
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .off)
    }
}

@MainActor
struct AwakeControllerRefusalTests {
    let h = Harness()

    @Test func refusedOnLowBattery() {
        let controller = h.startedController()
        h.onBattery(15)
        controller.setMode(.on)
        #expect(controller.mode == .off)
        #expect(!controller.isOn)
        #expect(!h.power.flag)
        #expect(controller.note == "Not turned on: on battery power at 15% (limit 20%)")
    }

    @Test func refusedWhenHot() {
        let controller = h.startedController()
        h.thermal = .critical
        controller.setMode(.on)
        #expect(controller.mode == .off)
        #expect(controller.note == "Not turned on: Mac is too hot")
    }

    @Test func firstUseInstallsTheRuleThenTurnsOn() {
        h.power.ruleInstalled = false
        let controller = h.startedController()
        #expect(!controller.sudoReady)
        controller.setMode(.on)
        #expect(h.power.setupCalls == 1)
        #expect(h.presenter.activations == 1)
        #expect(controller.sudoReady)
        #expect(controller.isOn)
    }

    @Test func cancelledPasswordDialogStaysOff() {
        h.power.ruleInstalled = false
        h.power.setupResult = .cancelled
        let controller = h.startedController()
        controller.setMode(.on)
        #expect(controller.mode == .off)
        #expect(!controller.isOn)
        #expect(!controller.sudoReady)
        #expect(h.presenter.failures.isEmpty)
    }

    @Test func failedSetupIsShown() {
        h.power.ruleInstalled = false
        h.power.setupResult = .failed("visudo said no")
        let controller = h.startedController()
        controller.setMode(.on)
        #expect(controller.mode == .off)
        #expect(h.presenter.failures == ["visudo said no"])
    }
}

@MainActor
struct AwakeControllerScheduleTests {
    let h = Harness()

    @Test func windowTurnsOnUntilItsEnd() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        #expect(controller.isOn)
        #expect(controller.endsAt == h.calendar.date(2026, 6, 10, 18))
        #expect(h.power.flag)
    }

    @Test func windowEndTurnsOffAndKeepsScheduleMode() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.clock.now = h.calendar.date(2026, 6, 10, 18)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .schedule)
        #expect(controller.note?.hasSuffix("schedule ended") == true)
        #expect(controller.nextWindowStart == h.calendar.date(2026, 6, 11, 8))
    }

    @Test func outsideTheWindowStaysAsleep() {
        h.clock.now = h.calendar.date(2026, 6, 13, 12)  // Saturday
        let controller = h.startedController()
        controller.setMode(.schedule)
        #expect(!controller.isOn)
        #expect(!h.power.flag)
    }

    @Test func chargerResumesInsideTheWindow() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.onBattery(10)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .lowBattery(percent: 10))

        h.power.batteryReading = Battery(percent: 11, onBattery: false)
        h.clock.advance(minutes: 30)
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.mode == .schedule)
        #expect(controller.endsAt == h.calendar.date(2026, 6, 10, 18))
    }

    @Test func pauseEndsWithItsWindow() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.onBattery(10)
        controller.tick()
        h.clock.now = h.calendar.date(2026, 6, 10, 19)
        controller.tick()
        #expect(controller.pauseReason == nil)
        h.power.batteryReading = Battery(percent: 11, onBattery: false)
        controller.tick()
        #expect(!controller.isOn)
    }

    @Test func heatPauseInsideAWindowResumesWhenNominal() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.thermal = .critical
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .schedule)
        #expect(controller.pauseReason == .hot)

        // Still warm (.fair): stays paused.
        h.thermal = .fair
        h.clock.advance(minutes: 10)
        controller.tick()
        #expect(!controller.isOn)

        // Cooled down (.nominal): resumes for the rest of the window.
        h.thermal = .nominal
        h.clock.advance(minutes: 20)
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.endsAt == h.calendar.date(2026, 6, 10, 18))
    }

    @Test func editingTheScheduleAppliesTheNewWindowRightAway() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.thermal = .serious
        controller.tick()
        #expect(!controller.isOn)

        h.thermal = .nominal
        controller.schedule.endMinute = 17 * 60
        #expect(controller.isOn)
        #expect(controller.endsAt == h.calendar.date(2026, 6, 10, 17))
    }

    @Test func switchingToScheduleOutsideAWindowEndsOn() {
        h.clock.now = h.calendar.date(2026, 6, 13, 12)  // Saturday
        let controller = h.startedController()
        controller.setMode(.on)
        controller.setMode(.schedule)
        #expect(!controller.isOn)
        #expect(!h.power.flag)
    }
}

@MainActor
struct AwakeControllerLifecycleTests {
    let h = Harness()

    @Test func scheduleSurvivesARestart() {
        h.startedController().setMode(.schedule)
        h.power.flag = false  // the Mac rebooted

        let restarted = h.startedController()
        #expect(restarted.mode == .schedule)
        #expect(restarted.isOn)
    }

    @Test func onDoesNotSurviveARestart() {
        h.startedController().setMode(.on)

        let restarted = h.startedController()
        #expect(restarted.mode == .off)
        #expect(!restarted.isOn)
        #expect(!h.power.flag)
    }

    @Test func leftoverFlagIsClearedOnStart() {
        h.power.flag = true
        let controller = h.startedController()
        #expect(!h.power.flag)
        #expect(!controller.isOn)
    }

    @Test func settingsAreRestored() {
        let first = h.startedController()
        first.batteryFloor = 40
        first.stopOnThermal = false
        first.requireCharger = true
        first.requireExternalDisplay = true
        first.choose(duration: 7200)

        let second = h.makeController()
        #expect(second.batteryFloor == 40)
        #expect(second.stopOnThermal == false)
        #expect(second.requireCharger == true)
        #expect(second.requireExternalDisplay == true)
        #expect(second.selectedDuration == 7200)
    }

    @Test func stopAndPowerOffRestoreSleep() {
        let controller = h.startedController()
        controller.setMode(.on)
        controller.systemWillPowerOff()
        #expect(!h.power.flag)
        #expect(!controller.isOn)

        controller.setMode(.off)
        controller.setMode(.on)
        controller.stop()
        #expect(!h.power.flag)
    }
}

/// Clearing the flag can fail (sudo rule removed, pmset error). The app must never show
/// normal sleep while the Mac cannot sleep without saying so.
@MainActor
struct AwakeControllerRestoreSleepTests {
    let h = Harness()

    @Test func turnOffRetriesOnce() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.clearFailures = 1
        controller.setMode(.off)
        #expect(!h.power.flag)
        #expect(controller.note == nil)
        #expect(h.power.setCalls.suffix(2) == [false, false])
    }

    @Test func failedTurnOffIsReported() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.clearFailures = 2
        controller.setMode(.off)
        #expect(controller.mode == .off)
        #expect(!controller.isOn)
        #expect(h.power.flag)
        #expect(controller.note == AwakeController.restoreFailedNote)
    }

    @Test func failedAutoOffIsReportedInsteadOfTheReason() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.clearFailures = 2
        h.onBattery(5)
        controller.tick()
        #expect(controller.mode == .off)
        #expect(controller.note == AwakeController.restoreFailedNote)
    }

    @Test func tickClearsAFlagLeftOnWhileOff() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.clearFailures = 2
        controller.setMode(.off)
        #expect(h.power.flag)

        controller.tick()
        #expect(!h.power.flag)
        #expect(controller.note == nil)
    }

    @Test func tickKeepsReportingAFlagItCannotClear() {
        let controller = h.startedController()
        h.power.flag = true
        h.power.clearFailures = 10
        controller.tick()
        #expect(h.power.flag)
        #expect(!controller.isOn)
        #expect(controller.note == AwakeController.restoreFailedNote)
    }

    @Test func leftoverFlagThatCannotBeClearedOnStartIsReported() {
        h.power.flag = true
        h.power.clearFailures = 10
        let controller = h.startedController()
        #expect(controller.note == AwakeController.restoreFailedNote)
    }
}

/// When the app turns the Mac back to normal sleep by itself, the user may be away from the
/// popover, so a system notification says so.
@MainActor
struct AwakeControllerNotificationTests {
    let h = Harness()

    private var bodies: [String] { h.notifier.sent.map(\.body) }

    @Test func timerEndNotifies() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.clock.advance(minutes: 60)
        controller.tick()
        #expect(h.notifier.sent.count == 1)
        #expect(h.notifier.sent.first?.title == "\(Config.appName) turned off")
        #expect(bodies.first?.hasSuffix("time is up.") == true)
    }

    @Test func scheduleEndNotifies() {
        let controller = h.startedController()
        controller.setMode(.schedule)
        h.clock.now = h.calendar.date(2026, 6, 10, 18, 5)
        controller.tick()
        #expect(bodies.count == 1)
        #expect(bodies.first?.hasSuffix("schedule ended.") == true)
    }

    @Test func safetyTurnOffNotifies() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.onBattery(12)
        controller.tick()
        #expect(bodies.first?.hasSuffix("down to 12%.") == true)

        controller.setMode(.off)
        controller.setMode(.on)
        #expect(controller.mode == .off)  // refused: the user is looking, no notification
        h.power.batteryReading = Battery(percent: 90, onBattery: false)
        controller.setMode(.on)
        h.thermal = .critical
        controller.tick()
        #expect(bodies.count == 2)
        #expect(bodies.last?.hasSuffix("Mac too hot.") == true)
    }

    @Test func userActionsDoNotNotify() {
        let controller = h.startedController()
        controller.setMode(.on)
        controller.setMode(.off)
        controller.setMode(.schedule)
        controller.schedule.weekdays = [1]  // the current window disappears
        #expect(h.notifier.sent.isEmpty)
    }

    @Test func stuckFlagNotifiesOncePerEpisode() {
        let controller = h.startedController()
        controller.setMode(.on)
        h.power.clearFailures = 6
        controller.setMode(.off)
        controller.tick()
        controller.tick()
        #expect(h.notifier.sent.count == 1)
        #expect(bodies.first == AwakeController.restoreFailedNote)

        controller.tick()  // the fake now clears the flag
        #expect(!h.power.flag)
        controller.setMode(.on)
        h.power.clearFailures = 2
        controller.setMode(.off)
        #expect(h.notifier.sent.count == 2)
    }
}

@MainActor
struct AwakeControllerAutoPauseTests {
    let h = Harness()

    @Test func unpluggedPausesAfterGracePeriodAndResumesOnCharger() {
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.on)
        let end = h.clock.now.addingTimeInterval(3600)

        h.onBattery(80)
        controller.tick()
        #expect(controller.isOn)  // grace period just started

        h.clock.advance(seconds: Config.awayGracePeriod - 1)
        controller.tick()
        #expect(controller.isOn)

        h.clock.advance(seconds: 1)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.mode == .on)
        #expect(controller.pauseReason == .away)
        #expect(controller.isPaused)
        #expect(!h.power.flag)
        #expect(h.notifier.sent.last?.title == "\(Config.appName) paused")

        // Still on battery: stays paused.
        h.clock.advance(minutes: 10)
        controller.tick()
        #expect(!controller.isOn)

        // Plugged back in: resumes with the original end time.
        h.power.batteryReading = Battery(percent: 78, onBattery: false)
        controller.tick()
        #expect(controller.isOn)
        #expect(h.power.flag)
        #expect(controller.pauseReason == nil)
        #expect(controller.endsAt == end)
        #expect(controller.note?.hasSuffix("charger connected") == true)
        #expect(h.notifier.sent.last?.title == "\(Config.appName) back on")
    }

    @Test func briefUnplugDoesNotPause() {
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.on)

        h.onBattery(80)
        controller.tick()
        h.clock.advance(seconds: Config.awayGracePeriod - 5)
        controller.tick()
        #expect(controller.isOn)

        // Reconnected before grace period finishes.
        h.power.batteryReading = Battery(percent: 80, onBattery: false)
        controller.tick()

        // A later unplug starts a fresh grace period.
        h.onBattery(80)
        controller.tick()
        h.clock.advance(seconds: 15)
        controller.tick()
        #expect(controller.isOn)
    }

    @Test func closingLidShortensGracePeriod() {
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.on)

        h.onBattery(80)
        h.power.lidClosed = true
        controller.tick()
        h.clock.advance(seconds: Config.awayClosedLidGracePeriod)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .away)
    }

    @Test func chargerOrExternalDisplayMatchesAny() {
        h.power.externalDisplay = true
        let controller = h.startedController()
        controller.requireCharger = true
        controller.requireExternalDisplay = true
        controller.setMode(.on)

        // Unplugged, but still docked to an external display: stays awake.
        h.onBattery(80)
        controller.tick()
        h.clock.advance(minutes: 5)
        controller.tick()
        #expect(controller.isOn)

        // Disconnect external display too: now away.
        h.power.externalDisplay = false
        controller.tick()
        h.clock.advance(seconds: Config.awayGracePeriod)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .away)

        // Reconnect external display while still on battery: resumes.
        h.power.externalDisplay = true
        controller.tick()
        #expect(controller.isOn)
        #expect(controller.note?.hasSuffix("external display connected") == true)
    }

    @Test func resumeAnywayOverridesAwayForCurrentSessionOnly() {
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.on)

        h.onBattery(80)
        controller.tick()
        h.clock.advance(seconds: Config.awayGracePeriod)
        controller.tick()
        #expect(controller.pauseReason == .away)

        controller.resumeAnyway()
        #expect(controller.isOn)
        #expect(controller.pauseReason == nil)
        #expect(h.power.flag)

        // Stays awake even past the grace period.
        h.clock.advance(minutes: 10)
        controller.tick()
        #expect(controller.isOn)

        // Still protected by safety limits (low battery pauses it).
        h.onBattery(20)
        controller.tick()
        #expect(!controller.isOn)
        #expect(controller.pauseReason == .lowBattery(percent: 20))
    }

    @Test func manualOnWhileAwayOverridesAutoPause() {
        h.onBattery(80)
        let controller = h.startedController()
        controller.requireCharger = true

        controller.setMode(.on)
        #expect(controller.isOn)
        h.clock.advance(minutes: 5)
        controller.tick()
        #expect(controller.isOn)
    }

    @Test func scheduleWindowStartingWhileAwayStaysPausedUntilReturn() {
        h.onBattery(80)
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.schedule)

        #expect(!controller.isOn)
        #expect(!h.power.flag)
        #expect(controller.mode == .schedule)
        #expect(controller.pauseReason == .away)
        #expect(h.notifier.sent.isEmpty)  // silent at window start

        // Arrive at desk and plug in: automatically turns on for the rest of the window.
        h.power.batteryReading = Battery(percent: 75, onBattery: false)
        controller.tick()
        #expect(controller.isOn)
        #expect(h.power.flag)
        #expect(controller.endsAt == h.calendar.date(2026, 6, 10, 18))
    }

    @Test func turningOffAutoPauseResumesImmediately() {
        let controller = h.startedController()
        controller.requireCharger = true
        controller.setMode(.on)

        h.onBattery(80)
        controller.tick()
        h.clock.advance(seconds: Config.awayGracePeriod)
        controller.tick()
        #expect(controller.pauseReason == .away)

        controller.requireCharger = false
        #expect(controller.isOn)
        #expect(controller.pauseReason == nil)
    }
}
