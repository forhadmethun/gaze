import GazeCore
import Testing
@testable import GazeSignals

struct CalendarMatcherTests {
    func facts(allDay: Bool = false, free: Bool = false, attendees: Int = 0, location: String? = nil,
               notes: String? = nil, url: String? = nil, title: String = "Standup") -> CalendarEventFacts {
        CalendarEventFacts(isAllDay: allDay, isFree: free, attendeeCount: attendees, location: location, notes: notes, url: url, title: title)
    }

    @Test func allDayNeverQualifies() { #expect(!calendarEventQualifies(facts(allDay: true, attendees: 2))) }
    @Test func freeNeverQualifies() { #expect(!calendarEventQualifies(facts(free: true, attendees: 2))) }
    @Test func attendeesQualify() { #expect(calendarEventQualifies(facts(attendees: 2))) }
    @Test func zoomLocationQualifies() { #expect(calendarEventQualifies(facts(location: "https://us02web.zoom.us/j/123"))) }
    @Test func meetNotesQualify() { #expect(calendarEventQualifies(facts(notes: "join: meet.google.com/abc"))) }
    @Test func urlFieldQualifies() { #expect(calendarEventQualifies(facts(url: "https://teams.microsoft.com/l/x"))) }
    @Test func plainLocationDoesNot() { #expect(!calendarEventQualifies(facts(location: "Room 4"))) }
    @Test func busyWithoutLinkDoesNot() { #expect(!calendarEventQualifies(facts())) }

    @Test func firstQualifyingEventBecomesReason() {
        let events = [facts(title: "Lunch"), facts(attendees: 3, title: "Sync"), facts(attendees: 2, title: "Other")]
        #expect(calendarReason(events, hideTitles: false) == .calendar(title: "Sync"))
        #expect(calendarReason(events, hideTitles: true) == .calendar(title: nil))
        #expect(calendarReason([facts()], hideTitles: false) == nil)
    }
}
