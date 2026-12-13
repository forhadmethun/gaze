import GazeCore
import SwiftUI

struct BreaksPage: View {
    @Bindable var model: SettingsModel

    private static let presets: [(PresetID, String)] = [
        (.balanced, "Balanced"), (.deepFocus, "Deep Focus"), (.eyeCare, "Eye Care"),
        (.wellness, "Wellness"), (.classicStretch, "Classic Stretch"), (.custom, "Custom"),
    ]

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
                    ForEach(Self.presets, id: \.0) { id, name in card(id, name) }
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
        }
        .formStyle(.grouped)
    }

    /// Bounds-checked: after a removal SwiftUI can still read a row's old index once.
    private func snoozeOption(_ i: Int) -> Binding<TimeInterval> {
        Binding { i < model.settings.snoozeOptions.count ? model.settings.snoozeOptions[i] : 60 }
            set: { if i < model.settings.snoozeOptions.count { model.settings.snoozeOptions[i] = $0 } }
    }

    private func card(_ id: PresetID, _ name: String) -> some View {
        let selected = model.currentPreset == id
        let p = GazeSettings.preset(id)
        let detail = id == .custom ? "Your own values"
            : "\(durationText(p.workInterval)) · \(durationText(p.shortBreak))" + (p.longBreak.map { " · \(durationText($0)) ×\(p.longEvery)" } ?? "")
        return Button { if id != .custom { model.choose(id) } } label: {
            VStack(alignment: .leading, spacing: Tokens.space[0]) {
                Text(name).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(Tokens.space[2])
            .contentShape(Rectangle())
            .background(selected ? Color.accentColor.opacity(0.18) : Color.clear,
                        in: RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 1.5 : 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) preset, \(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
