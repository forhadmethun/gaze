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
    s.content.showEncouragement = false; s.content.fetchQuotesOnline = true
    s.sounds.headsUp = .none; s.sounds.breakStart = .file(URL(filePath: "/tmp/a.wav")); s.sounds.breakEnd = .system("Ping"); s.sounds.volume = 0.2
    s.smartPause.calendar = true; s.smartPause.hideCalendarTitles = true; s.smartPause.sharing = true; s.smartPause.sharingApps = ["x.y"]
    s.reminders.posture.enabled = true; s.reminders.blink.interval = 300; s.reminders.resetAfterBreak = false; s.reminders.ripple = false; s.reminders.combine = true; s.lockOnBreak = .longOnly; s.lockScreenWidget = true; s.lockScreenWidgetPlacement = .abovePicture; s.toastScreen = .pinned(id: "U-1", name: "Studio")
    s.reminders.custom = [Reminder(title: "Water", symbol: "drop", size: .large, interval: 900, sound: .file(URL(filePath: "/tmp/w.wav")), stayUntilTicked: true)]
    s.plannedBreaks = [PlannedBreak(name: "Walk", symbol: "figure.walk", start: DateComponents(hour: 15, minute: 5), duration: 600, days: [1, 7], enabled: false)]
    s.stats.enabled = false; s.stats.appUsage = false; s.stats.websiteBrowsers = ["com.apple.Safari"]; s.stats.retentionDays = 90
    s.automation.hooks = [Hook(trigger: .breakSnooze, action: .appleScript("beep"), enabled: false), Hook(action: .shortcut("S")), Hook(action: .shell("echo"))]
    s.automation.hotKeys = [.snooze: KeyChord(keyCode: 1, modifiers: 0x900)]
    s.skipAheadLimit = 4
    // Every stored property above differs from the default.
    for (x, y) in [(Mirror(reflecting: s), Mirror(reflecting: GazeSettings())), (Mirror(reflecting: s.smartPause), Mirror(reflecting: SmartPauseSettings())), (Mirror(reflecting: s.stats), Mirror(reflecting: StatsSettings())), (Mirror(reflecting: s.content), Mirror(reflecting: ContentSettings())), (Mirror(reflecting: s.sounds), Mirror(reflecting: SoundSettings()))] {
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

@Test func v1FileLoadsWithV2Defaults() throws {
    let s = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"workInterval":1500}"#.utf8))
    #expect(s.reminders.custom.isEmpty); #expect(!s.reminders.posture.enabled); #expect(!s.reminders.blink.enabled)
    #expect(s.plannedBreaks.isEmpty); #expect(s.stats.retentionDays == 365); #expect(s.automation.hooks.isEmpty)
    #expect(!s.smartPause.calendar && !s.smartPause.sharing && s.smartPause.sharingApps == SmartPauseSettings.defaultSharingApps)
    #expect(s.reminders.posture.id == UUID(uuidString: "00000000-0000-0000-0000-00000000B001")!)
    #expect(GazeSettings() == GazeSettings())
}

@Test func hotKeysEncodeAsObjectKeyedByAction() throws {
    var s = GazeSettings()
    s.automation.hotKeys = [.pauseResume: KeyChord(keyCode: 5, modifiers: 0x100)]
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
    let keys = (json["automation"] as! [String: Any])["hotKeys"] as? [String: Any]
    #expect(keys?.keys.sorted() == ["pauseResume"])
}

@Test func validatedCapsCustomRemindersAtFive() {
    var s = GazeSettings()
    s.reminders.custom = (0..<9).map { Reminder(title: "r\($0)", symbol: "bell") }
    #expect(s.validated().reminders.custom.map(\.title) == ["r0", "r1", "r2", "r3", "r4"])
}

@Test func validatedClampsReminderInterval() {
    var s = GazeSettings()
    s.reminders.posture.interval = 5; s.reminders.blink.interval = 99999
    s.reminders.custom = [Reminder(title: "a", symbol: "b", interval: 5)]
    let v = s.validated().reminders
    #expect(v.posture.interval == 60 && v.blink.interval == 14400 && v.custom[0].interval == 60)
}

@Test func validatedClampsPlannedDuration() {
    var s = GazeSettings()
    s.plannedBreaks = [PlannedBreak(duration: 0, days: [0, 1, 8]), PlannedBreak(start: DateComponents(hour: 3), duration: 9000, days: [2])]
    let v = s.validated().plannedBreaks
    #expect(v[0].duration == 60 && v[0].days == [1] && v[1].duration == 7200)
}

@Test func validatedDisablesLaterOverlappingPlannedBreak() {
    func pb(_ day: Int, _ h: Int, _ m: Int, _ min: Double) -> PlannedBreak {
        PlannedBreak(start: DateComponents(hour: h, minute: m), duration: min * 60, days: [day])
    }
    var s = GazeSettings()
    s.plannedBreaks = [pb(2, 12, 0, 30), pb(2, 12, 15, 30), pb(7, 23, 50, 20), pb(1, 0, 5, 10), pb(2, 12, 30, 10)]
    let v = s.validated().plannedBreaks
    #expect(v[0].enabled && !v[1].enabled && v[2].enabled && !v[3].enabled)
    #expect(v[4].enabled) // touches A's end only; B is disabled so it doesn't count
}

