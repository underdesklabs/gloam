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
}
