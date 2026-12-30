import Foundation

/// Why the Mac must not be (or stay) awake right now.
public enum StopReason: Equatable, Sendable {
    case lowBattery(percent: Int)
    case hot
}

/// Snapshot of the zero-permission signals used for auto-pause ("away") detection.
public struct DeskSignals: Equatable, Sendable {
    public let onBattery: Bool
    public let hasExternalDisplay: Bool
    public let lidClosed: Bool

    public init(onBattery: Bool, hasExternalDisplay: Bool, lidClosed: Bool) {
        self.onBattery = onBattery
        self.hasExternalDisplay = hasExternalDisplay
        self.lidClosed = lidClosed
    }
}

public enum SafetyPolicy {
    /// The battery floor only applies on battery power: on AC the Mac keeps charging.
    /// `Config.batteryFloorNever` switches the battery check off.
    public static func stopReason(
        battery: Battery,
        thermal: ProcessInfo.ThermalState,
        batteryFloor: Int,
        stopOnThermal: Bool
    ) -> StopReason? {
        if batteryFloor != Config.batteryFloorNever, battery.onBattery,
           let percent = battery.percent, percent <= batteryFloor {
            return .lowBattery(percent: percent)
        }
        if stopOnThermal, isHot(thermal) {
            return .hot
        }
        return nil
    }

    public static func isHot(_ thermal: ProcessInfo.ThermalState) -> Bool {
        thermal == .serious || thermal == .critical
    }

    /// Requires `.nominal` before resuming from heat to avoid oscillating around `.serious`/`.fair`.
    public static func isCoolEnoughToResume(_ thermal: ProcessInfo.ThermalState) -> Bool {
        thermal == .nominal
    }

    /// True when at least one auto-pause rule is enabled and none of the checked signals match.
    public static func isAway(
        signals: DeskSignals,
        requireCharger: Bool,
        requireExternalDisplay: Bool
    ) -> Bool {
        guard requireCharger || requireExternalDisplay else { return false }
        let chargerOK = requireCharger && !signals.onBattery
        let displayOK = requireExternalDisplay && signals.hasExternalDisplay
        return !(chargerOK || displayOK)
    }

    public static func awayGracePeriod(lidClosed: Bool) -> TimeInterval {
        lidClosed ? Config.awayClosedLidGracePeriod : Config.awayGracePeriod
    }
}
