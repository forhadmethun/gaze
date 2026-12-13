import Foundation

public struct TickInput: Sendable {
    public var mono: TimeInterval
    public var wall: Date
    public var activity: Activity
    public init(mono: TimeInterval, wall: Date, activity: Activity = Activity()) {
        self.mono = mono; self.wall = wall; self.activity = activity
    }
}

public struct Activity: Sendable, Equatable {
    public var idleSeconds: TimeInterval = 0
    public var events: [AwayEvent] = [] // drained since last tick
    public var hardReasons: Set<PauseReason> = []
    public var softReasons: Set<PauseReason> = []
    public var holdOff = false
    public init(idleSeconds: TimeInterval = 0, events: [AwayEvent] = [], hardReasons: Set<PauseReason> = [],
                softReasons: Set<PauseReason> = [], holdOff: Bool = false) {
        self.idleSeconds = idleSeconds; self.events = events
        self.hardReasons = hardReasons; self.softReasons = softReasons; self.holdOff = holdOff
    }
}

public struct AwayEvent: Sendable, Equatable {
    public enum Kind: Sendable {
        case lock, unlock, willSleep, didWake, screensSleep, screensWake, sessionResign, sessionActive, screensaverStart, screensaverStop
    }
    public var kind: Kind
    public var mono: TimeInterval
    public init(kind: Kind, mono: TimeInterval) { self.kind = kind; self.mono = mono }
}

public enum PauseReason: Hashable, Sendable {
    case meeting(app: String), camera(device: String), presenting, calendar(title: String?) // hard
    case sharing(app: String?), planned(name: String) // hard
    case video(app: String), fullscreen(app: String), game(app: String), deepFocus(app: String), focus // soft

    public var isHard: Bool {
        switch self {
        case .meeting, .camera, .presenting, .calendar, .sharing, .planned: true
        case .video, .fullscreen, .game, .deepFocus, .focus: false
        }
    }

    public var isPlanned: Bool { if case .planned = self { true } else { false } }

    public var label: String {
        switch self {
        case .meeting(let app): "Meeting · \(app)"
        case .camera(let device): "Camera · \(device)"
        case .presenting: "Presenting"
        case .calendar(let title): title.map { "Calendar · \($0)" } ?? "Calendar"
        case .sharing(let app): app.map { "Sharing · \($0)" } ?? "Sharing"
        case .planned(let name): "Planned · \(name)"
        case .video(let app): "Video · \(app)"
        case .fullscreen(let app): "Fullscreen · \(app)"
        case .game(let app): "Gaming · \(app)"
        case .deepFocus(let app): "Focus · \(app)"
        case .focus: "Focus"
        }
    }
}

public enum BreakKind: String, Codable, Sendable { case short, long, custom, planned }
public enum BreakSource: Sendable { case schedule, ui, url, intent, demo } // demo: onboarding/preview, clamped to 5…60 s
public enum SkipPolicy: Equatable, Sendable, Codable { case anytime, after(TimeInterval), none }

public struct BreakInfo: Equatable, Sendable, Codable {
    public var kind: BreakKind
    public var total: TimeInterval
    public var remaining: TimeInterval
    public var skip: SkipPolicy
    public var endEarlyAt: TimeInterval? // elapsed seconds
    public var snoozable: Bool
    public init(kind: BreakKind, total: TimeInterval, remaining: TimeInterval, skip: SkipPolicy, endEarlyAt: TimeInterval?, snoozable: Bool) {
        self.kind = kind; self.total = total; self.remaining = remaining
        self.skip = skip; self.endEarlyAt = endEarlyAt; self.snoozable = snoozable
    }
    public var elapsed: TimeInterval { total - remaining }
}

public enum BreakOutcome: Equatable, Sendable, Codable { case taken, skipped, endedEarly, endedByCall(taken: Bool), emergency, snoozed }

public enum SchedulerState: Equatable, Sendable {
    case stopped, working, warning(secondsLeft: Int), countdown(Int), holdingOff,
         onBreak(BreakInfo), deferred(Set<PauseReason>), paused(until: Date?), outsideOfficeHours, safeMode
}

public enum SoundEvent: Equatable, Sendable { case headsUp, breakStart, breakEnd }

public enum StatsEvent: Equatable, Sendable, Codable {
    case breakEnded(BreakKind, BreakOutcome, TimeInterval)
    case naturalBreak(BreakKind, TimeInterval)
    case deferred(TimeInterval)
    case planned(UUID, PlannedOutcome)
    case sessionEnded(duration: TimeInterval, target: TimeInterval)
    case snoozed
    /// Reverses a natural break (the menu's undo); `removesSession` when that credit also ended a session; `duration` is the break time to take back (nil in old logs).
    case naturalBreakUndone(removesSession: Bool, duration: TimeInterval?)
}

public enum PlannedOutcome: Codable, Equatable, Sendable { case taken, autoCompleted, skipped }

/// The late pick-up card: Start now / Snooze 5 / Skip today. `remaining` is what Start now would run.
public struct PlannedPrompt: Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var remaining: TimeInterval
    public init(id: UUID, name: String, symbol: String, remaining: TimeInterval) {
        self.id = id; self.name = name; self.symbol = symbol; self.remaining = remaining
    }
}

public enum Effect: Equatable, Sendable {
    case showToast(BreakKind, secondsLeft: Int), hideToast
    case showCountdown(Int, BreakKind), showHoldOff, hideCountdown
    case startBreak(BreakInfo), updateBreak(BreakInfo), endBreak(BreakOutcome)
    case overtimeNudge(minutes: Int)
    case showPlannedPrompt(PlannedPrompt), hidePlannedPrompt
    case playSound(SoundEvent)
    case record(StatsEvent)
    case persist
    case lockScreen // right after `.startBreak`, once per break
}

public enum Command: Sendable {
    case startBreakNow, startNextBreak(BreakSource), customBreak(TimeInterval, BreakSource), snooze(TimeInterval), skip, endEarly, emergencyExit
    case pause(PauseDuration), resume, start, stop, undoLastAway, enterSafeMode
    case plannedStart(UUID), plannedSnooze(UUID), plannedSkipToday(UUID)
}

public enum PauseDuration: Sendable { case minutes(Int), untilTomorrow, indefinitely }
