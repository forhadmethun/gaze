import CoreGraphics
import Foundation
import Testing
@testable import GazeCore

private let a = ScreenRef(id: "A", frame: CGRect(x: 0, y: 0, width: 100, height: 100))
private let b = ScreenRef(id: "B", frame: CGRect(x: 100, y: 0, width: 100, height: 100))

@Suite struct ScreenPinTests {
    @Test func activeUsesScreenUnderPointer() {
        #expect(ScreenPin.active.resolve([a, b], mouse: CGPoint(x: 150, y: 50)) == b)
    }
    @Test func pinnedUsesThatScreen() {
        #expect(ScreenPin.pinned(id: "A", name: "A").resolve([a, b], mouse: CGPoint(x: 150, y: 50)) == a)
    }
    @Test func missingPinnedScreenFallsBackToActive() {
        #expect(ScreenPin.pinned(id: "gone", name: "X").resolve([a, b], mouse: CGPoint(x: 150, y: 50)) == b)
    }
    @Test func pointerOffAllScreensUsesFirst() {
        #expect(ScreenPin.active.resolve([a, b], mouse: CGPoint(x: 900, y: 900)) == a)
    }
    @Test func emptyScreensGivesNil() {
        #expect(ScreenPin.active.resolve([], mouse: .zero) == nil)
        #expect(ScreenPin.pinned(id: "A", name: "A").resolve([], mouse: .zero) == nil)
    }
    @Test func screenPinRoundTripsAndUnknownFallsBack() throws {
        var s = GazeSettings(); s.toastScreen = .pinned(id: "U-1", name: "Studio")
        #expect(try JSONDecoder().decode(GazeSettings.self, from: JSONEncoder().encode(s)).toastScreen == s.toastScreen)
        let bad = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"toastScreen":{"weird":{}},"workInterval":1500}"#.utf8))
        #expect(bad.toastScreen == .active && bad.workInterval == 1500)
        let old = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"workInterval":1500}"#.utf8))
        #expect(old.toastScreen == .active)
    }
}
