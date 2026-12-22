import Foundation

public enum SkipDifficulty: String, Codable, Sendable { case casual, balanced, hardcore }
public enum PresetID: String, Codable, Sendable, CaseIterable { case balanced, deepFocus, eyeCare, wellness, classicStretch, custom }
public enum MenuBarStyle: String, Codable, Sendable { case icon, text, iconAndText, progressRing }
public enum MenuBarMode: String, Codable, Sendable { case untilBreak, sinceLastBreak }

public enum GradientPreset: String, Codable, CaseIterable, Sendable { case dawn, lagoon, forest, dusk, ember, slate, mint, plum }
public enum AnimatedPreset: String, Codable, CaseIterable, Sendable { case aurora, nebula, drift, starfield, embers, waves }

public enum BackgroundChoice: Codable, Equatable, Sendable {
    case gradient(GradientPreset), animated(AnimatedPreset), wallpaper, image(URL), folder(URL)
    case texture(TextureKind), split(TextureKind) // split reveals the texture; the split animation is drawn by the break view
}

public struct AppearanceSettings: Codable, Equatable, Sendable {
    public var background: BackgroundChoice = .animated(.aurora)
    public var dim = 0.25   // 0...0.8
    public var blur = 30.0  // 0...60
    public static let `default` = AppearanceSettings()
    public init() {}

    private enum CodingKeys: String, CodingKey { case background, dim, blur }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppearanceSettings()
        // A background this build can't read (hand edit, newer file) falls back instead of voiding all settings.
        background = (try? c.decodeIfPresent(BackgroundChoice.self, forKey: .background)) ?? d.background
        dim = try c.decodeIfPresent(Double.self, forKey: .dim) ?? d.dim
        blur = try c.decodeIfPresent(Double.self, forKey: .blur) ?? d.blur
    }
}
public enum PickMode: String, Codable, CaseIterable, Sendable { case random, sequential }

/// Break headlines, ideas and toast lines (spec §8.1.6). Disabled sets index into `BundledContent`, which only grows by appending.
public struct ContentSettings: Codable, Equatable, Sendable {
    public var myMessages: [String]
    public var useQuotes: Bool
    public var useIdeas: Bool
    public var mode: PickMode // short, custom and planned breaks
    public var longMode: PickMode = .random
    public var toastLines: [String]
    public var disabledQuotes: Set<Int> = []
    public var disabledIdeas: Set<Int> = []
    public var showEncouragement = true
    public var fetchQuotesOnline = false
    public static let `default` = ContentSettings()

    public func mode(for kind: BreakKind) -> PickMode { kind == .long ? longMode : mode }
    /// The only state in which Gaze may use the network.
    public var wantsOnlineQuotes: Bool { showEncouragement && fetchQuotesOnline }

    public init(myMessages: [String] = [], useQuotes: Bool = true, useIdeas: Bool = true, mode: PickMode = .random,
                toastLines: [String] = ["Almost time. Your eyes will thank you."]) {
        self.myMessages = myMessages; self.useQuotes = useQuotes; self.useIdeas = useIdeas
        self.mode = mode; self.toastLines = toastLines
    }

    private enum CodingKeys: String, CodingKey { case myMessages, useQuotes, useIdeas, mode, longMode, toastLines, disabledQuotes, disabledIdeas, showEncouragement, fetchQuotesOnline }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ContentSettings()
        myMessages = try c.decodeIfPresent([String].self, forKey: .myMessages) ?? d.myMessages
        useQuotes = try c.decodeIfPresent(Bool.self, forKey: .useQuotes) ?? d.useQuotes
        useIdeas = try c.decodeIfPresent(Bool.self, forKey: .useIdeas) ?? d.useIdeas
        mode = (try? c.decodeIfPresent(PickMode.self, forKey: .mode)) ?? d.mode
        longMode = (try? c.decodeIfPresent(PickMode.self, forKey: .longMode)) ?? d.longMode
        toastLines = try c.decodeIfPresent([String].self, forKey: .toastLines) ?? d.toastLines
        disabledQuotes = try c.decodeIfPresent(Set<Int>.self, forKey: .disabledQuotes) ?? d.disabledQuotes
        disabledIdeas = try c.decodeIfPresent(Set<Int>.self, forKey: .disabledIdeas) ?? d.disabledIdeas
        showEncouragement = try c.decodeIfPresent(Bool.self, forKey: .showEncouragement) ?? d.showEncouragement
        fetchQuotesOnline = try c.decodeIfPresent(Bool.self, forKey: .fetchQuotesOnline) ?? d.fetchQuotesOnline
    }
}

