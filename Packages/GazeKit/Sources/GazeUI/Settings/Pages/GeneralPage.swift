import GazeCore
import SwiftUI

struct GeneralPage: View {
    @Bindable var model: SettingsModel
    private static let dayLetters = ["S", "M", "T", "W", "T", "F", "S"]
    private static let dayNames = Calendar.current.weekdaySymbols

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { model.settings.launchAtLogin }, set: {
                    model.settings.launchAtLogin = $0
                    model.actions.setLaunchAtLogin($0)
                }))
            }
            Section("Menu bar") {
                Picker("Style", selection: $model.settings.menuBarStyle) {
                    Text("Icon").tag(MenuBarStyle.icon)
                    Text("Text").tag(MenuBarStyle.text)
                    Text("Icon + text").tag(MenuBarStyle.iconAndText)
                    Text("Ring").tag(MenuBarStyle.progressRing)
                }
                .pickerStyle(.segmented)
                Picker("Show", selection: $model.settings.menuBarMode) {
                    Text("Time until the next break").tag(MenuBarMode.untilBreak)
                    Text("Minutes since the last break").tag(MenuBarMode.sinceLastBreak)
                }
                Toggle(isOn: $model.settings.hideMenuBarIcon) {
                    Text("Hide menu bar icon")
                    Text("Open Gaze again from Finder or Spotlight to get back to Settings.")
                }
            }
            Section("Office hours") {
                Toggle("Only remind me during office hours", isOn: $model.settings.officeHours.enabled)
                HStack(spacing: Tokens.space[1]) {
                    ForEach(1...7, id: \.self) { day in
                        let on = model.settings.officeHours.days.contains(day)
                        Toggle(Self.dayLetters[day - 1], isOn: Binding(get: { on }, set: { _ in
                            if on { model.settings.officeHours.days.remove(day) } else { model.settings.officeHours.days.insert(day) }
                        }))
                        .toggleStyle(.button)
                        .disabled(!SettingsModel.canToggle(day: day, in: model.settings.officeHours))
                        .accessibilityLabel(Self.dayNames[day - 1])
                    }
                }
                .disabled(!model.settings.officeHours.enabled)
                DatePicker("Start", selection: time($model.settings.officeHours.start), displayedComponents: .hourAndMinute)
                    .disabled(!model.settings.officeHours.enabled)
                DatePicker("End", selection: time($model.settings.officeHours.end), displayedComponents: .hourAndMinute)
                    .disabled(!model.settings.officeHours.enabled)
            }
            Section("Pause") {
                Picker("\u{201C}Until tomorrow\u{201D} resumes at", selection: $model.settings.tomorrowFallbackHour) {
                    ForEach(0..<24, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
                }
            }
            Section("Displays") {
                Toggle("Show breaks on all displays", isOn: $model.settings.showOnAllDisplays)
            }
        }
        .formStyle(.grouped)
    }

    /// Hour and minute components edited as a `Date` today.
    private func time(_ c: Binding<DateComponents>) -> Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: c.wrappedValue.hour ?? 0, minute: c.wrappedValue.minute ?? 0, second: 0, of: .now) ?? .now
        } set: {
            c.wrappedValue = Calendar.current.dateComponents([.hour, .minute], from: $0)
        }
    }
}
