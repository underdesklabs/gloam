/// Tells the user about something the app did on its own, when the popover may be closed.
public protocol Notifying {
    func notify(title: String, body: String)
}
