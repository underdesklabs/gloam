import Foundation
import Testing
@testable import LidAwakeCore

struct SafetyPolicyTests {
    private func reason(
        percent: Int?, onBattery: Bool,
        thermal: ProcessInfo.ThermalState = .nominal,
        floor: Int = 20, stopOnThermal: Bool = true
    ) -> StopReason? {
        SafetyPolicy.stopReason(
            battery: Battery(percent: percent, onBattery: onBattery),
            thermal: thermal, batteryFloor: floor, stopOnThermal: stopOnThermal)
    }

    @Test(arguments: [(19, true), (20, true), (21, false)])
    func batteryFloorIsInclusive(percent: Int, stops: Bool) {
        let result = reason(percent: percent, onBattery: true)
        #expect(result == (stops ? .lowBattery(percent: percent) : nil))
    }

    @Test func batteryFloorIgnoredOnAC() {
        #expect(reason(percent: 5, onBattery: false) == nil)
    }

    @Test func noBatteryReadingNeverStops() {
        #expect(reason(percent: nil, onBattery: true) == nil)
    }

    @Test(arguments: [
        (ProcessInfo.ThermalState.nominal, false),
        (.fair, false),
        (.serious, true),
        (.critical, true),
    ])
    func thermal(state: ProcessInfo.ThermalState, stops: Bool) {
        #expect(reason(percent: 80, onBattery: true, thermal: state) == (stops ? .hot : nil))
    }

    @Test func thermalToggleOff() {
        #expect(reason(percent: 80, onBattery: true, thermal: .critical, stopOnThermal: false) == nil)
    }

    @Test func lowBatteryWinsOverHeat() {
        #expect(reason(percent: 10, onBattery: true, thermal: .critical) == .lowBattery(percent: 10))
    }
}
