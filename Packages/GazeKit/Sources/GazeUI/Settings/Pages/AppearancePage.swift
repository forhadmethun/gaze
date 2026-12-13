import AppKit
import GazeCore
import SwiftUI

/// Task 17 adds messages, quotes and ideas.
struct AppearancePage: View {
    @Bindable var model: SettingsModel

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
        }
        .formStyle(.grouped)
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
