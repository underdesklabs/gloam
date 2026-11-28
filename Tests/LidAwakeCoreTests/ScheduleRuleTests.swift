import Foundation
import Testing
@testable import LidAwakeCore

struct ScheduleRuleTests {
    private let berlin = calendar("Europe/Berlin")
    private let weekdays8to18 = ScheduleRule(weekdays: [2, 3, 4, 5, 6], startMinute: 8 * 60, endMinute: 18 * 60)
    /// Friday night into Saturday morning.
    private let fridayNight = ScheduleRule(weekdays: [6], startMinute: 22 * 60, endMinute: 2 * 60)

    // 2026-06-10 is a Wednesday, 2026-06-12 a Friday.

    @Test func windowContainsTimeInside() {
        let window = weekdays8to18.window(containing: berlin.date(2026, 6, 10, 12), calendar: berlin)
        #expect(window == DateInterval(start: berlin.date(2026, 6, 10, 8), end: berlin.date(2026, 6, 10, 18)))
    }

    @Test func windowStartIsInsideAndEndIsOutside() {
        #expect(weekdays8to18.window(containing: berlin.date(2026, 6, 10, 8), calendar: berlin) != nil)
        #expect(weekdays8to18.window(containing: berlin.date(2026, 6, 10, 18), calendar: berlin) == nil)
        #expect(weekdays8to18.window(containing: berlin.date(2026, 6, 10, 7, 59), calendar: berlin) == nil)
    }

    @Test func dayOutsideTheRuleHasNoWindow() {
        // Saturday.
        #expect(weekdays8to18.window(containing: berlin.date(2026, 6, 13, 12), calendar: berlin) == nil)
    }

    @Test func midnightCrossingWindowBelongsToItsStartDay() {
        let expected = DateInterval(start: berlin.date(2026, 6, 12, 22), end: berlin.date(2026, 6, 13, 2))
        #expect(fridayNight.window(containing: berlin.date(2026, 6, 12, 23), calendar: berlin) == expected)
        // Saturday 01:00 is still Friday's window, although Saturday is not in the rule.
        #expect(fridayNight.window(containing: berlin.date(2026, 6, 13, 1), calendar: berlin) == expected)
        #expect(fridayNight.window(containing: berlin.date(2026, 6, 13, 2), calendar: berlin) == nil)
        // Friday 01:00 would belong to Thursday's window, and Thursday is not in the rule.
        #expect(fridayNight.window(containing: berlin.date(2026, 6, 12, 1), calendar: berlin) == nil)
    }

    @Test func nextStartIsLaterTodayOrOnTheNextRuleDay() {
        #expect(weekdays8to18.nextStart(after: berlin.date(2026, 6, 10, 7), calendar: berlin) == berlin.date(2026, 6, 10, 8))
        #expect(weekdays8to18.nextStart(after: berlin.date(2026, 6, 10, 8), calendar: berlin) == berlin.date(2026, 6, 11, 8))
        // Friday evening: skips the weekend.
        #expect(weekdays8to18.nextStart(after: berlin.date(2026, 6, 12, 19), calendar: berlin) == berlin.date(2026, 6, 15, 8))
    }

    @Test func nextStartWithOneDayIsAWeekLater() {
        let rule = ScheduleRule(weekdays: [4], startMinute: 9 * 60, endMinute: 10 * 60)
        #expect(rule.nextStart(after: berlin.date(2026, 6, 10, 9, 30), calendar: berlin) == berlin.date(2026, 6, 17, 9))
    }

    @Test(arguments: [
        ScheduleRule(weekdays: [], startMinute: 480, endMinute: 1080),
        ScheduleRule(weekdays: [2], startMinute: 480, endMinute: 480),
        ScheduleRule(weekdays: [2], startMinute: 480, endMinute: 1080, enabled: false),
    ])
    func unusableRuleHasNoWindows(rule: ScheduleRule) {
        #expect(!rule.isUsable)
        #expect(rule.window(containing: berlin.date(2026, 6, 8, 12), calendar: berlin) == nil)
        #expect(rule.nextStart(after: berlin.date(2026, 6, 8, 12), calendar: berlin) == nil)
    }

