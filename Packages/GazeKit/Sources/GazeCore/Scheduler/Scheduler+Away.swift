import Foundation

/// The latest away period, for the menu's "Last away 7m: counted as break" and its undo.
public struct AwayRecord: Equatable, Sendable, Codable {
    public var duration: TimeInterval
    public var credited: BreakKind?
    public var undoable: Bool
    public init(duration: TimeInterval, credited: BreakKind?, undoable: Bool) {
        self.duration = duration; self.credited = credited; self.undoable = undoable
    }
}

extension Scheduler {
    /// Rule 1: a tick gap longer than this is a sleep, hang or timer drift.
    public static let maxTickGap: TimeInterval = 5

    /// Tracks away periods (spec §6 rules 1, 2, 13). Returns the work seconds this tick earns
    /// and the effects of a return (credited natural break).
    mutating func observeAway(_ input: TickInput, prev: TimeInterval) -> (work: TimeInterval, fx: [Effect]) {
        let delta = max(0, input.mono - prev)
        var returnAt: TimeInterval?
        for event in input.activity.events {
            if let start = event.kind.endsAway {
                // Unlocked and in this session: no other condition can still hold, even if its end event was lost.
                if event.kind == .unlock || event.kind == .sessionActive { awayConditions = [] }
                else { awayConditions.remove(start) }
                returnAt = max(returnAt ?? event.mono, event.mono)
            } else {
                awayConditions.insert(event.kind)
                beginAway(at: event.mono, prev: prev) // sleep keeps an earlier backdated idle start
            }
        }
        let a = input.activity
        // Watching video or in a meeting: no input is not rest.
        let watching = a.softReasons.union(a.hardReasons).contains(where: \.keepsPresent)
        let idleAway = !watching && a.idleSeconds >= settings.idleThreshold
        if idleAway { beginAway(at: input.mono - a.idleSeconds, prev: prev) }

        guard let start = awayStart else {
            // A gap with no sleep event: the user was away at most for their idle time.
            guard delta > Self.maxTickGap else { return (delta, []) }
            let away = watching ? 0 : min(delta, a.idleSeconds)
            if away > 0 { notePlannedAway(from: input.mono - away, to: input.mono, input) }
            if away >= settings.shortBreak { return (0, endAway(naturalAway(from: input.mono - away, to: input.mono, input))) }
            return (delta - away, [])
        }
        if idleAway || !awayConditions.isEmpty {
            return (min(max(start - prev, 0), delta), []) // work before a mid-tick lock still counts
        }
        awayStart = nil
        let end = returnAt ?? input.mono
        notePlannedAway(from: start, to: end, input)
        // shortcut: work between the return and this tick (under 1 s) is dropped.
        return (0, endAway(naturalAway(from: start, to: end, input)))
    }

    /// Starts (or backdates) the away at `t`, removing work already counted after it.
    mutating func beginAway(at t: TimeInterval, prev: TimeInterval) {
        let t = max(t, awayFloor)
        let counted = min(awayStart ?? prev, prev) // work up to here was already added
        if accruesWork, t < counted {
            // shortcut: assumes the whole backdated window accrued work; wrong if a pause or hold-off sits inside it.
            activeWork = max(0, activeWork - (counted - t))
            sessionWork = max(0, sessionWork - (counted - t)) // bounded by itself, so it can't stay over-counted
        }
        awayStart = min(awayStart ?? t, t)
    }

    /// Rule 13: away (lock or idle) that began during a break only counts from the break's end.
    mutating func markBreakEnd(_ end: TimeInterval) {
        awayFloor = end
        awayStart = awayStart.map { max($0, end) }
    }

    /// Credits a natural break for an away of `a` seconds (rule 2) and resumes work with the 15 s floor.
    mutating func endAway(_ a: TimeInterval) -> [Effect] {
        switch state {
        case .onBreak, .stopped, .safeMode, .outsideOfficeHours: return [] // rule 13: a break in progress is not away
        default: break
        }
        let kind: BreakKind? = if let long = settings.longBreak, a >= long { .long }
            else if a >= settings.shortBreak { .short } else { nil }
        var fx: [Effect] = []
        if let kind { // only credited aways are recorded, so a short lock can't wipe out the undo
            lastAway = AwayRecord(duration: a, credited: kind, undoable: true)
            let (session, target) = (sessionWork, sessionTarget)
            let ended = endSession()
            preCredit = (activeWork, dueAtWork, cycleCount, snoozesUsed, session, target, !ended.isEmpty)
            cycleCount = kind == .long ? 0 : min(cycleCount + 1, settings.longEvery) // a pending long stays next
            resetWork()
            fx = ended + [.record(.naturalBreak(kind, a)), .persist]
            if case .deferred = state { state = .working } // the due break was just credited
            if case .holdingOff = state { state = .working }
        }
        return isWorkPhase ? fx + resumeWork() : fx
    }

    /// "That wasn't a break": restores the work timer and counter from before the credit.
    mutating func undoLastAway() -> [Effect] {
        guard lastAway?.undoable == true, let p = preCredit else { return [] }
        (activeWork, dueAtWork, cycleCount, snoozesUsed) = (p.work, p.due, p.cycle, p.snoozes)
        (sessionWork, sessionTarget) = (p.session, p.target)
        let undone = lastAway?.duration
        lastAway?.undoable = false
        preCredit = nil
        return [.record(.naturalBreakUndone(removesSession: p.endedSession, duration: undone)), .persist] + (isWorkPhase ? resumeWork() : [])
    }
}

extension AwayEvent.Kind {
    /// For an event that ends an away, the start event it cancels; nil for start events.
    var endsAway: AwayEvent.Kind? {
        switch self {
        case .unlock: .lock
        case .didWake: .willSleep
        case .screensWake: .screensSleep
        case .sessionActive: .sessionResign
        case .screensaverStop: .screensaverStart
        case .lock, .willSleep, .screensSleep, .sessionResign, .screensaverStart: nil
        }
    }
}

extension PauseReason {
    /// Rule 2 exception: idle input during these is watching, not resting.
    var keepsPresent: Bool {
        switch self {
        case .video, .meeting, .camera: true
        default: false
        }
    }
}
