import AppKit
import Combine
import GloamCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = AwakeController(
        power: PowerControl(),
        notifier: SystemNotifier(),
        presenter: AppKitPresenter(),
        settings: SettingsStore()
    )
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Fixed width: the sun and moon symbols differ in width, and a resizing item
        // would move the popover anchored to it.
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.imageScaling = .scaleProportionallyDown
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)

        let hosting = NSHostingController(rootView: PopoverView(
            controller: controller,
            openSettings: { [weak self] in self?.openSettings() },
            quit: { NSApp.terminate(nil) }
        ))
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        popover.behavior = .transient

        controller.$isOn
            .receive(on: RunLoop.main)
            .sink { [weak self] on in self?.updateIcon(on: on) }
            .store(in: &cancellables)

        controller.start()
        observeSystemEvents()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }

    private func observeSystemEvents() {
        NotificationCenter.default
            .publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.controller.tick() }
            .store(in: &cancellables)
        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.controller.tick() }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in self?.controller.tick() }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.willPowerOffNotification)
            .sink { [weak self] _ in self?.controller.systemWillPowerOff() }
            .store(in: &cancellables)

        timer = Timer.scheduledTimer(withTimeInterval: Config.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.controller.tick() }
        }
    }

    private func updateIcon(on: Bool) {
        // Sun = kept awake, moon = normal sleep.
        let name = on ? "sun.max.fill" : "moon.zzz"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: on ? "Awake" : "Normal sleep")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            controller.tick()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func openSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller)))
            window.title = "\(Config.appName) Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            // Open on the Space in use instead of jumping to another desktop.
            window.collectionBehavior = [.moveToActiveSpace]
            // Centered the first time, then wherever the user last left it.
            window.center()
            window.setFrameAutosaveName("GloamSettings")
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
