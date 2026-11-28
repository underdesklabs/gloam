/// The few UI actions the controller triggers itself, kept out of the core so it has no
/// AppKit dependency.
public protocol AppPresenting {
    /// Brings the app forward so the password dialog is not hidden behind other windows.
    func activate()
    func showSetupFailure(message: String)
}
