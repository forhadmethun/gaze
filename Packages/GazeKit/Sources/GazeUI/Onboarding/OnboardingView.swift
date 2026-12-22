import GazeCore
import SwiftUI

/// First-run welcome: 4 cards in a 560×460 glass window. A preset pick applies at once; Start only closes.
public struct OnboardingView: View {
    public nonisolated static let pageCount = 4
    /// Page after a Back (-1) or Next (+1) press, never outside the cards.
    static func page(_ p: Int, moving d: Int) -> Int { min(max(p + d, 0), pageCount - 1) }

    @State private var page: Int
    @State private var selected: PresetID
    let hasNotch: Bool
    let choose: (PresetID) -> Void, tryBreak: () -> Void, start: () -> Void

    public init(page: Int = 0, preset: PresetID, hasNotch: Bool, choose: @escaping (PresetID) -> Void,
                tryBreak: @escaping () -> Void, start: @escaping () -> Void) {
        _page = State(initialValue: page)
        _selected = State(initialValue: preset)
        self.hasNotch = hasNotch; self.choose = choose; self.tryBreak = tryBreak; self.start = start
    }

    public var body: some View {
        VStack(spacing: Tokens.space[3]) {
            Group {
                switch page {
                case 0: presetCard
                case 1: menuBarCard
                case 2: smartPauseCard
                default: doneCard
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            HStack {
                Button("Back") { go(-1) }
                    .opacity(page == 0 ? 0 : 1).disabled(page == 0)
                    .accessibilityLabel("Back")
                    .background { // one shortcut per button: arrows live on hidden buttons
                        Group {
                            Button("") { go(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                            Button("") { go(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                        }
                        .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
                    }
                Spacer()
                HStack(spacing: Tokens.space[1]) {
                    ForEach(0..<Self.pageCount, id: \.self) { i in
                        Circle().fill(i == page ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 8, height: 8)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Page \(page + 1) of \(Self.pageCount)")
                Spacer()
                if page < Self.pageCount - 1 {
                    Button("Next") { go(1) }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityLabel("Next")
                } else {
                    Button("Start", action: start).keyboardShortcut(.defaultAction)
                        .accessibilityLabel("Start using Gaze")
                }
            }
        }
        .padding(Tokens.space[4])
        .frame(width: 560, height: 460)
        .glassSurface()
    }

    private func go(_ d: Int) { withAnimation(Tokens.spring) { page = Self.page(page, moving: d) } }

    private func title(_ t: String) -> some View { Text(t).font(.title.weight(.semibold)).accessibilityAddTraits(.isHeader) }

    private var presetCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            title("Welcome to Gaze")
            Text("Pick how often to rest. You can change this any time in Settings.").foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Tokens.space[2])], spacing: Tokens.space[2]) {
                ForEach(PresetCard.all.filter { $0.0 != .custom }, id: \.0) { id, name in
                    PresetCard(id: id, name: name, selected: selected == id) { selected = id; choose(id) }
                }
            }
        }
    }

    private var menuBarCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            title("Gaze lives in your menu bar.")
            Text("The countdown shows when your next break is. Click it for a quick look, pause or settings.").foregroundStyle(.secondary)
            HStack(spacing: Tokens.space[2]) {
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                HStack(spacing: Tokens.space[0]) {
                    Image(systemName: "eye")
                    Text("19:42").font(Tokens.number(size: 13))
                }
                .padding(.horizontal, Tokens.space[1]).padding(.vertical, 2)
                .background(Color.accentColor.opacity(0.25), in: Capsule())
                Text("Mon 9:41").font(Tokens.number(size: 13, weight: .regular))
            }
            .padding(.horizontal, Tokens.space[2]).frame(height: 28)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Menu bar with the Gaze countdown, 19 minutes 42 seconds")
            if hasNotch {
                Label("If you can't see it, the notch may be hiding it; ⌘-drag other items to make room.", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var smartPauseCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            title("Breaks wait for you.")
            Text("Gaze holds a break while you're in a call, watching a video, presenting, away from the keyboard or in fullscreen. It picks up again when you're back.")
                .foregroundStyle(.secondary)
            Label("No permissions needed for this. Gaze stays offline unless you turn on online quotes in Settings.", systemImage: "lock.shield")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var doneCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            title("You're all set.")
            Text("Want to see what a break looks like first?").foregroundStyle(.secondary)
            Button("Try a 5-second break", action: tryBreak).controlSize(.large)
                .accessibilityLabel("Try a 5-second break")
        }
    }
}
