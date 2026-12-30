import Foundation
import Testing
@testable import GloamCore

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

    @Test(arguments: [50, 1, 0])
    func batteryFloorNeverIgnoresTheCharge(percent: Int) {
        #expect(reason(percent: percent, onBattery: true, floor: Config.batteryFloorNever) == nil)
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

    @Test(arguments: [
        (ProcessInfo.ThermalState.nominal, true),
        (.fair, false),
        (.serious, false),
        (.critical, false),
    ])
    func coolEnoughToResumeRequiresNominal(state: ProcessInfo.ThermalState, resumes: Bool) {
        #expect(SafetyPolicy.isCoolEnoughToResume(state) == resumes)
    }

    @Test func awayRulesDisabledNeverMarksAway() {
        let signals = DeskSignals(onBattery: true, hasExternalDisplay: false, lidClosed: true)
        #expect(!SafetyPolicy.isAway(signals: signals, requireCharger: false, requireExternalDisplay: false))
    }

    @Test func awayRuleMatchesAnyCheckedDeskSignal() {
        let onACNoDisplay = DeskSignals(onBattery: false, hasExternalDisplay: false, lidClosed: false)
        let onBatteryWithDisplay = DeskSignals(onBattery: true, hasExternalDisplay: true, lidClosed: false)
        let unpluggedNoDisplay = DeskSignals(onBattery: true, hasExternalDisplay: false, lidClosed: false)

        #expect(!SafetyPolicy.isAway(signals: onACNoDisplay, requireCharger: true, requireExternalDisplay: true))
        #expect(!SafetyPolicy.isAway(signals: onBatteryWithDisplay, requireCharger: true, requireExternalDisplay: true))
        #expect(SafetyPolicy.isAway(signals: unpluggedNoDisplay, requireCharger: true, requireExternalDisplay: true))
        #expect(SafetyPolicy.isAway(signals: onACNoDisplay, requireCharger: false, requireExternalDisplay: true))
        #expect(SafetyPolicy.isAway(signals: onBatteryWithDisplay, requireCharger: true, requireExternalDisplay: false))
    }

    @Test func awayGracePeriodIsShorterWithLidClosed() {
        #expect(SafetyPolicy.awayGracePeriod(lidClosed: false) == Config.awayGracePeriod)
        #expect(SafetyPolicy.awayGracePeriod(lidClosed: true) == Config.awayClosedLidGracePeriod)
        #expect(Config.awayClosedLidGracePeriod < Config.awayGracePeriod)
    }
}
