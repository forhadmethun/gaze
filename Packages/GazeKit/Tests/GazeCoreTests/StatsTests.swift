import Foundation
import Testing
@testable import GazeCore

private func statsTempDir() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "gaze-stats-\(UUID().uuidString)")
}

private func withStore(_ body: (URL, StatsStore) throws -> Void) rethrows {
    let dir = statsTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try body(dir, StatsStore(directory: dir, calendar: berlin))
}

struct StatsTests {
    @Test func adherenceMapping() {
        var d = DayStats()
        d.apply(.breakEnded(.short, .endedByCall(taken: false), 5)); #expect(d.taken == 1)
        d.apply(.breakEnded(.long, .emergency, 5)); #expect(d.skipped == 1); #expect(d.emergency == 1)
        d.apply(.breakEnded(.short, .snoozed, 0)); #expect(d.taken == 1 && d.skipped == 1)
        d.apply(.breakEnded(.custom, .skipped, 0)); #expect(d.skipped == 1)
        d.apply(.planned(UUID(), .skipped)); #expect(d.plannedSkipped == 1 && d.skipped == 1)
        d.apply(.planned(UUID(), .autoCompleted)); d.apply(.planned(UUID(), .taken)); #expect(d.plannedTaken == 2)
        d.apply(.breakEnded(.planned, .taken, 60)); #expect(d.taken == 1 && d.plannedTaken == 2)
        d.apply(.breakEnded(.planned, .emergency, 60)); #expect(d.skipped == 1 && d.emergency == 2)
        d.apply(.naturalBreak(.short, 30)); #expect(d.natural == 1)
        d.apply(.snoozed); #expect(d.snoozes == 1)
        d.apply(.deferred(42)); #expect(d.deferredSeconds == 42)
    }

    @Test func storeRoundTripsAcrossInstances() throws {
        try withStore { dir, s in
            let t = date("2026-12-14 10:00:00")
            s.record(.breakEnded(.short, .taken, 20), at: t)
            s.record(.sessionEnded(duration: 1200, target: 1200), at: t)
            s.addTime(screen: 60, active: 50, app: "com.a", site: (browser: "com.b", domain: "x.org"), at: t)
            try s.flush()
            let s2 = StatsStore(directory: dir, calendar: berlin)
            #expect(s2.day("2026-12-14") == s.day("2026-12-14"))
            let d = s2.day("2026-12-14")
            #expect(d.taken == 1 && d.sessions == [Session(duration: 1200, target: 1200)])
            #expect(d.screenTime == 60 && d.activeWork == 50 && d.apps["com.a"] == 60 && d.sites["com.b"]?["x.org"] == 60)
        }
    }

    @Test func midnightSplit() {
        withStore { _, s in
            s.addTime(screen: 1, active: 1, app: nil, site: nil, at: date("2026-12-14 23:59:59"))
            s.addTime(screen: 1, active: 1, app: nil, site: nil, at: date("2026-12-15 00:00:01"))
            #expect(s.day("2026-12-14").screenTime == 1 && s.day("2026-12-15").screenTime == 1)
        }
    }

    @Test func sessionEndingAfterMidnightLandsOnNewDay() {
        withStore { _, s in
            s.record(.sessionEnded(duration: 3600, target: 1200), at: date("2026-12-15 00:20:00"))
            #expect(s.day("2026-12-15").sessions.count == 1)
            #expect(s.day("2026-12-14").sessions.isEmpty)
        }
    }

    @Test func daysEndingAtIsOldestFirstAndPadded() {
        withStore { _, s in
            s.record(.snoozed, at: date("2026-12-14 10:00:00"))
            let days = s.days(endingAt: date("2026-12-15 09:00:00"), count: 3)
            #expect(days.map(\.key) == ["2026-12-13", "2026-12-14", "2026-12-15"])
            #expect(days[1].stats.snoozes == 1)
        }
    }

