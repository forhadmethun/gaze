import Foundation

/// What survives a relaunch (spec §6 rule 11). `pausedUntil` is wall time for every timed pause.
public struct SchedulerSnapshot: Codable, Equatable, Sendable {
    public var stateTag: String // SchedulerState.phase
    public var activeWork: TimeInterval
    public var dueAtWork: TimeInterval
    public var cycleCount: Int
    public var snoozesUsed: Int
    public var breakInfo: BreakInfo?
    public var breakElapsed: TimeInterval?
    public var pausedUntil: Date?
    public var savedAt: Date
    /// Planned break id → `yyyy-MM-dd` day it was resolved on (taken, auto-completed, skipped or started).
    public var plannedResolved: [String: String]?
    /// The session in progress (Decision 6); absent in older files.
    public var sessionWork: TimeInterval?
    public var sessionTarget: TimeInterval?
    /// The planned break in progress, so a quit during it still records its outcome; absent in older files.
    public var plannedOnBreak: UUID?
    /// Breaks skipped before they started that day; absent in older files.
    public var skipsAheadDay: String?
    public var skipsAhead: Int?
    public init(stateTag: String, activeWork: TimeInterval, dueAtWork: TimeInterval, cycleCount: Int, snoozesUsed: Int,
                breakInfo: BreakInfo?, breakElapsed: TimeInterval?, pausedUntil: Date?, savedAt: Date,
                plannedResolved: [String: String]? = nil, sessionWork: TimeInterval? = nil, sessionTarget: TimeInterval? = nil,
                plannedOnBreak: UUID? = nil, skipsAheadDay: String? = nil, skipsAhead: Int? = nil) {
        self.stateTag = stateTag; self.activeWork = activeWork; self.dueAtWork = dueAtWork
        self.cycleCount = cycleCount; self.snoozesUsed = snoozesUsed; self.breakInfo = breakInfo
        self.breakElapsed = breakElapsed; self.pausedUntil = pausedUntil; self.savedAt = savedAt
        self.plannedResolved = plannedResolved; self.sessionWork = sessionWork; self.sessionTarget = sessionTarget
        self.plannedOnBreak = plannedOnBreak; self.skipsAheadDay = skipsAheadDay; self.skipsAhead = skipsAhead
    }

    /// Only the core fields are required, so an added or dropped field never sends the file to `.bad`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stateTag = try c.decode(String.self, forKey: .stateTag)
        activeWork = try c.decode(TimeInterval.self, forKey: .activeWork)
        dueAtWork = try c.decode(TimeInterval.self, forKey: .dueAtWork)
        savedAt = try c.decode(Date.self, forKey: .savedAt)
        cycleCount = try c.decodeIfPresent(Int.self, forKey: .cycleCount) ?? 0
        snoozesUsed = try c.decodeIfPresent(Int.self, forKey: .snoozesUsed) ?? 0
        breakInfo = try c.decodeIfPresent(BreakInfo.self, forKey: .breakInfo)
        breakElapsed = try c.decodeIfPresent(TimeInterval.self, forKey: .breakElapsed)
        pausedUntil = try c.decodeIfPresent(Date.self, forKey: .pausedUntil)
        plannedResolved = try c.decodeIfPresent([String: String].self, forKey: .plannedResolved)
        sessionWork = try c.decodeIfPresent(TimeInterval.self, forKey: .sessionWork)
        sessionTarget = try c.decodeIfPresent(TimeInterval.self, forKey: .sessionTarget)
        plannedOnBreak = try c.decodeIfPresent(UUID.self, forKey: .plannedOnBreak)
        skipsAheadDay = try c.decodeIfPresent(String.self, forKey: .skipsAheadDay)
        skipsAhead = try c.decodeIfPresent(Int.self, forKey: .skipsAhead)
    }
}

public struct StoredState: Codable, Equatable, Sendable {
    public var snapshot: SchedulerSnapshot
    public var cleanExit: Bool
    public var uncleanExits: [Date]
    public init(snapshot: SchedulerSnapshot, cleanExit: Bool, uncleanExits: [Date]) {
        self.snapshot = snapshot; self.cleanExit = cleanExit; self.uncleanExits = uncleanExits
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try c.decode(SchedulerSnapshot.self, forKey: .snapshot)
        cleanExit = try c.decodeIfPresent(Bool.self, forKey: .cleanExit) ?? false
        uncleanExits = try c.decodeIfPresent([Date].self, forKey: .uncleanExits) ?? []
    }
}

public final class StateStore: Sendable {
    private let fileURL: URL

    public init(directory: URL) { fileURL = directory.appending(path: "state.json") }

    /// Nil on a missing file. A corrupt file is kept as `state.json.bad-<unix>` and nil returned.
    public func load() -> StoredState? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        do {
            return try JSONDecoder().decode(StoredState.self, from: data)
        } catch {
            let bad = fileURL.deletingLastPathComponent()
                .appending(path: "state.json.bad-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.moveItem(at: fileURL, to: bad)
            return nil
        }
    }

    public func save(_ s: StoredState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(s).write(to: fileURL, options: .atomic)
    }
}
