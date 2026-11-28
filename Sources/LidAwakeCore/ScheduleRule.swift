import Foundation

/// One recurring window during which the Mac is kept awake, e.g. Mon–Fri 08:00–18:00.
/// A window whose end is not after its start runs past midnight and belongs to the
/// weekday it starts on (Fri 22:00–02:00 ends on Saturday at 02:00).
public struct ScheduleRule: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var enabled = true
    /// Calendar weekday numbers: 1 = Sunday … 7 = Saturday.
    public var weekdays: Set<Int> = Config.defaultScheduleWeekdays
    /// Minutes after midnight, wall-clock time.
    public var startMinute = Config.defaultScheduleStartMinute
    public var endMinute = Config.defaultScheduleEndMinute

    public init() {}

    public init(weekdays: Set<Int>, startMinute: Int, endMinute: Int, enabled: Bool = true) {
        self.weekdays = weekdays
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.enabled = enabled
    }

    /// Monday-first display order.
    public static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    public static func shortName(_ weekday: Int) -> String {
        Calendar.current.shortWeekdaySymbols[weekday - 1]
    }

    public static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    public var isUsable: Bool {
        enabled && !weekdays.isEmpty && startMinute != endMinute
    }

    /// The window of this rule that contains `date`, if any.
    public func window(containing date: Date, calendar: Calendar = .current) -> DateInterval? {
        guard isUsable else { return nil }
        let today = calendar.startOfDay(for: date)
        // A window that started yesterday may still be running past midnight.
        for offset in [0, -1] {
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: today),
                weekdays.contains(calendar.component(.weekday, from: day)),
                let interval = interval(startingOn: day, calendar: calendar)
            else { continue }
            if interval.contains(date) && date < interval.end {
                return interval
            }
        }
        return nil
    }

    /// The first window start strictly after `date`, within the next week.
    public func nextStart(after date: Date, calendar: Calendar = .current) -> Date? {
        guard isUsable else { return nil }
        let today = calendar.startOfDay(for: date)
        for offset in 0...7 {
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: today),
                weekdays.contains(calendar.component(.weekday, from: day)),
                let start = calendar.date(byAdding: .minute, value: startMinute, to: day),
                start > date
            else { continue }
            return start
        }
        return nil
    }

    private func interval(startingOn day: Date, calendar: Calendar) -> DateInterval? {
        guard let start = calendar.date(byAdding: .minute, value: startMinute, to: day) else { return nil }
        let endDayOffset = endMinute <= startMinute ? 1 : 0
        guard
            let endDay = calendar.date(byAdding: .day, value: endDayOffset, to: day),
            let end = calendar.date(byAdding: .minute, value: endMinute, to: endDay)
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    public var daysSummary: String {
        switch weekdays {
        case []: return "No days"
        case Set(1...7): return "Every day"
        case [2, 3, 4, 5, 6]: return "Weekdays"
        case [1, 7]: return "Weekends"
        default:
            return Self.weekdayOrder.filter(weekdays.contains).map(Self.shortName).joined(separator: " ")
        }
    }

    public var summary: String {
        "\(daysSummary) \(Self.clock(startMinute))–\(Self.clock(endMinute))"
    }
}