    @Test func pruneDropsOldDays() throws {
        try withStore { dir, s in
            let now = date("2026-12-14 10:00:00")
            s.record(.snoozed, at: now.addingTimeInterval(-400 * 86400))
            s.record(.snoozed, at: now.addingTimeInterval(-10 * 86400))
            s.prune(now: now, retentionDays: 365)
            let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".jsonl") }
            #expect(files == ["2026-12-04.jsonl"])
            #expect(s.day("2025-11-09").snoozes == 0)
            #expect(s.day("2026-12-04").snoozes == 1)
        }
    }

    @Test func corruptRollupRebuildsFromEvents() throws {
        try withStore { dir, s in
            let t = date("2026-12-14 10:00:00")
            s.record(.breakEnded(.short, .taken, 20), at: t)
            s.record(.snoozed, at: t)
            s.addTime(screen: 60, active: 50, app: nil, site: nil, at: t)
            try s.flush()
            try Data("{nope".utf8).write(to: dir.appending(path: "rollups.json"))
            let s2 = StatsStore(directory: dir, calendar: berlin)
            let d = s2.day("2026-12-14")
            #expect(d.taken == 1 && d.snoozes == 1)
            #expect(d.screenTime == 0) // times live only in rollups
            let bad = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("rollups.json.bad-") }
            #expect(bad.count == 1)
            #expect(try Data(contentsOf: dir.appending(path: bad[0])) == Data("{nope".utf8))
        }
    }
}

struct WebsiteStatsTests {
    @Test func domainExtraction() {
        #expect(siteDomain(fromURL: "https://www.Example.com/a?b") == "example.com")
        #expect(siteDomain(fromURL: "http://sub.example.co.uk:8080/x") == "sub.example.co.uk")
        #expect(siteDomain(fromURL: "file:///Users/x") == nil)
        #expect(siteDomain(fromURL: "https://192.168.1.1/") == nil)
        #expect(siteDomain(fromURL: "https://[::1]:80/") == nil)
        #expect(siteDomain(fromURL: "about:blank") == nil)
        #expect(siteDomain(fromURL: "https://localhost:3000") == nil)
        #expect(siteDomain(fromURL: "https://www.www.a.com") == "www.a.com")
        #expect(siteDomain(fromURL: "https://Example.com./x") == "example.com")
        #expect(siteDomain(fromURL: "") == nil)
        #expect(siteDomain(fromURL: "https://") == nil)
    }

    @Test func scriptPerBrowser() {
        #expect(websiteScript(forBundleID: "com.apple.Safari") == "with timeout of 2 seconds\ntell application id \"com.apple.Safari\" to get URL of front document\nend timeout")
        #expect(websiteScript(forBundleID: "com.google.Chrome") == "with timeout of 2 seconds\ntell application id \"com.google.Chrome\" to get URL of active tab of front window\nend timeout")
        #expect(websiteScript(forBundleID: "org.mozilla.firefox") == nil)
        #expect(supportedBrowsers.count == 8)
    }

    @Test func pollDecision() {
        let on: Set<String> = ["com.apple.Safari"]
        #expect(shouldPollWebsite(frontmost: "com.apple.Safari", enabled: on, inFlight: false, sinceLast: 5))
        #expect(!shouldPollWebsite(frontmost: "com.apple.Safari", enabled: on, inFlight: true, sinceLast: 5))
        #expect(!shouldPollWebsite(frontmost: "com.apple.Safari", enabled: on, inFlight: false, sinceLast: 4.9))
        #expect(!shouldPollWebsite(frontmost: "com.google.Chrome", enabled: on, inFlight: false, sinceLast: 9))
        #expect(!shouldPollWebsite(frontmost: "org.mozilla.firefox", enabled: ["org.mozilla.firefox"], inFlight: false, sinceLast: 9))
        #expect(!shouldPollWebsite(frontmost: nil, enabled: on, inFlight: false, sinceLast: 9))
    }

