import GazeCore
import SwiftUI

public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general, breaks, smartPause, appearance, reminders, plannedBreaks, automation, stats, about
    public var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .breaks: "Breaks"
        case .smartPause: "Smart Pause"
        case .appearance: "Appearance"
        case .reminders: "Reminders"
        case .plannedBreaks: "Planned Breaks"
        case .automation: "Automation"
        case .stats: "Stats"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .breaks: "cup.and.saucer"
        case .smartPause: "pause.circle"
        case .appearance: "paintpalette"
        case .reminders: "bell"
        case .plannedBreaks: "calendar"
        case .automation: "bolt"
        case .stats: "chart.bar"
        case .about: "info.circle"
        }
    }

    /// v2 pages: listed, not selectable (owner call, spec §9).
    var comingInV2: Bool { [.automation].contains(self) }
}

/// The Settings window content: sidebar, the page, and the live preview on the right (spec §9).
public struct SettingsRootView: View {
    @Bindable var model: SettingsModel
    @State private var page: SettingsPage?

    public init(model: SettingsModel, page: SettingsPage = .general) {
        self.model = model
        _page = State(initialValue: page)
    }

    public var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(SettingsPage.allCases) { p in
                    if p.comingInV2 {
                        Label { Text(p.title) + Text("  Coming in v2").font(.caption).foregroundStyle(.tertiary) } icon: { Image(systemName: p.symbol) }
                            .foregroundStyle(.secondary)
                            .selectionDisabled()
                            .accessibilityLabel("\(p.title), coming in version 2")
                    } else {
                        Label(p.title, systemImage: p.symbol).tag(p)
                    }
                }
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            VStack(spacing: 0) {
                if model.safeMode { safeModeBanner }
                HStack(spacing: 0) {
                    content.frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    LivePreview(settings: model.settings, onPreviewBreak: model.actions.previewBreak)
                        .frame(width: 280)
                }
            }
        }
    }

    private var safeModeBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).accessibilityHidden(true)
            Text("Gaze recovered from a crash and paused breaks.")
            Spacer()
            Button("Resume", action: model.actions.resume)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.yellow.opacity(0.15))
    }

    @ViewBuilder private var content: some View {
        switch page ?? .general {
        case .general: GeneralPage(model: model)
        case .breaks: BreaksPage(model: model)
        case .smartPause: SmartPausePage(model: model)
        case .appearance: AppearancePage(model: model)
        case .about: AboutPage(model: model)
        case .reminders: RemindersPage(model: model)
        case .plannedBreaks: PlannedBreaksPage(model: model)
        case .stats: StatsPage(model: model)
        case .automation: EmptyView() // not selectable
        }
    }
}

// MARK: - Shared controls

/// Seconds edited in whole minutes.
func minutes(_ value: Binding<TimeInterval>) -> Binding<Int> {
    Binding { Int((value.wrappedValue / 60).rounded()) } set: { value.wrappedValue = TimeInterval($0) * 60 }
}

func durationText(_ seconds: TimeInterval) -> String {
    let s = Int(seconds)
    if s < 60 { return "\(s) s" }
    return s % 60 == 0 ? "\(s / 60) min" : "\(s / 60) min \(s % 60) s"
}

/// A removable list of strings with optional up/down reordering, an optional "Choose app…" button and a free-text field.
struct StringListEditor: View {
    let title: String
    @Binding var items: [String]
    var placeholder: String = "Bundle id"
    var chooseApps: (() -> [String])?
    var reorderable = false
    @State private var draft = ""

    var body: some View {
        Section(title) {
            ForEach(Array(items.enumerated()), id: \.element) { i, item in
                HStack {
                    Text(item).textSelection(.enabled)
                    Spacer()
                    if reorderable {
                        iconButton("chevron.up", "Move \(item) up") { items.swapAt(i, i - 1) }.disabled(i == 0)
                        iconButton("chevron.down", "Move \(item) down") { items.swapAt(i, i + 1) }.disabled(i == items.count - 1)
                    }
                    iconButton("minus.circle", "Remove \(item)") { items.removeAll { $0 == item } }
                }
            }
            HStack {
                TextField(placeholder, text: $draft).accessibilityLabel("Add to \(title)").onSubmit(add)
                Button("Add", action: add).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                if let chooseApps {
                    Button("Choose app…") { append(chooseApps()) }
                }
            }
        }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()) }
            .buttonStyle(.borderless).accessibilityLabel(label)
    }

    private func add() { append([draft.trimmingCharacters(in: .whitespaces)]); draft = "" }
    private func append(_ new: [String]) { items += new.filter { !$0.isEmpty && !items.contains($0) } }
}

/// A sound picker with system sounds, a custom file and a preview button.
struct SoundRow: View {
    let title: String
    @Binding var choice: SoundChoice
    let model: SettingsModel
    private static let customTag = "\u{0}file"

    var body: some View {
        let tag = Binding<String>(get: {
            switch choice { case .none: ""; case .system(let n): n; case .file: Self.customTag }
        }, set: {
            if $0 == Self.customTag { return } // "Custom file" is shown, never stored as a system name
            choice = $0.isEmpty ? .none : .system($0)
        })
        var names = model.actions.systemSounds()
        if case .system(let n) = choice, !names.contains(n) { names.append(n) } // a hand-edited name stays selectable
        return HStack {
            Picker(title, selection: tag) {
                Text("None").tag("")
                ForEach(names, id: \.self) { Text($0).tag($0) }
                if case .file(let u) = choice { Text(u.lastPathComponent).tag(Self.customTag) }
            }
            Button("Choose file…") { if let u = model.actions.chooseSoundFile() { choice = .file(u) } }
            Button { model.actions.previewSound(choice, model.settings.sounds.volume) } label: { Image(systemName: "play.fill") }
                .accessibilityLabel("Preview \(title) sound")
                .disabled(choice == .none)
        }
    }
}
