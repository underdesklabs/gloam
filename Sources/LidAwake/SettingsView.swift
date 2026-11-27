import SwiftUI

struct SettingsView: View {
    @ObservedObject var controller: AwakeController

    var body: some View {
        Form {
            Section {
                if controller.rules.isEmpty {
                    Text("No schedule yet. Add a window to keep the Mac awake automatically.")
                        .foregroundStyle(.secondary)
                }
                ForEach($controller.rules) { $rule in
                    RuleEditor(rule: $rule) {
                        let id = rule.id
                        controller.rules.removeAll { $0.id == id }
                    }
                }
                Button {
                    controller.rules.append(ScheduleRule())
                } label: {
                    Label("Add Window", systemImage: "plus")
                }
            } header: {
                Text("Schedule")
            } footer: {
                Text("The Mac stays awake while any window is running; overlapping windows run until the latest end. Switching off inside a window skips the rest of it (Resume Schedule undoes that). The schedule switch in the menu pauses every window. A window only starts while the Mac is awake: if it is asleep at that time, the window starts when it wakes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Safety") {
                Picker("Turn off below battery", selection: $controller.batteryFloor) {
                    ForEach([10, 20, 30, 40], id: \.self) { Text("\($0)%").tag($0) }
                }
                Toggle("Turn off when the Mac is hot", isOn: $controller.stopOnThermal)
            }

            Section("General") {
                Toggle("Open at Login", isOn: Binding(
                    get: { controller.openAtLogin },
                    set: { controller.setOpenAtLogin($0) }
                ))
                HStack {
                    Text("Permission")
                    Spacer()
                    if controller.sudoReady {
                        Text("Ready").foregroundStyle(.secondary)
                    } else {
                        Button("Set Up…") { controller.setUp() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: 460)
    }
}

private struct RuleEditor: View {
    @Binding var rule: ScheduleRule
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Toggle("", isOn: $rule.enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                Text(rule.summary).font(.headline)
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete this window")
            }

            HStack(spacing: 4) {
                ForEach(ScheduleRule.weekdayOrder, id: \.self) { day in
                    DayToggle(name: ScheduleRule.shortName(day), selected: rule.weekdays.contains(day)) {
                        if rule.weekdays.contains(day) {
                            rule.weekdays.remove(day)
                        } else {
                            rule.weekdays.insert(day)
                        }
                    }
                }
            }

            HStack(spacing: 16) {
                DatePicker("From", selection: minutes(\.startMinute), displayedComponents: .hourAndMinute)
                DatePicker("To", selection: minutes(\.endMinute), displayedComponents: .hourAndMinute)
                if rule.endMinute <= rule.startMinute {
                    Text("next day").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .opacity(rule.enabled ? 1 : 0.55)
    }

    /// Bridges minutes after midnight to the Date a DatePicker edits.
    private func minutes(_ keyPath: WritableKeyPath<ScheduleRule, Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.startOfDay(for: Date())
                    .addingTimeInterval(TimeInterval(rule[keyPath: keyPath] * 60))
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                rule[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

private struct DayToggle: View {
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(.caption.weight(selected ? .semibold : .regular))
                .frame(width: 38, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }
}
