import Foundation
import IOKit.ps

/// Thin wrapper around `pmset disablesleep` and the battery state.
///
/// `pmset -a disablesleep 1` sets the kernel SleepDisabled flag: the Mac does not sleep,
/// lid open or closed, until the flag is cleared (or the Mac reboots). It needs root, so
/// the app calls it through `sudo -n` and relies on a sudoers rule that allows exactly
/// these two commands. The app installs the rule itself on first use
/// (`installSudoersRule`); `scripts/install-sudoers.sh` does the same from Terminal.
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

    /// True when sudo would run `pmset -a disablesleep 1` without asking for a password.
    static func isRuleInstalled() -> Bool {
        run(sudo, ["-n", "-l", pmset, "-a", "disablesleep", "1"]).status == 0
    }

    enum SetupResult {
        case installed
        case cancelled
        case failed(String)
    }

    /// Installs /etc/sudoers.d/lid-awake through the standard macOS password dialog.
    /// The rule allows only `pmset -a disablesleep 1` and `... 0` for the current user,
    /// and is checked with `visudo -cf` before it is put in place.
    static func installSudoersRule() -> SetupResult {
        let user = NSUserName()
        // The name goes into a root shell command: accept plain account names only.
        guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return .failed("Unsupported user name: \(user)")
        }
        let rule = "\(user) ALL=(root) NOPASSWD: \(pmset) -a disablesleep 1, \(pmset) -a disablesleep 0"
        let shell = [
            "TMP=$(/usr/bin/mktemp)",
            "echo '\(rule)' > $TMP",
            "/usr/sbin/visudo -cf $TMP",
            "/usr/bin/install -m 0440 -o root -g wheel $TMP /etc/sudoers.d/lid-awake",
        ].joined(separator: " && ") + "; rc=$?; /bin/rm -f $TMP; exit $rc"

        let prompt = "LidAwake needs your password once to be allowed to turn sleep off and back on."
        let source = "do shell script \"\(escape(shell))\" with prompt \"\(escape(prompt))\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return .installed }
        if (error[NSAppleScript.errorNumber] as? Int) == -128 {
            return .cancelled
        }
        return .failed(error[NSAppleScript.errorMessage] as? String ?? "Unknown error")
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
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
