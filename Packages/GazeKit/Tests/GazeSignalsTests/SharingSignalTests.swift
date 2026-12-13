import Testing
@testable import GazeSignals

struct SharingSignalTests {
    let watched = ["com.obsproject.obs-studio", "com.loom.desktop"]

    @Test func watchedHolderWins() {
        #expect(sharingApp(assertionHolders: ["com.obsproject.obs-studio"], runningBundleIDs: [], watched: watched) == "com.obsproject.obs-studio")
    }
    @Test func runningWithoutAssertionIsNil() {
        #expect(sharingApp(assertionHolders: [], runningBundleIDs: ["com.obsproject.obs-studio"], watched: watched) == nil)
    }
    @Test func screencaptureuiRunning() {
        #expect(sharingApp(assertionHolders: [], runningBundleIDs: ["com.apple.screencaptureui"], watched: watched) == "com.apple.screencaptureui")
    }
    @Test func unwatchedHolderIsNil() {
        #expect(sharingApp(assertionHolders: ["com.spotify.client"], runningBundleIDs: [], watched: watched) == nil)
    }
    @Test func emptyIsNil() { #expect(sharingApp(assertionHolders: [], runningBundleIDs: [], watched: []) == nil) }
    @Test func watchedHolderBeatsScreencaptureui() {
        #expect(sharingApp(assertionHolders: ["com.loom.desktop"], runningBundleIDs: ["com.apple.screencaptureui"], watched: watched) == "com.loom.desktop")
    }
}

struct ScreenCaptureBoundTests {
    @Test func activeThenExpiresThenRelaunches() {
        var b = ScreenCaptureBound()
        let r681425 = b.isActive(pid: 10, now: 0); #expect(r681425)
        let r947561 = b.isActive(pid: 10, now: 29 * 60); #expect(r947561)
        let r375689 = b.isActive(pid: 10, now: 31 * 60); #expect(!r375689)
        let r912279 = b.isActive(pid: 10, now: 3 * 3600); #expect(!r912279)
        let r978719 = b.isActive(pid: 11, now: 3 * 3600 + 1); #expect(r978719)
    }
    @Test func exitAndRelaunchSamePidResets() {
        var b = ScreenCaptureBound()
        _ = b.isActive(pid: 10, now: 0)
        let r375689 = b.isActive(pid: 10, now: 31 * 60); #expect(!r375689)
        let r622134 = b.isActive(pid: nil, now: 32 * 60); #expect(!r622134)
        let r575753 = b.isActive(pid: 10, now: 33 * 60); #expect(r575753)
    }
}
