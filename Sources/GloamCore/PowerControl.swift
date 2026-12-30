import CoreGraphics
import Foundation
import IOKit
import IOKit.ps

/// The real power layer: `pmset disablesleep` and the battery state.
///
/// `pmset -a disablesleep 1` sets the kernel SleepDisabled flag: the Mac does not sleep,
/// lid open or closed, until the flag is cleared (or the Mac reboots). It needs root, so
/// the app calls it through `sudo -n` and relies on a sudoers rule that allows exactly
/// these two commands. The app installs the rule itself on first use
/// (`installSudoersRule`); `scripts/install-sudoers.sh` does the same from Terminal.
public struct PowerControl: PowerControlling {
    private static let pmset = "/usr/bin/pmset"
    private static let sudo = "/usr/bin/sudo"
    private static let sudoersFile = "/etc/sudoers.d/gloam"

    public init() {}

    /// `pmset -g` omits the SleepDisabled line when the flag is 0.
    public func isSleepDisabled() -> Bool {
        guard let out = Self.run(Self.pmset, ["-g"]).output else { return false }
        for line in out.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "SleepDisabled" {
                return parts[1] == "1"
            }
        }
        return false
    }

    @discardableResult
    public func setSleepDisabled(_ disabled: Bool) -> Bool {
        Self.run(Self.sudo, ["-n", Self.pmset, "-a", "disablesleep", disabled ? "1" : "0"]).status == 0
    }

    public func isRuleInstalled() -> Bool {
        Self.run(Self.sudo, ["-n", "-l", Self.pmset, "-a", "disablesleep", "1"]).status == 0
    }

    /// Installs the sudoers file through the standard macOS password dialog.
    /// The rule allows only `pmset -a disablesleep 1` and `... 0` for the current user,
    /// and is checked with `visudo -cf` before it is put in place.
    public func installSudoersRule() -> SudoersSetupResult {
        let user = NSUserName()
        // The name goes into a root shell command: accept plain account names only.
        guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return .failed("Unsupported user name: \(user)")
        }
        let rule = "\(user) ALL=(root) NOPASSWD: \(Self.pmset) -a disablesleep 1, \(Self.pmset) -a disablesleep 0"
        let shell = [
            "TMP=$(/usr/bin/mktemp)",
            "echo '\(rule)' > $TMP",
            "/usr/sbin/visudo -cf $TMP",
            "/usr/bin/install -m 0440 -o root -g wheel $TMP \(Self.sudoersFile)",
        ].joined(separator: " && ") + "; rc=$?; /bin/rm -f $TMP; exit $rc"

        let prompt = "\(Config.appName) needs your password once to be allowed to turn sleep off and back on."
        let source = "do shell script \"\(Self.escape(shell))\" with prompt \"\(Self.escape(prompt))\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return .installed }
        if (error[NSAppleScript.errorNumber] as? Int) == -128 {
            return .cancelled
        }
        return .failed(error[NSAppleScript.errorMessage] as? String ?? "Unknown error")
    }

    public func battery() -> Battery {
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

    /// Reads `AppleClamshellState` from `IOPMrootDomain`. Returns false if unavailable (desktop Macs).
    public func isLidClosed() -> Bool {
        let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard rootDomain != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(rootDomain) }
        guard let value = IORegistryEntryCreateCFProperty(
            rootDomain,
            "AppleClamshellState" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return false
        }
        return (value as? Bool) ?? false
    }

    /// True when at least one online display is not built in.
    public func hasExternalDisplay() -> Bool {
        let maxDisplays: UInt32 = 16
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(maxDisplays))
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(maxDisplays, &displays, &count) == .success else {
            return false
        }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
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
