import Foundation

public struct ReminderContext: Sendable, Equatable {
    public var counting: Bool
    public var blocked: Bool
    public init(counting: Bool, blocked: Bool) { self.counting = counting; self.blocked = blocked }

    /// `hardReason` must be computed WITHOUT `.planned(name:)`: a planned deferral is a wait, not a call (Decision 1).
    public static func from(state: SchedulerState, away: Bool, hardReason: Bool) -> ReminderContext {
        switch state {
        case .working, .warning, .deferred:
            return ReminderContext(counting: !away, blocked: hardReason)
        case .countdown, .holdingOff, .onBreak:
            return ReminderContext(counting: !away, blocked: true)
        case .stopped, .paused, .outsideOfficeHours, .safeMode:
            return ReminderContext(counting: false, blocked: hardReason)
        }
    }
}

public struct ReminderAppearance: Equatable, Sendable {
    public var ids: [UUID]
    public var sound: SoundChoice?
    public init(ids: [UUID], sound: SoundChoice?) { self.ids = ids; self.sound = sound }
}

public struct ReminderClock: Sendable {
    private var reminders: [Reminder]
    private var resetAfterBreak: Bool
    private var combine: Bool
    private var elapsed: [UUID: TimeInterval] = [:]
    private var pending: Set<UUID> = []

    public init(settings: ReminderSettings) {
        reminders = settings.all; resetAfterBreak = settings.resetAfterBreak; combine = settings.combine
    }

    /// How soon a reminder must be due to join one that shows now: a minute, or a quarter of its interval if shorter.
    static func combineWindow(_ interval: TimeInterval) -> TimeInterval { min(60, interval / 4) }

    /// Keeps elapsed per id; new ids start at 0.
    public mutating func apply(_ settings: ReminderSettings) {
        reminders = settings.all; resetAfterBreak = settings.resetAfterBreak; combine = settings.combine
        let live = Set(reminders.map(\.id))
        elapsed = elapsed.filter { live.contains($0.key) }
        pending = pending.filter { id in reminders.contains { $0.id == id && $0.enabled } }
    }

    public mutating func tick(delta: TimeInterval, context: ReminderContext) -> ReminderAppearance? {
        if context.counting {
            for r in reminders where r.enabled {
                let e = (elapsed[r.id] ?? 0) + delta
                if e >= r.interval { elapsed[r.id] = 0; pending.insert(r.id) } else { elapsed[r.id] = e }
            }
        }
        guard !context.blocked else { return nil }
        var due = reminders.filter { $0.enabled && pending.contains($0.id) }
        pending = []
        guard !due.isEmpty else { return nil }
        if combine {
            for r in reminders where r.enabled && !due.contains(where: { $0.id == r.id })
            && r.interval - (elapsed[r.id] ?? 0) <= Self.combineWindow(r.interval) {
                elapsed[r.id] = 0 // shown early: its next one is a full interval from now
                due.append(r)
            }
            due = reminders.filter { r in due.contains { $0.id == r.id } } // keep display and sound priority order
        }
        let sound = due.map(\.sound).first { $0 != .none }
        return ReminderAppearance(ids: due.map(\.id), sound: sound)
    }

    public mutating func breakEnded() { if resetAfterBreak { elapsed = [:] } }

    public func elapsed(_ id: UUID) -> TimeInterval { elapsed[id] ?? 0 }
}
