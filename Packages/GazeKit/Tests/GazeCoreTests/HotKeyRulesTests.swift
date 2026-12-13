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
@Test func actionMapping() {
    let snz: [TimeInterval] = [120, 300]
    guard case .startBreakNow? = hotKeyCommand(.startBreak, state: .working, snoozeOptions: snz) else { Issue.record("startBreak"); return }
    guard case .snooze(120)? = hotKeyCommand(.snooze, state: .working, snoozeOptions: snz) else { Issue.record("snooze"); return }
    #expect(hotKeyCommand(.snooze, state: .working, snoozeOptions: []) == nil)
    guard case .pause(.indefinitely)? = hotKeyCommand(.pauseResume, state: .working, snoozeOptions: snz) else { Issue.record("pause"); return }
    guard case .resume? = hotKeyCommand(.pauseResume, state: .paused(until: nil), snoozeOptions: snz) else { Issue.record("resume"); return }
    guard case .start? = hotKeyCommand(.toggle, state: .stopped, snoozeOptions: snz) else { Issue.record("start"); return }
    guard case .stop? = hotKeyCommand(.toggle, state: .working, snoozeOptions: snz) else { Issue.record("stop"); return }
}

@Test func duplicateChordFindsTheOtherAction() {
    let keys: [HotKeyAction: KeyChord] = [.snooze: chord(11, ctrl | opt)]
    #expect(hotKeyConflict(chord(11, ctrl | opt), for: .startBreak, in: keys) == .snooze)
    #expect(hotKeyConflict(chord(11, ctrl | opt), for: .snooze, in: keys) == nil) // re-recording its own chord
    #expect(hotKeyConflict(chord(12, ctrl | opt), for: .startBreak, in: keys) == nil)
}

@Test func extraModifierBitsAreMasked() {
    let dirty = chord(11, ctrl | opt | 0x10000 | 0x4)
    #expect(dirty.masked == chord(11, ctrl | opt))
    var s = GazeSettings()
    s.automation.hotKeys = [.snooze: dirty]
    #expect(s.validated().automation.hotKeys == [.snooze: chord(11, ctrl | opt)])
}

@Test func plannedHeadsUpRoutesPlainBreakRequests() {
    let id = UUID(), warn = SchedulerState.warning(secondsLeft: 30)
    guard case .plannedStart(id)? = hotKeyCommand(.startBreak, state: warn, snoozeOptions: [120], plannedWarning: id) else { Issue.record("startBreak"); return }
    #expect(hotKeyCommand(.snooze, state: warn, snoozeOptions: [120], plannedWarning: id) == nil) // the toast hides Snooze too
    guard case .pause(.indefinitely)? = hotKeyCommand(.pauseResume, state: warn, snoozeOptions: [120], plannedWarning: id) else { Issue.record("pause"); return }
    guard case .plannedStart(id) = plainBreakCommand(.startNextBreak(.url), plannedWarning: id) else { Issue.record("url"); return }
    guard case .startNextBreak(.url) = plainBreakCommand(.startNextBreak(.url), plannedWarning: nil) else { Issue.record("no heads-up"); return }
}
