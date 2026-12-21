import GazeCore
import SwiftUI

struct BreaksPage: View {
    @Bindable var model: SettingsModel

    static func explanation(_ d: SkipDifficulty) -> String {
        switch d {
        case .casual: "Skip any time."
        case .balanced: "Skip turns on after 5 seconds."
        case .hardcore: "No Skip, Snooze or End early on scheduled breaks. The emergency exit always works."
        }
    }

    var body: some View {
        Form {
            Section("Preset") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Tokens.space[2])], spacing: Tokens.space[2]) {
                    ForEach(PresetCard.all, id: \.0) { id, name in
                        PresetCard(id: id, name: name, selected: model.currentPreset == id) { model.choose(id) }
                    }
                }
            }
            Section("Schedule") {
                Stepper("Work: \(model.settings.workInterval / 60, specifier: "%.0f") min",
                        value: minutes($model.settings.workInterval), in: 1...180)
                Stepper("Short break: \(durationText(model.settings.shortBreak))",
                        value: $model.settings.shortBreak, in: 5...600, step: 5)
                Toggle("Long breaks", isOn: Binding(get: { model.settings.longBreak != nil },
                                                    set: { model.settings.longBreak = $0 ? 300 : nil }))
                if model.settings.longBreak != nil {
                    Stepper("Long break: \(durationText(model.settings.longBreak ?? 300))",
                            value: minutes(Binding(get: { model.settings.longBreak ?? 300 }, set: { model.settings.longBreak = $0 })), in: 1...60)
                    Stepper("Every \(model.settings.longEvery) short breaks", value: $model.settings.longEvery, in: 1...12)
                }
            }
            Section("Difficulty") {
                Picker("Difficulty", selection: $model.settings.difficulty) {
                    Text("Casual").tag(SkipDifficulty.casual)
                    Text("Balanced").tag(SkipDifficulty.balanced)
                    Text("Hardcore").tag(SkipDifficulty.hardcore)
                }
                .pickerStyle(.segmented)
                Text(Self.explanation(model.settings.difficulty)).font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Picker("Lock the Mac when a break starts", selection: $model.settings.lockOnBreak) {
                    Text("Off").tag(LockOnBreak.off)
                    Text("Long breaks only").tag(LockOnBreak.longOnly)
                    Text("All breaks").tag(LockOnBreak.all)
                }
            } footer: {
                Text("Uses a private macOS function; may need your password after the break.")
            }
            Section("Warnings") {
                Stepper("Heads-up: \(durationText(model.settings.warnLead)) before", value: $model.settings.warnLead, in: 15...300, step: 15)
                Picker("Countdown", selection: $model.settings.countdownLead) {
                    Text("5 s").tag(TimeInterval(5))
                    Text("10 s").tag(TimeInterval(10))
                }
                .pickerStyle(.segmented)
            }
            Section("Snooze") {
                ForEach(model.settings.snoozeOptions.indices, id: \.self) { i in
                    HStack {
                        Stepper("Option \(i + 1): \(durationText(snoozeOption(i).wrappedValue))",
                                value: minutes(snoozeOption(i)), in: 1...120)
                        Button { model.settings.snoozeOptions.remove(at: i) } label: { Image(systemName: "minus.circle").frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()) }
                            .buttonStyle(.borderless).disabled(model.settings.snoozeOptions.count <= 1)
                            .accessibilityLabel("Remove snooze option \(i + 1)")
                    }
                }
                if model.settings.snoozeOptions.count < 5 {
                    Button("Add snooze option") { model.settings.snoozeOptions.append((model.settings.snoozeOptions.last ?? 300) + 300) }
                }
                Stepper("At most \(model.settings.maxSnoozes) snoozes per break", value: $model.settings.maxSnoozes, in: 0...10)
                Toggle("Snooze only during the heads-up", isOn: $model.settings.snoozeOnlyDuringWarning)
            }
            Section {
                Toggle("Limit skipping breaks before they start", isOn: Binding(
                    get: { model.settings.skipAheadLimit != nil },
                    set: { model.settings.skipAheadLimit = $0 ? 3 : nil }))
                if let limit = model.settings.skipAheadLimit {
                    Stepper("At most \(limit) \(limit == 1 ? "skip" : "skips") a day", value: Binding(
                        get: { model.settings.skipAheadLimit ?? limit }, set: { model.settings.skipAheadLimit = $0 }), in: 0...20)
                }
            } header: { Text("Skip ahead") } footer: {
                Text("Counts skips from the menu, shortcuts and the heads-up. Skipping a break that is already on screen doesn't count.")
            }
        }
        .formStyle(.grouped)
    }

    /// Bounds-checked: after a removal SwiftUI can still read a row's old index once.
    private func snoozeOption(_ i: Int) -> Binding<TimeInterval> {
        Binding { i < model.settings.snoozeOptions.count ? model.settings.snoozeOptions[i] : 60 }
            set: { if i < model.settings.snoozeOptions.count { model.settings.snoozeOptions[i] = $0 } }
    }
}
