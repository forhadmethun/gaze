import Foundation

/// How the scheduler starts, from the last stored state (spec §6 rule 11).
public enum LaunchDecision: Equatable, Sendable {
    case fresh
    case restore(SchedulerSnapshot)
    /// The snapshot is restored first, then the downtime is credited as an away (rule 2).
    case creditAway(SchedulerSnapshot, away: TimeInterval)
    /// A fresh full interval. The scheduler's launch effects record the break (from the stored snapshot) with this outcome.
    case abandonBreak(SchedulerSnapshot, BreakOutcome)
    case safeMode
}

/// The app saves the snapshot at least this often while running.
public let snapshotInterval: TimeInterval = 30

/// Unclean exits count toward the crash-loop guard for this long.
let uncleanExitWindow: TimeInterval = 300

/// Decides the launch and returns the unclean exits to store: the last 5 min, plus this launch when the last exit was unclean.
public func decideLaunch(stored: StoredState?, now: Date, shortBreak: TimeInterval) -> (LaunchDecision, uncleanExits: [Date]) {
    guard let stored else { return (.fresh, []) }
    var exits = stored.uncleanExits.filter { (0...uncleanExitWindow).contains(now.timeIntervalSince($0)) } // future-dated: wall clock moved back
    if !stored.cleanExit { exits.append(now) }
    if exits.count >= 2, !stored.cleanExit { return (.safeMode, exits) }
    let s = stored.snapshot
    // A break is never restored, even after a clean exit (quitting during a break ends it).
    if s.stateTag == "onBreak" || (!stored.cleanExit && ["warning", "countdown", "holdingOff"].contains(s.stateTag)) {
        let taken = s.breakInfo.map { (s.breakElapsed ?? $0.elapsed) >= 0.5 * $0.total } ?? false
        return (.abandonBreak(s, taken ? .taken : .skipped), exits)
    }
    // After a crash the snapshot may be up to one save interval stale, and that time may have been work.
    let downtime = now.timeIntervalSince(s.savedAt) - (stored.cleanExit ? 0 : snapshotInterval)
    return (downtime >= shortBreak ? .creditAway(s, away: downtime) : .restore(s), exits)
}

extension Scheduler {
    /// Takes the persistent part of the state. Timed pauses are stored as wall deadlines.
    public func snapshot(wall: Date) -> SchedulerSnapshot {
        var info: BreakInfo?
        var paused: Date?
        switch state {
        case .onBreak(let i): info = i
        case .paused(let until): paused = pauseEndMono.map { wall.addingTimeInterval($0 - lastMono) } ?? until
        default: break
        }
        return SchedulerSnapshot(stateTag: state.phase, activeWork: activeWork, dueAtWork: dueAtWork, cycleCount: cycleCount,
                                 snoozesUsed: snoozesUsed, breakInfo: info, breakElapsed: info?.elapsed,
                                 pausedUntil: paused, savedAt: wall, plannedResolved: plannedResolved,
                                 sessionWork: sessionWork, sessionTarget: sessionTarget, plannedOnBreak: plannedOnBreak,
                                 skipsAheadDay: skipsAhead.day, skipsAhead: skipsAhead.count)
    }

    /// Starts from a launch decision. Emits nothing; the first tick shows whatever the restored state needs.
    /// `plannedResolved` comes from the stored snapshot separately: `.abandonBreak` carries none, and a started
    /// planned break is already in it, so an abandoned one stays resolved for its day.
    /// `stored` is the stored snapshot, if any: safe mode carries none, but its planned and skip-ahead days must survive.
    public init(settings: GazeSettings, calendar: Calendar, now: TickInput, launch: LaunchDecision,
                stored: SchedulerSnapshot? = nil) {
        self.init(settings: settings, calendar: calendar, now: now)
        plannedResolved = stored?.plannedResolved ?? [:]
        skipsAhead = (stored?.skipsAheadDay ?? "", stored?.skipsAhead ?? 0)
        switch launch {
        case .fresh: break
        case .abandonBreak(let s, let outcome): launchEffects = abandon(s, outcome)
        case .safeMode: state = .safeMode
        case .restore(let s): restore(s, wall: now.wall)
        case .creditAway(let s, let away):
            restore(s, wall: now.wall)
            launchEffects = endAway(away)
            if isWorkPhase { state = .working } // no toast was shown, so let the first tick re-enter warning
        }
    }

    /// Records a break cut short by a quit. Decision 6: the session ends only if the recorded outcome is credited
    /// (half the break or more ran, so `.taken`); otherwise it carries on into the fresh interval.
    private mutating func abandon(_ s: SchedulerSnapshot, _ outcome: BreakOutcome) -> [Effect] {
        sessionWork = s.sessionWork ?? s.activeWork
        sessionTarget = s.sessionTarget ?? (sessionWork > 0 ? settings.workInterval : nil)
        skipsAhead = (s.skipsAheadDay ?? "", s.skipsAhead ?? 0)
        guard let info = s.breakInfo else { return [] } // a warning, countdown or hold-off: no break ran
        var fx: [Effect] = [.record(.breakEnded(info.kind, outcome, s.breakElapsed ?? info.elapsed))]
        if info.kind == .planned, let id = s.plannedOnBreak { fx.append(.record(.planned(id, outcome.isCredited ? .taken : .skipped))) }
        // Same crediting as finishBreak: a custom break shorter than a short break (a preview) doesn't count.
        if outcome.isCredited, info.kind != .custom || info.total >= settings.shortBreak { fx += endSession() }
        return fx
    }

    private mutating func restore(_ s: SchedulerSnapshot, wall: Date) {
        activeWork = s.activeWork
        sessionWork = s.sessionWork ?? s.activeWork // an older file: the session began with the work
        sessionTarget = s.sessionTarget ?? (sessionWork > 0 ? settings.workInterval : nil)
        dueAtWork = s.dueAtWork
        cycleCount = s.cycleCount
        snoozesUsed = s.snoozesUsed
        skipsAhead = (s.skipsAheadDay ?? "", s.skipsAhead ?? 0)
        switch s.stateTag {
        case "stopped": state = .stopped
        case "safeMode": state = .safeMode
        case "outsideOfficeHours": state = .outsideOfficeHours // the first tick re-checks the hours
        case "paused":
            // Wall deadline for both pause kinds: monotonic time does not carry over a relaunch.
            if let until = s.pausedUntil, until <= wall { restoreWorking() } else { state = .paused(until: s.pausedUntil) }
        case "onBreak": resetWork() // not reached via decideLaunch; a break is never restored
        default: restoreWorking() // working, warning, countdown, deferred, holding off: signals re-decide on the next tick
        }
    }

    private mutating func restoreWorking() {
        dueAtWork = max(dueAtWork, activeWork + Self.minWarning)
        state = .working
    }
}
