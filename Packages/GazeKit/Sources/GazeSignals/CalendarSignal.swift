import EventKit
import Foundation
import GazeCore

/// Calendar Smart Pause (hard reason): a qualifying event is happening now. EventKit is touched only while the toggle is on.
@MainActor public final class CalendarSignal: ActivitySignal {
    public static let pollInterval: TimeInterval = 60
    private let enabled: () -> Bool
    private let hideTitles: () -> Bool
    private var store: EKEventStore? // created on first enable
    private var observer: NSObjectProtocol?
    private var requested = false
    private var dirty = true
    private var lastRead: Date?
    private var facts: [CalendarEventFacts] = []

    public init(enabled: @escaping () -> Bool, hideTitles: @escaping () -> Bool) {
        self.enabled = enabled
        self.hideTitles = hideTitles
    }

    /// Denied or restricted, read live from the system. Only meaningful while the toggle is on.
    public var needsPermission: Bool {
        guard enabled() else { return false }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .denied, .restricted, .writeOnly: return true
        default: return false
        }
    }

    public func start() {}

    public func stop() { detach() }

    public func contribute(to activity: inout Activity) {
        guard enabled() else { if store != nil { detach(); facts = []; requested = false }; return }
        attach()
        requestIfNeeded()
        readIfDue()
        // Decided per tick from the cached facts: an event that starts between reads counts from its start.
        // Not cached: toggling "Hide event titles" takes effect on the next tick.
        if let reason = calendarReason(facts, hideTitles: hideTitles(), now: Date()) { activity.hardReasons.insert(reason) }
    }

    private func attach() {
        let store = self.store ?? EKEventStore()
        self.store = store
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dirty = true }
        }
    }

    private func detach() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil; store = nil; dirty = true; lastRead = nil
    }

    private func requestIfNeeded() {
        guard !requested, EKEventStore.authorizationStatus(for: .event) == .notDetermined, let store else { return }
        requested = true // once per toggle-on; macOS itself shows the prompt only once
        Task { [weak self] in
            _ = try? await store.requestFullAccessToEvents()
            self?.dirty = true
        }
    }

    private func readIfDue() {
        guard let store, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { facts = []; return }
        let now = Date()
        guard dirty || lastRead.map({ now.timeIntervalSince($0) >= Self.pollInterval }) ?? true else { return }
        dirty = false; lastRead = now
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(Self.pollInterval), calendars: nil) // until the next read
        facts = store.events(matching: predicate).map {
            CalendarEventFacts(isAllDay: $0.isAllDay, isFree: $0.availability == .free, attendeeCount: $0.attendees?.count ?? 0,
                               location: $0.location, notes: $0.notes, url: $0.url?.absoluteString, title: $0.title ?? "", start: $0.startDate, end: $0.endDate)
        }
    }
}
