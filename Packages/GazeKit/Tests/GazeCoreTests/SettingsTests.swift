import Foundation
import Testing
@testable import GazeCore

@Test func presetsMatchSpec() {
    let d = GazeSettings.preset(.deepFocus); #expect(d.workInterval == 2700 && d.shortBreak == 30 && d.longBreak == 300 && d.longEvery == 3)
    let e = GazeSettings.preset(.eyeCare); #expect(e.workInterval == 900 && e.shortBreak == 15 && e.longBreak == 180 && e.longEvery == 4)
    let w = GazeSettings.preset(.wellness); #expect(w.workInterval == 1500 && w.shortBreak == 45 && w.longBreak == 300 && w.longEvery == 2)
    let c = GazeSettings.preset(.classicStretch); #expect(c.workInterval == 600 && c.shortBreak == 20 && c.longBreak == 300 && c.longEvery == 3)
    let b = GazeSettings.preset(.balanced); #expect(b.workInterval == 1200 && b.shortBreak == 20 && b.longBreak == nil)
}

@Test func partialJSONDecodesWithDefaults() throws {
    let s = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"schemaVersion":1,"workInterval":900}"#.utf8))
    #expect(s.workInterval == 900 && s.shortBreak == 20 && s.maxSnoozes == 3 && s.idleThreshold == 180)
}

@Test func outOfRangeValuesAreClamped() {
    var s = GazeSettings(); s.workInterval = 0; s.shortBreak = 0; s.longBreak = 1; s.longEvery = 0; s.snoozeOptions = [-5, 30]; s.countdownLead = 7
    let v = s.validated()
    #expect(v.workInterval == 60 && v.shortBreak == 5 && v.longBreak == 30 && v.longEvery == 1 && v.snoozeOptions == [60, 60] && v.countdownLead == 5)
}

@Test func otherFieldsAreClamped() {
    var s = GazeSettings(); s.countdownLead = 10; s.maxSnoozes = -1; s.idleThreshold = 1; s.cooldown = -1; s.holdOffCap = -1; s.maxSoftDeferral = 5
    let v = s.validated()
    #expect(v.countdownLead == 10 && v.maxSnoozes == 0 && v.idleThreshold == 30 && v.cooldown == 0 && v.holdOffCap == 0 && v.maxSoftDeferral == 60)
    s.maxSoftDeferral = nil
    #expect(s.validated().maxSoftDeferral == nil)
}

@Test func defaultsMatchSpec() {
    let s = GazeSettings()
    #expect(s.officeHours == OfficeHours(enabled: false, days: [2, 3, 4, 5, 6], start: DateComponents(hour: 9, minute: 0), end: DateComponents(hour: 17, minute: 0)))
    #expect(s.smartPause.micIgnoreBundleIDs.count == 4)
    #expect(s.smartPause.videoHolderIgnore == ["caffeinate", "com.if.Amphetamine", "info.marcel-dierkes.KeepingYouAwake", "com.sindresorhus.Lungo", "powerd"])
}

@Test func corruptFileFallsBackAndIsKept() throws {
    let dir = tempDir(); try Data("{not json".utf8).write(to: dir.appending(path: "settings.json"))
    let s = SettingsStore(directory: dir).load()
    #expect(s == GazeSettings())
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.hasPrefix("settings.json.bad-") })
}

@Test func missingFileGivesDefaults() {
    #expect(SettingsStore(directory: tempDir()).load() == GazeSettings())
}

@Test func saveIsAtomicAndRoundTrips() throws {
    let store = SettingsStore(directory: tempDir())
    let w = GazeSettings.preset(.wellness)
    try store.save(w)
    #expect(store.load() == w)
}

