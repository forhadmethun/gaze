import Foundation
import GazeCore

/// What the matcher needs from one calendar event, so the rule runs without EventKit.
public struct CalendarEventFacts: Sendable {
    public var isAllDay: Bool, isFree: Bool, attendeeCount: Int
    public var location: String?, notes: String?, url: String?, title: String, start: Date, end: Date
    public init(isAllDay: Bool, isFree: Bool, attendeeCount: Int, location: String?, notes: String?, url: String?, title: String, start: Date, end: Date) {
        self.isAllDay = isAllDay; self.isFree = isFree; self.attendeeCount = attendeeCount
        self.location = location; self.notes = notes; self.url = url; self.title = title; self.start = start; self.end = end
    }
}

private let meetingHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]

/// Decision 11: a timed, non-free event with attendees or a call link.
public func calendarEventQualifies(_ e: CalendarEventFacts) -> Bool {
    guard !e.isAllDay, !e.isFree else { return false }
    if e.attendeeCount > 0 { return true }
    return [e.location, e.notes, e.url].contains { text in
        guard let text = text?.lowercased() else { return false }
        return meetingHosts.contains { text.contains($0) }
    }
}

/// The reason for the earliest qualifying event under way at `now` (ties by title, so the shown title never flips);
/// the title is dropped when the user hides titles.
public func calendarReason(_ events: [CalendarEventFacts], hideTitles: Bool, now: Date) -> PauseReason? {
    events.filter { $0.start <= now && now < $0.end }.sorted { ($0.start, $0.title) < ($1.start, $1.title) }
        .first(where: calendarEventQualifies).map { .calendar(title: hideTitles ? nil : $0.title) }
}
