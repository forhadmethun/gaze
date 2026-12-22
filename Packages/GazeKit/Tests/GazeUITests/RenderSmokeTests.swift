import GazeCore
@testable import GazeUI
import SwiftUI
import Testing

@MainActor struct RenderSmokeTests {
    private func info(_ skip: SkipPolicy, elapsed: TimeInterval = 0, endEarlyAt: TimeInterval? = nil, snoozable: Bool = false) -> BreakInfo {
        BreakInfo(kind: .short, total: 20, remaining: 20 - elapsed, skip: skip, endEarlyAt: endEarlyAt, snoozable: snoozable)
    }

    @Test(arguments: [SkipPolicy.anytime, .after(5), .none], [ColorScheme.light, .dark])
    func rendersBreakView(skip: SkipPolicy, scheme: ColorScheme) {
        let model = BreakViewModel(info: info(skip), headline: "Rest your eyes", idea: Idea(text: "Look at something far away.", symbol: "eye"),
                                   snoozeOptions: [60, 300])
        let renderer = ImageRenderer(content: BreakView(model: model).frame(width: 1440, height: 900).environment(\.colorScheme, scheme))
        #expect(renderer.nsImage != nil)
    }

    /// `BreakText`, not `BreakView`: the break's text is transparent until it appears.
    @Test func encouragementShowsWhenItFitsAndYieldsWhenItDoesNot() {
        func png(_ line: Encouragement?, _ w: CGFloat, _ h: CGFloat) -> Data? {
            let m = BreakViewModel(info: info(.anytime), headline: "Rest", idea: nil, snoozeOptions: [])
            m.encouragement = line
            return ImageRenderer(content: BreakText(model: m).frame(width: w, height: h)).nsImage?.tiffRepresentation
        }
        let line = Encouragement(text: String(repeating: "word ", count: 17) + "end", by: "Someone", online: true)
        #expect(png(line, 1440, 900) != nil)
        #expect(png(line, 1440, 900) != png(nil, 1440, 900))
        #expect(png(line, 640, 300) == png(nil, 640, 300)) // no room: same as today
    }

    @Test func hardcoreHasNoButtons() {
        #expect(BreakView.visibleButtons(for: info(.none)) == [])
        // .none hides everything, even if a caller set the other fields.
        #expect(BreakView.visibleButtons(for: info(.none, endEarlyAt: 0, snoozable: true)) == [])
    }

    @Test func skipDisabledUntilAfterElapses() {
        #expect(BreakView.visibleButtons(for: info(.after(5), elapsed: 2)) == [.skipDisabled])
        #expect(BreakView.visibleButtons(for: info(.after(5), elapsed: 5)) == [.skip])
    }

    @Test func anytimeEndEarlyAndSnooze() {
        #expect(BreakView.visibleButtons(for: info(.anytime, elapsed: 10, endEarlyAt: 16, snoozable: true)) == [.skip, .snooze])
        #expect(BreakView.visibleButtons(for: info(.anytime, elapsed: 16, endEarlyAt: 16)) == [.skip, .endEarly])
    }

