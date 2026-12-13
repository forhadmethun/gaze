import AppKit
import GazeCore
import GazeSignals
import GazeUI
import os
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// The Settings window: an own `NSWindow` (not a SwiftUI `Settings` scene), 880×600, reused while open.
@MainActor final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    weak var engine: Engine? {
        didSet {
            // Outside writers call `flush()` before they read engine.settings, so the user's edit is already in it.
            // No flush here: that would write the stale model over the outside change. Minimized windows reset too.
            engine?.onSettingsChanged = { [weak self] in
                guard let self, let model, let engine = self.engine else { return }
                model.reset(to: engine.settings)
            }
        }
    }
    private var window: NSWindow?
    private var model: SettingsModel?
    private let log = Logger(category: "settings")
    private var appNames: [String: String] = [:] // display names never change while running

    /// The user asked for Settings, so activating is allowed here (never for a break).
    func show() {
        guard let engine else { return }
        LoginItem.sync(engine) // the system may have changed it since launch
        let model = model ?? SettingsModel(settings: engine.settings, actions: actions())
        self.model = model
        refreshState()
        if window?.isVisible != true {
            model.flush() // a minimized window can still hold an edit inside the debounce
            model.reset(to: engine.settings)
        }
        let window = window ?? makeWindow(model)
        self.window = window
        model.windowVisible = true
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless() // macOS may refuse the activation (cooperative activation); still bring the window above other apps
    }

    /// Saves an edit still inside the debounce (window closing, app quitting, and before any outside settings writer reads).
    func flush() { model?.flush() }

    /// Follows the scheduler state the window shows (the safe-mode banner). Called after every engine run.
    func refreshState() {
        guard let model, let engine else { return }
        let safe = engine.scheduler.state == .safeMode
        if model.safeMode != safe { model.safeMode = safe }
    }

    func windowWillClose(_ notification: Notification) { model?.windowVisible = false; flush() }
    func windowDidMiniaturize(_ notification: Notification) { model?.windowVisible = false }
    func windowDidDeminiaturize(_ notification: Notification) { model?.windowVisible = true }

    private func makeWindow(_ model: SettingsModel) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Gaze Settings"
        window.contentViewController = NSHostingController(rootView: SettingsRootView(model: model))
        window.setContentSize(NSSize(width: 880, height: 600))
        window.contentMinSize = NSSize(width: 880, height: 600)
        window.isReleasedWhenClosed = false
        // Opens on the current Space, also over another app's fullscreen Space.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        window.center()
        return window
    }

    private func actions() -> SettingsActions {
        var a = SettingsActions { [weak self] in self?.engine?.update(settings: $0) }
        a.setLaunchAtLogin = { try LoginItem.setEnabled($0) }
        a.loginItemRow = { LoginItem.row }
        a.openLoginItemsSettings = { SMAppService.openSystemSettingsLoginItems() }
        a.websitePermissionNeeded = { [weak self] in self?.engine?.websites.needsPermission ?? [] }
        a.openAutomationSettings = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!) }
        a.calendarPermissionNeeded = { [weak self] in self?.engine?.calendar.needsPermission ?? false }
        a.openCalendarSettings = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
        a.screenRecordingGranted = { CGPreflightScreenCaptureAccess() }
        a.requestScreenRecording = { CGRequestScreenCaptureAccess() }
        a.screenRecordingAsked = { UserDefaults.standard.bool(forKey: "screenRecordingAsked") }
        a.markScreenRecordingAsked = { UserDefaults.standard.set(true, forKey: "screenRecordingAsked") }
        a.openScreenRecordingSettings = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!) }
        a.screens = { NSScreen.screens.compactMap { s in s.uuidString.map { (id: $0, name: s.localizedName) } } }
        a.statsSnapshot = { [weak self] in self?.statsSnapshot() ?? StatsSnapshot() }
        a.deleteAllStats = { [weak self] in self?.engine?.recorder.deleteAll() }
        a.previewBreak = { [weak self] in self?.engine?.send(.customBreak(5, .demo)) }
        a.showWelcome = { OnboardingWindowController.shared.show() }
        a.resume = { [weak self] in self?.engine?.send(.resume) }
        a.chooseApps = { [weak self] in self?.chooseApps() ?? [] }
        a.chooseImage = { Self.choose(files: true) }
        a.chooseFolder = { Self.choose(files: false) }
        a.chooseSoundFile = {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.aiff, .wav, .mpeg4Audio, .mp3]
            panel.prompt = "Choose"
            return panel.runModal() == .OK ? panel.url : nil
        }
        a.previewSound = { [weak self] choice, volume in self?.engine?.previewSound(choice, volume: volume) }
        a.testHook = { [weak self] in self?.engine?.testHook($0) }
        a.installCLI = { await CLIInstaller.chooseAndInstall() }
        a.previewReminder = { [weak self] in self?.engine?.previewReminder($0) }
        a.cameras = { CameraSignal.devices() }
        a.exportSettings = { [weak self] in self?.exportSettings() }
        a.importSettings = { [weak self] in self?.importSettings() }
        a.restoreDefaults = { [weak self] in self?.restoreDefaults() }
        a.revealSettingsFile = { [weak self] in
            self?.flush()
            NSWorkspace.shared.activateFileViewerSelecting([Paths.support.appending(path: "settings.json")])
        }
        return a
    }

    private func statsSnapshot() -> StatsSnapshot {
        var s = StatsSnapshot()
        guard let recorder = engine?.recorder else { return s }
        s.days = recorder.recentDays
        s.todayScore = recorder.todayScore
        s.ongoing = recorder.ongoing.flatMap { $0.duration > 0 ? $0 : nil }
        for id in Set(s.days.flatMap { $0.stats.apps.keys }) where appNames[id] == nil {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { appNames[id] = FileManager.default.displayName(atPath: url.path) }
        }
        s.appNames = appNames
        return s
    }

    private static func choose(files: Bool) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = files
        panel.canChooseDirectories = !files
        if files { panel.allowedContentTypes = [.png, .jpeg, .heic] }
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func chooseApps() -> [String] {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.prompt = "Choose"
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
    }

    private func exportSettings() {
        guard let engine else { return }
        flush() // export reads the saved file
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Gaze Settings.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try engine.settingsStore.export(to: url) } catch { alert("Couldn't export settings", error, detail: "The settings were not written.") }
    }

    /// A bad file shows an alert and changes nothing.
    private func importSettings() {
        guard let engine else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var s = try engine.settingsStore.importSettings(from: url).normalizedPreset()
            // Like restore defaults: onboarding and launch-at-login are this Mac's state, not portable preferences.
            s.onboardingDone = engine.settings.onboardingDone
            s.launchAtLogin = engine.settings.launchAtLogin
            model?.reset(to: s)
            engine.update(settings: s)
        } catch {
            alert("Couldn't import settings", error, detail: "The file isn't valid Gaze settings. Nothing was changed.")
        }
    }

    /// Confirmed in the About page. Onboarding and launch-at-login are system state, not preferences, so they stay.
    private func restoreDefaults() {
        guard let engine else { return }
        var s = GazeSettings()
        s.onboardingDone = engine.settings.onboardingDone
        s.launchAtLogin = engine.settings.launchAtLogin
        model?.reset(to: s)
        engine.update(settings: s)
    }

    private func alert(_ title: String, _ error: Error, detail: String) {
        log.error("\(title, privacy: .public): \(error, privacy: .public)")
        let a = NSAlert()
        a.messageText = title
        a.informativeText = "\(detail)\n\n\(error.localizedDescription)"
        if let window { a.beginSheetModal(for: window) } else { a.runModal() }
    }
}
