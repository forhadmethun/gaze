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
