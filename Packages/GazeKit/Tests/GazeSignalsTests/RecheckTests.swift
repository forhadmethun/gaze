import Foundation
import Testing
import GazeCore
@testable import GazeSignals

/// A missed CoreAudio / CoreMediaIO notification must not keep a call reason alive after the call ends.
@MainActor struct RecheckTests {
    final class Clock { var t: TimeInterval = 1000 }

    @Test func gateIsDueFirstThenEveryInterval() {
        var gate = RecheckGate()
        #expect(gate.isDue(now: 0))
        gate.mark(now: 10)
        #expect(!gate.isDue(now: 10 + RecheckGate.interval - 0.1))
        #expect(gate.isDue(now: 10 + RecheckGate.interval))
    }

    @Test func microphoneDropsStaleUserOnRecheck() {
        let clock = Clock()
        let s = MicrophoneSignal(enabled: { true }, ignore: { [] }, now: { clock.t })
        s.start(); defer { s.stop() }
        s.users = [MicrophoneSignal.User(ids: ["stale.app"], name: "StaleApp")] // as if the "stopped" notification never came
        var a = Activity(); s.contribute(to: &a)
        #expect(a.hardReasons.contains(.meeting(app: "StaleApp")))
        clock.t += RecheckGate.interval
        a = Activity(); s.contribute(to: &a)
        #expect(!a.hardReasons.contains(.meeting(app: "StaleApp")))
    }

    @Test func cameraDropsStaleDeviceOnRecheck() {
        let clock = Clock()
        let s = CameraSignal(enabled: { true }, ignoreDevices: { [] }, now: { clock.t })
        s.start(); defer { s.stop() }
        s.running = [CameraSignal.Device(uid: "stale-uid", name: "StaleCam")]
        var a = Activity(); s.contribute(to: &a)
        #expect(a.hardReasons.contains(.camera(device: "StaleCam")))
        clock.t += RecheckGate.interval
        a = Activity(); s.contribute(to: &a)
        #expect(!a.hardReasons.contains(.camera(device: "StaleCam")))
    }

    @Test func resubscribeKeepsListenerCount() {
        let s = MicrophoneSignal(enabled: { true }, ignore: { [] })
        s.start(); let n = s.listenerCount
        s.resubscribe(); #expect(s.listenerCount == n)
        s.stop(); #expect(s.listenerCount == 0)
        s.resubscribe(); #expect(s.listenerCount == 0) // no-op once stopped
    }
}
