import AppKit
import GazeCore
import SwiftUI

/// Backgrounds, dim and blur, then the break messages, quotes, ideas and heads-up lines.
struct AppearancePage: View {
    @Bindable var model: SettingsModel
    @State private var screenRecording = false
    @State private var askedScreenRecording = false

    private var choices: [(name: String, choice: BackgroundChoice)] {
        GradientPreset.allCases.map { ($0.rawValue.capitalized, .gradient($0)) }
            + AnimatedPreset.allCases.map { ("\($0.rawValue.capitalized) (animated)", .animated($0)) }
            + [("Desktop wallpaper", .wallpaper)]
    }

    var body: some View {
        Form {
            Section("Background") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Tokens.space[2])], spacing: Tokens.space[2]) {
                    ForEach(choices, id: \.name) { c in tile(c.name, c.choice) { BackgroundView(c.choice, screen: NSScreen.main, thumbnail: true) } }
                    tile("Image", imageChoice) { fileTile(imageChoice) }
                    tile("Folder", folderChoice) { fileTile(folderChoice) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Tokens.space[2])], spacing: Tokens.space[2]) {
                    ForEach(TextureKind.gallery, id: \.self) { k in
                        let choice = BackgroundChoice.texture(k.isLeather ? .leather(leatherColor) : k)
                        tile(k.title, choice) { BackgroundView(choice, screen: NSScreen.main, thumbnail: true) }
                    }
                    tile("Split the screen", .split(currentTexture)) {
                        BackgroundView(.split(currentTexture), screen: NSScreen.main, thumbnail: true)
                    }
                }
                switch model.settings.appearance.background {
                case .texture(.leather(let c)): leatherPicker(c, split: false)
                case .split(let k):
                    texturePicker
                    if case .leather(let c) = k { leatherPicker(c, split: true) }
                    screenRecordingRow
                default: EmptyView()
                }
                HStack {
                    Button("Choose image…") { if let u = model.actions.chooseImage() { model.settings.appearance.background = .image(u) } }
                    Button("Choose folder…") { if let u = model.actions.chooseFolder() { model.settings.appearance.background = .folder(u) } }
                }
                if let path = chosenPath { Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            }
            Section("Dim and blur") {
                Slider(value: $model.settings.appearance.dim, in: 0...0.8) { Text("Dim") }
                Slider(value: $model.settings.appearance.blur, in: 0...60) { Text("Blur") }
            }
            Section("Messages") {
                orderPicker("Short breaks", $model.settings.content.mode)
                orderPicker("Long breaks", $model.settings.content.longMode)
                Toggle("Include quotes", isOn: $model.settings.content.useQuotes)
                Toggle("Show break ideas", isOn: $model.settings.content.useIdeas)
                Toggle("Show encouragement", isOn: $model.settings.content.showEncouragement)
                Toggle("Fetch new quotes online", isOn: $model.settings.content.fetchQuotesOnline)
                    .disabled(!model.settings.content.showEncouragement)
                Text("Once a day, from ZenQuotes. They can see your IP address.").font(.caption).foregroundStyle(.secondary)
                Link("Inspirational quotes provided by ZenQuotes API", destination: URL(string: "https://zenquotes.io/")!).font(.caption)
                Text("Nothing repeats until every enabled item has been shown.").font(.caption).foregroundStyle(.secondary)
            }
            StringListEditor(title: "My messages", items: $model.settings.content.myMessages,
                             placeholder: "A message for your breaks", reorderable: true)
            Section("Quotes") {
                DisclosureGroup(count(BundledContent.quotes.count, \.disabledQuotes)) {
                    ForEach(BundledContent.quotes.indices, id: \.self) { i in
                        Toggle(BundledContent.quotes[i], isOn: enabled(i, \.disabledQuotes))
                    }
                }
            }
            .disabled(!model.settings.content.useQuotes)
            Section("Break ideas") {
                DisclosureGroup(count(BundledContent.ideas.count, \.disabledIdeas)) {
                    ForEach(BundledContent.ideas.indices, id: \.self) { i in
                        let idea = BundledContent.ideas[i]
                        Toggle(isOn: enabled(i, \.disabledIdeas)) {
                            Label(idea.text, systemImage: idea.symbol)
                            if idea.long { Text("Long breaks").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
            .disabled(!model.settings.content.useIdeas)
            StringListEditor(title: "Heads-up lines", items: $model.settings.content.toastLines,
                             placeholder: "A line for the heads-up toast")
        }
        .formStyle(.grouped)
    }

    private func orderPicker(_ title: String, _ mode: Binding<PickMode>) -> some View {
        Picker(title, selection: mode) {
            Text("Random").tag(PickMode.random)
            Text("In order").tag(PickMode.sequential)
        }
    }

    private func count(_ total: Int, _ key: KeyPath<ContentSettings, Set<Int>>) -> String {
        "\(total - model.settings.content[keyPath: key].filter { (0..<total).contains($0) }.count) of \(total) enabled"
    }

    private func enabled(_ i: Int, _ key: WritableKeyPath<ContentSettings, Set<Int>>) -> Binding<Bool> {
        Binding(get: { !model.settings.content[keyPath: key].contains(i) },
                set: { on in if on { model.settings.content[keyPath: key].remove(i) } else { model.settings.content[keyPath: key].insert(i) } })
    }

    /// The texture behind the current choice, so picking "Split the screen" keeps it; linen if none.
    private var currentTexture: TextureKind {
        switch model.settings.appearance.background {
        case .texture(let k), .split(let k): k
        default: .linen
        }
    }
    private var leatherColor: LeatherColor { if case .leather(let c) = currentTexture { c } else { .tan } }

    private func leatherPicker(_ c: LeatherColor, split: Bool) -> some View {
        Picker("Leather colour", selection: Binding(get: { c }, set: { model.settings.appearance.background = split ? .split(.leather($0)) : .texture(.leather($0)) })) {
            ForEach(LeatherColor.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
        }
    }

    /// Without Screen Recording the split break shows only its texture. Re-checked each second while shown.
    private var screenRecordingRow: some View {
        VStack(alignment: .leading, spacing: Tokens.space[1]) {
            LabeledContent("Screen Recording", value: screenRecording ? "Allowed" : "Not allowed")
            if !screenRecording {
                Text("Without it, the split break shows only the texture.").font(.caption).foregroundStyle(.secondary)
                if askedScreenRecording {
                    Button("Open Privacy Settings", action: model.actions.openScreenRecordingSettings)
                    Text("Quit and reopen Gaze after allowing.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button("Allow Screen Recording…") {
                        screenRecording = model.actions.requestScreenRecording()
                        model.actions.markScreenRecordingAsked(); askedScreenRecording = true // the system asks only once; after that, only Settings can grant it
                    }
                }
            }
        }
        .task {
            askedScreenRecording = model.actions.screenRecordingAsked()
            while !Task.isCancelled {
                screenRecording = model.actions.screenRecordingGranted()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var texturePicker: some View {
        Picker("Texture", selection: Binding(get: { currentTexture }, set: { model.settings.appearance.background = .split($0) })) {
            ForEach(TextureKind.gallery.map { $0.isLeather ? .leather(leatherColor) : $0 }, id: \.self) { Text($0.title).tag($0) }
        }
    }

    private var imageChoice: BackgroundChoice? { if case .image = model.settings.appearance.background { model.settings.appearance.background } else { nil } }
    private var folderChoice: BackgroundChoice? { if case .folder = model.settings.appearance.background { model.settings.appearance.background } else { nil } }
    private var chosenPath: String? {
        switch model.settings.appearance.background {
        case .image(let u), .folder(let u): u.path(percentEncoded: false)
        default: nil
        }
    }

    /// A placeholder until a file or folder is chosen, else the chosen one.
    @ViewBuilder private func fileTile(_ chosen: BackgroundChoice?) -> some View {
        if let chosen { BackgroundView(chosen, screen: nil, thumbnail: true) } else { Rectangle().fill(.quaternary) }
    }

    private func tile<V: View>(_ name: String, _ choice: BackgroundChoice?, @ViewBuilder _ thumb: () -> V) -> some View {
        let selected = choice != nil && choice == model.settings.appearance.background
        return Button {
            if let choice { model.settings.appearance.background = choice }
            else if name == "Image", let u = model.actions.chooseImage() { model.settings.appearance.background = .image(u) }
            else if name == "Folder", let u = model.actions.chooseFolder() { model.settings.appearance.background = .folder(u) }
        } label: {
            thumb().aspectRatio(16.0 / 10.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.3), lineWidth: selected ? 3 : 1))
                .overlay(alignment: .bottomLeading) { Text(name).font(.caption2.weight(.medium)).padding(Tokens.space[1] + 2).foregroundStyle(.white).shadow(radius: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension TextureKind {
    var isLeather: Bool { if case .leather = self { true } else { false } }
}
