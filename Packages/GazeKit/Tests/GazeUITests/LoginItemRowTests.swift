@testable import GazeUI
import ServiceManagement
import Testing

struct LoginItemRowTests {
    private func row(debug: Bool = false, path: String = "/Applications/Gaze.app", _ s: SMAppService.Status) -> LoginItemRow {
        LoginItemRow(isDebug: debug, bundlePath: path, status: s)
    }

    @Test func debugBuildIsDisabledEvenIfRegistered() {
        #expect(row(debug: true, .enabled) == .unavailable("Available in the installed app"))
    }

    @Test func outsideApplicationsIsDisabled() {
        for p in ["/Users/me/Downloads/Gaze.app", "/Applicationsx/Gaze.app", "/Applications"] {
            #expect(row(path: p, .notRegistered) == .unavailable("Move Gaze to Applications to launch at login"))
        }
    }

    @Test func statusMapsToToggleOrApproval() {
        #expect(row(.enabled) == .toggle(on: true))
        #expect(row(.notRegistered) == .toggle(on: false))
        #expect(row(.notFound) == .toggle(on: false))
        #expect(row(.requiresApproval) == .needsApproval)
    }

    @Test func approvalBeatsLocationCheckOnlyInInstalledApp() {
        #expect(row(path: "/tmp/Gaze.app", .requiresApproval) == .unavailable("Move Gaze to Applications to launch at login"))
    }
}
