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

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep awake").font(.headline)
                    Text(statusLine).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { controller.isOn },
                    set: { $0 ? controller.switchOn() : controller.switchOff() }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }

            HStack(spacing: 6) {
                Image(systemName: "timer").foregroundStyle(.secondary)
                ForEach(AwakeController.durations, id: \.label) { choice in
                    DurationChip(
                        label: choice.label,
                        selected: controller.selectedDuration == choice.seconds
                    ) {
                        controller.choose(duration: choice.seconds)
                    }
                }
            }

            if let note = controller.note {
                Text(note).font(.caption).foregroundStyle(.orange)
            }

            Divider()

            InfoRow(icon: "calendar", title: "Schedule", value: scheduleLine)
            InfoRow(icon: batteryIcon, title: "Battery", value: batteryLine)
            InfoRow(icon: "thermometer.medium", title: "Temperature", value: thermalLine)

            Divider()

            HStack {
                Button("Settings…", action: openSettings)
                Spacer()
                Button("Quit", action: quit)
                    .help("Quitting restores normal sleep")
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 290)
    }

    private var statusLine: String {
        guard controller.isOn else { return "Normal sleep" }
        let until = controller.endsAt.map { "until \(AwakeController.time($0))" } ?? "until turned off"
        let by = controller.source == .schedule ? " · schedule" : ""
        return "Lid can be closed · \(until)\(by)"
    }

    private var scheduleLine: String {
        let active = controller.rules.filter(\.isUsable)
        guard !active.isEmpty else { return "Off" }
        if let next = controller.nextScheduledStart {
            let formatter = DateFormatter()
            formatter.setLocalizedDateFormatFromTemplate("EEE HH:mm")
            let count = active.count == 1 ? active[0].summary : "\(active.count) windows"
            return "\(count) · next \(formatter.string(from: next))"
        }
        return active.count == 1 ? active[0].summary : "\(active.count) windows"
    }

    private var batteryLine: String {
        guard let pct = controller.battery.percent else { return "—" }
        let power = controller.battery.onBattery ? "" : " · on AC"
        return "\(pct)%\(power) · off below \(controller.batteryFloor)%"
    }

    private var batteryIcon: String {
        controller.battery.onBattery ? "battery.75percent" : "powerplug"
    }

    private var thermalLine: String {
        let state: String
        switch controller.thermal {
        case .nominal: state = "Normal"
        case .fair: state = "Warm"
        case .serious: state = "Hot"
        case .critical: state = "Very hot"
        @unknown default: state = "Unknown"
        }
        return controller.stopOnThermal ? state : "\(state) · no auto-off"
    }
}

private struct DurationChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.callout.weight(selected ? .semibold : .regular))
                .frame(minWidth: 30)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selected ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct InfoRow: View {
    let icon: String
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .font(.callout)
    }
}
