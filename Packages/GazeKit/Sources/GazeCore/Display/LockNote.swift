/// The "finished while you were away" rule: remembers whether a break was taken in full while the screen was locked.
/// Lock events can arrive after the break started (lock-on-break), so only the break's end matters, not its start.
public struct LockNote: Sendable {
    public static let text = "Break finished while you were away"
    private var locked = false, finished = false
    public var isLocked: Bool { locked }
    /// A break was taken in full while locked: the same rule as the note.
    public var finishedWhileLocked: Bool { locked && finished }

    public init() {}

    /// True when this tick's last lock-type event ends the lock: an unlock, or coming back to this session
    /// (fast user switching, or an unlock event that never arrived).
    public static func unlocks(_ events: [AwayEvent]) -> Bool {
        events.last { [.lock, .unlock, .sessionActive].contains($0.kind) }.map { $0.kind != .lock } ?? false
    }

    public mutating func screenLocked() { locked = true }

    public mutating func breakEnded(_ outcome: BreakOutcome) {
        if locked, outcome == .taken { finished = true }
    }

    /// The note to show now, once per lock.
    public mutating func screenUnlocked() -> String? {
        defer { locked = false; finished = false }
        return locked && finished ? Self.text : nil
    }
}