    @Test func errorMapping() {
        #expect(websitePollOutcome(url: "https://www.a.com/x", errorCode: nil) == .domain("a.com"))
        #expect(websitePollOutcome(url: "about:blank", errorCode: nil) == .noDomain)
        #expect(websitePollOutcome(url: nil, errorCode: -600) == .noDomain)
        #expect(websitePollOutcome(url: nil, errorCode: -1728) == .noDomain)
        #expect(websitePollOutcome(url: nil, errorCode: -1743) == .needsPermission)
        #expect(websitePollOutcome(url: nil, errorCode: -1) == .noDomain)
        #expect(websitePollOutcome(url: nil, errorCode: -1712) == .noDomain) // Apple Event timed out: not a permission problem
    }

    private let safari = "com.apple.Safari", chrome = "com.google.Chrome"

    @Test func stateMachinePollsOnceAndCredits() {
        var s = WebsitePollState()
        let on: Set<String> = [safari]
        #expect(s.tick(frontmost: safari, enabled: on, now: 100).poll)
        #expect(!s.tick(frontmost: safari, enabled: on, now: 105).poll) // in flight
        s.finish(.domain("a.com"), browser: safari, late: false, now: 101)
        #expect(s.tick(frontmost: safari, enabled: on, now: 102).site?.domain == "a.com")
        #expect(s.tick(frontmost: safari, enabled: on, now: 106).poll)
    }

    @Test func lateResultDropsAndClears() {
        var s = WebsitePollState()
        let on: Set<String> = [safari]
        _ = s.tick(frontmost: safari, enabled: on, now: 0); s.finish(.domain("a.com"), browser: safari, late: false, now: 0.1)
        #expect(s.tick(frontmost: safari, enabled: on, now: 5).poll)
        s.finish(.domain("b.com"), browser: safari, late: true, now: 9)
        #expect(s.tick(frontmost: safari, enabled: on, now: 9.5).site == nil)
    }

    @Test func staleDomainIsNotCredited() {
        var s = WebsitePollState()
        let on: Set<String> = [safari]
        _ = s.tick(frontmost: safari, enabled: on, now: 0); s.finish(.domain("a.com"), browser: safari, late: false, now: 0.1)
        #expect(s.tick(frontmost: safari, enabled: on, now: 5).poll) // hangs: never finishes
        #expect(s.tick(frontmost: safari, enabled: on, now: 9).site?.domain == "a.com")
        #expect(s.tick(frontmost: safari, enabled: on, now: 11).site == nil) // older than 2 x 5 s
    }

    @Test func browserSwitchNeverCreditsTheOther() {
        var s = WebsitePollState()
        let on: Set<String> = [safari, chrome]
        _ = s.tick(frontmost: safari, enabled: on, now: 0); s.finish(.domain("a.com"), browser: safari, late: false, now: 0.1)
        #expect(s.tick(frontmost: chrome, enabled: on, now: 1).site == nil)
        _ = s.tick(frontmost: chrome, enabled: on, now: 6) // chrome poll in flight
        s.finish(.domain("a.com"), browser: safari, late: false, now: 6.1) // a stale Safari result arrives
        #expect(s.tick(frontmost: chrome, enabled: on, now: 6.2).site == nil)
        #expect(s.tick(frontmost: nil, enabled: on, now: 7).site == nil)
    }

    @Test func permissionFlagSetClearedAndReset() {
        var s = WebsitePollState()
        let on: Set<String> = [safari]
        _ = s.tick(frontmost: safari, enabled: on, now: 0); s.finish(.needsPermission, browser: safari, late: false, now: 0.1)
        #expect(s.needsPermission == [safari] && s.tick(frontmost: safari, enabled: on, now: 1).site == nil)
        s.reset(); #expect(s.needsPermission.isEmpty)
        _ = s.tick(frontmost: safari, enabled: on, now: 10); s.finish(.domain("a.com"), browser: safari, late: false, now: 10.1)
        s.reset(); #expect(s.tick(frontmost: safari, enabled: [], now: 11).site == nil)
    }
}
