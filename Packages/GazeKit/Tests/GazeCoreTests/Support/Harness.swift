import Foundation
@testable import GazeCore

/// Drives a Scheduler with a fake clock, one tick per second.
struct Harness {
    var clock: FakeClock
    var activity = Activity()
    var scheduler: Scheduler

    init(settings: GazeSettings, wall: Date = date("2026-12-14 10:00:00")) {
        clock = FakeClock(wall: wall)
        scheduler = Scheduler(settings: settings, calendar: berlin, now: TickInput(mono: clock.mono, wall: wall, activity: Activity()))
    }

    var mono: TimeInterval { clock.mono }

    var input: TickInput { TickInput(mono: clock.mono, wall: clock.wall, activity: activity) }

    /// Ticks once per second. The activity's events are delivered on the first tick only.
    @discardableResult
    mutating func advance(_ seconds: Int, _ activity: Activity = .init()) -> [Effect] {
        var effects: [Effect] = []
        self.activity = activity
        for _ in 0..<seconds {
            clock.advance(1)
            effects += scheduler.tick(input)
            self.activity.events = []
        }
        return effects
    }

    @discardableResult
    mutating func send(_ command: Command) -> [Effect] {
        scheduler.handle(command, at: input)
    }

    /// One tick after a gap of `seconds`, for sleep and hang tests. Events are stamped at the post-gap mono time.
    @discardableResult
    mutating func jump(_ seconds: Int, idle: TimeInterval, events: [AwayEvent.Kind] = [], soft: Set<PauseReason> = []) -> [Effect] {
        clock.advance(TimeInterval(seconds))
        activity = Activity(idleSeconds: idle, events: events.map { AwayEvent(kind: $0, mono: clock.mono) }, softReasons: soft)
        let effects = scheduler.tick(input)
        activity.events = []
        return effects
    }

    mutating func setWall(_ wall: Date) { clock.wall = wall }
}
