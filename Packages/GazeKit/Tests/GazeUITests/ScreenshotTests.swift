import AppKit
import GazeCore
@testable import GazeUI
import SwiftUI
import Testing

/// Renders README screenshots offscreen with ImageRenderer (no screen capture, no app launch).
/// Skipped unless GAZE_SCREENSHOTS names an output directory: `make screenshots`.
@MainActor struct ScreenshotTests {
    nonisolated static let outDir = ProcessInfo.processInfo.environment["GAZE_SCREENSHOTS"]

    private func save(_ view: some View, _ name: String, size: CGSize) throws {
        let dir = try #require(Self.outDir)
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let r = ImageRenderer(content: view.frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark).preferredColorScheme(.dark))
        r.scale = 2
        let cg = try #require(r.cgImage)
        let png = try #require(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]))
        try png.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }

    /// A soft "desktop" so floating glass views read like the product in use.
    private func desktop<V: View>(_ size: CGSize, alignment: Alignment = .center, @ViewBuilder _ content: () -> V) -> some View {
        ZStack(alignment: alignment) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.20, blue: 0.42), Color(red: 0.45, green: 0.25, blue: 0.50),
                                    Color(red: 0.85, green: 0.50, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing)
            content().padding(32)
        }
        .frame(width: size.width, height: size.height)
    }

    private func breakModel(_ bg: BackgroundChoice) -> BreakViewModel {
        let info = BreakInfo(kind: .short, total: 20, remaining: 12, skip: .after(5), endEarlyAt: nil, snoozable: true)
        let m = BreakViewModel(info: info, headline: "Rest your eyes", idea: Idea(text: "Look at something far away.", symbol: "eye"),
                               snoozeOptions: [60, 300])
        m.appearance.background = bg
        return m
    }

    @Test(.enabled(if: outDir != nil)) func breakScreens() throws {
        let size = CGSize(width: 1000, height: 625)
        try save(BreakView(model: breakModel(.animated(AnimatedPreset.allCases[0]))), "break-animated", size: size)
        try save(BreakView(model: breakModel(.texture(.leather(.tan)))), "break-texture", size: size)
    }

    @Test(.enabled(if: outDir != nil)) func toasts() throws {
        let size = CGSize(width: 520, height: 230)
        let m = ToastModel()
        m.mode = .full; m.secondsLeft = 40; m.snoozeOptions = [60, 300, 900]; m.line = "Almost time. Your eyes will thank you."
        try save(desktop(size) { ToastView(model: m) }, "toast", size: size)
        let n = ToastModel()
        n.mode = .note("Break finished while you were away")
        try save(desktop(CGSize(width: 520, height: 120)) { ToastView(model: n) }, "toast-away", size: CGSize(width: 520, height: 120))
    }

    @Test(.enabled(if: outDir != nil)) func quickLook() throws {
        var s = Scheduler(settings: GazeSettings(), calendar: .current, now: TickInput(mono: 0, wall: .now))
        for i in 1...420 { _ = s.tick(TickInput(mono: TimeInterval(i), wall: .now)) }
        let actions = QuickLookActions(send: { _ in }, openSettings: {}, quit: {})
        let model = QuickLookModel(scheduler: s, interval: 1200, snoozeOptions: [60, 300, 900],
                                   chips: QuickLookChips(screenTime: 15120, breaks: 9, score: 84), actions: actions)
        let size = CGSize(width: 440, height: 400)
        // ImageRenderer draws the borderless Settings/Quit buttons as placeholders, so clip the footer off.
        let panel = QuickLookView(model: model).frame(width: 340, height: 288, alignment: .top).clipped()
            .background(Color(white: 0.13).opacity(0.9), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        try save(desktop(size) { panel }, "quick-look", size: size)
    }

    @Test(.enabled(if: outDir != nil)) func stats() throws {
        func day(_ key: String, work: TimeInterval, taken: Int, skipped: Int) -> (key: String, stats: DayStats) {
            var d = DayStats(); d.activeWork = work; d.screenTime = work * 1.25; d.breakTime = work * 0.08; d.taken = taken; d.skipped = skipped; d.natural = 1
            d.sessions = [Session(duration: 1500, target: 1200), Session(duration: 2400, target: 1200), Session(duration: 1100, target: 1200)]
            d.apps = ["com.apple.dt.Xcode": work * 0.5, "com.apple.Safari": work * 0.25, "com.apple.Terminal": work * 0.15]
            return (key, d)
        }
        let week = [("2026-12-14", 21000.0, 7, 2), ("2026-12-15", 25000, 9, 1), ("2026-12-16", 18000, 6, 3), ("2026-12-17", 23000, 8, 1),
                    ("2026-12-18", 15000, 6, 1)].map { day($0.0, work: $0.1, taken: $0.2, skipped: $0.3) }
        let names = ["com.apple.dt.Xcode": "Xcode", "com.apple.Safari": "Safari", "com.apple.Terminal": "Terminal"]
        let size = CGSize(width: 640, height: 700)
        let view = StatsView(days: week, todayScore: 84, ongoing: Session(duration: 300, target: 1200), appNames: names, range: .week, showsRangePicker: false)
        try save(view.frame(width: size.width, height: size.height, alignment: .top).background(Color(white: 0.12)), "stats", size: size)
    }

    @Test(.enabled(if: outDir != nil)) func reminders() throws {
        let posture = Reminder(title: "Sit up straight", symbol: "figure.stand", size: .medium)
        let water = Reminder(title: "Hydrate", symbol: "drop.fill", size: .medium, stayUntilTicked: true)
        let blink = Reminder(title: "Blink", symbol: "eye", size: .small)
        let stretch = Reminder(title: "Stretch", symbol: "figure.flexibility", size: .large, stayUntilTicked: true)
        let size = CGSize(width: 560, height: 220)
        try save(desktop(size) {
            ReminderView(reminders: [posture, water, blink], folded: [stretch], ripple: false, onTick: { _ in })
        }, "reminders", size: size)
    }

    /// Form-based Settings pages draw blank under ImageRenderer (AppKit-backed), so this shows the Breaks preset grid and the
    /// Appearance background gallery, built from the same PresetCard and BackgroundView the pages use.
    @Test(.enabled(if: outDir != nil)) func settingsGallery() throws {
        let cols = [GridItem(.adaptive(minimum: 150), spacing: 12)]
        let choices: [(String, BackgroundChoice)] = [("Plum", .gradient(.plum)), ("Aurora (animated)", .animated(AnimatedPreset.allCases[0])),
                                                     ("Linen", .texture(.linen)), ("Cutting mat", .texture(.cuttingMat)),
                                                     ("Leather", .texture(.leather(.tan))), ("Brushed metal", .texture(.brushedMetal))]
        let view = VStack(alignment: .leading, spacing: 14) {
            Text("Preset").font(.headline)
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(PresetCard.all, id: \.0) { id, name in PresetCard(id: id, name: name, selected: id == .balanced) {} }
            }
            Text("Background").font(.headline).padding(.top, 8)
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(choices, id: \.0) { name, c in
                    VStack(spacing: 4) {
                        BackgroundView(c, screen: nil, thumbnail: true).frame(height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Text(name).font(.caption)
                    }
                }
            }
        }
        .padding(24).background(Color(white: 0.17))
        try save(view, "settings", size: CGSize(width: 640, height: 470))
    }
}
