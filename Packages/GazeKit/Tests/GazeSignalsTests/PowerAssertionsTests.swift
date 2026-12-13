import Darwin
import Testing
@testable import GazeSignals

struct PowerAssertionsTests {
    @Test func caffeinateIgnored() {
        let h = [PowerAssertions.Holder(pid: 50, processName: "caffeinate")]
        #expect(PowerAssertions.videoApp(holders: h, ignore: ["caffeinate"], ownPID: 1, frontmostPID: 50, frontmostOnly: false, resolve: { ($0.processName, nil, $0.pid) }) == nil)
    }

    @Test func ignoreMatchesResolvedBundleID() {
        let h = [PowerAssertions.Holder(pid: 60, processName: "Amphetamine")]
        #expect(PowerAssertions.videoApp(holders: h, ignore: ["com.if.Amphetamine"], ownPID: 1, frontmostPID: 60, frontmostOnly: false, resolve: { _ in ("Amphetamine", "com.if.Amphetamine", 60) }) == nil)
    }

    @Test func ownProcessExcluded() {
        let h = [PowerAssertions.Holder(pid: 7, processName: "Gaze")]
        #expect(PowerAssertions.videoApp(holders: h, ignore: [], ownPID: 7, frontmostPID: 7, frontmostOnly: false, resolve: { ($0.processName, nil, $0.pid) }) == nil)
    }

    @Test func backgroundVideoIgnoredWhenFrontmostOnly() {
        let h = [PowerAssertions.Holder(pid: 900, processName: "com.apple.WebKit.GPU")]
        let resolve: (PowerAssertions.Holder) -> (app: String, bundleID: String?, ownerPID: pid_t) = { _ in ("Safari", "com.apple.Safari", 300) }
        #expect(PowerAssertions.videoApp(holders: h, ignore: [], ownPID: 1, frontmostPID: 400, frontmostOnly: true, resolve: resolve) == nil)
        #expect(PowerAssertions.videoApp(holders: h, ignore: [], ownPID: 1, frontmostPID: 400, frontmostOnly: false, resolve: resolve) == "Safari")
        #expect(PowerAssertions.videoApp(holders: h, ignore: [], ownPID: 1, frontmostPID: 300, frontmostOnly: true, resolve: resolve) == "Safari")
    }

    @Test func parsesDisplaySleepAssertionsOnly() {
        let fixture: [pid_t: [[String: Any]]] = [
            10: [["AssertType": "PreventSystemSleep", "Process Name": "backupd"]],
            20: [["AssertType": "PreventUserIdleSystemSleep", "Process Name": "Safari"],
                 ["AssertType": "PreventUserIdleDisplaySleep", "Process Name": "Safari"]],
            30: [["AssertType": "NoDisplaySleepAssertion", "Process Name": "VLC"]],
        ]
        let holders = PowerAssertions.displayHolders(fixture)
        #expect(holders == [.init(pid: 20, processName: "Safari"), .init(pid: 30, processName: "VLC")])
    }

    @Test func onBehalfOfPIDWins() {
        let fixture: [pid_t: [[String: Any]]] = [
            40: [["AssertType": "PreventUserIdleDisplaySleep", "Process Name": "coreaudiod", "AssertionOnBehalfOfPID": 41]],
        ]
        #expect(PowerAssertions.displayHolders(fixture) == [.init(pid: 41, processName: "coreaudiod")])
    }

    @Test func holderOrderIsStableByPID() {
        let fixture: [pid_t: [[String: Any]]] = Dictionary(uniqueKeysWithValues: (1...20).reversed().map {
            (pid_t($0), [["AssertType": "PreventUserIdleDisplaySleep", "Process Name": "p\($0)"]])
        })
        let holders = PowerAssertions.displayHolders(fixture)
        #expect(holders.map(\.pid) == Array(1...20).map(pid_t.init))
        #expect(PowerAssertions.videoApp(holders: holders, ignore: [], ownPID: 0, frontmostPID: nil, frontmostOnly: false,
                                         resolve: { ($0.processName, nil, $0.pid) }) == "p1")
    }
}
