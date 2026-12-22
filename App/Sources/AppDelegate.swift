import AppKit
import GazeCore
import GazeSignals
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engine: Engine?
    private var statusItem: StatusItemController?
    private var hotKey: EmergencyHotKey?
    private var hotKeys: HotKeyCenter?
    private var pendingURLs: [URL] = []
    private let watchdog = Watchdog()
    private let quotes = QuoteFetcher(store: OnlineQuotesStore(directory: Paths.support),
                                      onError: { Logger(category: "quotes").error("online quotes: \($0, privacy: .public)") },
                                      load: QuoteDownload.load)

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panels = BreakPanelController(watchdog: watchdog)
        let runner = EffectRunner(panels: panels)
        let presenting = PresentingSignal()
        let sp = { [weak self] in self?.engine?.settings.smartPause ?? .default }
        let poll = { [weak self] in self?.engine?.shouldPollExpensive ?? false }
        // Fullscreen runs before deep focus, which reads its poll for this tick.
        let fullscreen = FullscreenSignal(enabled: { sp().fullscreen },
                                          shouldPoll: { [weak self] in poll() && (sp().fullscreen || self?.engine?.frontmostNeedsFullscreen == true) })
        let calendar = CalendarSignal(enabled: { sp().calendar }, hideTitles: { sp().hideCalendarTitles })
        let engine = Engine(settings: SettingsStore(directory: Paths.support), state: StateStore(directory: Paths.support),
                            hub: SignalHub(signals: [
                                IdleSignal(), AwayEventSignal(), HoldOffSignal(),
                                MicrophoneSignal(enabled: { [weak self] in self?.engine?.settings.smartPause.meeting ?? true },
                                                 ignore: { [weak self] in self?.engine?.settings.smartPause.micIgnoreBundleIDs ?? [] }),
                                CameraSignal(enabled: { [weak self] in self?.engine?.settings.smartPause.meeting ?? true },
                                             ignoreDevices: { [weak self] in self?.engine?.settings.smartPause.cameraIgnoreDeviceIDs ?? [] }),
                                VideoSignal(enabled: { sp().video }, shouldPoll: poll, ignore: { sp().videoHolderIgnore },
                                            frontmostOnly: { sp().videoFrontmostOnly }),
                                fullscreen,
                                DeepFocusSignal(enabled: { sp().deepFocus }, apps: { sp().deepFocusApps },
                                                fullscreenBundleID: { [weak fullscreen] in fullscreen?.fullscreenBundleID }),
                                presenting, FocusFilterSignal.shared, calendar,
                                SharingSignal(enabled: { sp().sharing }, shouldPoll: poll, watched: { sp().sharingApps }),
                            ]), presenting: presenting, calendar: calendar, runner: runner)
        panels.showOnAllDisplays = { [weak engine] in engine?.settings.showOnAllDisplays ?? true }
        runner.engine = engine
        let statusItem = StatusItemController(engine: engine, openSettings: { [weak self] in self?.showSettings() })
        runner.onlineQuotes = { [quotes] in quotes.quotes }
        runner.onRun = { [weak statusItem, weak engine, watchdog, quotes] in
            watchdog.heartbeat()
            if let engine { quotes.tick(engine.settings.content) }
            statusItem?.refresh()
            SettingsWindowController.shared.refreshState()
        }
        let hotKey = EmergencyHotKey { [weak engine] in engine?.emergencyExit() }
        hotKey.register()
        TerminationHandler.install { [weak engine] in SettingsWindowController.shared.flush(); engine?.shutDown() }
        engine.start()
        LoginItem.sync(engine)
        statusItem.refresh()
        self.engine = engine
        IntentBridge.engine = engine
        // A relaunch, or a launch by the Focus, with a stored Focus: reconcile it the way perform() would.
        let focus = UserDefaults.standard.string(forKey: Engine.focusFilterModeKey).flatMap(FocusDecision.Mode.init) ?? .noChange
        engine.applyFocus(focus)
        self.statusItem = statusItem
        self.hotKey = hotKey
        // After the emergency key: Carbon calls the newest handler first, and ours passes on ids it doesn't own.
        let hotKeys = HotKeyCenter(engine: engine)
        hotKeys.apply()
        self.hotKeys = hotKeys
        SettingsWindowController.shared.engine = engine
        OnboardingWindowController.shared.engine = engine
        if !engine.settings.onboardingDone { OnboardingWindowController.shared.show() }
        pendingURLs.forEach { URLCommandHandler.handle($0, engine: engine) }
        pendingURLs = []
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let engine else { return pendingURLs += urls }
        urls.forEach { URLCommandHandler.handle($0, engine: engine) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        SettingsWindowController.shared.flush()
        engine?.shutDown()
    }

    /// With the menu-bar icon hidden, opening the app again is the way back to Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if engine?.settings.hideMenuBarIcon == true { showSettings() }
        return false
    }

    private func showSettings() { SettingsWindowController.shared.show() }
}
