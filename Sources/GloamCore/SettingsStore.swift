import Foundation

/// The user's choices, kept in UserDefaults. Tests pass their own suite.
public final class SettingsStore {
    private enum Keys {
        static let duration = "duration"
        static let floor = "batteryFloor"
        static let thermal = "stopOnThermal"
        static let requireCharger = "requireCharger"
        static let requireExternalDisplay = "requireExternalDisplay"
        static let schedule = "schedule"
        static let mode = "mode"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The duration picked for On; nil runs until switched off.
    public var duration: TimeInterval? {
        get {
            // 0 is how "until switched off" is stored; no value yet means the default.
            guard let saved = defaults.object(forKey: Keys.duration) as? Double else {
                return Config.defaultDuration
            }
            return saved > 0 ? saved : nil
        }
        set { defaults.set(newValue ?? 0, forKey: Keys.duration) }
    }

    public var batteryFloor: Int {
        get { defaults.object(forKey: Keys.floor) as? Int ?? Config.defaultBatteryFloor }
        set { defaults.set(newValue, forKey: Keys.floor) }
    }

    public var stopOnThermal: Bool {
        get { defaults.object(forKey: Keys.thermal) as? Bool ?? Config.defaultStopOnThermal }
        set { defaults.set(newValue, forKey: Keys.thermal) }
    }

    public var requireCharger: Bool {
        get { defaults.object(forKey: Keys.requireCharger) as? Bool ?? Config.defaultRequireCharger }
        set { defaults.set(newValue, forKey: Keys.requireCharger) }
    }

    public var requireExternalDisplay: Bool {
        get { defaults.object(forKey: Keys.requireExternalDisplay) as? Bool ?? Config.defaultRequireExternalDisplay }
        set { defaults.set(newValue, forKey: Keys.requireExternalDisplay) }
    }

    public var schedule: ScheduleRule {
        get {
            guard
                let data = defaults.data(forKey: Keys.schedule),
                let saved = try? JSONDecoder().decode(ScheduleRule.self, from: data)
            else { return ScheduleRule() }
            return saved
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.schedule)
            }
        }
    }

    public var mode: AwakeController.Mode {
        get { defaults.string(forKey: Keys.mode).flatMap(AwakeController.Mode.init(rawValue:)) ?? .off }
        set { defaults.set(newValue.rawValue, forKey: Keys.mode) }
    }
}
