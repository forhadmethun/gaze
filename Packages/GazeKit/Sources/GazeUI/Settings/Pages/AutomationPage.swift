import AppKit
import GazeCore
import SwiftUI

struct AutomationPage: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            HooksSection(model: model)
            HotKeysSection(model: model)
            CLISection(model: model)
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
            Button("Test", action: test).controlSize(.large).accessibilityLabel("Test hook: \(summary)")
            Button("Delete", role: .destructive, action: delete).controlSize(.large).accessibilityLabel("Delete hook: \(summary)")
        }
    }
}

private struct CLISection: View {
    let model: SettingsModel
    @State private var result: CLIInstallResult?
    @State private var busy = false

    var body: some View {
        Section("Command line") {
            Button("Install command-line tool\u{2026}") {
                busy = true
                Task {
                    if let r = await model.actions.installCLI() {
                        result = r
                        AccessibilityNotification.Announcement(r.text).post()
                    }
                    busy = false
                }
            }
            .controlSize(.large).disabled(busy)
            if busy { ProgressView().controlSize(.small).accessibilityLabel("Installing") }
            if let result {
                Text(result.text).font(.caption).foregroundStyle(result.failed ? Color.red : Color.primary).textSelection(.enabled)
                    .accessibilityLabel(result.text)
            }
            Text("Lets scripts and terminals control Gaze: break, pause, resume, emergency, presenting, settings, status. The default folder is ~/.local/bin; it must be on your shell PATH.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct HotKeysSection: View {
    @Bindable var model: SettingsModel

    private static let titles: [HotKeyAction: String] = [
        .startBreak: "Start break", .snooze: "Snooze", .pauseResume: "Pause or resume", .toggle: "Start or stop Gaze",
    ]

    var body: some View {
        Section("Hot keys") {
            ForEach(HotKeyAction.allCases, id: \.self) { action in
                HotKeyRecorder(title: Self.titles[action] ?? action.rawValue,
                               conflict: { c in hotKeyConflict(c, for: action, in: model.settings.automation.hotKeys).map { Self.titles[$0] ?? $0.rawValue } },
                               chord: Binding {
                    model.settings.automation.hotKeys[action]
                } set: { model.settings.automation.hotKeys[action] = $0 })
            }
            Text("Works from any app. Needs ⌘ or ⌃ in the chord. The emergency exit (⌃⌥⌘⎋ held 3 seconds) is always separate.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Owns the local key monitor so it is removed when recording ends, or the view goes away.
@MainActor private final class RecorderState: ObservableObject {
    @Published var recording = false
    @Published var message: String?
    private var monitor: Any?

    func start(conflict: @escaping (KeyChord) -> String?, _ commit: @escaping (KeyChord) -> Void) {
        stop()
        message = nil
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let f = event.modifierFlags
            let chord = KeyChord(keyCode: UInt32(event.keyCode), modifiers: KeyChord.carbonModifiers(
                command: f.contains(.command), shift: f.contains(.shift), option: f.contains(.option), control: f.contains(.control)))
            if chord.modifiers == 0 && chord.keyCode == 53 { stop(); return nil } // bare Esc cancels
            if let why = hotKeyRejection(chord) { message = Self.text(why) }
            else if let other = conflict(chord) { message = "Already used by \(other)" }
            else { commit(chord) }
            stop()
            return nil // swallowed: the keystroke must not reach the window
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    static func text(_ r: HotKeyRejection) -> String {
        switch r {
        case .optionOnly: "Add \u{2318} or \u{2303}: macOS ignores \u{2325}-only shortcuts"
        case .emergencyChord: "Reserved for the emergency exit"
        case .systemChord(let name): "Used by macOS (\(name))"
        case .noModifier: "Add a modifier key"
        }
    }
}

private struct HotKeyRecorder: View {
    let title: String
    let conflict: (KeyChord) -> String?
    @Binding var chord: KeyChord?
    @StateObject private var state = RecorderState()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Button(state.recording ? "Press keys\u{2026}" : (chord.map(Self.label) ?? "Record")) {
                    state.recording ? state.stop() : state.start(conflict: conflict) { chord = $0 }
                }
                .controlSize(.large)
                .accessibilityLabel("\(title) hot key: \(chord.map(Self.label) ?? "none")\(state.recording ? ", recording, press keys" : "")")
                if chord != nil { Button("Clear") { chord = nil }.controlSize(.large).accessibilityLabel("Clear \(title) hot key") }
            }
            if let m = state.message { Text(m).font(.caption).foregroundStyle(.red) }
        }
        .onDisappear { state.stop() }
    }

    // shortcut: ANSI layout only, other layouts show "Key N" or the wrong glyph; upgrade with UCKeyTranslate.
    private static let keys: [UInt32: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K", 37: "L", 46: "M",
        45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 53: "Esc", 123: "\u{2190}", 124: "\u{2192}", 125: "\u{2193}", 126: "\u{2191}",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        27: "-", 24: "=", 33: "[", 30: "]", 41: ";", 39: "'", 43: ",", 47: ".", 44: "/", 42: "\\", 50: "`",
    ]

    static func label(_ c: KeyChord) -> String {
        (c.modifiers & 0x1000 != 0 ? "\u{2303}" : "") + (c.modifiers & 0x800 != 0 ? "\u{2325}" : "")
            + (c.modifiers & 0x200 != 0 ? "\u{21E7}" : "") + (c.modifiers & 0x100 != 0 ? "\u{2318}" : "")
            + (keys[c.keyCode] ?? "Key \(c.keyCode)")
    }
}
