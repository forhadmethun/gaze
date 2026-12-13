import GazeCore
import SwiftUI

/// One preset choice, shared by the Breaks page and onboarding. "Custom" is shown but does nothing when tapped.
struct PresetCard: View {
    static let all: [(PresetID, String)] = [
        (.balanced, "Balanced"), (.deepFocus, "Deep Focus"), (.eyeCare, "Eye Care"),
        (.wellness, "Wellness"), (.classicStretch, "Classic Stretch"), (.custom, "Custom"),
    ]
    let id: PresetID, name: String, selected: Bool, choose: () -> Void

    var body: some View {
        let p = GazeSettings.preset(id)
        let detail = id == .custom ? "Your own values"
            : "\(durationText(p.workInterval)) · \(durationText(p.shortBreak))" + (p.longBreak.map { " · \(durationText($0)) ×\(p.longEvery)" } ?? "")
        Button { if id != .custom { choose() } } label: {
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
