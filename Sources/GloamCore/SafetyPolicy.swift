import Foundation

/// Why the Mac must not be (or stay) awake right now.
public enum StopReason: Equatable, Sendable {
    case lowBattery(percent: Int)
    case hot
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
}
