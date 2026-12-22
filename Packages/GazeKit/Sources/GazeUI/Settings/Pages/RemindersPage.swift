import GazeCore
import SwiftUI

struct RemindersPage: View {
    @Bindable var model: SettingsModel
    private static let maxCustom = 5

    var body: some View {
        Form {
            Section("Built in") {
                ReminderRows(reminder: $model.settings.reminders.posture, model: model, editsText: false)
            }
            Section {
                ReminderRows(reminder: $model.settings.reminders.blink, model: model, editsText: false)
            }
            Section("Custom") {
                ForEach($model.settings.reminders.custom) { $r in
                    ReminderRows(reminder: $r, model: model, editsText: true) {
                        model.settings.reminders.custom.removeAll { $0.id == r.id }
                    }
                    if r.id != model.settings.reminders.custom.last?.id { Divider() }
                }
                Button("Add reminder") {
                    model.settings.reminders.custom.append(Reminder(title: "Stretch", symbol: "figure.walk"))
                }
                .disabled(model.settings.reminders.custom.count >= Self.maxCustom)
            }
            Section {
                Toggle("Reset timers after each break", isOn: $model.settings.reminders.resetAfterBreak)
                Toggle("Ripple when a reminder appears", isOn: $model.settings.reminders.ripple)
                Toggle("Combine reminders due around the same time", isOn: $model.settings.reminders.combine)
                    .help("A reminder due within the next minute shows together with the one due now.")
                Text("Reminders pause while you're away, in a break or in a call, and show together afterwards.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// One reminder's controls. `editsText` is for custom ones: title and symbol are free text.
private struct ReminderRows: View {
    @Binding var reminder: Reminder
    let model: SettingsModel
    let editsText: Bool
    var onDelete: (() -> Void)?

    var body: some View {
        Toggle(isOn: $reminder.enabled) {
            if editsText { TextField("Title", text: $reminder.title) } else { Text(reminder.title) }
        }
        if editsText {
            HStack {
                TextField("Symbol name", text: $reminder.symbol)
                Image(systemName: ReminderView.symbolName(reminder.symbol)).frame(width: 28, height: 28).accessibilityHidden(true)
            }
        }
        Stepper(value: minutes($reminder.interval), in: 1...240) { Text("Every \(Int(reminder.interval / 60)) min") }
        Picker("Size", selection: $reminder.size) {
            Text("Small").tag(ReminderSize.small)
            Text("Medium").tag(ReminderSize.medium)
            Text("Large").tag(ReminderSize.large)
        }
        .pickerStyle(.segmented)
        SoundRow(title: "Sound", choice: $reminder.sound, model: model)
        Toggle("Stay until I tick it", isOn: $reminder.stayUntilTicked)
        HStack {
            Button("Preview") { model.actions.previewReminder(reminder) }
            if let onDelete { Button("Delete", role: .destructive, action: onDelete) }
        }
    }
}
