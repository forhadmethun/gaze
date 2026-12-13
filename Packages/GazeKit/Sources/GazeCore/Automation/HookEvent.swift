import Foundation

public struct HookEvent: Equatable, Sendable {
    public var trigger: HookTrigger
    public var kind: BreakKind
    public var seconds: Int
    public var outcome: String?
    public init(trigger: HookTrigger, kind: BreakKind, seconds: Int, outcome: String?) {
        self.trigger = trigger; self.kind = kind; self.seconds = seconds; self.outcome = outcome
    }
}

extension HookTrigger {
    var eventName: String {
        switch self {
        case .breakStart: "break_start"
        case .breakEnd: "break_end"
        case .breakSkip: "break_skip"
        case .breakSnooze: "break_snooze"
        }
    }
}

extension BreakOutcome {
    var hookName: String {
        switch self {
        case .taken: "taken"
        case .skipped: "skipped"
        case .endedEarly: "ended_early"
        case .endedByCall: "ended_by_call"
        case .emergency: "emergency"
        case .snoozed: "snoozed"
        }
    }
}

/// Maps one effect batch to hook events. `before` is the scheduler state before the batch ran, which holds the ending break's info.
public func hookEvents(for effects: [Effect], state before: SchedulerState) -> [HookEvent] {
    var out: [HookEvent] = []
    var current: BreakInfo? = if case .onBreak(let i) = before { i } else { nil }
    var ended = false
    for fx in effects {
        switch fx {
        case .startBreak(let i):
            current = i
            out.append(HookEvent(trigger: .breakStart, kind: i.kind, seconds: Int(i.total), outcome: nil))
        case .endBreak(let o):
            ended = true
            guard let i = current else { continue } // no break to describe
            let e = HookEvent(trigger: .breakEnd, kind: i.kind, seconds: Int(i.total), outcome: o.hookName)
            if o == .skipped || o == .emergency { out.append(HookEvent(trigger: .breakSkip, kind: e.kind, seconds: e.seconds, outcome: e.outcome)) }
            out.append(e)
        case .record(.snoozed):
            out.append(HookEvent(trigger: .breakSnooze, kind: current?.kind ?? .short, seconds: 0, outcome: nil))
        default: break
        }
    }
    if !ended { // v1 "skip the next break" outside a break
        for case .record(.breakEnded(let kind, .skipped, _)) in effects {
            out.append(HookEvent(trigger: .breakSkip, kind: kind, seconds: 0, outcome: "skipped"))
        }
    }
    return out
}

public func hookEnvironment(_ e: HookEvent) -> [String: String] {
    var env = ["GAZE_EVENT": e.trigger.eventName, "GAZE_BREAK_KIND": e.kind.rawValue, "GAZE_BREAK_SECONDS": String(e.seconds)]
    if let o = e.outcome { env["GAZE_OUTCOME"] = o }
    return env
}

public extension HookAction {
    /// Whitespace-only text: there is nothing to run.
    var isBlank: Bool {
        switch self {
        case .shell(let t), .appleScript(let t), .shortcut(let t): t.allSatisfy(\.isWhitespace)
        }
    }
}

/// The command text goes to the interpreter as one argv element, never spliced into another string.
public func hookInvocation(_ action: HookAction, inputFile: URL) -> (executable: String, arguments: [String]) {
    switch action {
    case .shell(let c): ("/bin/zsh", ["-c", c])
    case .appleScript(let s): ("/usr/bin/osascript", ["-e", s])
    case .shortcut(let n): ("/usr/bin/shortcuts", ["run", n, "--input-path", inputFile.path])
    }
}

public enum HookLimits {
    public static let logBytes = 4096
    public static let timeout: TimeInterval = 30
    public static let killGrace: TimeInterval = 2
    public static let maxConcurrent = 4

    public static func truncate(_ data: Data) -> String {
        let s = String(decoding: data.prefix(logBytes), as: UTF8.self)
        return data.count > logBytes ? s + "…" : s
    }
}
