import Foundation

public struct Session: Codable, Equatable, Sendable {
    public var duration: TimeInterval
    public var target: TimeInterval
    public init(duration: TimeInterval, target: TimeInterval) { self.duration = duration; self.target = target }
}

/// One local day's rollup. Decision 6 defines what counts.
public struct DayStats: Codable, Equatable, Sendable {
    public var screenTime: TimeInterval = 0, activeWork: TimeInterval = 0, deferredSeconds: TimeInterval = 0
    /// Seconds on breaks of every kind (ended breaks and natural breaks).
    public var breakTime: TimeInterval = 0
    public var taken = 0, skipped = 0, natural = 0, plannedTaken = 0, plannedSkipped = 0, emergency = 0, snoozes = 0
    public var sessions: [Session] = []
    public var apps: [String: TimeInterval] = [:] // bundle id → seconds
    public var sites: [String: [String: TimeInterval]] = [:] // browser bundle id → domain → seconds

    public init() {}

    /// Older rollups may lack fields added later.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func d(_ k: CodingKeys) throws -> TimeInterval { try c.decodeIfPresent(TimeInterval.self, forKey: k) ?? 0 }
        func i(_ k: CodingKeys) throws -> Int { try c.decodeIfPresent(Int.self, forKey: k) ?? 0 }
        screenTime = try d(.screenTime); activeWork = try d(.activeWork); deferredSeconds = try d(.deferredSeconds); breakTime = try d(.breakTime)
        taken = try i(.taken); skipped = try i(.skipped); natural = try i(.natural)
        plannedTaken = try i(.plannedTaken); plannedSkipped = try i(.plannedSkipped)
        emergency = try i(.emergency); snoozes = try i(.snoozes)
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        apps = try c.decodeIfPresent([String: TimeInterval].self, forKey: .apps) ?? [:]
        sites = try c.decodeIfPresent([String: [String: TimeInterval]].self, forKey: .sites) ?? [:]
    }

    /// Adherence mapping (Decision 6). Planned breaks count only through `.planned`, except that an emergency exit
    /// from one still bumps `emergency`.
    public mutating func apply(_ event: StatsEvent) {
        switch event {
        case .breakEnded(let kind, let outcome, let elapsed):
            breakTime += max(elapsed, 0)
            if outcome == .emergency { emergency += 1 }
            guard kind == .short || kind == .long else { return }
            switch outcome {
            case .taken, .endedEarly, .endedByCall: taken += 1
            case .skipped, .emergency: skipped += 1
            case .snoozed: break
            }
        case .naturalBreak(_, let seconds): natural += 1; breakTime += max(seconds, 0)
        case .deferred(let s): deferredSeconds += s
        case .planned(_, let outcome):
            switch outcome {
            case .taken, .autoCompleted: plannedTaken += 1
            case .skipped: plannedSkipped += 1
            }
        case .sessionEnded(let duration, let target): sessions.append(Session(duration: duration, target: target))
        case .snoozed: snoozes += 1
        case .naturalBreakUndone(let removesSession, let seconds):
            natural = max(0, natural - 1)
            breakTime = max(0, breakTime - (seconds ?? 0))
            if removesSession, !sessions.isEmpty { sessions.removeLast() }
        }
    }
}

/// The stats day: the local calendar day, `yyyy-MM-dd`.
public func dayKey(_ date: Date, calendar: Calendar) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}
