import Foundation

/// Pure, tick-driven break scheduler (spec §6). Feed it `TickInput` at 1 Hz and commands; it returns `[Effect]`.
/// Stored fields are internal, not private, so the `Scheduler+*.swift` extensions can reach them.
public struct Scheduler: Sendable {
    /// Rule 3: a missed warning lead still gets at least this much warning.
    static let minWarning: TimeInterval = 15

    public internal(set) var state: SchedulerState // internal: the Scheduler+*.swift extensions set it
    var settings: GazeSettings
    let calendar: Calendar
    var dueAtWork: TimeInterval // active-work seconds at which the next break is due
    var activeWork: TimeInterval = 0
    /// Effects of crediting the downtime at launch (`.creditAway`); the app runs them once, before the first tick.
    public internal(set) var launchEffects: [Effect] = []
    /// Hands the launch effects over once, so a later read can't run (and record) them again.
    public mutating func consumeLaunchEffects() -> [Effect] { defer { launchEffects = [] }; return launchEffects }
    var sessionWork: TimeInterval = 0 // grows like activeWork; reset only where `.sessionEnded` is emitted (Decision 6)
    /// The session in progress, for the Screen Score.
    public var ongoingSession: Session { Session(duration: sessionWork, target: sessionTarget ?? settings.workInterval) }
    var sessionTarget: TimeInterval? // the work interval when the session's first work was counted
    var cycleCount = 0 // short breaks (taken or skipped) since the last long break
    var snoozesUsed = 0
    /// Breaks skipped before they started, on `day` (a `dayKey`); counted against `settings.skipAheadLimit`.
    var skipsAhead: (day: String, count: Int) = ("", 0)
    var lastMono: TimeInterval
    var pauseEndMono: TimeInterval? // timed pauses expire on monotonic time; `paused(until:)` is for display
    // Away (rules 1, 2, 13): see Scheduler+Away.swift
    public internal(set) var lastAway: AwayRecord?
    var awayStart: TimeInterval? // mono time the current away began; nil when present
    /// True while the user is away (reminders stop counting).
    public var isAway: Bool { awayStart != nil }
    var awayConditions: Set<AwayEvent.Kind> = [] // start events (lock, sleep, ...) not yet ended
    var awayFloor: TimeInterval = -.infinity // away never starts before the last break ended (rule 13)
    var preCredit: (work: TimeInterval, due: TimeInterval, cycle: Int, snoozes: Int,
                    session: TimeInterval, target: TimeInterval?, endedSession: Bool)? // for undoLastAway
    // Smart Pause and hold-off (rules 4, 5): see Scheduler+SmartPause.swift
    var hardReasons: Set<PauseReason> = [] // as of the last tick
    var reasonsSeen = false // before the first tick, a call already on (at launch or restore) is not a call starting
    var softReasons: Set<PauseReason> = []
    var holdOffActive = false
    var softClock: TimeInterval = 0
    var softExhausted = false
    var cooldownElapsed: TimeInterval? // nil while a reason is active
    var deferredSeconds: TimeInterval = 0 // the current deferral, recorded once it ends
    var holdOffElapsed: TimeInterval = 0
    var overtimeFrom: TimeInterval? // the due before the first deferral of this due break
    var lastNudge = 0 // overtime minutes last nudged
    var officeStartPending = false // the break in progress saw time outside office hours
    // Planned breaks (Decisions 2–4): see Scheduler+Planned.swift
    var plannedResolved: [String: String] = [:] // planned id → day key it was resolved on
    var plannedReason: PauseReason? // §6.6 suppression; folded into activeReasons, never into hardReasons
    var plannedRun: PlannedRun? // heads-up, hold-off or late pick-up of the current window
    var plannedOnBreak: UUID? // the planned break in progress
    var plannedWall: Date // wall time of the last tick
    var plannedAwaySpans: [Range<Date>] = [] // finished away periods in wall time, for windows
    var plannedCache: (day: Range<Date>, zone: TimeZone, occurrences: [PlannedOccurrence])? // reset when settings change

    public init(settings: GazeSettings, calendar: Calendar, now: TickInput) {
        self.settings = settings.validated()
        self.calendar = calendar
        self.state = .working
        self.dueAtWork = self.settings.workInterval
        self.lastMono = now.mono
        self.plannedWall = now.wall
    }

