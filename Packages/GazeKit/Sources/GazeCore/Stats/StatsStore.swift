import Foundation

/// Per-day JSON-lines event logs plus a `rollups.json` of `DayStats`. Used from the main actor only.
public final class StatsStore: @unchecked Sendable {
    private struct Line: Codable { var at: Date; var event: StatsEvent }

    private let directory: URL
    private let calendar: Calendar
    private var rollups: [String: DayStats] = [:]
    private var rollupURL: URL { directory.appending(path: "rollups.json") }

    public init(directory: URL, calendar: Calendar) {
        self.directory = directory
        self.calendar = calendar
        load()
    }

    public func record(_ event: StatsEvent, at: Date) {
        let key = dayKey(at, calendar: calendar)
        rollups[key, default: DayStats()].apply(event)
        guard var data = try? JSONEncoder().encode(Line(at: at, event: event)) else { return }
        data.append(10)
        let url = directory.appending(path: "\(key).jsonl")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }

    /// Times live only in the rollups. App and site seconds are the screen seconds of the tick.
    public func addTime(screen: TimeInterval, active: TimeInterval, app: String?, site: (browser: String, domain: String)?, at: Date) {
        let key = dayKey(at, calendar: calendar)
        rollups[key, default: DayStats()].screenTime += screen
        rollups[key, default: DayStats()].activeWork += active
        if let app { rollups[key, default: DayStats()].apps[app, default: 0] += screen }
        if let site { rollups[key, default: DayStats()].sites[site.browser, default: [:]][site.domain, default: 0] += screen }
    }

    public func day(_ key: String) -> DayStats { rollups[key] ?? DayStats() }

    /// Oldest first, `count` local days up to and including the day of `endingAt`; days with no data are empty.
    public func days(endingAt: Date, count: Int) -> [(key: String, stats: DayStats)] {
        let end = calendar.startOfDay(for: endingAt)
        return (0..<max(count, 0)).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: end).map { let k = dayKey($0, calendar: calendar); return (k, day(k)) }
        }
    }

    /// Forgets everything, in memory and on disk, so a later flush cannot bring it back.
    public func deleteAll() {
        rollups = [:]
        for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] {
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }

    public func flush() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(rollups).write(to: rollupURL, options: .atomic)
    }

    public func prune(now: Date, retentionDays: Int) {
        guard let cutoff = calendar.date(byAdding: .day, value: -retentionDays, to: calendar.startOfDay(for: now)) else { return }
        let oldest = dayKey(cutoff, calendar: calendar)
        rollups = rollups.filter { $0.key >= oldest }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        where name.hasSuffix(".jsonl") && String(name.dropLast(6)) < oldest {
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }

    /// A missing rollup file is rebuilt from the logs too. A corrupt one is kept as `rollups.json.bad-<unix>` first.
    private func load() {
        if let data = try? Data(contentsOf: rollupURL) {
            if let r = try? JSONDecoder().decode([String: DayStats].self, from: data) { rollups = r; return }
            let bad = directory.appending(path: "rollups.json.bad-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.moveItem(at: rollupURL, to: bad)
        }
        let decoder = JSONDecoder()
        for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] where name.hasSuffix(".jsonl") {
            guard let text = try? String(contentsOf: directory.appending(path: name), encoding: .utf8) else { continue }
            let key = String(name.dropLast(6))
            for line in text.split(separator: "\n") {
                guard let l = try? decoder.decode(Line.self, from: Data(line.utf8)) else { continue } // a torn last line
                rollups[key, default: DayStats()].apply(l.event)
            }
        }
    }
}
