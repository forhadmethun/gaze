import AppKit
import GazeCore
import SwiftUI

struct GeneralPage: View {
    @Bindable var model: SettingsModel
    @State private var loginRow: LoginItemRow = .toggle(on: false)
    @State private var loginError: String?
    private static let dayLetters = ["S", "M", "T", "W", "T", "F", "S"]
    private static let dayNames = Calendar.current.weekdaySymbols

    var body: some View {
        Form {
            Section { launchAtLogin }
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
            Section("Sounds") {
                soundRow("Heads-up", $model.settings.sounds.headsUp)
                soundRow("Break starts", $model.settings.sounds.breakStart)
                soundRow("Break ends", $model.settings.sounds.breakEnd)
                Slider(value: $model.settings.sounds.volume, in: 0...1) { Text("Volume") }
                Text("Sounds stay off while you're presenting or in a call.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Displays") {
                Toggle("Show breaks on all displays", isOn: $model.settings.showOnAllDisplays)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var launchAtLogin: some View {
        let disabled: String? = if case .unavailable(let note, _) = loginRow { note } else { nil }
        Toggle(isOn: Binding(get: { loginRow.isOn }, set: { setLogin($0) })) {
            Text("Launch at login")
            if let disabled { Text(disabled) }
        }
        .disabled(disabled != nil || loginRow == .needsApproval)
        .onAppear { refreshLogin(clearingError: true) }
        // Approval in System Settings, then back to Gaze: show the new state.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLogin(clearingError: true)
        }
        if loginRow == .needsApproval {
            HStack {
                Text("Approve Gaze in Login Items")
                Spacer()
                Button("Open Login Items") { model.actions.openLoginItemsSettings() }
            }
        }
        if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
    }

    /// The system decides: on failure the toggle stays as it was and the error shows in the row.
    private func setLogin(_ on: Bool) {
        do {
            try model.actions.setLaunchAtLogin(on)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        refreshLogin()
    }

    /// A refresh on appear or activation drops an old error; after a failed toggle the error stays.
    private func refreshLogin(clearingError: Bool = false) {
        if clearingError { loginError = nil }
        loginRow = model.actions.loginItemRow()
        switch loginRow {
        case .toggle(let on): model.settings.launchAtLogin = on
        case .needsApproval, .unavailable: break
        }
    }

    private static let customTag = "\u{0}file"

    private func soundRow(_ title: String, _ choice: Binding<SoundChoice>) -> some View {
        let tag = Binding<String>(get: {
            switch choice.wrappedValue { case .none: ""; case .system(let n): n; case .file: Self.customTag }
        }, set: {
            if $0 == Self.customTag { return } // "Custom file" is shown, never stored as a system name
            choice.wrappedValue = $0.isEmpty ? .none : .system($0)
        })
        var names = model.actions.systemSounds()
        if case .system(let n) = choice.wrappedValue, !names.contains(n) { names.append(n) } // a hand-edited name stays selectable
        return HStack {
            Picker(title, selection: tag) {
                Text("None").tag("")
                ForEach(names, id: \.self) { Text($0).tag($0) }
                if case .file(let u) = choice.wrappedValue { Text(u.lastPathComponent).tag(Self.customTag) }
            }
            Button("Choose file…") { if let u = model.actions.chooseSoundFile() { choice.wrappedValue = .file(u) } }
            Button { model.actions.previewSound(choice.wrappedValue, model.settings.sounds.volume) } label: { Image(systemName: "play.fill") }
                .accessibilityLabel("Preview \(title) sound")
                .disabled(choice.wrappedValue == .none)
        }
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