    public var secondsUntilDue: TimeInterval { max(0, dueAtWork - activeWork) }
    public var nextBreakKind: BreakKind {
        settings.longBreak != nil && cycleCount >= settings.longEvery ? .long : .short
    }
    public var activeWorkSeconds: TimeInterval { activeWork }
    public var snoozesRemaining: Int { max(0, settings.maxSnoozes - snoozesUsed) }
    /// Skips ahead left today; nil when there is no limit. "Today" is the day of the last tick.
    public var skipsAheadRemaining: Int? {
        settings.skipAheadLimit.map { max(0, $0 - (skipsAhead.day == dayKey(plannedWall, calendar: calendar) ? skipsAhead.count : 0)) }
    }

    public mutating func tick(_ input: TickInput) -> [Effect] {
        let prev = lastMono
        let delta = max(0, input.mono - lastMono)
        lastMono = input.mono
        let before = state
        let resolvedBefore = plannedResolved
        refreshPlannedCache(input.wall)
        let callStarted = observeReasons(input.activity)
        // Away is tracked in every state: a lock outside office hours still counts for planned breaks. It earns no work there.
        let (awayWork, awayFx) = observeAway(input, prev: prev)
        let work = state == .outsideOfficeHours ? 0 : awayWork
        plannedReason = suppressingPlanned(at: input.wall)
        var fx = awayFx
        switch state {
        case .working, .warning, .countdown:
            addWork(work)
            // A hang can jump past the whole warning window; still warn for at least 15 s.
            if delta > Self.maxTickGap { dueAtWork = max(dueAtWork, activeWork + Self.minWarning) }
            fx += updateWorkPhase()
        case .onBreak(var info):
            let breakEnd = prev + info.remaining
            info.remaining = max(0, info.remaining - delta)
            state = .onBreak(info)
            if info.remaining == 0 {
                fx += finishBreak(.taken, endedAt: breakEnd)
            } else if callStarted {
                fx += finishBreak(.endedByCall(taken: info.elapsed >= 0.5 * info.total))
            } else {
                fx.append(.updateBreak(info))
            }
        case .paused(let until):
            if let end = pauseEndMono { if input.mono >= end { fx = resumeWork() } }
            else if let until, input.wall >= until { fx = resumeWork() } // "until tomorrow" is wall-clock by spec
        case .deferred:
            addWork(work) // deferred time is still work: overtime
            fx += updateDeferral(delta)
        case .holdingOff:
            fx += updateHoldOff(delta)
        case .stopped, .outsideOfficeHours, .safeMode:
            break
        }
        fx += updatePlanned(input, delta: delta)
        fx += updateOfficeHours(input.wall)
        fx += flushDeferral()
        if state.phase != before.phase || plannedResolved != resolvedBefore { fx.append(.persist) }
        return fx
    }

