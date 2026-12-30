import GloamCore
import SwiftUI

/// The panel shown when the menu bar icon is clicked.
struct PopoverView: View {
    @ObservedObject var controller: AwakeController
    let openSettings: () -> Void
    let quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !controller.sudoReady {
                Button {
                    controller.setUp()
                } label: {
                    Label("Set up — asks for your password once", systemImage: "exclamationmark.triangle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.orange)
            }

            header

            Picker("", selection: Binding(
                get: { controller.mode },
                set: { controller.setMode($0) }
            )) {
                Text("Off").tag(AwakeController.Mode.off)
                Text("On").tag(AwakeController.Mode.on)
                Text("Schedule").tag(AwakeController.Mode.schedule)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)

            // Same height in every mode, so the popover never resizes when switching.
            Group {
                switch controller.mode {
                case .off:
                    Text("Pick On for a while, or Schedule for set hours.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .on:
                    durationRow
                case .schedule:
                    scheduleRow
                }
            }
            .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading)

            if let note = controller.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(controller.isPaused ? Color.secondary : Color.orange)
            }

            if controller.pauseReason == .away, !controller.isOn {
                Button("Resume anyway") {
                    controller.resumeAnyway()
                }
                .controlSize(.small)
            }

            Divider()

            HStack(spacing: 14) {
                Label(batteryLine, systemImage: controller.battery.onBattery ? "battery.75percent" : "powerplug")
                Label(thermalLine, systemImage: "thermometer.medium")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Divider()

            VStack(spacing: 0) {
                Button(action: openSettings) {
                    MenuRowLabel(title: "Settings…", shortcut: "⌘,")
                }
                .keyboardShortcut(",", modifiers: .command)
                Button(action: quit) {
                    MenuRowLabel(title: "Quit \(Config.appName)", shortcut: "⌘Q")
                }
                .keyboardShortcut("q", modifiers: .command)
                .help("Quitting restores normal sleep")
            }
            .buttonStyle(HoverRowStyle())
            // The hover background reaches past the content edge, like a system menu row.
            .padding(.horizontal, -8)
        }
        .padding(14)
        .frame(width: 300)
    }

    // MARK: - Header: what the Mac is doing now, and until when

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: controller.isOn ? "sun.max.fill" : "moon.zzz")
                .font(.title2)
                .foregroundStyle(controller.isOn ? .orange : .secondary)
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.isOn ? "Awake — lid can be closed" : "Normal sleep")
                    .font(.headline)
                    .lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private var detail: String {
        if let reason = controller.pauseReason, !controller.isOn {
            switch reason {
            case .lowBattery:
                return "Paused: low battery — back on charger"
            case .hot:
                return "Paused: too hot — back when cool"
            case .away:
                return "Paused: away — back when \(controller.awayHint)"
            }
        }
        switch (controller.mode, controller.isOn) {
        case (_, true):
            let until = controller.endsAt.map { "until \(TimeFormat.time($0))" } ?? "until you switch it off"
            return controller.mode == .schedule ? "By schedule, \(until)" : until.prefix(1).uppercased() + until.dropFirst()
        case (.schedule, false):
            if let next = controller.nextWindowStart {
                return "Schedule starts \(TimeFormat.dayTime(next))"
            }
            return "Schedule has no days selected"
        default:
            return "Mac sleeps as usual"
        }
    }

    // MARK: - Mode details

    private var durationRow: some View {
        HStack(spacing: 6) {
            Text("For").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            ForEach(Config.durations, id: \.label) { choice in
                Chip(label: choice.label, selected: controller.selectedDuration == choice.seconds) {
                    controller.choose(duration: choice.seconds)
                }
            }
        }
    }

    private var scheduleRow: some View {
        Button(action: openSettings) {
            HStack {
                Image(systemName: "calendar").foregroundStyle(.secondary)
                Text(controller.schedule.summary).font(.callout)
                Spacer()
                Text("Edit").font(.caption).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(HoverRowStyle())
        .padding(.horizontal, -8)
        .help("Change the schedule")
    }

    // MARK: - Footer

    private var batteryLine: String {
        guard let pct = controller.battery.percent else { return "—" }
        guard controller.batteryFloor != Config.batteryFloorNever else { return "\(pct)%" }
        return "\(pct)% · off ≤ \(controller.batteryFloor)%"
    }

    private var thermalLine: String {
        switch controller.thermal {
        case .nominal: return "Normal"
        case .fair: return "Warm"
        case .serious: return "Hot"
        case .critical: return "Very hot"
        @unknown default: return "Unknown"
        }
    }
}

private struct Chip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(selected ? .semibold : .regular))
                .frame(minWidth: 28)
                .padding(.vertical, 3)
                .padding(.horizontal, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5).fill(fill)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        if selected { return Color.accentColor.opacity(hovering ? 0.35 : 0.25) }
        return Color.secondary.opacity(hovering ? 0.22 : 0.12)
    }
}

/// A full-width row that gets a rounded background on hover and when pressed,
/// like the rows of Control Center and system menu bar panels.
private struct HoverRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.08 : 0))
                )
                .onHover { hovering = $0 }
        }
    }
}

private struct MenuRowLabel: View {
    let title: String
    let shortcut: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(shortcut).foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}
