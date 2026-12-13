import Foundation
import GazeUI
import ServiceManagement

/// Launch at login through `SMAppService.mainApp`: no LaunchAgent, so no KeepAlive and no crash relaunch (spec §10).
@MainActor enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }

    static var row: LoginItemRow {
        #if DEBUG
        let debug = true
        #else
        let debug = false
        #endif
        return LoginItemRow(isDebug: debug, bundlePath: Bundle.main.bundleURL.path, status: status)
    }

    static func setEnabled(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    /// The system state is the truth: mirror it into the saved setting, writing only on a difference.
    static func sync(_ engine: Engine) {
        guard case .toggle(let on) = row else { return }
        SettingsWindowController.shared.flush() // a pending Settings edit commits first, so this write keeps it
        guard engine.settings.launchAtLogin != on else { return }
        var s = engine.settings
        s.launchAtLogin = on
        engine.update(settings: s)
    }
}
