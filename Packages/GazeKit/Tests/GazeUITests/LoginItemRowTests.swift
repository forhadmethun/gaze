@testable import GazeUI
import ServiceManagement
import Testing

struct LoginItemRowTests {
    private func row(debug: Bool = false, path: String = "/Applications/Gaze.app", _ s: SMAppService.Status) -> LoginItemRow {
        LoginItemRow(isDebug: debug, bundlePath: path, status: s)
    }

    @Test func debugBuildIsDisabledEvenIfRegistered() {
        #expect(row(debug: true, .enabled) == .unavailable("Available in the installed app", on: true))
    }

    @Test func outsideApplicationsIsDisabled() {
        for p in ["/Users/me/Downloads/Gaze.app", "/Applicationsx/Gaze.app", "/Applications"] {
            #expect(row(path: p, .notRegistered) == .unavailable("Move Gaze to Applications to launch at login", on: false))
        }
    }

    @Test func statusMapsToToggleOrApproval() {
        #expect(row(.enabled) == .toggle(on: true))
        #expect(row(.notRegistered) == .toggle(on: false))
        #expect(row(.notFound) == .toggle(on: false))
        #expect(row(.requiresApproval) == .needsApproval)
    }

    @Test func locationCheckBeatsApproval() {
        #expect(row(path: "/tmp/Gaze.app", .requiresApproval) == .unavailable("Move Gaze to Applications to launch at login", on: false))
    }

    /// A disabled row's toggle shows the system state, not the saved setting.
    @Test func toggleShowsSystemStateOnlyEnabledIsOn() {
        #expect(row(debug: true, .enabled).isOn)
        #expect(!row(debug: true, .notRegistered).isOn)
        #expect(!row(.requiresApproval).isOn)
        #expect(row(.enabled).isOn && !row(.notFound).isOn)
    }
}
