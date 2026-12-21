import Foundation

/// The Monday-first week containing the newest day of `days`, or the week `weeksBack` before it: seven entries, days with no data empty.
public func weekRollup(_ days: [(key: String, stats: DayStats)], calendar: Calendar, weeksBack: Int = 0) -> [(key: String, stats: DayStats)] {
    guard let last = days.last?.key, let newest = date(fromKey: last, calendar: calendar),
          let date = calendar.date(byAdding: .day, value: -7 * weeksBack, to: newest) else { return [] }
    let sinceMonday = (calendar.component(.weekday, from: date) + 5) % 7
    let byKey = Dictionary(days.map { ($0.key, $0.stats) }, uniquingKeysWith: { $1 })
    return (0..<7).compactMap { i in
        calendar.date(byAdding: .day, value: i - sinceMonday, to: date).map {
            let k = dayKey($0, calendar: calendar); return (k, byKey[k] ?? DayStats())
        }
    }
}

private func date(fromKey key: String, calendar: Calendar) -> Date? {
    let p = key.split(separator: "-").compactMap { Int($0) }
    guard p.count == 3 else { return nil }
    return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
}

/// Longest and median session over the days plus the ongoing one. Median of an even count is the mean of the middle two.
public func sessionSummary(_ days: [DayStats], ongoing: Session? = nil) -> (median: TimeInterval?, longest: TimeInterval?) {
    let all = (days.flatMap(\.sessions) + (ongoing.map { [$0] } ?? [])).map(\.duration).sorted()
    guard let longest = all.last else { return (nil, nil) }
    let n = all.count
    return (n % 2 == 1 ? all[n / 2] : (all[n / 2 - 1] + all[n / 2]) / 2, longest)
}

public struct UsageRow: Equatable, Sendable {
    public var id: String // bundle id, or a domain when `isSite`
    public var seconds: TimeInterval
    public var isSite: Bool
    public var key: String { (isSite ? "site:" : "app:") + id }
    public init(id: String, seconds: TimeInterval, isSite: Bool) { self.id = id; self.seconds = seconds; self.isSite = isSite }
}

/// Top apps and sites. A browser's time is split into its domains; what no domain explains stays under the browser.
public func topUsage(_ days: [DayStats], limit: Int = 10) -> [UsageRow] {
    var apps: [String: TimeInterval] = [:], sites: [String: TimeInterval] = [:]
    for d in days {
        for (id, s) in d.apps { apps[id, default: 0] += s }
        for (browser, domains) in d.sites {
            let total = domains.values.reduce(0, +)
            for (domain, s) in domains { sites[domain, default: 0] += s }
            // Day by day, so one day's surplus cannot eat another day's leftover.
            apps[browser, default: 0] -= min(total, d.apps[browser] ?? 0)
        }
    }
    let rows = apps.map { UsageRow(id: $0.key, seconds: $0.value, isSite: false) }
        + sites.map { UsageRow(id: $0.key, seconds: $0.value, isSite: true) }
    return rows.filter { $0.seconds > 0 }
        .sorted { $0.seconds != $1.seconds ? $0.seconds > $1.seconds : $0.id < $1.id }
        .prefix(max(limit, 0)).map { $0 }
}