    @Test func summary() {
        #expect(weekdays8to18.summary == "Weekdays 08:00–18:00")
        #expect(ScheduleRule(weekdays: Set(1...7), startMinute: 0, endMinute: 90).summary == "Every day 00:00–01:30")
        #expect(ScheduleRule(weekdays: [1, 7], startMinute: 600, endMinute: 660).daysSummary == "Weekends")
    }

    // MARK: - Daylight saving time (America/New_York)
    // 2026-03-08: 02:00 EST jumps to 03:00 EDT (23-hour day).
    // 2026-11-01: 02:00 EDT falls back to 01:00 EST (25-hour day).

    private let newYork = calendar("America/New_York")
    private let everyDay8to18 = ScheduleRule(weekdays: Set(1...7), startMinute: 8 * 60, endMinute: 18 * 60)
    private let overnight23to07 = ScheduleRule(weekdays: Set(1...7), startMinute: 23 * 60, endMinute: 7 * 60)

    @Test(arguments: [(3, 8), (11, 1)])
    func windowKeepsWallClockTimesOnDSTDays(month: Int, day: Int) {
        let window = everyDay8to18.window(containing: newYork.date(2026, month, day, 12), calendar: newYork)
        #expect(window == DateInterval(
            start: newYork.date(2026, month, day, 8), end: newYork.date(2026, month, day, 18)))
    }

    @Test func overnightWindowAcrossSpringForward() {
        let expected = DateInterval(start: newYork.date(2026, 3, 7, 23), end: newYork.date(2026, 3, 8, 7))
        #expect(expected.duration == 7 * 3600)
        #expect(overnight23to07.window(containing: newYork.date(2026, 3, 8, 6, 30), calendar: newYork) == expected)
        #expect(overnight23to07.window(containing: newYork.date(2026, 3, 8, 7, 30), calendar: newYork) == nil)
    }

    @Test func overnightWindowAcrossFallBack() {
        let expected = DateInterval(start: newYork.date(2026, 10, 31, 23), end: newYork.date(2026, 11, 1, 7))
        #expect(expected.duration == 9 * 3600)
        #expect(overnight23to07.window(containing: newYork.date(2026, 11, 1, 6, 30), calendar: newYork) == expected)
    }

    @Test func startInsideTheSpringForwardGapMovesLater() {
        // 02:30 does not exist on 2026-03-08; the window starts at 03:30 EDT.
        let rule = ScheduleRule(weekdays: [1], startMinute: 2 * 60 + 30, endMinute: 5 * 60)
        let start = newYork.date(2026, 3, 8, 3, 30)
        #expect(rule.nextStart(after: newYork.date(2026, 3, 8, 0), calendar: newYork) == start)
        #expect(rule.window(containing: newYork.date(2026, 3, 8, 4), calendar: newYork)?.start == start)
    }

    @Test(arguments: [(3, 8), (11, 1)])
    func nextStartKeepsWallClockTimeOnDSTDays(month: Int, day: Int) {
        #expect(everyDay8to18.nextStart(after: newYork.date(2026, month, day, 0), calendar: newYork)
            == newYork.date(2026, month, day, 8))
    }

    @Test func weekdayMembershipOnDSTDays() {
        let sundays = ScheduleRule(weekdays: [1], startMinute: 8 * 60, endMinute: 18 * 60)
        #expect(sundays.window(containing: newYork.date(2026, 3, 8, 12), calendar: newYork) != nil)
        #expect(sundays.window(containing: newYork.date(2026, 3, 9, 12), calendar: newYork) == nil)
        #expect(sundays.window(containing: newYork.date(2026, 11, 1, 17, 59), calendar: newYork) != nil)
        #expect(sundays.window(containing: newYork.date(2026, 10, 31, 12), calendar: newYork) == nil)
    }

    @Test(arguments: [(3, 8), (11, 1)])
    func minuteOfDayRoundTripsOnDSTDays(month: Int, day: Int) {
        let date = ScheduleRule.date(minute: 18 * 60 + 15, on: newYork.date(2026, month, day, 12), calendar: newYork)
        #expect(date == newYork.date(2026, month, day, 18, 15))
        #expect(date.map { ScheduleRule.minute(of: $0, calendar: newYork) } == 18 * 60 + 15)
    }
}
