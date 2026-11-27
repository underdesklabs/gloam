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
            .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .leading)

            if let note = controller.note {
                Text(note).font(.caption).foregroundStyle(.orange)
            }

            Divider()

            HStack(spacing: 14) {
                Label(batteryLine, systemImage: controller.battery.onBattery ? "battery.75percent" : "powerplug")
                Label(thermalLine, systemImage: "thermometer.medium")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack {
                Button("Settings…", action: openSettings)
                Spacer()
                Button("Quit", action: quit)
                    .help("Quitting restores normal sleep")
            }
            .buttonStyle(.borderless)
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
        switch (controller.mode, controller.isOn) {
        case (_, true):
            let until = controller.endsAt.map { "until \(AwakeController.time($0))" } ?? "until you switch it off"
            return controller.mode == .schedule ? "By schedule, \(until)" : until.prefix(1).uppercased() + until.dropFirst()
        case (.schedule, false):
            if let next = controller.nextWindowStart {
                return "Schedule starts \(AwakeController.dayTime(next))"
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
            ForEach(AwakeController.durations, id: \.label) { choice in
                Chip(label: choice.label, selected: controller.selectedDuration == choice.seconds) {
                    controller.choose(duration: choice.seconds)
                }
            }
        }
    }

    private var scheduleRow: some View {
        HStack {
            Image(systemName: "calendar").foregroundStyle(.secondary)
            Text(controller.schedule.summary).font(.callout)
            Spacer()
            Button("Edit…", action: openSettings).buttonStyle(.link).font(.caption)
        }
    }

    // MARK: - Footer

    private var batteryLine: String {
        guard let pct = controller.battery.percent else { return "—" }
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

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(selected ? .semibold : .regular))
                .frame(minWidth: 28)
                .padding(.vertical, 3)
                .padding(.horizontal, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }
}
