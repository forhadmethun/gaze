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
