import AppKit
import LidAwakeCore

struct AppKitPresenter: AppPresenting {
    func activate() {
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSetupFailure(message: String) {
        let alert = NSAlert()
        alert.messageText = "\(Config.appName) could not be set up"
        alert.informativeText = message + "\n\nYou can also run scripts/install-sudoers.sh in Terminal."
        alert.runModal()
    }
}
