import Foundation

/// One day's window of a planned break, `[start, end)`. A window that crosses midnight belongs to its start day.
struct PlannedOccurrence: Equatable, Sendable {
    var plan: PlannedBreak
    var start: Date
    var end: Date
    var dayKey: String // yyyy-MM-dd of the start day
}

/// The planned heads-up and late pick-up. Kept out of `state`, which changes only when the break starts:
/// office hours and the regular due path would otherwise treat it as the regular break's warning.
enum PlannedPhase: Equatable, Sendable {
    case headsUp(Int) // seconds to start; the cursor countdown from `countdownLead`
    case holdingOff(TimeInterval) // elapsed
    case waiting(graceFrom: TimeInterval?) // blocked or in the grace; nil while a pause reason is active
    case prompt
    case snoozed(until: TimeInterval)
}

struct PlannedRun: Equatable, Sendable {
    var occurrence: PlannedOccurrence
    var phase: PlannedPhase
}

extension Scheduler {
    /// Decision 3: a late pick-up after a pause reason waits this long after the last reason ends.
    static let plannedGrace: TimeInterval = 120
    /// Decision 4: the regular break waits for a planned break starting within this long of its due time.
    static let plannedSuppression: TimeInterval = 600
    static let plannedSnoozeLength: TimeInterval = 300

    /// For the Quick Look panel: the next planned break not yet resolved whose window hasn't ended.
    public var nextPlanned: (name: String, start: Date)? {
        plannedOccurrences(around: plannedWall, days: -1...7)
            .first { !isResolved($0) && plannedWall < $0.end }
            .map { ($0.plan.name, $0.start) }
    }

    /// The kind the toast and cursor pill show.
    public var warningKind: BreakKind { plannedWarning == nil ? nextBreakKind : .planned }

    public var plannedWarning: (id: UUID, secondsLeft: Int, countdown: Bool, holdingOff: Bool)? {
        guard let run = plannedRun, !isOnBreak else { return nil } // a command-started break shows before the next tick clears the phase
        switch run.phase {
        case .headsUp(let n): return (run.occurrence.plan.id, n, Double(n) <= settings.countdownLead, false)
        case .holdingOff: return (run.occurrence.plan.id, 0, false, true)
        default: return nil
        }
    }

    // MARK: - Windows

    /// Enabled windows starting yesterday, today and tomorrow, sorted by start. Cached per local day: calendar math every tick is slow.
    /// Rebuilt when `wall` leaves the cached day (clock changes) or the calendar's time zone changes (`.autoupdatingCurrent`).
    func plannedOccurrences(around wall: Date) -> [PlannedOccurrence] {
        if let c = plannedCache, c.day.contains(wall), c.zone == calendar.timeZone { return c.occurrences }
        return plannedOccurrences(around: wall, days: -1...1)
    }

    mutating func refreshPlannedCache(_ wall: Date) {
        if let c = plannedCache, c.day.contains(wall), c.zone == calendar.timeZone { return }
        guard let day = calendar.dateInterval(of: .day, for: wall) else { plannedCache = nil; return }
        plannedCache = (day.start..<day.end, calendar.timeZone, plannedOccurrences(around: wall, days: -1...1))
    }

