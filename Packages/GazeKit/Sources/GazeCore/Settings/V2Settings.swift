import Foundation

/// Decodes to nil instead of throwing, so one bad element can't void the whole file.
private struct Failable<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

extension KeyedDecodingContainer {
    func tolerantArray<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> [T]? {
        try decodeIfPresent([Failable<T>].self, forKey: key)?.compactMap(\.value)
    }
}

public enum ReminderSize: String, Codable, CaseIterable, Sendable { case small, medium, large }

public struct Reminder: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var symbol: String
    public var size: ReminderSize
    public var interval: TimeInterval
    public var sound: SoundChoice
    public var stayUntilTicked: Bool
    public var enabled: Bool

    public init(id: UUID = UUID(), title: String, symbol: String, size: ReminderSize = .medium, interval: TimeInterval = 1800,
                sound: SoundChoice = .none, stayUntilTicked: Bool = false, enabled: Bool = true) {
        self.id = id; self.title = title; self.symbol = symbol; self.size = size; self.interval = interval
        self.sound = sound; self.stayUntilTicked = stayUntilTicked; self.enabled = enabled
    }

    // Fixed ids keep `GazeSettings() == GazeSettings()`.
    public static let posture = Reminder(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000B001")!, title: "Sit up straight", symbol: "figure.stand",
        size: .medium, interval: 1800, sound: .system("Pop"), enabled: false)
    public static let blink = Reminder(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000B002")!, title: "Blink", symbol: "eye",
        size: .small, interval: 600, sound: .none, enabled: false)

    private enum CodingKeys: String, CodingKey { case id, title, symbol, size, interval, sound, stayUntilTicked, enabled }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Reminder(title: "Reminder", symbol: "bell")
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? d.title
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? d.symbol
        size = (try? c.decodeIfPresent(ReminderSize.self, forKey: .size)) ?? d.size
        interval = try c.decodeIfPresent(TimeInterval.self, forKey: .interval) ?? d.interval
        sound = (try? c.decodeIfPresent(SoundChoice.self, forKey: .sound)) ?? d.sound
        stayUntilTicked = try c.decodeIfPresent(Bool.self, forKey: .stayUntilTicked) ?? d.stayUntilTicked
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
    }
}

public struct ReminderSettings: Codable, Equatable, Sendable {
    public var posture = Reminder.posture
    public var blink = Reminder.blink
    public var custom: [Reminder] = []
    public var resetAfterBreak = true
    /// Ripple over the orb when a reminder appears or expands.
    public var ripple = true
    /// A reminder coming due soon shows with one that is due now, instead of a moment later on its own.
    public var combine = false
    /// Order = display and sound priority.
    public var all: [Reminder] { [posture, blink] + custom }
    public init() {}

    private enum CodingKeys: String, CodingKey { case posture, blink, custom, resetAfterBreak, ripple, combine }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ReminderSettings()
        posture = try c.decodeIfPresent(Reminder.self, forKey: .posture) ?? d.posture
        blink = try c.decodeIfPresent(Reminder.self, forKey: .blink) ?? d.blink
        custom = try c.tolerantArray(Reminder.self, forKey: .custom) ?? d.custom
        resetAfterBreak = try c.decodeIfPresent(Bool.self, forKey: .resetAfterBreak) ?? d.resetAfterBreak
        ripple = (try? c.decodeIfPresent(Bool.self, forKey: .ripple)) ?? d.ripple
        combine = (try? c.decodeIfPresent(Bool.self, forKey: .combine)) ?? d.combine
    }
}

