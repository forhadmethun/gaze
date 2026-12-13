import Foundation
import GazeCore
import Testing
@testable import GazeSignals

struct CalendarMatcherTests {
    let at = Date(timeIntervalSince1970: 200)

    func facts(allDay: Bool = false, free: Bool = false, attendees: Int = 0, location: String? = nil,
               notes: String? = nil, url: String? = nil, title: String = "Standup", start: Double = 0, end: Double = 3600) -> CalendarEventFacts {
        CalendarEventFacts(isAllDay: allDay, isFree: free, attendeeCount: attendees, location: location, notes: notes, url: url, title: title,
                           start: Date(timeIntervalSince1970: start), end: Date(timeIntervalSince1970: end))
    }

    @Test func allDayNeverQualifies() { #expect(!calendarEventQualifies(facts(allDay: true, attendees: 2))) }
    @Test func freeNeverQualifies() { #expect(!calendarEventQualifies(facts(free: true, attendees: 2))) }
    @Test func attendeesQualify() { #expect(calendarEventQualifies(facts(attendees: 2))) }
    @Test func zoomLocationQualifies() { #expect(calendarEventQualifies(facts(location: "https://us02web.zoom.us/j/123"))) }
    @Test func meetNotesQualify() { #expect(calendarEventQualifies(facts(notes: "join: meet.google.com/abc"))) }
    @Test func urlFieldQualifies() { #expect(calendarEventQualifies(facts(url: "https://teams.microsoft.com/l/x"))) }
    @Test func plainLocationDoesNot() { #expect(!calendarEventQualifies(facts(location: "Room 4"))) }
    @Test func busyWithoutLinkDoesNot() { #expect(!calendarEventQualifies(facts())) }

    @Test func mixedCaseLinkQualifies() { #expect(calendarEventQualifies(facts(location: "https://Acme.ZOOM.US/j/1"))) }
    @Test func lookalikeWordDoesNot() { #expect(!calendarEventQualifies(facts(notes: "zoom in on the chart"))) }

    @Test func inputOrderDoesNotChangeTheResult() {
        let a = facts(attendees: 1, title: "Zeta", start: 100), b = facts(attendees: 1, title: "Alpha", start: 100), c = facts(attendees: 1, title: "Early", start: 50)
        #expect(calendarReason([a, b, c], hideTitles: false, now: at) == .calendar(title: "Early"))
        #expect(calendarReason([c, b, a], hideTitles: false, now: at) == .calendar(title: "Early"))
        #expect(calendarReason([a, b], hideTitles: false, now: at) == .calendar(title: "Alpha"))
        #expect(calendarReason([b, a], hideTitles: false, now: at) == .calendar(title: "Alpha"))
    }

    @Test func firstQualifyingEventBecomesReason() {
        let events = [facts(title: "Lunch", start: 1), facts(attendees: 3, title: "Sync", start: 2), facts(attendees: 2, title: "Other", start: 3)]
        #expect(calendarReason(events, hideTitles: false, now: at) == .calendar(title: "Sync"))
        #expect(calendarReason(events, hideTitles: true, now: at) == .calendar(title: nil))
        #expect(calendarReason([facts()], hideTitles: false, now: at) == nil)
    }

    @Test func eventFetchedBeforeItStartsQualifiesAtItsStart() {
        // Read at 0 for [0, 60]; the call starts at 30 and is decided per tick from the cached facts.
        let call = [facts(attendees: 2, title: "Call", start: 30, end: 90)]
        #expect(calendarReason(call, hideTitles: false, now: Date(timeIntervalSince1970: 29)) == nil)
        #expect(calendarReason(call, hideTitles: false, now: Date(timeIntervalSince1970: 30)) == .calendar(title: "Call"))
        #expect(calendarReason(call, hideTitles: false, now: Date(timeIntervalSince1970: 90)) == nil) // end is exclusive
    }
}
