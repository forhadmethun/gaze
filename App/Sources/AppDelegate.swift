import AppKit
import GazeCore
import GazeSignals
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engine: Engine?
    private var statusItem: StatusItemController?
    private var hotKey: EmergencyHotKey?
    private var pendingURLs: [URL] = []
    private let watchdog = Watchdog()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panels = BreakPanelController(watchdog: watchdog)
        let runner = EffectRunner(panels: panels)
        let engine = Engine(settings: SettingsStore(directory: Paths.support), state: StateStore(directory: Paths.support),
                            hub: SignalHub(signals: [
                                IdleSignal(), AwayEventSignal(), HoldOffSignal(),
                                MicrophoneSignal(enabled: { [weak self] in self?.engine?.settings.smartPause.meeting ?? true },
                                                 ignore: { [weak self] in self?.engine?.settings.smartPause.micIgnoreBundleIDs ?? [] }),
                                CameraSignal(enabled: { [weak self] in self?.engine?.settings.smartPause.meeting ?? true },
                                             ignoreDevices: { [weak self] in self?.engine?.settings.smartPause.cameraIgnoreDeviceIDs ?? [] }),
                            ]), runner: runner) // video/fullscreen arrive in Task 14
        panels.showOnAllDisplays = { [weak engine] in engine?.settings.showOnAllDisplays ?? true }
        runner.engine = engine
        let statusItem = StatusItemController(engine: engine, openSettings: { [weak self] in self?.showSettings() })
        runner.onRun = { [weak statusItem, watchdog] in
            watchdog.heartbeat()
            statusItem?.refresh()
        }
        let hotKey = EmergencyHotKey { [weak engine] in engine?.emergencyExit() }
        hotKey.register()
        TerminationHandler.install { [weak engine] in engine?.shutDown() }
        engine.start()
        statusItem.refresh()
        self.engine = engine
        self.statusItem = statusItem
        self.hotKey = hotKey
        pendingURLs.forEach { URLCommandHandler.handle($0, engine: engine) }
        pendingURLs = []
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let engine else { return pendingURLs += urls }
        urls.forEach { URLCommandHandler.handle($0, engine: engine) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine?.shutDown()
    }

    /// With the menu-bar icon hidden, opening the app again is the way back to Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if engine?.settings.hideMenuBarIcon == true { showSettings() }
        return false
    }

    private func showSettings() {
        // shortcut: the Settings window arrives in Task 15; until then this only logs.
        Logger(category: "app").info("Settings requested")
    }
}
