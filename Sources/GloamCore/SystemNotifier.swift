import Foundation
import UserNotifications

/// Posts notifications through Notification Center. Permission is asked the first time a
/// notification is needed, not at launch; if it is denied, notifications are dropped.
public final class SystemNotifier: NSObject, Notifying, UNUserNotificationCenterDelegate {
    /// `UNUserNotificationCenter.current()` raises an exception in a process that is not an
    /// app bundle (the bare binary from `swift run`), so there is no center there.
    private lazy var center: UNUserNotificationCenter? = {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else {
            return nil
        }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        return center
    }()

    public func notify(title: String, body: String) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        // Prompts only the first time; afterwards it returns the stored answer.
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            center.add(request)
        }
    }

    /// Shows the banner even while the app counts as frontmost (popover or settings open).
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
