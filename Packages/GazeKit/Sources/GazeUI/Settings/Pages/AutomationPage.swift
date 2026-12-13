import GazeCore
import SwiftUI

struct AutomationPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            HooksSection(model: model)
        }
        .formStyle(.grouped)
    }
}

private enum ActionKind: String, CaseIterable { case shell = "Shell", appleScript = "AppleScript", shortcut = "Shortcut" }

private struct HooksSection: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section("Hooks") {
            ForEach($model.settings.automation.hooks) { $hook in
                HookRow(hook: $hook, test: { model.actions.testHook(hook) }) {
                    model.settings.automation.hooks.removeAll { $0.id == hook.id }
                }
                if hook.id != model.settings.automation.hooks.last?.id { Divider() }
            }
            Button("Add hook") { model.settings.automation.hooks.append(Hook()) }
            Text("Shell and AppleScript hooks read GAZE_EVENT, GAZE_BREAK_KIND, GAZE_BREAK_SECONDS and GAZE_OUTCOME from the environment. Shortcuts get the same fields as a JSON file. A hook is stopped after 30 seconds.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct HookRow: View {
    @Binding var hook: Hook
    let test: () -> Void
    let delete: () -> Void

    private var kind: Binding<ActionKind> {
        Binding {
            switch hook.action { case .shell: .shell; case .appleScript: .appleScript; case .shortcut: .shortcut }
        } set: {
            let t = text.wrappedValue
            hook.action = switch $0 { case .shell: .shell(t); case .appleScript: .appleScript(t); case .shortcut: .shortcut(t) }
        }
    }

    private var text: Binding<String> {
        Binding {
            switch hook.action { case .shell(let s), .appleScript(let s), .shortcut(let s): s }
        } set: {
            hook.action = switch hook.action { case .shell: .shell($0); case .appleScript: .appleScript($0); case .shortcut: .shortcut($0) }
        }
    }

    private var summary: String {
        let t = switch hook.trigger { case .breakStart: "Break start"; case .breakEnd: "Break end"; case .breakSkip: "Break skip"; case .breakSnooze: "Break snooze" }
        return "\(t), \(kind.wrappedValue.rawValue)"
    }

    var body: some View {
        Toggle("Enabled", isOn: $hook.enabled)
        Picker("When", selection: $hook.trigger) {
            Text("Break starts").tag(HookTrigger.breakStart)
            Text("Break ends").tag(HookTrigger.breakEnd)
            Text("Break skipped").tag(HookTrigger.breakSkip)
            Text("Break snoozed").tag(HookTrigger.breakSnooze)
        }
        Picker("Run", selection: kind) {
            ForEach(ActionKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        if kind.wrappedValue == .appleScript {
            TextEditor(text: text).font(.body.monospaced()).frame(height: 70).accessibilityLabel("AppleScript source")
        } else {
            TextField(kind.wrappedValue == .shortcut ? "Shortcut name" : "Command", text: text)
                .font(kind.wrappedValue == .shell ? .body.monospaced() : .body)
        }
        HStack {
            Button("Test", action: test).frame(minHeight: 28).accessibilityLabel("Test hook: \(summary)")
            Button("Delete", role: .destructive, action: delete).frame(minHeight: 28).accessibilityLabel("Delete hook: \(summary)")
        }
    }
}