public enum SoundChoice: Codable, Equatable, Sendable { case none, system(String), file(URL), synth(SynthSound) }

public struct SoundSettings: Codable, Equatable, Sendable {
    public var headsUp: SoundChoice = .system("Tink")
    public var breakStart: SoundChoice = .system("Glass")
    public var breakEnd: SoundChoice = .system("Hero")
    public var volume = 0.6 // 0...1
    public static let `default` = SoundSettings()
    public init() {}

    public func choice(for event: SoundEvent) -> SoundChoice {
        switch event { case .headsUp: headsUp; case .breakStart: breakStart; case .breakEnd: breakEnd }
    }

    private enum CodingKeys: String, CodingKey { case headsUp, breakStart, breakEnd, volume }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SoundSettings()
        // A choice this build can't read falls back to that event's default instead of voiding all settings.
        headsUp = (try? c.decodeIfPresent(SoundChoice.self, forKey: .headsUp)) ?? d.headsUp
        breakStart = (try? c.decodeIfPresent(SoundChoice.self, forKey: .breakStart)) ?? d.breakStart
        breakEnd = (try? c.decodeIfPresent(SoundChoice.self, forKey: .breakEnd)) ?? d.breakEnd
        volume = (try? c.decodeIfPresent(Double.self, forKey: .volume)) ?? d.volume
    }
}

public enum SoundPolicy {
    /// Silent while a hard reason holds (spec §8.1): deferred for one, a hard reason in the live activity, or "I'm presenting".
    public static func isMuted(state: SchedulerState, activity: Activity, presenting: Bool) -> Bool {
        if presenting || !activity.hardReasons.isEmpty { return true }
        // A planned break is a wait, not a call: it doesn't mute (Decision 4).
        if case .deferred(let reasons) = state { return reasons.contains { $0.isHard && !$0.isPlanned } }
        return false
    }

    /// Read once: the settings page asks on every redraw.
    public static let cachedSystemSoundNames = systemSoundNames()

    /// Names in `/System/Library/Sounds` without extension, sorted; the defaults if the folder can't be read.
    public static func systemSoundNames(directory: URL = URL(filePath: "/System/Library/Sounds")) -> [String] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { !$0.hasPrefix(".") }.map { ($0 as NSString).deletingPathExtension }.sorted()
        return names.isEmpty ? ["Tink", "Glass", "Hero"] : names
    }
}

public struct OfficeHours: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var days: Set<Int> // 1 = Sun ... 7 = Sat
    public var start: DateComponents // hour/minute only
    public var end: DateComponents

    public init(enabled: Bool, days: Set<Int>, start: DateComponents, end: DateComponents) {
        self.enabled = enabled; self.days = days; self.start = start; self.end = end
    }

    public static let `default` = OfficeHours(
        enabled: false, days: [2, 3, 4, 5, 6],
        start: DateComponents(hour: 9, minute: 0), end: DateComponents(hour: 17, minute: 0))

    private enum CodingKeys: String, CodingKey { case enabled, days, start, end }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = OfficeHours.default
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        days = try c.decodeIfPresent(Set<Int>.self, forKey: .days) ?? d.days
        start = try c.decodeIfPresent(DateComponents.self, forKey: .start) ?? d.start
        end = try c.decodeIfPresent(DateComponents.self, forKey: .end) ?? d.end
    }
}

public struct DeepFocusApp: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable { case open, foreground, foregroundFullscreen }
    public var bundleID: String
    public var mode: Mode
    public init(bundleID: String, mode: Mode) { self.bundleID = bundleID; self.mode = mode }
}

public struct SmartPauseSettings: Codable, Equatable, Sendable {
    public var meeting = true, video = true, fullscreen = true, deepFocus = true
    public var videoFrontmostOnly = true
    public var micIgnoreBundleIDs: [String]
    public var cameraIgnoreDeviceIDs: [String]
    public var videoHolderIgnore: [String]
    public var deepFocusApps: [DeepFocusApp]
    public var calendar = false, hideCalendarTitles = false, sharing = false
    public var sharingApps: [String]

