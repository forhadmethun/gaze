import AppKit
import GazeCore
import SwiftUI

/// The wellness reminders on screen: one glass card per reminder, sticky ones folded into small orbs above.
public struct ReminderView: View {
    let reminders: [Reminder]
    let folded: [Reminder]
    let ripple: Bool
    let onTick: (UUID) -> Void
    let onExpand: (UUID) -> Void
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(reminders: [Reminder], folded: [Reminder], ripple: Bool = true, onTick: @escaping (UUID) -> Void, onExpand: @escaping (UUID) -> Void = { _ in }) {
        self.reminders = reminders; self.folded = folded; self.ripple = ripple; self.onTick = onTick; self.onExpand = onExpand
    }

    /// Orb diameter, also the symbol frame inside a card.
    static func iconSize(_ size: ReminderSize) -> CGFloat {
        switch size { case .small: 44; case .medium: 56; case .large: 72 }
    }

    /// A typo in the symbol name shows a placeholder instead of nothing.
    public static func symbolName(_ name: String) -> String {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "questionmark.square.dashed" : name
    }

    public var body: some View {
        let stack = VStack(spacing: Tokens.space[1]) {
            if !folded.isEmpty {
                HStack(spacing: Tokens.space[0]) { ForEach(folded) { foldedOrb($0) } }
            }
            HStack(alignment: .top, spacing: Tokens.space[1]) { ForEach(reminders) { card($0) } }
        }
        .fixedSize()
        if #available(macOS 26, *) {
            // One container so a card folding into an orb (and back) morphs.
            GlassEffectContainer(spacing: 12) { stack }
                .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15), value: reminders.map(\.id) + folded.map(\.id))
        } else {
            stack
        }
    }

    private func morph(_ r: Reminder) -> (id: UUID, namespace: Namespace.ID) { (r.id, glass) }

    private func card(_ r: Reminder) -> some View {
        let icon = Self.iconSize(r.size)
        let titled = r.size != .small && !r.title.isEmpty // small, or no title: the orb alone
        return HStack(spacing: Tokens.space[2]) {
            RippleOrb(diameter: icon, enabled: ripple) {
                Image(systemName: Self.symbolName(r.symbol))
                    .font(.system(size: icon * 0.45, weight: .medium))
                    .frame(width: icon, height: icon)
            }
            .accessibilityHidden(true)
            if titled {
                Text(r.title).font(.system(size: r.size == .large ? 20 : 15, weight: .semibold, design: .rounded))
            }
            if r.stayUntilTicked {
                Button { onTick(r.id) } label: {
                    Image(systemName: "checkmark").frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(r.title.isEmpty ? "Done" : "Done, \(r.title)")
            }
        }
        .padding(.trailing, titled ? Tokens.space[3] : (r.stayUntilTicked ? Tokens.space[1] : 0))
        .glassSurface(radius: icon / 2, morph: morph(r))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(r.title.isEmpty ? "Reminder" : r.title)
    }

    private func foldedOrb(_ r: Reminder) -> some View {
        Button { onExpand(r.id) } label: {
            Image(systemName: Self.symbolName(r.symbol)).font(.system(size: 13, weight: .medium)).frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .glassSurface(radius: 14, morph: morph(r))
        .accessibilityLabel("Show \(r.title)")
    }
}

/// Plays the ripple once when it appears: a card showing up, or an orb expanding into one.
private struct RippleOrb<Content: View>: View {
    let diameter: CGFloat
    let enabled: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trigger = 0

    var body: some View {
        content
            .modifier(RippleEffect(trigger: enabled ? trigger : 0, diameter: diameter, reduceMotion: reduceMotion))
            .onAppear { trigger += 1 }
    }
}
