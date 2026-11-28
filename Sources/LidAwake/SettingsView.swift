import LidAwakeCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var controller: AwakeController
    @State private var openAtLogin = LoginItem.isEnabled

    var body: some View {
        Form {
            Section {
                ScheduleEditor(rule: $controller.schedule)
            } header: {
                Text("Schedule")
            } footer: {
                Text("Used when the mode is Schedule: the Mac stays awake inside this window and sleeps as usual outside it. The window only starts while the Mac is awake; if it is asleep at that time, the window starts when it wakes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Safety") {
                Picker("Turn off below battery", selection: $controller.batteryFloor) {
                    ForEach(Config.batteryFloorChoices, id: \.self) { Text("\($0)%").tag($0) }
                }
                Toggle("Turn off when the Mac is hot", isOn: $controller.stopOnThermal)
            }

            Section("General") {
                Toggle("Open at Login", isOn: Binding(
                    get: { openAtLogin },
                    set: {
                        LoginItem.setEnabled($0)
                        openAtLogin = LoginItem.isEnabled
                    }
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
        .frame(width: 460)
        .frame(minHeight: 400)
    }
}

private struct ScheduleEditor: View {
    @Binding var rule: ScheduleRule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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

            Text(rule.summary).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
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
                .frame(width: 40, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }
}