    public init(
        meeting: Bool = true, video: Bool = true, fullscreen: Bool = true, deepFocus: Bool = true,
        videoFrontmostOnly: Bool = true,
        micIgnoreBundleIDs: [String] = SmartPauseSettings.defaultMicIgnore,
        cameraIgnoreDeviceIDs: [String] = [],
        videoHolderIgnore: [String] = SmartPauseSettings.defaultVideoHolderIgnore,
        deepFocusApps: [DeepFocusApp] = [],
        calendar: Bool = false, hideCalendarTitles: Bool = false, sharing: Bool = false,
        sharingApps: [String] = SmartPauseSettings.defaultSharingApps
    ) {
        self.meeting = meeting; self.video = video; self.fullscreen = fullscreen; self.deepFocus = deepFocus
        self.videoFrontmostOnly = videoFrontmostOnly
        self.micIgnoreBundleIDs = micIgnoreBundleIDs; self.cameraIgnoreDeviceIDs = cameraIgnoreDeviceIDs
        self.videoHolderIgnore = videoHolderIgnore; self.deepFocusApps = deepFocusApps
        self.calendar = calendar; self.hideCalendarTitles = hideCalendarTitles; self.sharing = sharing; self.sharingApps = sharingApps
    }

    // Talon, Superwhisper, MacWhisper, Wispr Flow. Bundle ids not verified against the apps.
    public static let defaultMicIgnore = [
        "com.talonvoice.Talon", "com.superduper.superwhisper",
        "com.goodsnooze.MacWhisper", "com.electron.wispr-flow",
    ]
    public static let defaultVideoHolderIgnore = [
        "caffeinate", "com.if.Amphetamine", "info.marcel-dierkes.KeepingYouAwake",
        "com.sindresorhus.Lungo", "powerd",
    ]
    public static let defaultSharingApps = [
        "com.obsproject.obs-studio", "com.loom.desktop", "pl.maketheweb.cleanshotx", "com.apple.QuickTimePlayerX",
    ]
    public static let `default` = SmartPauseSettings()

    private enum CodingKeys: String, CodingKey {
        case meeting, video, fullscreen, deepFocus, videoFrontmostOnly
        case micIgnoreBundleIDs, cameraIgnoreDeviceIDs, videoHolderIgnore, deepFocusApps
        case calendar, hideCalendarTitles, sharing, sharingApps
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SmartPauseSettings()
        meeting = try c.decodeIfPresent(Bool.self, forKey: .meeting) ?? d.meeting
        video = try c.decodeIfPresent(Bool.self, forKey: .video) ?? d.video
        fullscreen = try c.decodeIfPresent(Bool.self, forKey: .fullscreen) ?? d.fullscreen
        deepFocus = try c.decodeIfPresent(Bool.self, forKey: .deepFocus) ?? d.deepFocus
        videoFrontmostOnly = try c.decodeIfPresent(Bool.self, forKey: .videoFrontmostOnly) ?? d.videoFrontmostOnly
        micIgnoreBundleIDs = try c.decodeIfPresent([String].self, forKey: .micIgnoreBundleIDs) ?? d.micIgnoreBundleIDs
        cameraIgnoreDeviceIDs = try c.decodeIfPresent([String].self, forKey: .cameraIgnoreDeviceIDs) ?? d.cameraIgnoreDeviceIDs
        videoHolderIgnore = try c.decodeIfPresent([String].self, forKey: .videoHolderIgnore) ?? d.videoHolderIgnore
        deepFocusApps = try c.decodeIfPresent([DeepFocusApp].self, forKey: .deepFocusApps) ?? d.deepFocusApps
        calendar = try c.decodeIfPresent(Bool.self, forKey: .calendar) ?? d.calendar
        hideCalendarTitles = try c.decodeIfPresent(Bool.self, forKey: .hideCalendarTitles) ?? d.hideCalendarTitles
        sharing = try c.decodeIfPresent(Bool.self, forKey: .sharing) ?? d.sharing
        sharingApps = try c.decodeIfPresent([String].self, forKey: .sharingApps) ?? d.sharingApps
    }
}