    @Test func welcomeBackOnlyAfterACompletedBreak() {
        for o: BreakOutcome in [.taken, .endedEarly, .endedByCall(taken: true)] { #expect(BreakView.showsWelcomeBack(after: o)) }
        for o: BreakOutcome in [.skipped, .snoozed, .emergency, .endedByCall(taken: false)] { #expect(!BreakView.showsWelcomeBack(after: o)) }
    }

    @Test func announcementPluralizesAndRounds() {
        #expect(BreakView.announcement(total: 20) == "Break started, 20 seconds")
        #expect(BreakView.announcement(total: 1) == "Break started, 1 second")
        #expect(BreakView.announcement(total: 60) == "Break started, 1 minute")
        #expect(BreakView.announcement(total: 90) == "Break started, 2 minutes")
        #expect(BreakView.announcement(total: 300) == "Break started, 5 minutes")
    }

    @Test func keysOnlyWithoutModifiers() {
        #expect(BreakView.KeyAction(keyCode: 53, hasModifiers: false) == .escape)
        #expect(BreakView.KeyAction(keyCode: 76, hasModifiers: false) == .enter)
        #expect(BreakView.KeyAction(keyCode: 36, hasModifiers: true) == nil)
        #expect(BreakView.KeyAction(keyCode: 53, hasModifiers: true) == nil)
        #expect(BreakView.KeyAction(keyCode: 0, hasModifiers: false) == nil)
    }

    @Test func keysMapToAvailableButtons() {
        #expect(BreakView.action(for: .escape, info: info(.after(5), elapsed: 2)) == nil)
        #expect(BreakView.action(for: .escape, info: info(.after(5), elapsed: 6)) == .skip)
        #expect(BreakView.action(for: .escape, info: info(.none)) == nil)
        #expect(BreakView.action(for: .enter, info: info(.anytime, elapsed: 16, endEarlyAt: 16)) == .endEarly)
        #expect(BreakView.action(for: .enter, info: info(.none, elapsed: 16, endEarlyAt: 16)) == nil)
    }

    // MARK: backgrounds (Task 16)

    nonisolated static let allChoices: [BackgroundChoice] =
        GradientPreset.allCases.map { .gradient($0) } + AnimatedPreset.allCases.map { .animated($0) } + [.wallpaper]
        + TextureKind.gallery.map { .texture($0) } + [.split(.linen)]

    @Test(arguments: allChoices)
    func rendersEveryBackground(choice: BackgroundChoice) {
        let r = ImageRenderer(content: BackgroundView(choice, screen: nil, dim: 0.25, blur: 30).frame(width: 640, height: 400))
        #expect(r.nsImage != nil)
    }

    @Test func breakViewRendersWithABackground() {
        let model = BreakViewModel(info: info(.anytime), headline: "Rest", idea: nil, snoozeOptions: [])
        model.appearance.background = .gradient(.plum)
        #expect(ImageRenderer(content: BreakView(model: model).frame(width: 640, height: 400)).nsImage != nil)
    }

    @Test func folderPickChoosesOnlyImageFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "gaze-bg-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(BackgroundChoice.folder(dir).resolvedForBreak() == .gradient(.slate)) // empty
        try Data().write(to: dir.appending(path: "notes.txt"))
        #expect(BackgroundChoice.folder(dir).resolvedForBreak() == .gradient(.slate))
        let img = dir.appending(path: "a.HEIC")
        try Data().write(to: img)
        guard case .image(let picked) = BackgroundChoice.folder(dir).resolvedForBreak() else { Issue.record("no image picked"); return }
        #expect(picked.lastPathComponent == img.lastPathComponent)
        #expect(BackgroundChoice.folder(dir.appending(path: "missing")).resolvedForBreak() == .gradient(.slate))
        #expect(BackgroundChoice.wallpaper.resolvedForBreak() == .wallpaper)
    }

    @Test func meshStaysInUnitSquareAndMoves() {
        for t in stride(from: 0.0, to: 120, by: 7) {
            let pts = BackgroundView.meshPoints(at: t)
            #expect(pts.count == 9 && pts.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        }
        #expect(BackgroundView.meshPoints(at: 0) != BackgroundView.meshPoints(at: 5))
    }

    @Test func unreadableImageLoadsAsNil() {
        #expect(BackgroundView.loadImage(URL(filePath: "/nonexistent.png"), maxPixel: 100) == nil)
    }

    // MARK: onboarding (Task 20)

    @Test(arguments: Array(0..<OnboardingView.pageCount), [ColorScheme.light, .dark])
    func rendersEveryOnboardingCard(page: Int, scheme: ColorScheme) {
        let v = OnboardingView(page: page, preset: .balanced, hasNotch: page == 1, choose: { _ in }, tryBreak: {}, start: {})
        #expect(ImageRenderer(content: v.environment(\.colorScheme, scheme)).nsImage != nil)
    }

    @Test func onboardingPagingClamps() {
        #expect(OnboardingView.page(0, moving: -1) == 0)
        #expect(OnboardingView.page(0, moving: 1) == 1)
        #expect(OnboardingView.page(3, moving: 1) == 3)
    }

    // MARK: Reminders

    private func reminder(_ size: ReminderSize, title: String = "Sit up straight", sticky: Bool = false) -> Reminder {
        Reminder(title: title, symbol: "figure.stand", size: size, stayUntilTicked: sticky)
    }

    private func imageSize(_ view: ReminderView, scheme: ColorScheme = .light) -> CGSize? {
        ImageRenderer(content: view.environment(\.colorScheme, scheme)).nsImage?.size
    }

    @Test(arguments: ReminderSize.allCases, [ColorScheme.light, .dark])
    func rendersReminderCards(size: ReminderSize, scheme: ColorScheme) {
        let s = imageSize(ReminderView(reminders: [reminder(size, sticky: true)], folded: [], onTick: { _ in }), scheme: scheme)
        #expect((s?.width ?? 0) > 0 && (s?.height ?? 0) > 0)
    }

    @Test func emptyTitleRendersOrbOnly() {
        for size in [ReminderSize.medium, .large] {
            let titled = imageSize(ReminderView(reminders: [reminder(size)], folded: [], onTick: { _ in }))
            let orb = imageSize(ReminderView(reminders: [reminder(size, title: "")], folded: [], onTick: { _ in }))
            #expect(orb?.width == ReminderView.iconSize(size))
            #expect((orb?.width ?? 0) < (titled?.width ?? 0))
        }
        // Small is always icon-only.
        #expect(imageSize(ReminderView(reminders: [reminder(.small)], folded: [], onTick: { _ in }))?.width == 44)
    }

    @Test func foldedOrbsAddARow() {
        let r = reminder(.medium)
        let plain = imageSize(ReminderView(reminders: [r], folded: [], onTick: { _ in }))
        let folded = imageSize(ReminderView(reminders: [r], folded: [reminder(.large, sticky: true)], onTick: { _ in }))
        #expect((folded?.height ?? 0) > (plain?.height ?? 0))
    }

    @Test(arguments: [true, false])
    func reminderViewRendersWithAndWithoutRipple(ripple: Bool) {
        let v = ReminderView(reminders: [reminder(.medium), reminder(.small)], folded: [reminder(.large, sticky: true)], ripple: ripple, onTick: { _ in })
        #expect(ImageRenderer(content: v).nsImage != nil)
    }

    private func chipWidth(_ chips: QuickLookChips) -> CGFloat? {
        ImageRenderer(content: QuickLookChipsView(chips: chips)).nsImage?.size.width
    }

    @Test func quickLookChipsShowScoreOnlyWhenKnown() {
        let without = chipWidth(QuickLookChips(screenTime: 15120, breaks: 9, score: nil))
        let with = chipWidth(QuickLookChips(screenTime: 15120, breaks: 9, score: 84))
        #expect((without ?? 0) > 0)
        #expect((with ?? 0) > (without ?? 0))
    }

    @Test func quickLookChipText() {
        #expect(QuickLookChips.duration(15120) == "4h12")
        #expect(QuickLookChips.duration(3600) == "1h00")
        #expect(QuickLookChips.duration(2700) == "45m")
        #expect(QuickLookChips.duration(20) == "0m")
    }
}

@MainActor struct StatsViewRenderTests {
    private func day(_ key: String, work: TimeInterval = 3600) -> (key: String, stats: DayStats) {
        var d = DayStats(); d.activeWork = work; d.screenTime = work * 1.2; d.taken = 3; d.skipped = 1; d.natural = 1
        d.sessions = [Session(duration: 1500, target: 1200), Session(duration: 2400, target: 1200)]
        d.apps = ["com.apple.Safari": 900, "com.xcode": 1200]; d.sites = ["com.apple.Safari": ["example.com": 600]]
        return (key, d)
    }
    private func renders(_ v: StatsView, _ scheme: ColorScheme) -> Bool {
        ImageRenderer(content: v.frame(width: 640, height: 900).environment(\.colorScheme, scheme)).nsImage != nil
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func rendersEmptyFullWeekAndScores(scheme: ColorScheme) {
        #expect(renders(StatsView(days: [("2026-12-13", DayStats())], todayScore: nil, ongoing: nil), scheme))
        let week = ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"].map { day($0) }
        #expect(renders(StatsView(days: week, todayScore: 84, ongoing: Session(duration: 300, target: 1200), appNames: ["com.xcode": "Xcode"]), scheme))
    }

    @Test func emptyOnlyWithoutAnyWorkOrSessions() {
        #expect(StatsView.isEmpty([("2026-12-13", DayStats())], ongoing: nil))
        #expect(!StatsView.isEmpty([day("2026-12-13")], ongoing: nil))
        #expect(!StatsView.isEmpty([("2026-12-13", DayStats())], ongoing: Session(duration: 10, target: 1200)))
    }

    @Test func ringLabelsAndCaption() {
        #expect(ScoreRing.accessibilityLabel(84) == "Screen Score 84, good")
        #expect(ScoreRing.accessibilityLabel(60) == "Screen Score 60, fair")
        #expect(ScoreRing.accessibilityLabel(20) == "Screen Score 20, poor")
        #expect(ScoreRing.accessibilityLabel(nil) == "Screen Score not yet available. After 30 min of work")
    }

    @Test func periodPagesBackToTheOldestDayWithData() {
        let cal = Calendar(identifier: .gregorian)
        // Empty Thu 03, data Fri 04, empty days, data Wed 16 (today).
        let days = (3...16).map { d -> (key: String, stats: DayStats) in
            let k = String(format: "2026-12-%02d", d); return d == 4 || d == 16 ? day(k) : (k, DayStats())
        }
        let today = StatsView.period(days, range: .day, back: 0, calendar: cal)
        #expect(today.shown.map(\.key) == ["2026-12-16"] && today.canGoBack)
        let oldest = StatsView.period(days, range: .day, back: 12, calendar: cal)
        #expect(oldest.shown.map(\.key) == ["2026-12-04"] && !oldest.canGoBack)
        #expect(StatsView.period(days, range: .day, back: 99, calendar: cal).shown.isEmpty)
        let lastWeek = StatsView.period(days, range: .week, back: 1, calendar: cal)
        #expect(lastWeek.shown.first?.key == "2026-12-07" && lastWeek.canGoBack)
        #expect(!StatsView.period(days, range: .week, back: 2, calendar: cal).canGoBack) // week of Nov 30 holds Dec 04
        #expect(!StatsView.period([day("2026-12-16")], range: .day, back: 0, calendar: cal).canGoBack)
    }

    @Test func periodTitles() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 16))!
        func t(_ k: [String], _ r: StatsView.Range, _ b: Int) -> String { StatsView.title(k, range: r, back: b, calendar: cal, now: now) }
        #expect(t(["2026-12-16"], .day, 0) == "Today" && t(["2026-12-15"], .day, 1) == "Yesterday")
        #expect(t([], .week, 0) == "This week")
        #expect(t(["2026-12-10"], .day, 6).contains("10") && !t(["2026-12-10"], .day, 6).contains("2026"))
        #expect(t(["2025-12-29", "2026-01-04"], .week, 2).contains("2025"))
    }

    @Test func tilesSumTheShownDays() {
        let t = StatsView.tiles(days: [day("2026-12-12").stats, day("2026-12-13").stats], ongoing: nil)
        #expect(t.taken == 6 && t.skipped == 2 && t.natural == 2 && t.screenTime == 8640)
        #expect(t.longest == 2400 && t.median == 1950)
    }
}

@MainActor struct AnimatedSceneTests {
    @Test func randomIsStableAndInRange() {
        let values = (0..<1000).map { AnimatedScene.random($0, 3) }
        #expect(values.allSatisfy { $0 >= 0 && $0 < 1 })
        #expect(values == (0..<1000).map { AnimatedScene.random($0, 3) })
        #expect(Set(values).count > 990) // spread, not a handful of repeats
    }

    @Test func onlyTheMeshPresetsHaveMeshColors() {
        #expect(AnimatedPreset.allCases.filter { $0.meshColors == nil } == [.starfield, .embers, .waves])
    }
}
