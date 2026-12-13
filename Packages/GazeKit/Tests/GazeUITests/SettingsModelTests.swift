import GazeCore
@testable import GazeUI
import SwiftUI
import Testing

@MainActor struct SettingsModelTests {
    private func model(_ commits: @escaping (GazeSettings) -> Void) -> SettingsModel {
        let m = SettingsModel(settings: GazeSettings(), actions: SettingsActions(commit: commits))
        m.debounce = .milliseconds(20)
        return m
    }

    /// Polls instead of a fixed sleep, so a slow CI machine doesn't fail the test.
    /// Counts polls, not wall time: render tests can hold the main actor for over 2 s, and a wall deadline
    /// then expires before the debounced commit (also on the main actor) gets its turn.
    private func waitUntil(_ done: () -> Bool) async throws {
        for _ in 0..<400 where !done() { try await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func editsAreDebouncedIntoOneValidatedNormalizedCommit() async throws {
        var commits: [GazeSettings] = []
        let m = model { commits.append($0) }
        m.settings.workInterval = 900
        m.settings.workInterval = 10 // below the 60 s floor
        #expect(commits.isEmpty)
        try await waitUntil { !commits.isEmpty }
        #expect(commits.count == 1)
        #expect(commits.first?.workInterval == 60 && commits.first?.preset == .custom)
        #expect(m.settings == commits.first) // the UI shows what was saved
        try await Task.sleep(for: .milliseconds(60))
        #expect(commits.count == 1) // writing back the saved value does not commit again
    }

    @Test func choosingAPresetSetsItsValuesOnly() {
        let m = model { _ in }
        m.settings.difficulty = .hardcore
        m.choose(.deepFocus)
        #expect(m.settings.workInterval == 2700 && m.settings.longBreak == 300 && m.settings.difficulty == .hardcore)
        #expect(m.currentPreset == .deepFocus)
        m.settings.shortBreak = 31
        #expect(m.currentPreset == .custom)
    }

    @Test func resetDoesNotCommit() async throws {
        var commits = 0
        let m = model { _ in commits += 1 }
        m.settings.maxSnoozes = 7 // a pending edit that reset must drop
        m.reset(to: .preset(.wellness))
        m.flush() // nothing pending after reset
        #expect(commits == 0)
        try await Task.sleep(for: .milliseconds(80))
        #expect(commits == 0 && m.settings == .preset(.wellness))
    }

    @Test func externalChangeThenEditDoesNotRevertIt() {
        var commits: [GazeSettings] = []
        let m = model { commits.append($0) }
        var external = m.settings // e.g. onboarding picked a preset and finished
        external.applyPreset(.eyeCare); external.onboardingDone = true
        m.reset(to: external)
        m.settings.maxSnoozes = 7
        m.flush()
        #expect(commits.count == 1 && commits[0].preset == .eyeCare && commits[0].onboardingDone && commits[0].maxSnoozes == 7)
    }

    @Test func flushCommitsAPendingEditNow() {
        var commits: [GazeSettings] = []
        let m = model { commits.append($0) }
        m.settings.maxSnoozes = 5
        m.flush()
        #expect(commits.map(\.maxSnoozes) == [5])
        m.flush()
        #expect(commits.count == 1)
    }

    @Test func lastOfficeDayCannotBeUnchecked() {
        var oh = OfficeHours.default
        oh.enabled = true; oh.days = [2]
        #expect(!SettingsModel.canToggle(day: 2, in: oh))
        #expect(SettingsModel.canToggle(day: 3, in: oh))
        oh.enabled = false // still kept: enabling later must not find an empty set
        #expect(!SettingsModel.canToggle(day: 2, in: oh))
    }

    /// Final review item 13: an outside writer (login item, onboarding) flushes first, writes, then the model resets.
    @Test func outsideWriteKeepsPendingEditAndShowsOutsideChange() {
        var saved = GazeSettings()
        let m = model { saved = $0 }
        m.settings.maxSnoozes = 7 // still inside the debounce
        m.flush() // the outside writer's first step
        var s = saved
        s.launchAtLogin = true // the outside change
        saved = s
        m.reset(to: saved) // the engine hook, no flush
        #expect(saved.maxSnoozes == 7 && saved.launchAtLogin)
        #expect(m.settings == saved)
    }
}

@MainActor struct SettingsRenderTests {
    @Test func rendersSafeModeBanner() {
        let model = SettingsModel(settings: GazeSettings(), actions: SettingsActions(commit: { _ in }))
        model.safeMode = true
        #expect(ImageRenderer(content: SettingsRootView(model: model).frame(width: 880, height: 600)).nsImage != nil)
    }

    @Test(arguments: SettingsPage.allCases.filter { !$0.comingInV2 }, [ColorScheme.light, .dark])
    func rendersEveryPage(page: SettingsPage, scheme: ColorScheme) {
        var s = GazeSettings.preset(.deepFocus)
        s.smartPause.deepFocusApps = [DeepFocusApp(bundleID: "com.apple.dt.Xcode", mode: .foreground)]
        s.smartPause.cameraIgnoreDeviceIDs = ["unplugged-uid"]
        let model = SettingsModel(settings: s, actions: SettingsActions(commit: { _ in }))
        let view = SettingsRootView(model: model, page: page).frame(width: 880, height: 600).environment(\.colorScheme, scheme)
        #expect(ImageRenderer(content: view).nsImage != nil)
    }

    @Test(arguments: [SkipDifficulty.casual, .balanced, .hardcore])
    func rendersLivePreview(difficulty: SkipDifficulty) {
        var s = GazeSettings(); s.difficulty = difficulty
        #expect(ImageRenderer(content: LivePreview(settings: s, onPreviewBreak: {}).frame(width: 280, height: 500)).nsImage != nil)
    }

    @Test func everyDifficultyHasAnExplanation() {
        #expect(Set([SkipDifficulty.casual, .balanced, .hardcore].map(BreaksPage.explanation)).count == 3)
    }

}
