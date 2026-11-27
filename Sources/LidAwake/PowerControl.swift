import Foundation
import IOKit.ps

/// Thin wrapper around `pmset disablesleep` and the battery state.
///
/// `pmset -a disablesleep 1` sets the kernel SleepDisabled flag: the Mac does not sleep,
/// lid open or closed, until the flag is cleared (or the Mac reboots). It needs root, so
/// the app calls it through `sudo -n` and relies on the sudoers rule installed by
/// `scripts/install-sudoers.sh`, which allows exactly these two commands.
enum PowerControl {
    private static let pmset = "/usr/bin/pmset"
    private static let sudo = "/usr/bin/sudo"

    /// True when the SleepDisabled flag is set. `pmset -g` omits the line when it is 0.
    static func isSleepDisabled() -> Bool {
        guard let out = run(pmset, ["-g"]).output else { return false }
        for line in out.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "SleepDisabled" {
                return parts[1] == "1"
            }
        }
        return false
    }

    /// Sets or clears the flag. Returns false when sudo refuses (rule not installed).
    @discardableResult
    static func setSleepDisabled(_ on: Bool) -> Bool {
        run(sudo, ["-n", pmset, "-a", "disablesleep", on ? "1" : "0"]).status == 0
    }

    struct Battery {
        let percent: Int?
        let onBattery: Bool
    }

    static func battery() -> Battery {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return Battery(percent: nil, onBattery: false)
        }
        let providing = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
        let onBattery = providing == kIOPSBatteryPowerValue
        var percent: Int?
        if let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as [CFTypeRef]? {
            for source in list {
                guard
                    let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                    let current = desc[kIOPSCurrentCapacityKey] as? Int,
                    let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0
                else { continue }
                percent = current * 100 / max
                break
            }
        }
        return Battery(percent: percent, onBattery: onBattery)
    }

    private static func run(_ path: String, _ args: [String]) -> (status: Int32, output: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return (-1, nil)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8))
    }
}
