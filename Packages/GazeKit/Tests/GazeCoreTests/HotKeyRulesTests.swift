import Foundation
import Testing
@testable import GazeCore

private let cmd: UInt32 = 0x100, shift: UInt32 = 0x200, opt: UInt32 = 0x800, ctrl: UInt32 = 0x1000
private func chord(_ k: UInt32, _ m: UInt32) -> KeyChord { KeyChord(keyCode: k, modifiers: m) }

@Test func emergencyChordRejected() { #expect(hotKeyRejection(chord(53, ctrl | opt | cmd)) == .emergencyChord) }
@Test func optionOnlyRejected() {
    #expect(hotKeyRejection(chord(40, opt)) == .optionOnly)
    #expect(hotKeyRejection(chord(40, opt | shift)) == .optionOnly)
}
@Test func noModifierRejected() {
    #expect(hotKeyRejection(chord(40, 0)) == .noModifier)
    #expect(hotKeyRejection(chord(40, shift)) == .noModifier)
}
@Test func systemChordsRejected() {
    for (k, m) in [(48, cmd), (48, cmd | shift), (49, cmd), (49, ctrl), (12, cmd), (13, cmd), (4, cmd), (46, cmd),
                   (53, opt | cmd), (20, cmd | shift), (21, cmd | shift), (23, cmd | shift), (12, ctrl | cmd), (3, ctrl | cmd)] {
        guard case .systemChord = hotKeyRejection(chord(UInt32(k), m)) else { Issue.record("\(k) \(m) not rejected"); continue }
    }
}
@Test func goodChordsPass() {
    #expect(hotKeyRejection(chord(11, ctrl | opt)) == nil)
    #expect(hotKeyRejection(chord(11, cmd | shift)) == nil)
}
@Test func validatedDropsRejectedChords() {
    var s = GazeSettings()
    s.automation.hotKeys = [.startBreak: chord(40, opt), .snooze: chord(11, ctrl | opt)]
    #expect(s.validated().automation.hotKeys == [.snooze: chord(11, ctrl | opt)])
}
@Test func hotKeysEncodeAsObject() throws {
    var a = AutomationSettings(); a.hotKeys = [.snooze: chord(11, ctrl | opt)]
    let json = try String(decoding: JSONEncoder().encode(a), as: UTF8.self)
    #expect(json.contains("\"hotKeys\":{\"snooze\":{"))
}
@Test func carbonModifiersFromFlags() {
    #expect(KeyChord.carbonModifiers(command: true, shift: false, option: true, control: true) == cmd | opt | ctrl)
    #expect(KeyChord.carbonModifiers(command: false, shift: true, option: false, control: false) == shift)
}
private func d(_ c: Command?) -> String { c.map { String(describing: $0) } ?? "nil" }
@Test func actionMapping() {
    let snz: [TimeInterval] = [120, 300]
    #expect(d(hotKeyCommand(.startBreak, state: .working, snoozeOptions: snz)) == "startBreakNow")
    #expect(d(hotKeyCommand(.snooze, state: .working, snoozeOptions: snz)) == "snooze(120.0)")
    #expect(d(hotKeyCommand(.snooze, state: .working, snoozeOptions: [])) == "nil")
    #expect(d(hotKeyCommand(.pauseResume, state: .working, snoozeOptions: snz)) == "pause(GazeCore.PauseDuration.indefinitely)")
    #expect(d(hotKeyCommand(.pauseResume, state: .paused(until: nil), snoozeOptions: snz)) == "resume")
    #expect(d(hotKeyCommand(.toggle, state: .stopped, snoozeOptions: snz)) == "start")
    #expect(d(hotKeyCommand(.toggle, state: .working, snoozeOptions: snz)) == "stop")
}