public struct GazeSettings: Codable, Equatable, Sendable {
    public var schemaVersion = 1
    public var preset: PresetID = .balanced
    public var workInterval: TimeInterval = 1200, shortBreak: TimeInterval = 20
    public var longBreak: TimeInterval? = nil, longEvery = 3
    public var warnLead: TimeInterval = 60, countdownLead: TimeInterval = 5 // countdownLead is 5 or 10
    public var difficulty: SkipDifficulty = .balanced
    public var snoozeOptions: [TimeInterval] = [60, 300, 900], maxSnoozes = 3, snoozeOnlyDuringWarning = false
    /// Breaks that may be skipped before they start, per local day; nil is no limit.
    public var skipAheadLimit: Int? = nil
    public var idleThreshold: TimeInterval = 180, cooldown: TimeInterval = 120
    public var maxSoftDeferral: TimeInterval? = 1800, holdOffCap: TimeInterval = 60
    public var officeHours = OfficeHours.default, tomorrowFallbackHour = 9
    public var smartPause = SmartPauseSettings.default
    public var menuBarStyle: MenuBarStyle = .iconAndText, menuBarMode: MenuBarMode = .untilBreak, hideMenuBarIcon = false
    public var appearance = AppearanceSettings.default
    public var content = ContentSettings.default
    public var sounds = SoundSettings.default
    public var showOnAllDisplays = true, launchAtLogin = false, onboardingDone = false
    public var reminders = ReminderSettings()
    public var plannedBreaks: [PlannedBreak] = []
    public var stats = StatsSettings()
    public var automation = AutomationSettings()
    public var lockOnBreak: LockOnBreak = .off
    public var lockScreenWidget = false
    public var lockScreenWidgetPlacement: LockScreenWidgetPlacement = .underClock
    public var toastScreen: ScreenPin = .active

    public init() {}