public struct PlannedBreak: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var start: DateComponents // hour, minute
    public var duration: TimeInterval
    public var days: Set<Int> // 1 = Sun ... 7 = Sat
    public var enabled: Bool

    public init(id: UUID = UUID(), name: String = "Lunch", symbol: String = "fork.knife",
                start: DateComponents = DateComponents(hour: 12, minute: 0), duration: TimeInterval = 1800,
                days: Set<Int> = [2, 3, 4, 5, 6], enabled: Bool = true) {
        self.id = id; self.name = name; self.symbol = symbol; self.start = start
        self.duration = duration; self.days = days; self.enabled = enabled
    }

    var startMinute: Int { (start.hour ?? 0) * 60 + (start.minute ?? 0) }

    /// Start plus duration passes 24:00.
    public var crossesMidnight: Bool { Double(startMinute) + duration / 60 > 1440 }

    /// Compared in minutes of the week, wrapping Sat to Sun. Ignores `enabled`.
    public func overlaps(_ other: PlannedBreak) -> Bool {
        let week = 10080.0
        for d1 in days {
            for d2 in other.days {
                let a = Double((d1 - 1) * 1440 + startMinute), b = Double((d2 - 1) * 1440 + other.startMinute)
                let ab = (b - a).truncatingRemainder(dividingBy: week), ba = (a - b).truncatingRemainder(dividingBy: week)
                if (ab < 0 ? ab + week : ab) < duration / 60 || (ba < 0 ? ba + week : ba) < other.duration / 60 { return true }
            }
        }
        return false
    }

    private enum CodingKeys: String, CodingKey { case id, name, symbol, start, duration, days, enabled }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PlannedBreak()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? d.symbol
        start = try c.decodeIfPresent(DateComponents.self, forKey: .start) ?? d.start
        duration = try c.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? d.duration
        days = try c.decodeIfPresent(Set<Int>.self, forKey: .days) ?? d.days
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
    }
}

public struct StatsSettings: Codable, Equatable, Sendable {
    public var enabled = true
    public var appUsage = true
    public var websiteBrowsers: Set<String> = []
    public var retentionDays = 365
    public init() {}

    private enum CodingKeys: String, CodingKey { case enabled, appUsage, websiteBrowsers, retentionDays }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = StatsSettings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        appUsage = try c.decodeIfPresent(Bool.self, forKey: .appUsage) ?? d.appUsage
        websiteBrowsers = try c.decodeIfPresent(Set<String>.self, forKey: .websiteBrowsers) ?? d.websiteBrowsers
        retentionDays = try c.decodeIfPresent(Int.self, forKey: .retentionDays) ?? d.retentionDays
    }
}

public enum HookTrigger: String, Codable, CaseIterable, Sendable { case breakStart, breakEnd, breakSkip, breakSnooze }
public enum HookAction: Codable, Equatable, Sendable { case shortcut(String), appleScript(String), shell(String) }

public struct Hook: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var trigger: HookTrigger
    public var action: HookAction
    public var enabled: Bool
    public init(id: UUID = UUID(), trigger: HookTrigger = .breakStart, action: HookAction = .shell(""), enabled: Bool = true) {
        self.id = id; self.trigger = trigger; self.action = action; self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey { case id, trigger, action, enabled }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Hook()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        trigger = (try? c.decodeIfPresent(HookTrigger.self, forKey: .trigger)) ?? d.trigger
        action = (try? c.decodeIfPresent(HookAction.self, forKey: .action)) ?? d.action
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
    }
}

/// Carbon modifiers: cmdKey 0x100, shiftKey 0x200, optionKey 0x800, controlKey 0x1000.
public struct KeyChord: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public init(keyCode: UInt32, modifiers: UInt32) { self.keyCode = keyCode; self.modifiers = modifiers }

    private enum CodingKeys: String, CodingKey { case keyCode, modifiers }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try c.decodeIfPresent(UInt32.self, forKey: .keyCode) ?? 0
        modifiers = try c.decodeIfPresent(UInt32.self, forKey: .modifiers) ?? 0
    }
}

/// `CodingKeyRepresentable` makes `[HotKeyAction: KeyChord]` a JSON object, not a flat array.
public enum HotKeyAction: String, Codable, CaseIterable, Hashable, Sendable, CodingKeyRepresentable {
    case startBreak, snooze, pauseResume, toggle
}

public struct AutomationSettings: Codable, Equatable, Sendable {
    public var hooks: [Hook] = []
    public var hotKeys: [HotKeyAction: KeyChord] = [:]
    public init() {}

    private enum CodingKeys: String, CodingKey { case hooks, hotKeys }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AutomationSettings()
        hooks = try c.tolerantArray(Hook.self, forKey: .hooks) ?? d.hooks
        // Unknown actions (hand edit, newer file) and bad chords are skipped.
        let raw = try c.decodeIfPresent([String: Failable<KeyChord>].self, forKey: .hotKeys) ?? [:]
        hotKeys = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in
            guard let a = HotKeyAction(rawValue: k), let chord = v.value else { return nil }
            return (a, chord)
        })
    }
}