@Test func exportImportRoundTripsAndClamps() throws {
    let store = SettingsStore(directory: tempDir())
    let file = tempDir().appending(path: "export.json")
    try store.export(to: file)
    #expect(try store.importSettings(from: file) == GazeSettings())
    try Data(#"{"workInterval":0}"#.utf8).write(to: file)
    #expect(try store.importSettings(from: file).workInterval == 60)
    try Data("junk".utf8).write(to: file)
    #expect(throws: (any Error).self) { try store.importSettings(from: file) }
}

@Test func editingAPresetValueFlipsToCustom() {
    var s = GazeSettings.preset(.deepFocus)
    s.workInterval = 1000
    #expect(s.normalizedPreset().preset == .custom)
}

@Test func presetValuesMatchTheirPreset() {
    var s = GazeSettings.preset(.eyeCare)
    s.difficulty = .hardcore // only work/break values decide the preset
    #expect(s.normalizedPreset().preset == .eyeCare)
    s.preset = .custom
    s.workInterval = 2700; s.shortBreak = 30; s.longBreak = 300; s.longEvery = 3
    #expect(s.normalizedPreset().preset == .deepFocus)
    #expect(s.normalizedPreset().workInterval == 2700)
}

@Test func exportImportRoundTripsEditedSettings() throws {
    let store = SettingsStore(directory: tempDir())
    var s = GazeSettings.preset(.wellness)
    s.difficulty = .hardcore; s.maxSoftDeferral = nil; s.smartPause.deepFocusApps = [DeepFocusApp(bundleID: "com.apple.dt.Xcode", mode: .open)]
    s.officeHours.enabled = true; s.officeHours.days = [2, 4]; s.menuBarStyle = .progressRing
    try store.save(s)
    let file = tempDir().appending(path: "export.json")
    try store.export(to: file)
    #expect(try store.importSettings(from: file) == s)
}

@Test func neverSoftDeferralSurvivesSave() throws {
    let store = SettingsStore(directory: tempDir())
    var s = GazeSettings(); s.maxSoftDeferral = nil
    try store.save(s)
    #expect(store.load().maxSoftDeferral == nil)
}

/// Guards the hand-written `encode(to:)`: every field non-default must survive encode then decode.
@Test func everyFieldSurvivesEncodeDecode() throws {
    var s = GazeSettings()
    s.schemaVersion = 2; s.preset = .wellness; s.workInterval = 1500; s.shortBreak = 45; s.longBreak = 300; s.longEvery = 2
    s.warnLead = 30; s.countdownLead = 10; s.difficulty = .hardcore; s.snoozeOptions = [120]; s.maxSnoozes = 1
    s.snoozeOnlyDuringWarning = true; s.idleThreshold = 300; s.cooldown = 60; s.maxSoftDeferral = nil; s.holdOffCap = 30
    s.officeHours = OfficeHours(enabled: true, days: [1, 7], start: DateComponents(hour: 8, minute: 30), end: DateComponents(hour: 18, minute: 15))
    s.tomorrowFallbackHour = 7
    s.smartPause = SmartPauseSettings(meeting: false, video: false, fullscreen: false, deepFocus: false, videoFrontmostOnly: false,
                                      micIgnoreBundleIDs: ["a"], cameraIgnoreDeviceIDs: ["b"], videoHolderIgnore: ["c"],
                                      deepFocusApps: [DeepFocusApp(bundleID: "d", mode: .foregroundFullscreen)])
    s.menuBarStyle = .progressRing; s.menuBarMode = .sinceLastBreak; s.hideMenuBarIcon = true
    s.showOnAllDisplays = false; s.launchAtLogin = true; s.onboardingDone = true
    s.appearance.background = .folder(URL(filePath: "/tmp/pics")); s.appearance.dim = 0.5; s.appearance.blur = 10
    s.content = ContentSettings(myMessages: ["m"], useQuotes: false, useIdeas: false, mode: .sequential, toastLines: ["t"])
    s.content.disabledQuotes = [1]; s.content.disabledIdeas = [2]; s.content.longMode = .sequential
    s.sounds.headsUp = .none; s.sounds.breakStart = .file(URL(filePath: "/tmp/a.wav")); s.sounds.breakEnd = .system("Ping"); s.sounds.volume = 0.2
    // Every stored property above differs from the default.
    for (x, y) in [(Mirror(reflecting: s), Mirror(reflecting: GazeSettings())), (Mirror(reflecting: s.content), Mirror(reflecting: ContentSettings())), (Mirror(reflecting: s.sounds), Mirror(reflecting: SoundSettings()))] {
        for (a, b) in zip(x.children, y.children) {
            #expect(String(describing: a.value) != String(describing: b.value), "\(a.label ?? "?") is still the default")
        }
    }
    #expect(try JSONDecoder().decode(GazeSettings.self, from: JSONEncoder().encode(s)) == s)
}

@Test func appearanceIsClampedAndTolerant() throws {
    var s = GazeSettings()
    s.appearance.dim = 5; s.appearance.blur = -3
    #expect(s.validated().appearance.dim == 0.8 && s.validated().appearance.blur == 0)
    s.appearance.dim = -1; s.appearance.blur = 99
    #expect(s.validated().appearance.dim == 0 && s.validated().appearance.blur == 60)
    let bad = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"appearance":{"background":{"nope":1},"dim":0.4}}"#.utf8))
    #expect(bad.appearance.background == .animated(.aurora) && bad.appearance.dim == 0.4)
}