    public mutating func handle(_ command: Command, at input: TickInput) -> [Effect] {
        let before = (state, dueAtWork, snoozesUsed, plannedResolved, skipsAhead.count)
        var fx: [Effect] = []
        switch command {
        case .startBreakNow:
            guard canStartBreak else { return [] }
            let kind = nextBreakKind
            fx = beginBreak(makeBreak(kind, total: length(of: kind), source: .ui), locks: true)
        case .startNextBreak(let source):
            guard canStartBreak else { return [] }
            let kind = nextBreakKind
            fx = beginBreak(makeBreak(kind, total: length(of: kind), source: source), locks: source == .ui)
        case .customBreak(let seconds, let source):
            guard canStartBreak else { return [] }
            let range: ClosedRange<TimeInterval> = switch source {
            case .schedule, .ui: 60...3600
            case .url, .intent: 60...1800
            case .demo: 5...60
            }
            fx = beginBreak(makeBreak(.custom, total: min(max(seconds, range.lowerBound), range.upperBound), source: source))
        case .snooze(let seconds):
            fx = snooze(seconds)
        case .skip:
            guard skipAvailable else { return [] }
            fx = isOnBreak ? finishBreak(.skipped) : skipNextBreak(wall: input.wall)
        case .endEarly:
            guard case .onBreak(let info) = state, let at = info.endEarlyAt, info.elapsed >= at else { return [] }
            fx = finishBreak(.endedEarly)
        case .emergencyExit:
            guard case .onBreak = state else { return [] }
            fx = finishBreak(.emergency)
        case .pause(let duration):
            switch state {
            case .working, .warning, .countdown, .paused, .deferred, .holdingOff: break
            default: return []
            }
            fx = dismissWarning() + clearPlannedRun()
            state = .paused(until: pauseEnd(duration, from: input.wall))
            if case .minutes(let m) = duration { pauseEndMono = input.mono + TimeInterval(m) * 60 } else { pauseEndMono = nil }
        case .resume where state == .safeMode, .start:
            guard state == .stopped || state == .safeMode else { return [] }
            resetWork()
            state = .working
        case .resume:
            guard case .paused = state else { return [] }
            fx = resumeWork()
        case .stop, .enterSafeMode:
            if case .onBreak = state { fx = finishBreak(.skipped, thenWork: false) } else { fx = dismissWarning() }
            fx += clearPlannedRun()
            state = command.isSafeMode ? .safeMode : .stopped
        case .undoLastAway:
            fx = undoLastAway()
        case .plannedStart, .plannedSnooze, .plannedSkipToday:
            fx = handlePlanned(command, at: input)
        }
        fx += flushDeferral()
        if (state, dueAtWork, snoozesUsed, plannedResolved, skipsAhead.count) != before { fx.append(.persist) }
        return fx
    }

    /// `unclamped` is for the Debug menu's short timers only (work 30 s is below the 60 s floor).
    @discardableResult
    public mutating func apply(settings: GazeSettings, at input: TickInput, unclamped: Bool = false) -> [Effect] {
        let new = unclamped ? settings : settings.validated()
        let change = new.workInterval - self.settings.workInterval
        let oldLeft = secondsUntilDue
        dueAtWork += change // keeps snooze and minimum-warning offsets
        self.settings = new
        plannedCache = nil
        plannedReason = suppressingPlanned(at: plannedWall) // planned breaks are re-read from settings on every tick
        // A break in progress is left alone; the next session uses the new interval anyway.
        // Unrelated edits (a sound toggle mid-countdown) must not restart the warning.
        guard isWorkPhase, change != 0 else { return [] }
        // A shorter interval gets the 15 s floor, but never more time than was already left.
        if change < 0 { dueAtWork = max(dueAtWork, activeWork + min(Self.minWarning, oldLeft)) }
        return updateWorkPhase()
    }

    // MARK: - Work phase

    var isWorkPhase: Bool {
        switch state {
        case .working, .warning, .countdown: true
        default: false
        }
    }

    /// Deferred time is still work (overtime).
    var accruesWork: Bool { if case .deferred = state { true } else { isWorkPhase } }

    /// An explicit break request overrides Smart Pause and hold-off.
    var canStartBreak: Bool { accruesWork || state == .holdingOff }

    /// Moves between working / warning / countdown / break from the time left (rule 3).
    mutating func updateWorkPhase() -> [Effect] {
        if awayStart != nil { // rule 2: nothing shows while away; the due waits for the return
            let fx = dismissWarning()
            state = .working
            return fx
        }
        let left = secondsUntilDue
        let n = Int(left.rounded(.up))
        let kind = nextBreakKind
        if left <= settings.warnLead, !activeReasons.isEmpty { return enterDeferral() }
        if left <= 0 {
            if holdOffActive, settings.holdOffCap > 0 { return enterHoldOff() }
            return beginBreak(makeBreak(kind, total: length(of: kind), source: .schedule), locks: true)
        }
        if left <= settings.countdownLead {
            state = .countdown(n)
            return [.showCountdown(n, kind)]
        }
        if left <= settings.warnLead {
            let was = state
            state = .warning(secondsLeft: n)
            switch was {
            case .working: return [.showToast(kind, secondsLeft: n), .playSound(.headsUp)]
            case .countdown: return [.hideCountdown] // only when the due moved later (apply)
            default: return []
            }
        }
        let fx = dismissWarning()
        state = .working
        return fx
    }

