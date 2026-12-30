import Foundation

/// The values a maintainer may want to change, in one place.
public enum Config {
    public static let appName = "Gloam"

    /// How often the app re-checks the timer, the battery, the heat and the schedule.
    public static let tickInterval: TimeInterval = 15

    /// Extra attempts to clear the SleepDisabled flag before reporting that it is stuck.
    public static let restoreSleepRetries = 1

    /// The durations offered for On; `nil` runs until switched off.
    public static let durations: [DurationChoice] = [
        DurationChoice(label: "1h", seconds: 3600),
        DurationChoice(label: "2h", seconds: 7200),
        DurationChoice(label: "4h", seconds: 14400),
        DurationChoice(label: "8h", seconds: 28800),
        DurationChoice(label: "∞", seconds: nil),
    ]
    /// What a fresh install picks for On; `nil` runs until switched off.
    public static let defaultDuration: TimeInterval? = nil

    /// Stored as the battery floor when the user picks "Never": the charge level is not checked.
    public static let batteryFloorNever = 0
    public static let batteryFloorChoices = [batteryFloorNever, 10, 20, 30, 40]
    public static let defaultBatteryFloor = 20
    public static let defaultStopOnThermal = true

    /// Auto-pause ("away") defaults: opt-in so existing behavior stays unchanged.
    public static let defaultRequireCharger = false
    public static let defaultRequireExternalDisplay = false
    /// How long to wait before pausing when away (avoids flapping on brief unplugs).
    public static let awayGracePeriod: TimeInterval = 60
    /// Shorter grace period when the lid is already closed (very likely going into a bag).
    public static let awayClosedLidGracePeriod: TimeInterval = 10

    /// Calendar weekday numbers: 1 = Sunday … 7 = Saturday.
    public static let defaultScheduleWeekdays: Set<Int> = [2, 3, 4, 5, 6]
    public static let defaultScheduleStartMinute = 8 * 60
    public static let defaultScheduleEndMinute = 18 * 60
}

public struct DurationChoice: Equatable, Sendable {
    public let label: String
    public let seconds: TimeInterval?
}
