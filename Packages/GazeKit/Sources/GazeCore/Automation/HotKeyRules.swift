import Foundation

public enum HotKeyRejection: Equatable, Sendable { case noModifier, optionOnly, emergencyChord, systemChord(String) }

private let cmdKey: UInt32 = 0x100, shiftKey: UInt32 = 0x200, optionKey: UInt32 = 0x800, controlKey: UInt32 = 0x1000

private let systemChords: [(code: UInt32, mods: UInt32, name: String)] = [
    (49, cmdKey, "Spotlight"), (49, controlKey, "Input sources"),
    (48, cmdKey, "App switcher"), (48, cmdKey | shiftKey, "App switcher"),
    (12, cmdKey, "Quit"), (13, cmdKey, "Close window"), (4, cmdKey, "Hide"), (46, cmdKey, "Minimize"),
    (53, optionKey | cmdKey, "Force Quit"),
    (20, cmdKey | shiftKey, "Screenshot"), (21, cmdKey | shiftKey, "Screenshot"), (23, cmdKey | shiftKey, "Screenshot"),
    (12, controlKey | cmdKey, "Lock Screen"), (3, controlKey | cmdKey, "Full Screen"),
]

/// Why a chord can't be a global hot key, or nil when it can.
public func hotKeyRejection(_ c: KeyChord) -> HotKeyRejection? {
    let m = c.modifiers & (cmdKey | shiftKey | optionKey | controlKey)
    if m == 0 || m == shiftKey { return .noModifier }
    if m == optionKey || m == optionKey | shiftKey { return .optionOnly }
    if c.keyCode == 53 && m == controlKey | optionKey | cmdKey { return .emergencyChord }
    if let s = systemChords.first(where: { $0.code == c.keyCode && $0.mods == m }) { return .systemChord(s.name) }
    return nil
}

public extension KeyChord {
    /// Only the four modifier bits: hand-edited extra bits must not register a different chord.
    var masked: KeyChord { KeyChord(keyCode: keyCode, modifiers: modifiers & (0x100 | 0x200 | 0x800 | 0x1000)) }

    /// Carbon modifier bits from the recorder's NSEvent flags (kept here so it is testable without AppKit).
    static func carbonModifiers(command: Bool, shift: Bool, option: Bool, control: Bool) -> UInt32 {
        (command ? cmdKey : 0) | (shift ? shiftKey : 0) | (option ? optionKey : 0) | (control ? controlKey : 0)
    }
}

/// Decision 8. Nil when there is nothing to send (no snooze option, or a planned heads-up, whose toast hides Snooze).
public func hotKeyCommand(_ action: HotKeyAction, state: SchedulerState, snoozeOptions: [TimeInterval], plannedWarning: UUID? = nil) -> Command? {
    switch action {
    case .startBreak: return plainBreakCommand(.startBreakNow, plannedWarning: plannedWarning)
    case .snooze: return plannedWarning == nil ? snoozeOptions.first.map { .snooze($0) } : nil
    case .pauseResume: if case .paused = state { return .resume } else { return .pause(.indefinitely) }
    case .toggle: return state == .stopped ? .start : .stop
    }
}

/// A break request without a length (hot key, `gaze://break`, Take a Break without minutes): during a planned
/// heads-up (`Scheduler.plannedWarning`) it starts that planned break, like the toast's Start now.
public func plainBreakCommand(_ command: Command, plannedWarning: UUID?) -> Command {
    plannedWarning.map { .plannedStart($0) } ?? command
}

/// The other action already using `chord`, so a duplicate can't reach `RegisterEventHotKey`.
public func hotKeyConflict(_ chord: KeyChord, for action: HotKeyAction, in keys: [HotKeyAction: KeyChord]) -> HotKeyAction? {
    keys.first { $0.key != action && $0.value.masked == chord.masked }?.key
}
