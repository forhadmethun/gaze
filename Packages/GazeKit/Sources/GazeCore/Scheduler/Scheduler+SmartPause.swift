import Foundation

extension Scheduler {
    /// Pause reasons that defer right now. Soft reasons stop counting once the soft cap is used up (rule 4).
    /// A planned break waiting (`plannedReason`) is a hard reason too.
    var activeReasons: Set<PauseReason> {
        let hard = plannedReason.map { hardReasons.union([$0]) } ?? hardReasons
        return softExhausted ? hard : hard.union(softReasons)
    }

    /// Stores this tick's reasons. Returns true when a call reason (mic, camera, presenting) just started.
    mutating func observeReasons(_ a: Activity) -> Bool {
        let callStarted = reasonsSeen && a.hardReasons.subtracting(hardReasons).contains(where: \.endsBreak)
        reasonsSeen = true
        hardReasons = a.hardReasons
        softReasons = a.softReasons
        holdOffActive = a.holdOff
        return callStarted
    }

    /// Rule 4: a reason in warning, countdown, hold-off or at due defers the break. The work timer keeps running.
    mutating func enterDeferral() -> [Effect] {
        let fx = dismissWarning()
        overtimeFrom = overtimeFrom ?? dueAtWork
        cooldownElapsed = nil
        state = .deferred(activeReasons)
        return fx
    }

    /// One tick in `deferred`: deferral and soft clocks, overtime nudge, cooldown, exit to a 15 s warning.
    mutating func updateDeferral(_ delta: TimeInterval) -> [Effect] {
        let present = awayStart == nil // away time is a natural break, not deferral
        // A reason was active up to the last tick. Waiting only for a planned break is not Smart Pause deferral.
        let smartPause = if case .deferred(let r) = state { r.contains { !$0.isPlanned } } else { false }
        if present, cooldownElapsed == nil, smartPause { deferredSeconds += delta }
        var expired = false
        if present, let cap = settings.maxSoftDeferral, !softExhausted, hardReasons.isEmpty, plannedReason == nil, !softReasons.isEmpty {
            softClock += delta
            if softClock >= cap { softExhausted = true; expired = true }
        }
        let fx = overtimeNudge()
        let reasons = activeReasons
        if !reasons.isEmpty {
            cooldownElapsed = nil
            state = .deferred(reasons)
            return fx
        }
        if expired { return fx + resumeWork() } // soft cap expiry skips the cooldown
        let cooled = (cooldownElapsed ?? 0) + delta
        cooldownElapsed = cooled
        guard cooled >= settings.cooldown else { return fx }
        cooldownElapsed = nil
        return fx + resumeWork()
    }

    /// §8.1.3: once per 10 min of work past the original due, never while a hard reason is active.
    mutating func overtimeNudge() -> [Effect] {
        guard hardReasons.isEmpty, plannedReason == nil, let from = overtimeFrom else { return [] }
        let mark = Int((activeWork - from) / 600) * 10
        guard mark >= 10, mark > lastNudge else { return [] }
        lastNudge = mark
        return [.overtimeNudge(minutes: mark)]
    }

    /// Rule 5: hold the break while the user is mid-input, up to `holdOffCap`.
    mutating func enterHoldOff() -> [Effect] {
        let fx = dismissWarning()
        holdOffElapsed = 0
        state = .holdingOff
        return fx + [.showHoldOff]
    }

    mutating func updateHoldOff(_ delta: TimeInterval) -> [Effect] {
        if awayStart != nil { // locked mid hold-off: away crediting decides, as for any due while away
            let fx = dismissWarning()
            state = .working
            return fx
        }
        if !activeReasons.isEmpty { return enterDeferral() }
        holdOffElapsed += delta
        guard !holdOffActive || holdOffElapsed >= settings.holdOffCap else { return [] }
        let kind = nextBreakKind
        // Cap expired with the user still typing: never lock under their hands.
        return beginBreak(makeBreak(kind, total: length(of: kind), source: .schedule), locks: !holdOffActive)
    }

    /// One `record(.deferred)` per deferral, emitted once the scheduler has left `deferred`.
    mutating func flushDeferral() -> [Effect] {
        if case .deferred = state { return [] }
        guard deferredSeconds > 0 else { return [] }
        defer { deferredSeconds = 0 }
        return [.record(.deferred(deferredSeconds))]
    }

    /// Soft cap and overtime belong to one due break: reset on take, skip, credit or snooze.
    mutating func resetSmartPause() {
        softClock = 0
        softExhausted = false
        overtimeFrom = nil
        lastNudge = 0
    }
}

extension PauseReason {
    /// Rule 4: a call or presentation starting during a break ends it.
    var endsBreak: Bool {
        switch self {
        case .meeting, .camera, .presenting: true
        default: false
        }
    }
}