    func plannedOccurrences(around wall: Date, days: ClosedRange<Int>) -> [PlannedOccurrence] {
        let today = calendar.startOfDay(for: wall)
        var result: [PlannedOccurrence] = []
        for plan in settings.plannedBreaks where plan.enabled {
            for offset in days {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                      plan.days.contains(calendar.component(.weekday, from: day)),
                      let start = calendar.date(bySettingHour: plan.start.hour ?? 0, minute: plan.start.minute ?? 0, second: 0, of: day)
                else { continue }
                let c = calendar.dateComponents([.year, .month, .day], from: day)
                result.append(PlannedOccurrence(plan: plan, start: start, end: start + plan.duration,
                                                dayKey: String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)))
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    func isResolved(_ o: PlannedOccurrence) -> Bool { plannedResolved[o.plan.id.uuidString] == o.dayKey }

    /// Never moves a break's resolution back to an earlier day.
    mutating func markResolved(_ o: PlannedOccurrence) {
        let id = o.plan.id.uuidString
        if (plannedResolved[id] ?? "") < o.dayKey { plannedResolved[id] = o.dayKey }
    }

    /// §6.6: the regular break waits for an unresolved planned break starting within 10 min of its due time, until the window ends.
    func suppressingPlanned(at wall: Date) -> PauseReason? {
        let due = wall + secondsUntilDue
        return plannedOccurrences(around: wall)
            .first { !isResolved($0) && wall < $0.end && $0.start.timeIntervalSince(due) <= Self.plannedSuppression }
            .map { .planned(name: $0.plan.name) }
    }

    // MARK: - Away inside a window

    /// Called by `observeAway` when an away period ends; stored in wall time.
    mutating func notePlannedAway(from start: TimeInterval, to end: TimeInterval, _ input: TickInput) {
        let s = input.wall - (input.mono - start), e = input.wall - (input.mono - end)
        plannedAwaySpans.append(s..<max(s, e))
    }

    /// The part of an away `[start, end]` (mono) left for a natural break: an unresolved window it overlaps owns its share.
    /// A window that ended during the away and was away the whole time owns everything up to its end (it auto-completes);
    /// a window still open owns everything from its start (the late pick-up runs only what is still owed).
    func naturalAway(from start: TimeInterval, to end: TimeInterval, _ input: TickInput) -> TimeInterval {
        var s = start, e = end
        let mono = { (d: Date) in input.mono - input.wall.timeIntervalSince(d) }
        for o in plannedOccurrences(around: input.wall) where !isResolved(o) {
            let ws = mono(o.start), we = mono(o.end)
            guard ws < e, we > s else { continue }
            if we <= e { if awayInside(o, input) >= o.plan.duration { s = max(s, we) } } else { e = min(e, ws) }
        }
        return max(0, e - s)
    }

    /// Seconds of the window up to now that the user was away, the current away included.
    func awayInside(_ o: PlannedOccurrence, _ input: TickInput) -> TimeInterval {
        var spans = plannedAwaySpans
        if let a = awayStart { let s = input.wall - (input.mono - a); spans.append(s..<max(s, input.wall)) }
        let window = o.start..<max(o.start, min(o.end, input.wall))
        return spans.reduce(0) { sum, span in
            sum + max(0, min(span.upperBound, window.upperBound).timeIntervalSince(max(span.lowerBound, window.lowerBound)))
        }
    }

    // MARK: - Tick

    /// Decision 2: planned breaks run in every state except stopped, paused and safe mode.
    var plannedRuns: Bool {
        switch state {
        case .stopped, .paused, .safeMode: false
        default: true
        }
    }

    /// One tick, after the regular state machine. Returns the effects of planned phases and resolutions.
    mutating func updatePlanned(_ input: TickInput, delta: TimeInterval) -> [Effect] {
        let now = input.wall
        defer { plannedWall = now }
        if settings.plannedBreaks.isEmpty, plannedRun == nil { // the common case, kept cheap: ticks run for hours in tests
            if !plannedAwaySpans.isEmpty { plannedAwaySpans = [] }
            return []
        }
        plannedAwaySpans.removeAll { $0.upperBound < now - 4 * 3600 } // windows are at most 2 h long
        guard plannedRuns else {
            // A start passing while off is missed for the day: no late prompt on resume, no stats.
            for o in plannedOccurrences(around: now) where o.start <= now && now < o.end && !isResolved(o) { markResolved(o) }
            return clearPlannedRun()
        }
        var fx: [Effect] = []
        // Windows that ended since the last tick, never started: away the whole time is a taken break.
        for o in plannedOccurrences(around: now) where !isResolved(o) && o.end > plannedWall && o.end <= now {
            if plannedRun?.occurrence == o { fx += clearPlannedRun() }
            let auto = awayInside(o, input) >= o.plan.duration
            // The auto-complete owns the away so far: the return credits only away time after the window.
            if auto, awayStart != nil { markBreakEnd(input.mono - now.timeIntervalSince(o.end)) }
            fx += resolvePlanned(o, auto ? .autoCompleted : .skipped)
        }
        let target = plannedOccurrences(around: now)
            .first { !isResolved($0) && now >= $0.start - settings.warnLead && now < $0.end }
        if plannedRun?.occurrence != target { fx += clearPlannedRun() } // also an edited or disabled break
        if let target {
            if plannedRun == nil { plannedRun = PlannedRun(occurrence: target, phase: .waiting(graceFrom: -.infinity)) }
            fx += stepPlanned(input, delta: delta)
        }
        return fx + releaseRegular(at: now)
    }

    private mutating func stepPlanned(_ input: TickInput, delta: TimeInterval) -> [Effect] {
        guard var run = plannedRun else { return [] }
        let o = run.occurrence, now = input.wall
        let reasons = activeReasons.filter { !$0.isPlanned }
        let blocked = awayStart != nil || !reasons.isEmpty || isOnBreak // a regular break in progress
        let late = now >= o.start
        switch run.phase {
        case .headsUp:
            if blocked { return toWaiting(reasonActive: !reasons.isEmpty) }
            if late {
                // Slept or hung through the start: a late pick-up, never a break panel with no warning.
                if now.timeIntervalSince(o.start) > Self.maxTickGap { return toWaiting(reasonActive: !reasons.isEmpty) + stepPlanned(input, delta: delta) }
                if holdOffActive, settings.holdOffCap > 0 {
                    let fx = dismissPlanned()
                    plannedRun?.phase = .holdingOff(0)
                    return fx + [.showHoldOff]
                }
                return startPlanned(o, total: o.plan.duration)
            }
            return headsUp(o, now, entering: false)
        case .holdingOff(let elapsed):
            if blocked { return toWaiting(reasonActive: !reasons.isEmpty) }
            if holdOffActive, elapsed + delta < settings.holdOffCap { plannedRun?.phase = .holdingOff(elapsed + delta); return [] }
            return startPlanned(o, total: o.plan.duration)
        case .waiting(var grace):
            if !reasons.isEmpty { grace = nil } else if !blocked, grace == nil { grace = input.mono }
            if late, belowQuarter(o, now) { return clearPlannedRun() + resolvePlanned(o, .skipped) }
            guard !blocked, let g = grace, input.mono - g >= Self.plannedGrace else {
                plannedRun?.phase = .waiting(graceFrom: grace)
                return []
            }
            if !late { return headsUp(o, now, entering: true) }
            run.phase = .prompt
            plannedRun = run
            return [.showPlannedPrompt(PlannedPrompt(id: o.plan.id, name: o.plan.name, symbol: o.plan.symbol,
                                                     remaining: remaining(o, input)))]
        case .prompt:
            // §8.2.13: an open prompt closes at the 25% line, as a skip.
            return belowQuarter(o, now) ? clearPlannedRun() + resolvePlanned(o, .skipped) : []
        case .snoozed(let until):
            if belowQuarter(o, now) { return clearPlannedRun() + resolvePlanned(o, .skipped) }
            guard input.mono >= until else { return [] }
            plannedRun?.phase = .waiting(graceFrom: -.infinity)
            return stepPlanned(input, delta: delta)
        }
    }

    /// Hides what shows and waits: for the grace after a reason, or for the return or the regular break's end.
    private mutating func toWaiting(reasonActive: Bool) -> [Effect] {
        let fx = dismissPlanned()
        plannedRun?.phase = .waiting(graceFrom: reasonActive ? nil : -.infinity)
        return fx
    }

    /// Decision 3: under 25% of the duration left in the window. Decided on return while away (the whole window may be away).
    private func belowQuarter(_ o: PlannedOccurrence, _ now: Date) -> Bool {
        awayStart == nil && o.end.timeIntervalSince(now) < 0.25 * o.plan.duration
    }

    /// Decision 3: the time still owed.
    private func remaining(_ o: PlannedOccurrence, _ input: TickInput) -> TimeInterval {
        min(o.plan.duration - awayInside(o, input), o.end.timeIntervalSince(input.wall))
    }

    private mutating func headsUp(_ o: PlannedOccurrence, _ now: Date, entering: Bool) -> [Effect] {
        let n = Int(o.start.timeIntervalSince(now).rounded(.up))
        plannedRun?.phase = .headsUp(n)
        if Double(n) <= settings.countdownLead { return [.showCountdown(n, .planned)] }
        return entering ? [.showToast(.planned, secondsLeft: n), .playSound(.headsUp)] : []
    }

    func dismissPlanned() -> [Effect] {
        switch plannedRun?.phase {
        case .headsUp(let n): Double(n) <= settings.countdownLead ? [.hideToast, .hideCountdown] : [.hideToast]
        case .holdingOff: [.hideCountdown]
        case .prompt: [.hidePlannedPrompt]
        default: []
        }
    }

    mutating func clearPlannedRun() -> [Effect] {
        defer { plannedRun = nil }
        return dismissPlanned()
    }

    // MARK: - Start, end, resolve

    private mutating func startPlanned(_ o: PlannedOccurrence, total: TimeInterval) -> [Effect] {
        let fx = clearPlannedRun()
        markResolved(o) // a started break never runs again that day, even if the app quits mid-break
        plannedOnBreak = o.plan.id
        plannedReason = nil
        return fx + beginBreak(makeBreak(.planned, total: total, source: .schedule))
    }

    /// From `finishBreak`: records the outcome and credits the regular cycle for a taken break.
    mutating func endPlannedBreak(_ outcome: BreakOutcome, total: TimeInterval) -> [Effect] {
        defer { plannedOnBreak = nil; plannedReason = suppressingPlanned(at: plannedWall) }
        let fx: [Effect] = outcome.isCredited ? creditPlanned(total) : []
        guard let id = plannedOnBreak else { return fx }
        return fx + [.record(.planned(id, outcome.isCredited ? .taken : .skipped))]
    }

    private mutating func resolvePlanned(_ o: PlannedOccurrence, _ outcome: PlannedOutcome) -> [Effect] {
        markResolved(o)
        let fx = outcome == .autoCompleted ? creditPlanned(o.plan.duration) : []
        return fx + [.record(.planned(o.plan.id, outcome))]
    }

    /// Decision 4: like a natural break of the same length.
    private mutating func creditPlanned(_ length: TimeInterval) -> [Effect] {
        let long = settings.longBreak.map { length >= $0 } ?? false
        cycleCount = long ? 0 : min(cycleCount + 1, settings.longEvery)
        resetWork()
        return endSession()
    }

    /// Once the planned break is resolved or its window ends, a regular break it held resumes at once (no cooldown):
    /// overdue after a skip, so a 15 s warning.
    mutating func releaseRegular(at wall: Date) -> [Effect] {
        let was = plannedReason
        plannedReason = suppressingPlanned(at: wall)
        guard was != nil, plannedReason == nil, case .deferred = state, activeReasons.isEmpty else { return [] }
        cooldownElapsed = nil
        return resumeWork()
    }

    // MARK: - Commands

    mutating func handlePlanned(_ command: Command, at input: TickInput) -> [Effect] {
        switch command {
        case .plannedStart(let id):
            guard let o = plannedRun?.occurrence, o.plan.id == id, plannedRuns, !isOnBreak else { return [] }
            let total = remaining(o, input)
            guard total > 0 else { return [] }
            return startPlanned(o, total: total)
        case .plannedSnooze(let id):
            guard plannedRun?.occurrence.plan.id == id, plannedRun?.phase == .prompt else { return [] }
            plannedRun?.phase = .snoozed(until: input.mono + Self.plannedSnoozeLength)
            return [.hidePlannedPrompt]
        case .plannedSkipToday(let id):
            if plannedOnBreak == id, case .onBreak(let info) = state { return canSkip(info) ? finishBreak(.skipped) : [] }
            let o = plannedRun?.occurrence.plan.id == id ? plannedRun?.occurrence
                : plannedOccurrences(around: input.wall).first { $0.plan.id == id && !isResolved($0) && input.wall < $0.end }
            guard let o else { return [] }
            let fx = plannedRun?.occurrence == o ? clearPlannedRun() : []
            return fx + resolvePlanned(o, .skipped) + releaseRegular(at: input.wall)
        default:
            return []
        }
    }
}