    /// Back to work after a pause (or similar), with at least `minWarning` before the break.
    mutating func resumeWork() -> [Effect] {
        dueAtWork = max(dueAtWork, activeWork + Self.minWarning)
        pauseEndMono = nil
        state = .working
        return updateWorkPhase()
    }

    mutating func addWork(_ seconds: TimeInterval) {
        guard seconds > 0 else { return }
        activeWork += seconds
        sessionWork += seconds
        if sessionTarget == nil { sessionTarget = settings.workInterval }
    }

    /// A credited break ends the session. Nothing is emitted for an empty one, so one away never yields two.
    mutating func endSession() -> [Effect] {
        defer { sessionWork = 0; sessionTarget = nil }
        guard sessionWork > 0 else { return [] }
        return [.record(.sessionEnded(duration: sessionWork, target: sessionTarget ?? settings.workInterval))]
    }

    mutating func resetWork() {
        activeWork = 0
        dueAtWork = settings.workInterval
        snoozesUsed = 0
        resetSmartPause()
    }

    func dismissWarning() -> [Effect] {
        switch state {
        case .warning: [.hideToast]
        case .countdown: [.hideToast, .hideCountdown]
        case .holdingOff: [.hideCountdown] // the hold-off message is in the cursor pill
        default: []
        }
    }

    // MARK: - Skip

    var isOnBreak: Bool { if case .onBreak = state { true } else { false } }

    /// The menu's Skip: the break in progress if its policy allows, else the next break (never in Hardcore).
    public var skipAvailable: Bool {
        switch state {
        case .onBreak(let info): canSkip(info)
        case .working, .warning, .countdown, .deferred, .holdingOff: settings.difficulty != .hardcore && skipsAheadRemaining != 0
        default: false
        }
    }

    /// Skips the coming break as if it had started and been skipped: recorded, cycle advanced, a fresh interval.
    mutating func skipNextBreak(wall: Date) -> [Effect] {
        let kind = nextBreakKind
        let today = dayKey(wall, calendar: calendar) // the command's time: no tick may have run since midnight or a wake
        skipsAhead = (today, (skipsAhead.day == today ? skipsAhead.count : 0) + 1)
        let fx = dismissWarning() + [.record(.breakEnded(kind, .skipped, 0))]
        markBreakEnd(lastMono)
        lastAway?.undoable = false
        preCredit = nil
        if kind == .long { cycleCount = 0 } else { cycleCount += 1 }
        resetWork()
        state = .working
        return fx + updateWorkPhase()
    }

    // MARK: - Snooze (rule 7)

    mutating func snooze(_ seconds: TimeInterval) -> [Effect] {
        guard snoozesUsed < settings.maxSnoozes else { return [] }
        let seconds = max(seconds, 60)
        var fx: [Effect] = []
        switch state {
        case .warning, .countdown, .deferred, .holdingOff:
            fx = dismissWarning()
        case .working where !settings.snoozeOnlyDuringWarning:
            break
        case .onBreak(let info) where info.snoozable && !settings.snoozeOnlyDuringWarning:
            // No stats and no cycle advance: the same break comes back.
            markBreakEnd(lastMono)
            fx = [.endBreak(.snoozed), .playSound(.breakEnd)]
        default:
            return []
        }
        fx.append(.record(.snoozed))
        snoozesUsed += 1
        resetSmartPause()
        dueAtWork = max(dueAtWork, activeWork) + seconds
        state = .working
        return fx + updateWorkPhase()
    }

    // MARK: - Breaks (rules 6, 8)

    func length(of kind: BreakKind) -> TimeInterval {
        kind == .long ? settings.longBreak ?? settings.shortBreak : settings.shortBreak
    }

    func makeBreak(_ kind: BreakKind, total: TimeInterval, source: BreakSource) -> BreakInfo {
        // Start now (.ui) is the scheduled break brought forward, so it gets the difficulty's policy; custom, URL and intent breaks stay skippable.
        let regular = kind == .short || kind == .long
        let skip: SkipPolicy = switch settings.difficulty {
        case .casual: .anytime
        case .balanced: .after(5)
        case .hardcore: regular && (source == .schedule || source == .ui) ? .none : .after(5)
        }
        return BreakInfo(kind: kind, total: total, remaining: total, skip: skip,
                         endEarlyAt: skip == .none ? nil : 0.8 * total,
                         snoozable: source == .schedule && regular && settings.difficulty != .hardcore
                             && !settings.snoozeOnlyDuringWarning && snoozesRemaining > 0)
    }