@Test func warnLeadIsClamped() {
    var s = GazeSettings()
    s.warnLead = 1; #expect(s.validated().warnLead == 15)
    s.warnLead = 900; #expect(s.validated().warnLead == 300)
    s.workInterval = 60; s.warnLead = 120; #expect(s.validated().warnLead == 60)
}

@Test func enabledOfficeHoursWithNoDaysGetDefaultDays() {
    var s = GazeSettings()
    s.officeHours.enabled = true; s.officeHours.days = []
    #expect(s.validated().officeHours.days == OfficeHours.default.days)
    s.officeHours.enabled = false
    #expect(s.validated().officeHours.days == [])
}

@Test func officeDaysAndFallbackHourAreClamped() {
    var s = GazeSettings()
    s.officeHours.enabled = true; s.officeHours.days = [0, 2, 8]
    #expect(s.validated().officeHours.days == [2])
    s.officeHours.days = [0, 9]
    #expect(s.validated().officeHours.days == OfficeHours.default.days)
    s.tomorrowFallbackHour = 24; #expect(s.validated().tomorrowFallbackHour == 23)
    s.tomorrowFallbackHour = -1; #expect(s.validated().tomorrowFallbackHour == 0)
}

@Test func soundVolumeIsClampedAndDecodeTolerant() throws {
    var s = GazeSettings()
    s.sounds.volume = 7; #expect(s.validated().sounds.volume == 1)
    s.sounds.volume = -1; #expect(s.validated().sounds.volume == 0)
    s.sounds.volume = .nan; #expect(s.validated().sounds.volume == 0.6)
    let bad = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"sounds":{"headsUp":{"nope":1},"breakEnd":{"none":{}},"volume":"x"}}"#.utf8))
    #expect(bad.sounds.headsUp == .system("Tink") && bad.sounds.breakEnd == .none && bad.sounds.volume == 0.6)
}

@Test func soundMutedByHardReasonsOnly() {
    let hard = Activity(hardReasons: [.meeting(app: "Zoom")]), soft = Activity(softReasons: [.video(app: "x")])
    #expect(!SoundPolicy.isMuted(state: .working, activity: Activity(), presenting: false))
    #expect(SoundPolicy.isMuted(state: .working, activity: hard, presenting: false))
    #expect(SoundPolicy.isMuted(state: .working, activity: Activity(), presenting: true))
    #expect(!SoundPolicy.isMuted(state: .working, activity: soft, presenting: false))
    #expect(SoundPolicy.isMuted(state: .deferred([.presenting]), activity: Activity(), presenting: false))
    #expect(!SoundPolicy.isMuted(state: .deferred([.video(app: "x")]), activity: Activity(), presenting: false))
}

@Test func systemSoundNamesSortedWithFallback() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "snd-\(UUID())")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(SoundPolicy.systemSoundNames(directory: dir) == ["Tink", "Glass", "Hero"])
    for n in ["b.aiff", "a.aiff"] { FileManager.default.createFile(atPath: dir.appending(path: n).path, contents: Data()) }
    #expect(SoundPolicy.systemSoundNames(directory: dir) == ["a", "b"])
}

@Test func applyPresetSetsOnlyTheFourValuesAndId() {
    var s = GazeSettings(); s.onboardingDone = true; s.maxSnoozes = 7
    s.applyPreset(.eyeCare)
    #expect(s.workInterval == 900 && s.shortBreak == 15 && s.longBreak == 180 && s.longEvery == 4 && s.preset == .eyeCare)
    #expect(s.onboardingDone && s.maxSnoozes == 7)
}