@Test func validatedDropsDuplicatePlannedIDs() {
    let a = PlannedBreak(name: "Lunch", start: DateComponents(hour: 12), duration: 1800, days: [2])
    var dup = PlannedBreak(name: "Copy", start: DateComponents(hour: 15), duration: 600, days: [3]); dup.id = a.id
    let other = PlannedBreak(name: "Walk", start: DateComponents(hour: 16), duration: 600, days: [4])
    var s = GazeSettings(); s.plannedBreaks = [a, dup, other]
    #expect(s.validated().plannedBreaks.map(\.name) == ["Lunch", "Walk"]) // the first keeps the id
}

@Test func crossesMidnightFlag() {
    #expect(PlannedBreak(start: DateComponents(hour: 23, minute: 30), duration: 2700).crossesMidnight)
    #expect(!PlannedBreak(start: DateComponents(hour: 22, minute: 0), duration: 3600).crossesMidnight)
}

@Test func retentionClamped() {
    var s = GazeSettings()
    s.stats.retentionDays = 5; #expect(s.validated().stats.retentionDays == 30)
    s.stats.retentionDays = 99999; #expect(s.validated().stats.retentionDays == 3650)
}

@Test func plannedReasonDoesNotMuteSounds() {
    #expect(!SoundPolicy.isMuted(state: .deferred([.planned(name: "Lunch")]), activity: Activity(), presenting: false))
    #expect(SoundPolicy.isMuted(state: .deferred([.planned(name: "Lunch"), .presenting]), activity: Activity(), presenting: false))
}

private func decodeSettings(_ json: String) throws -> GazeSettings {
    try JSONDecoder().decode(GazeSettings.self, from: Data(json.utf8))
}

@Test func unknownHotKeyActionIsDroppedNotFatal() throws {
    let s = try decodeSettings(#"{"automation":{"hotKeys":{"startBreak":{"keyCode":1,"modifiers":256},"launchRockets":{"keyCode":2,"modifiers":256},"snooze":"bad"}}}"#)
    #expect(s.automation.hotKeys == [.startBreak: KeyChord(keyCode: 1, modifiers: 256)])
}

@Test func badHookElementIsDropped() throws {
    let s = try decodeSettings(#"{"automation":{"hooks":[{"trigger":"breakEnd","action":{"shell":{"_0":"x"}}},"junk",7]}}"#)
    #expect(s.automation.hooks.count == 1 && s.automation.hooks[0].trigger == .breakEnd)
}

@Test func badPlannedBreakAndReminderElementsAreDropped() throws {
    let s = try decodeSettings(#"{"plannedBreaks":[{"name":"A"},"junk"],"reminders":{"custom":[{"title":"W"},5]}}"#)
    #expect(s.plannedBreaks.map(\.name) == ["A"])
    #expect(s.reminders.custom.map(\.title) == ["W"])
}

@Test func nonFiniteDurationClamps() {
    var s = GazeSettings()
    s.plannedBreaks = [PlannedBreak(duration: .nan), PlannedBreak(duration: .infinity, days: [3])]
    #expect(s.validated().plannedBreaks.map(\.duration) == [60, 60])
}

@Test func validatedCleansSharingApps() {
    var s = GazeSettings()
    s.smartPause.sharingApps = [" a.b ", "", "  ", "a.b", "c.d"]
    #expect(s.validated().smartPause.sharingApps == ["a.b", "c.d"])
}

@Test func rippleDefaultsOnAndDecodesWhenMissing() throws {
    let old = try JSONDecoder().decode(ReminderSettings.self, from: Data(#"{"resetAfterBreak":false}"#.utf8))
    #expect(old.ripple == true && old.resetAfterBreak == false)
    var r = ReminderSettings(); r.ripple = false
    let back = try JSONDecoder().decode(ReminderSettings.self, from: JSONEncoder().encode(r))
    #expect(back.ripple == false)
}

/// Guard test: passes before the change too (tolerant decode of a wrong-typed value).
@Test func rippleWrongTypeFallsBackToTrue() throws {
    let r = try JSONDecoder().decode(ReminderSettings.self, from: Data(#"{"ripple":"x","resetAfterBreak":false}"#.utf8))
    #expect(r.ripple == true && r.resetAfterBreak == false)
}

@Test func unknownBackgroundFallsBack() throws {
    let a = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"appearance":{"background":{"texture":{"_0":"velvet"}},"dim":0.4}}"#.utf8))
    #expect(a.appearance.background == .animated(.aurora) && a.appearance.dim == 0.4)
    let b = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"appearance":{"background":{"texture":{"_0":{"granite":{}}}},"dim":0.4}}"#.utf8))
    #expect(b.appearance.background == .animated(.aurora) && b.appearance.dim == 0.4)
}

@Test func textureAndSplitRoundTrip() throws {
    for b in [BackgroundChoice.texture(.leather(.oxblood)), .split(.cuttingMat), .texture(.brushedMetal)] {
        var a = AppearanceSettings(); a.background = b
        #expect(try JSONDecoder().decode(AppearanceSettings.self, from: JSONEncoder().encode(a)).background == b)
    }
}
