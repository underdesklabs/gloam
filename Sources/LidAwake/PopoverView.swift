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
            if !controller.isOn {
                durationPicker
            }
            if case .skipped = controller.status {
                Button("Resume Schedule") { controller.resumeSchedule() }
            }
            if let note = controller.note {
                Text(note).font(.caption).foregroundStyle(.orange)
            }

            Divider()
            scheduleSection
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

    // MARK: - Header: state, who is in control, the switch

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: controller.isOn ? "sun.max.fill" : "moon.zzz")
                .font(.title2)
                .foregroundStyle(controller.isOn ? .orange : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(controller.isOn ? "Awake — lid can be closed" : "Normal sleep")
                    .font(.headline)
                HStack(spacing: 6) {
                    if let badge {
                        Text(badge.text)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(badge.color.opacity(0.2)))
                            .foregroundStyle(badge.color)
                    }
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { controller.isOn },
                set: { $0 ? controller.switchOn() : controller.switchOff() }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .help(controller.currentWindow != nil && controller.isOn
                  ? "Turning off skips the rest of this schedule window"
                  : "Keep the Mac awake now")
        }
    }

    private var badge: (text: String, color: Color)? {
        switch controller.status {
        case .awake(.schedule, _): return ("SCHEDULE", .blue)
        case .awake(.manual, _): return ("MANUAL", .orange)
        case .skipped: return ("SKIPPED", .gray)
        case .asleep: return nil
        }
    }

    private var detail: String {
        switch controller.status {
        case .awake(_, let until):
            return until.map { "until \(AwakeController.time($0))" } ?? "until you turn it off"
        case .skipped(let until):
            return "schedule resumes after \(AwakeController.time(until))"
        case .asleep(let next):
            if !controller.scheduleEnabled { return "Schedule paused" }
            if let next { return "Next schedule: \(AwakeController.dayTime(next))" }
            return "No schedule"
        }
    }

    private var durationPicker: some View {
        HStack(spacing: 6) {
            Text("Duration").font(.caption).foregroundStyle(.secondary)
                .help("How long the switch keeps the Mac awake")
            Spacer(minLength: 0)
            ForEach(AwakeController.durations, id: \.label) { choice in
                Chip(label: choice.label, selected: controller.selectedDuration == choice.seconds) {
                    controller.selectedDuration = choice.seconds
                }
            }
        }
    }

    // MARK: - Schedule

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Schedule", systemImage: "calendar").font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: Binding(
                    get: { controller.scheduleEnabled },
                    set: { controller.setScheduleEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            let usable = controller.rules.filter(\.isUsable)
            if usable.isEmpty {
                Button("Add a window…", action: openSettings).buttonStyle(.link).font(.caption)
            } else {
                ForEach(usable) { rule in
                    HStack {
                        Text(rule.summary)
                        Spacer()
                        if controller.isRunning(rule) {
                            Text("now").font(.caption2.weight(.semibold)).foregroundStyle(.blue)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(controller.scheduleEnabled ? .primary : .secondary)
                }
            }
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
                .frame(minWidth: 24)
                .padding(.vertical, 2)
                .padding(.horizontal, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }
}
