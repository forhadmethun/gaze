import AppKit
import GazeCore
import GazeSignals
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engine: Engine?
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let runner = EffectRunner()
        let engine = Engine(settings: SettingsStore(directory: Paths.support), state: StateStore(directory: Paths.support),
                            hub: SignalHub(signals: []), runner: runner) // signals arrive in Tasks 11, 13, 14
        let statusItem = StatusItemController(engine: engine, openSettings: { [weak self] in self?.showSettings() })
        runner.onRun = { [weak statusItem] in statusItem?.refresh() }
        engine.start()
        statusItem.refresh()
        self.engine = engine
        self.statusItem = statusItem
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
        Logger(subsystem: "dev.gaze.Gaze", category: "app").info("Settings requested")
    }
}