    public func validated() -> GazeSettings {
        var s = self
        s.workInterval = max(workInterval, 60)
        s.shortBreak = max(shortBreak, 5)
        s.longBreak = longBreak.map { max($0, 30) }
        s.longEvery = max(longEvery, 1)
        s.snoozeOptions = snoozeOptions.map { max($0, 60) }
        s.countdownLead = countdownLead == 10 ? 10 : 5
        s.maxSnoozes = max(maxSnoozes, 0)
        s.skipAheadLimit = skipAheadLimit.map { min(max($0, 0), 20) }
        s.idleThreshold = max(idleThreshold, 30)
        s.cooldown = max(cooldown, 0)
        s.holdOffCap = max(holdOffCap, 0)
        s.maxSoftDeferral = maxSoftDeferral.map { max($0, 60) }
        s.warnLead = min(max(warnLead, 15), 300, s.workInterval) // work is ≥ 60, so this stays ≥ 15
        s.appearance.dim = min(max(appearance.dim, 0), 0.8)
        s.appearance.blur = min(max(appearance.blur, 0), 60)
        s.sounds.volume = min(max(sounds.volume.isFinite ? sounds.volume : SoundSettings.default.volume, 0), 1)
        s.content.myMessages = Self.dedupedKeepingBlanks(content.myMessages)
        s.content.toastLines = Self.dedupedKeepingBlanks(content.toastLines)
        s.officeHours.days = officeHours.days.filter { (1...7).contains($0) }
        s.tomorrowFallbackHour = min(max(tomorrowFallbackHour, 0), 23)
        if s.officeHours.enabled && s.officeHours.days.isEmpty { s.officeHours.days = OfficeHours.default.days }
        var seen = Set<String>()
        s.smartPause.sharingApps = smartPause.sharingApps.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }
        s.reminders.custom = Array(reminders.custom.prefix(5))
        s.reminders.posture.interval = Self.clampedInterval(reminders.posture.interval)
        s.reminders.blink.interval = Self.clampedInterval(reminders.blink.interval)
        s.reminders.custom = s.reminders.custom.map { var r = $0; r.interval = Self.clampedInterval(r.interval); return r }
        s.stats.retentionDays = min(max(stats.retentionDays, 30), 3650)
        var plannedIDs = Set<UUID>() // a duplicate id would share one resolved-today entry: the first keeps it
        s.plannedBreaks = plannedBreaks.filter { plannedIDs.insert($0.id).inserted }.map { var b = $0; b.duration = b.duration.isFinite ? min(max(b.duration, 60), 7200) : 60; b.days = b.days.filter { (1...7).contains($0) }; return b }
        // The later of two overlapping enabled breaks (array order) loses.
        for i in s.plannedBreaks.indices where s.plannedBreaks[i].enabled {
            if s.plannedBreaks[..<i].contains(where: { $0.enabled && $0.overlaps(s.plannedBreaks[i]) }) { s.plannedBreaks[i].enabled = false }
        }
        s.automation.hotKeys = automation.hotKeys.mapValues(\.masked).filter { hotKeyRejection($0.value) == nil }
        return s
    }

    private static func clampedInterval(_ t: TimeInterval) -> TimeInterval { min(max(t.isFinite ? t : 1800, 60), 14400) }

    /// Blank rows stay: the editor writes the validated value back, and a row the user just added must not vanish.
    /// Whoever uses the content filters blanks (MessagePicker, ToastView.line).
    private static func dedupedKeepingBlanks(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || seen.insert($0).inserted }
    }

    // A new key must also be written in `encode(to:)`; `everyFieldSurvivesEncodeDecode` catches a missed one.
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, preset, workInterval, shortBreak, longBreak, longEvery, warnLead, countdownLead
        case difficulty, snoozeOptions, maxSnoozes, snoozeOnlyDuringWarning, skipAheadLimit, idleThreshold, cooldown
        case maxSoftDeferral, holdOffCap, officeHours, tomorrowFallbackHour, smartPause
        case menuBarStyle, menuBarMode, hideMenuBarIcon, appearance, content, sounds
        case showOnAllDisplays, launchAtLogin, onboardingDone
        case reminders, plannedBreaks, stats, automation, lockOnBreak, lockScreenWidget, lockScreenWidgetPlacement, toastScreen
    }

    /// Synthesized encoding drops nil keys, so a "Never" `maxSoftDeferral` would reload as the default. Write it as null.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion); try c.encode(preset, forKey: .preset)
        try c.encode(workInterval, forKey: .workInterval); try c.encode(shortBreak, forKey: .shortBreak)
        try c.encodeIfPresent(longBreak, forKey: .longBreak); try c.encode(longEvery, forKey: .longEvery)
        try c.encode(warnLead, forKey: .warnLead); try c.encode(countdownLead, forKey: .countdownLead)
        try c.encode(difficulty, forKey: .difficulty); try c.encode(snoozeOptions, forKey: .snoozeOptions)
        try c.encode(maxSnoozes, forKey: .maxSnoozes); try c.encode(snoozeOnlyDuringWarning, forKey: .snoozeOnlyDuringWarning)
        try c.encode(skipAheadLimit, forKey: .skipAheadLimit)
        try c.encode(idleThreshold, forKey: .idleThreshold); try c.encode(cooldown, forKey: .cooldown)
        try c.encode(maxSoftDeferral, forKey: .maxSoftDeferral); try c.encode(holdOffCap, forKey: .holdOffCap)
        try c.encode(officeHours, forKey: .officeHours); try c.encode(tomorrowFallbackHour, forKey: .tomorrowFallbackHour)
        try c.encode(smartPause, forKey: .smartPause)
        try c.encode(menuBarStyle, forKey: .menuBarStyle); try c.encode(menuBarMode, forKey: .menuBarMode)
        try c.encode(hideMenuBarIcon, forKey: .hideMenuBarIcon)
        try c.encode(appearance, forKey: .appearance); try c.encode(content, forKey: .content); try c.encode(sounds, forKey: .sounds)
        try c.encode(showOnAllDisplays, forKey: .showOnAllDisplays); try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(onboardingDone, forKey: .onboardingDone)
        try c.encode(reminders, forKey: .reminders); try c.encode(plannedBreaks, forKey: .plannedBreaks)
        try c.encode(stats, forKey: .stats); try c.encode(automation, forKey: .automation)
        try c.encode(lockOnBreak, forKey: .lockOnBreak); try c.encode(toastScreen, forKey: .toastScreen)
        try c.encode(lockScreenWidget, forKey: .lockScreenWidget); try c.encode(lockScreenWidgetPlacement, forKey: .lockScreenWidgetPlacement)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GazeSettings()
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? d.schemaVersion
        preset = try c.decodeIfPresent(PresetID.self, forKey: .preset) ?? d.preset
        workInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .workInterval) ?? d.workInterval
        shortBreak = try c.decodeIfPresent(TimeInterval.self, forKey: .shortBreak) ?? d.shortBreak
        longBreak = try c.decodeIfPresent(TimeInterval.self, forKey: .longBreak) ?? d.longBreak
        longEvery = try c.decodeIfPresent(Int.self, forKey: .longEvery) ?? d.longEvery
        warnLead = try c.decodeIfPresent(TimeInterval.self, forKey: .warnLead) ?? d.warnLead
        countdownLead = try c.decodeIfPresent(TimeInterval.self, forKey: .countdownLead) ?? d.countdownLead
        difficulty = try c.decodeIfPresent(SkipDifficulty.self, forKey: .difficulty) ?? d.difficulty
        snoozeOptions = try c.decodeIfPresent([TimeInterval].self, forKey: .snoozeOptions) ?? d.snoozeOptions
        maxSnoozes = try c.decodeIfPresent(Int.self, forKey: .maxSnoozes) ?? d.maxSnoozes
        snoozeOnlyDuringWarning = try c.decodeIfPresent(Bool.self, forKey: .snoozeOnlyDuringWarning) ?? d.snoozeOnlyDuringWarning
        skipAheadLimit = try c.decodeIfPresent(Int.self, forKey: .skipAheadLimit) ?? d.skipAheadLimit
        idleThreshold = try c.decodeIfPresent(TimeInterval.self, forKey: .idleThreshold) ?? d.idleThreshold
        cooldown = try c.decodeIfPresent(TimeInterval.self, forKey: .cooldown) ?? d.cooldown
        // An explicit null (no cap) is kept; only a missing key takes the default.
        maxSoftDeferral = c.contains(.maxSoftDeferral)
            ? try c.decode(TimeInterval?.self, forKey: .maxSoftDeferral) : d.maxSoftDeferral
        holdOffCap = try c.decodeIfPresent(TimeInterval.self, forKey: .holdOffCap) ?? d.holdOffCap
        officeHours = try c.decodeIfPresent(OfficeHours.self, forKey: .officeHours) ?? d.officeHours
        tomorrowFallbackHour = try c.decodeIfPresent(Int.self, forKey: .tomorrowFallbackHour) ?? d.tomorrowFallbackHour
        smartPause = try c.decodeIfPresent(SmartPauseSettings.self, forKey: .smartPause) ?? d.smartPause
        menuBarStyle = try c.decodeIfPresent(MenuBarStyle.self, forKey: .menuBarStyle) ?? d.menuBarStyle
        menuBarMode = try c.decodeIfPresent(MenuBarMode.self, forKey: .menuBarMode) ?? d.menuBarMode
        hideMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .hideMenuBarIcon) ?? d.hideMenuBarIcon
        appearance = try c.decodeIfPresent(AppearanceSettings.self, forKey: .appearance) ?? d.appearance
        content = try c.decodeIfPresent(ContentSettings.self, forKey: .content) ?? d.content
        sounds = try c.decodeIfPresent(SoundSettings.self, forKey: .sounds) ?? d.sounds
        showOnAllDisplays = try c.decodeIfPresent(Bool.self, forKey: .showOnAllDisplays) ?? d.showOnAllDisplays
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
        onboardingDone = try c.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? d.onboardingDone
        reminders = try c.decodeIfPresent(ReminderSettings.self, forKey: .reminders) ?? d.reminders
        plannedBreaks = try c.tolerantArray(PlannedBreak.self, forKey: .plannedBreaks) ?? d.plannedBreaks
        stats = try c.decodeIfPresent(StatsSettings.self, forKey: .stats) ?? d.stats
        automation = try c.decodeIfPresent(AutomationSettings.self, forKey: .automation) ?? d.automation
        lockOnBreak = (try? c.decodeIfPresent(LockOnBreak.self, forKey: .lockOnBreak)) ?? d.lockOnBreak
        toastScreen = (try? c.decodeIfPresent(ScreenPin.self, forKey: .toastScreen)) ?? d.toastScreen
        lockScreenWidget = (try? c.decodeIfPresent(Bool.self, forKey: .lockScreenWidget)) ?? d.lockScreenWidget
        lockScreenWidgetPlacement = (try? c.decodeIfPresent(LockScreenWidgetPlacement.self, forKey: .lockScreenWidgetPlacement)) ?? d.lockScreenWidgetPlacement
    }
}
