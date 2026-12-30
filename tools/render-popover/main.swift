// Renders the real PopoverView with sample data to PNGs for the README and the website.
// Built and run by tools/render-popover.sh (compiled together with GloamCore and PopoverView.swift).
import AppKit
import SwiftUI

final class SamplePower: PowerControlling {
    var flag = false
    var reading = Battery(percent: 72, onBattery: true)
    func isSleepDisabled() -> Bool { flag }
    func setSleepDisabled(_ disabled: Bool) -> Bool { flag = disabled; return true }
    func battery() -> Battery { reading }
    func isLidClosed() -> Bool { false }
    func hasExternalDisplay() -> Bool { false }
    func isRuleInstalled() -> Bool { true }
    func installSudoersRule() -> SudoersSetupResult { .installed }
}

struct Silent: Notifying, AppPresenting {
    func notify(title: String, body: String) {}
    func activate() {}
    func showSetupFailure(message: String) {}
}

/// The popover panel on a soft backdrop, like the macOS menu bar panel.
struct Frame: View {
    let controller: AwakeController
    let dark: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.13, green: 0.14, blue: 0.22), Color(red: 0.19, green: 0.14, blue: 0.22)]
                    : [Color(red: 0.64, green: 0.75, blue: 0.91), Color(red: 0.80, green: 0.72, blue: 0.88)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            PopoverView(controller: controller, openSettings: {}, quit: {})
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor))
                        .shadow(color: .black.opacity(dark ? 0.5 : 0.18), radius: 14, y: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(dark ? 0.25 : 0.15), lineWidth: 1))
        }
        .frame(width: 372, height: 328)
    }
}

@MainActor
func controller(mode: AwakeController.Mode) -> AwakeController {
    let defaults = UserDefaults(suiteName: "gloam.render.\(UUID().uuidString)")!
    let settings = SettingsStore(defaults: defaults)
    settings.duration = 7200
    settings.batteryFloor = 20
    var parts = DateComponents()
    (parts.year, parts.month, parts.day, parts.hour, parts.minute) = (2026, 6, 10, 12, 30)  // a Wednesday
    let now = Calendar.current.date(from: parts)!
    let power = SamplePower()
    let c = AwakeController(power: power, notifier: Silent(), presenter: Silent(), settings: settings,
                            now: { now }, thermalState: { .nominal })
    c.start()
    if mode != .off { c.setMode(mode) }
    if mode == .schedule {
        // Show the "starts" line rather than an active window.
        c.setMode(.off)
        parts.hour = 19
        let evening = Calendar.current.date(from: parts)!
        let s = AwakeController(power: power, notifier: Silent(), presenter: Silent(), settings: settings,
                                now: { evening }, thermalState: { .nominal })
        s.start()
        s.setMode(.schedule)
        return s
    }
    return c
}

/// Draws the view at `scale` pixels per point: a 2x window, with the content scaled up by
/// scale/2 so text and controls are drawn sharp at that size, not upscaled afterwards.
@MainActor
func render(mode: AwakeController.Mode, dark: Bool, scale: CGFloat, to url: URL) throws {
    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
    let view = NSHostingView(rootView: Frame(controller: controller(mode: mode), dark: dark))
    view.appearance = appearance
    view.frame = CGRect(x: 0, y: 0, width: 372, height: 328)
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = appearance
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    let size = CGSize(width: 372 * scale, height: 328 * scale)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
    rep.size = view.bounds.size
    view.cacheDisplay(in: view.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let scale = CGFloat(Double(CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "4") ?? 4)
_ = NSApplication.shared
MainActor.assumeIsolated {
    for mode in [AwakeController.Mode.off, .on, .schedule] {
        for dark in [false, true] {
            let url = out.appendingPathComponent("popover-\(mode.rawValue)-\(dark ? "dark" : "light").png")
            do { try render(mode: mode, dark: dark, scale: scale, to: url); print("wrote \(url.path)") }
            catch { print("failed \(url.path): \(error)"); exit(1) }
        }
    }
}
