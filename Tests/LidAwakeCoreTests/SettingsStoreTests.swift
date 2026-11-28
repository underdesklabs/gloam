import Foundation
import Testing
@testable import LidAwakeCore

struct SettingsStoreTests {
    @Test func defaultsComeFromConfig() {
        let store = SettingsStore(defaults: makeTestDefaults())
        #expect(store.duration == Config.defaultDuration)
        #expect(store.batteryFloor == Config.defaultBatteryFloor)
        #expect(store.stopOnThermal == Config.defaultStopOnThermal)
        #expect(store.schedule.weekdays == Config.defaultScheduleWeekdays)
        #expect(store.mode == .off)
    }

    @Test func valuesRoundTrip() {
        let defaults = makeTestDefaults()
        let store = SettingsStore(defaults: defaults)
        let rule = ScheduleRule(weekdays: [1, 7], startMinute: 22 * 60, endMinute: 6 * 60)
        store.duration = 7200
        store.batteryFloor = 40
        store.stopOnThermal = false
        store.schedule = rule
        store.mode = .schedule

        let reopened = SettingsStore(defaults: defaults)
        #expect(reopened.duration == 7200)
        #expect(reopened.batteryFloor == 40)
        #expect(reopened.stopOnThermal == false)
        #expect(reopened.schedule == rule)
        #expect(reopened.mode == .schedule)
    }
}
