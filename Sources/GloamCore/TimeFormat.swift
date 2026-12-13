import Foundation

public enum TimeFormat {
    /// "14:05" or "2:05 PM", following the user's locale.
    public static func time(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }

    /// "9 Dec, 19:32", following the user's locale. For notes that stay on screen for days.
    public static func dateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("d MMM HH:mm")
        return formatter.string(from: date)
    }

    /// "Mon 08:00", following the user's locale.
    public static func dayTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE HH:mm")
        return formatter.string(from: date)
    }
}
