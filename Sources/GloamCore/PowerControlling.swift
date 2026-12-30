import Foundation

/// The system calls the controller depends on, so it can be tested with a fake.
public protocol PowerControlling {
    /// True when the kernel SleepDisabled flag is set.
    func isSleepDisabled() -> Bool
    /// Sets or clears the flag. Returns false when the command is refused.
    @discardableResult
    func setSleepDisabled(_ disabled: Bool) -> Bool
    func battery() -> Battery
    /// True when the built-in lid is closed (always false on desktop Macs).
    func isLidClosed() -> Bool
    /// True when at least one non-built-in display is connected and online.
    func hasExternalDisplay() -> Bool
    /// True when the flag can be changed without asking for a password.
    func isRuleInstalled() -> Bool
    /// Asks for the password once and installs the rule that allows changing the flag.
    func installSudoersRule() -> SudoersSetupResult
}

public struct Battery: Equatable, Sendable {
    /// Charge level; nil on a Mac without a battery.
    public let percent: Int?
    public let onBattery: Bool

    public init(percent: Int?, onBattery: Bool) {
        self.percent = percent
        self.onBattery = onBattery
    }
}

public enum SudoersSetupResult: Equatable, Sendable {
    case installed
    case cancelled
    case failed(String)
}
