import Foundation

/// The next office-hours start strictly after `after`, or nil when hours are off or no day is selected.
public func nextOfficeStart(after: Date, hours: OfficeHours, calendar: Calendar) -> Date? {
    guard hours.enabled, !hours.days.isEmpty else { return nil }
    let today = calendar.startOfDay(for: after)
    for offset in 0...8 { // 8 covers one week plus the day after `after`
        guard let day = calendar.date(byAdding: .day, value: offset, to: today),
              hours.days.contains(calendar.component(.weekday, from: day)),
              let start = hours.window(startingOn: day, calendar: calendar)?.lowerBound,
              start > after else { continue }
        return start
    }
    return nil
}

/// Rule 10: the next office start on a later calendar day, or tomorrow at the fallback hour without office hours.
/// Before today's start (office start, or the fallback hour without hours) it means "until this morning".
public func pauseUntilTomorrow(now: Date, settings: GazeSettings, calendar: Calendar) -> Date {
    let hours = settings.officeHours
    let todayStart: Date? = if hours.enabled {
        hours.days.contains(calendar.component(.weekday, from: now)) ? hours.window(startingOn: now, calendar: calendar)?.lowerBound : nil
    } else {
        calendar.date(bySettingHour: settings.tomorrowFallbackHour, minute: 0, second: 0, of: now)
    }
    if let todayStart, now < todayStart { return todayStart }
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
    if let start = nextOfficeStart(after: tomorrow.addingTimeInterval(-1), hours: settings.officeHours, calendar: calendar) {
        return start
    }
    return calendar.date(bySettingHour: settings.tomorrowFallbackHour, minute: 0, second: 0, of: tomorrow) ?? tomorrow
}

extension OfficeHours {
    /// The window that starts on `day`; `end <= start` runs past midnight.
    func window(startingOn day: Date, calendar: Calendar) -> Range<Date>? {
        let day = calendar.startOfDay(for: day)
        guard let s = calendar.date(bySettingHour: start.hour ?? 0, minute: start.minute ?? 0, second: 0, of: day),
              var e = calendar.date(bySettingHour: end.hour ?? 0, minute: end.minute ?? 0, second: 0, of: day) else { return nil }
        if e <= s { e = calendar.date(byAdding: .day, value: 1, to: e) ?? e }
        return s..<e
    }

    /// A window belongs to the weekday it starts on, so yesterday's window can still be open.
    func contains(_ wall: Date, calendar: Calendar) -> Bool {
        guard enabled else { return true }
        return [0, -1].contains { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: wall),
                  days.contains(calendar.component(.weekday, from: day)) else { return false }
            return window(startingOn: day, calendar: calendar)?.contains(wall) ?? false
        }
    }
}

extension Scheduler {
    /// Rule 9. Leaving hours ends work and the session at once (an open break finishes first); entering starts a fresh day.
    /// Paused, stopped and safe mode are manual and stay as they are.
    mutating func updateOfficeHours(_ wall: Date) -> [Effect] {
        let inside = settings.officeHours.contains(wall, calendar: calendar)
        switch state {
        case .outsideOfficeHours where inside:
            startOfficeDay()
            // Away is tracked outside hours too: a lock still in force carries over, but only in-hours away is credited.
            markBreakEnd(lastMono) // also floors idle backdating (HID idle keeps counting while locked)
            state = .working
        case .working, .warning, .countdown, .deferred, .holdingOff:
            guard !inside else { return [] }
            var fx = dismissWarning()
            resetSmartPause()
            fx += endSession() // Decision 6: a session ends at a credited break or the end of office hours
            lastAway?.undoable = false // undo would restore the session just recorded
            preCredit = nil
            state = .outsideOfficeHours
            return fx
        case .onBreak where !inside:
            officeStartPending = true // finishBreak starts the day if the hours begin before the break ends
        default: break
        }
        return []
    }

    /// The day-start reset: a fresh interval and cycle.
    mutating func startOfficeDay() {
        resetWork()
        cycleCount = 0
        preCredit = nil
    }
}
