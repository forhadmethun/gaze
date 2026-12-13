import GazeCore
import Observation
import SwiftUI

/// What the Stats page shows, read fresh every few seconds.
public struct StatsSnapshot {
    public var days: [(key: String, stats: DayStats)] = []
    public var todayScore: Int?
    public var ongoing: Session?
    public var appNames: [String: String] = [:]
    public init() {}
}

/// What the Settings pages ask the app to do. The app target fills these in; previews and tests use the defaults.
public struct SettingsActions {
    /// Saves and applies validated settings (spec §9: every change saves debounced 300 ms).
    public var commit: (GazeSettings) -> Void
    /// Registers or unregisters the login item; throws if the system refuses.
    public var setLaunchAtLogin: (Bool) throws -> Void = { _ in }
    /// The system's current login-item state (read each time the General page appears).
    public var loginItemRow: () -> LoginItemRow = { .toggle(on: false) }
    public var openLoginItemsSettings: () -> Void = {}
    /// Browsers whose Automation permission was refused on the last poll.
    public var websitePermissionNeeded: () -> Set<String> = { [] }
    public var openAutomationSettings: () -> Void = {}
    /// Calendar access was denied or restricted while Calendar Smart Pause is on.
    public var calendarPermissionNeeded: () -> Bool = { false }
    public var openCalendarSettings: () -> Void = {}
    /// Screen Recording for the split break. `screenRecordingGranted` never prompts; `requestScreenRecording` is the
    /// only call in the app that may (the Allow button), and returns whether access is granted now.
    public var screenRecordingGranted: () -> Bool = { false }
    public var requestScreenRecording: () -> Bool = { false }
    public var openScreenRecordingSettings: () -> Void = {}
    /// Whether the Allow button was pressed before (persisted: the system asks only once, so a denial must outlive the page).
    public var screenRecordingAsked: () -> Bool = { false }
    public var markScreenRecordingAsked: () -> Void = {}
    public var statsSnapshot: () -> StatsSnapshot = { StatsSnapshot() }
    /// Erases every stored stat, on disk and in memory.
    public var deleteAllStats: () -> Void = {}
    public var previewBreak: () -> Void = {}
    /// Bundle ids of apps the user picked, or empty if cancelled.
    public var chooseApps: () -> [String] = { [] }
    /// An image file or a folder of images the user picked, or nil if cancelled.
    public var chooseImage: () -> URL? = { nil }
    public var chooseFolder: () -> URL? = { nil }
    /// Connected screens as (display UUID, name), for the toast screen picker.
    public var screens: () -> [(id: String, name: String)] = { [] }
    /// Connected cameras as (UID, name).
    public var cameras: () -> [(uid: String, name: String)] = { [] }
    /// A sound file the user picked, or nil if cancelled.
    public var chooseSoundFile: () -> URL? = { nil }
    /// Plays a choice at the volume now, muted or not (the preview button).
    public var previewSound: (SoundChoice, Double) -> Void = { _, _ in }
    /// Shows a reminder on screen now (the Preview button).
    public var previewReminder: (Reminder) -> Void = { _ in }
    /// Runs a hook now with a sample breakStart event (the Test button).
    public var testHook: (Hook) -> Void = { _ in }
    /// Asks for a folder, installs the command-line tool and returns the result text; nil if cancelled.
    public var installCLI: () async -> CLIInstallResult? = { nil }
    public var systemSounds: () -> [String] = { SoundPolicy.cachedSystemSoundNames }
    public var exportSettings: () -> Void = {}
    public var importSettings: () -> Void = {}
    public var restoreDefaults: () -> Void = {}
    public var revealSettingsFile: () -> Void = {}
    public var showWelcome: () -> Void = {}
    /// Leaves safe mode (the banner's Resume button).
    public var resume: () -> Void = {}

    public init(commit: @escaping (GazeSettings) -> Void) { self.commit = commit }
}

/// What the Install command-line tool row shows afterwards.
public struct CLIInstallResult: Sendable { public var text: String; public var failed: Bool
    public init(text: String, failed: Bool) { self.text = text; self.failed = failed } }

/// The in-progress settings the pages edit. Edits commit after a quiet `debounce`, validated and with the preset normalized.
@Observable @MainActor public final class SettingsModel {
    public var settings: GazeSettings {
        didSet { if settings != committed { schedule() } }
    }
    /// The scheduler is in safe mode after a crash loop: the window shows a banner with Resume.
    public var safeMode = false
    /// True while the Settings window is on screen; the Stats page refreshes only then.
    public var windowVisible = false
    @ObservationIgnored public var actions: SettingsActions
    @ObservationIgnored public var debounce: Duration = .milliseconds(300)
    @ObservationIgnored private var committed: GazeSettings
    @ObservationIgnored private var pending: Task<Void, Never>?

    public init(settings: GazeSettings, actions: SettingsActions) {
        self.settings = settings
        committed = settings
        self.actions = actions
    }

    /// The preset the current values match, live (the saved `preset` field catches up on commit).
    public var currentPreset: PresetID { settings.normalizedPreset().preset }

    /// A preset card sets only the work and break values; everything else stays.
    public func choose(_ id: PresetID) {
        settings.applyPreset(id)
    }

    /// Shows settings that are already saved (window opened, import, restore defaults) without committing them again.
    public func reset(to s: GazeSettings) {
        pending?.cancel()
        pending = nil
        committed = s
        settings = s
    }

    /// Commits a pending edit now (window closing, app quitting, before export).
    public func flush() {
        guard pending != nil else { return }
        pending?.cancel()
        pending = nil
        let s = settings.validated().normalizedPreset()
        committed = s
        if settings != s { settings = s }
        actions.commit(s)
    }

    /// Office hours must keep at least one day, so the last checked day cannot be unchecked.
    public static func canToggle(day: Int, in hours: OfficeHours) -> Bool { hours.days != [day] }

    private func schedule() {
        pending?.cancel()
        pending = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }
}
