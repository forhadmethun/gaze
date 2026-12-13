import EventKit
import Foundation
import GazeCore

/// Calendar Smart Pause (hard reason): a qualifying event is happening now. Access is requested only while the toggle is on.
@MainActor public final class CalendarSignal: ActivitySignal {
    public static let pollInterval: TimeInterval = 60
    private let enabled: () -> Bool
    private let hideTitles: () -> Bool
    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var requested = false
    private var dirty = true
    private var lastRead: Date?
    private var reason: PauseReason?
    /// Access was denied or restricted; the Smart Pause page shows "Needs calendar access".
    public private(set) var needsPermission = false

    public init(enabled: @escaping () -> Bool, hideTitles: @escaping () -> Bool) {
        self.enabled = enabled
        self.hideTitles = hideTitles
    }

    public func start() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dirty = true }
        }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    public func contribute(to activity: inout Activity) {
        guard enabled() else { reason = nil; needsPermission = false; requested = false; dirty = true; return }
        refreshAccess()
        if let reason = readIfDue() { activity.hardReasons.insert(reason) }
    }

    private func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: needsPermission = false
        case .denied, .restricted, .writeOnly: needsPermission = true
        case .notDetermined:
            guard !requested else { return }
            requested = true // once per toggle-on; macOS itself shows the prompt only once
            Task { [weak self] in
                _ = try? await self?.store.requestFullAccessToEvents()
                self?.dirty = true
            }
        @unknown default: needsPermission = true
        }
    }

    private func readIfDue() -> PauseReason? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { reason = nil; return nil }
        let now = Date()
        if dirty || lastRead.map({ now.timeIntervalSince($0) >= Self.pollInterval }) ?? true {
            dirty = false; lastRead = now
            let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(1), calendars: nil)
            let facts = store.events(matching: predicate).map {
                CalendarEventFacts(isAllDay: $0.isAllDay, isFree: $0.availability == .free, attendeeCount: $0.attendees?.count ?? 0,
                                   location: $0.location, notes: $0.notes, url: $0.url?.absoluteString, title: $0.title ?? "")
            }
            reason = calendarReason(facts, hideTitles: hideTitles())
        }
        return reason
    }
}