    func canSkip(_ info: BreakInfo) -> Bool {
        switch info.skip {
        case .anytime: true
        case .after(let s): info.elapsed >= s
        case .none: false
        }
    }

    /// `locks`: the caller started a scheduled or UI break; the setting and the kind decide the rest.
    mutating func beginBreak(_ info: BreakInfo, locks: Bool = false) -> [Effect] {
        let fx = dismissWarning()
        officeStartPending = state == .outsideOfficeHours
        state = .onBreak(info)
        let lock = locks && (settings.lockOnBreak == .all ? [.short, .long].contains(info.kind) : settings.lockOnBreak == .longOnly && info.kind == .long)
        return fx + flushDeferral() + [.startBreak(info)] + (lock ? [.lockScreen] : []) + [.playSound(.breakStart)]
    }

    /// Ends the break. With `thenWork` false the caller sets the next state itself (stop, safe mode).
    /// `endedAt` defaults to the last tick, for breaks ended by a command.
    mutating func finishBreak(_ outcome: BreakOutcome, thenWork: Bool = true, endedAt: TimeInterval? = nil) -> [Effect] {
        guard case .onBreak(let info) = state else { return [] }
        defer { officeStartPending = false }
        markBreakEnd(endedAt ?? lastMono)
        var fx: [Effect] = [.endBreak(outcome), .playSound(.breakEnd), .record(.breakEnded(info.kind, outcome, info.elapsed))]
        lastAway?.undoable = false // undo would now rewind past this break
        preCredit = nil
        switch info.kind {
        case .short: cycleCount += 1; resetWork() // skipped breaks advance the counter too
        case .long: cycleCount = 0; resetWork()
        case .custom: if outcome.isCredited && info.total >= settings.shortBreak { resetWork(); fx += endSession() } // a 5 s preview doesn't count
        case .planned: fx += endPlannedBreak(outcome, total: info.total)
        }
        if info.kind != .custom && info.kind != .planned && outcome.isCredited { fx += endSession() }
        let inside = settings.officeHours.contains(plannedWall, calendar: calendar)
        // A planned break can run outside office hours (Decision 2): it returns there, not to work.
        if info.kind == .planned, thenWork, !inside {
            state = .outsideOfficeHours
            return fx
        }
        // Office hours began during the break: start the day as if the break had ended outside them.
        if thenWork, officeStartPending, inside {
            startOfficeDay()
            state = .working
            return fx
        }
        // resumeWork: an uncredited custom break keeps the old due, which may need the 15 s minimum.
        return thenWork ? fx + resumeWork() : fx
    }

    // MARK: - Pause (rule 10)

    func pauseEnd(_ duration: PauseDuration, from wall: Date) -> Date? {
        switch duration {
        case .minutes(let m): wall.addingTimeInterval(TimeInterval(m) * 60)
        case .indefinitely: nil
        case .untilTomorrow: pauseUntilTomorrow(now: wall, settings: settings, calendar: calendar)
        }
    }
}

extension BreakOutcome {
    var isCredited: Bool {
        switch self {
        case .taken, .endedEarly, .endedByCall(taken: true): true
        case .skipped, .endedByCall(taken: false), .emergency, .snoozed: false
        }
    }
}

extension Command {
    fileprivate var isSafeMode: Bool { if case .enterSafeMode = self { true } else { false } }
}

extension SchedulerState {
    /// The state without its payload, so per-second updates don't count as transitions.
    public var phase: String {
        switch self {
        case .stopped: "stopped"
        case .working: "working"
        case .warning: "warning"
        case .countdown: "countdown"
        case .holdingOff: "holdingOff"
        case .onBreak: "onBreak"
        case .deferred: "deferred"
        case .paused: "paused"
        case .outsideOfficeHours: "outsideOfficeHours"
        case .safeMode: "safeMode"
        }
    }
}
