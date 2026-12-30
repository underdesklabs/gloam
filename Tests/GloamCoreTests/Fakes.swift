import Foundation
@testable import GloamCore

/// Stands in for `pmset`, `sudo` and IOKit. The flag only changes through `setSleepDisabled`.
final class FakePower: PowerControlling {
    var flag = false
    var ruleInstalled = true
    var batteryReading = Battery(percent: 80, onBattery: false)
    var lidClosed = false
    var externalDisplay = false
    var setupResult: SudoersSetupResult = .installed
    /// The next this many attempts to clear the flag are refused and leave it set.
    var clearFailures = 0
    private(set) var setCalls: [Bool] = []
    private(set) var setupCalls = 0

    func isSleepDisabled() -> Bool { flag }

    func setSleepDisabled(_ disabled: Bool) -> Bool {
        setCalls.append(disabled)
        guard ruleInstalled else { return false }
        if !disabled, clearFailures > 0 {
            clearFailures -= 1
            return false
        }
        flag = disabled
        return true
    }

    func battery() -> Battery { batteryReading }
    func isLidClosed() -> Bool { lidClosed }
    func hasExternalDisplay() -> Bool { externalDisplay }

    func isRuleInstalled() -> Bool { ruleInstalled }

    func installSudoersRule() -> SudoersSetupResult {
        setupCalls += 1
        if setupResult == .installed { ruleInstalled = true }
        return setupResult
    }
}

final class FakePresenter: AppPresenting {
    private(set) var activations = 0
    private(set) var failures: [String] = []

    func activate() { activations += 1 }
    func showSetupFailure(message: String) { failures.append(message) }
}

final class FakeNotifier: Notifying {
    private(set) var sent: [(title: String, body: String)] = []

    func notify(title: String, body: String) { sent.append((title, body)) }
}

final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
    func advance(seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

/// A UserDefaults suite of its own per test, so tests never share or leak settings.
func makeTestDefaults() -> UserDefaults {
    let name = "GloamCoreTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

func calendar(_ timeZone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone)!
    return calendar
}

extension Calendar {
    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
