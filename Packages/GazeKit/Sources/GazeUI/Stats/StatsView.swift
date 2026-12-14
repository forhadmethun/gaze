import Charts
import GazeCore
import SwiftUI

/// The Stats screen (spec §9). `days` is oldest first and ends today; the Week view shows the Monday-first week of its last day.
public struct StatsView: View {
    public var days: [(key: String, stats: DayStats)]
    public var todayScore: Int?
    public var ongoing: Session?
    /// Bundle id → display name, resolved by the app. Unknown ids show as themselves.
    public var appNames: [String: String]
    @State private var range = Range.day
    private let calendar = Calendar.autoupdatingCurrent

    enum Range: String, CaseIterable { case day = "Day", week = "Week" }

    /// False only for README screenshots: ImageRenderer draws a segmented Picker as a placeholder.
    var showsRangePicker = true

    public init(days: [(key: String, stats: DayStats)], todayScore: Int?, ongoing: Session?, appNames: [String: String] = [:]) {
        self.days = days; self.todayScore = todayScore; self.ongoing = ongoing; self.appNames = appNames
    }

    init(days: [(key: String, stats: DayStats)], todayScore: Int?, ongoing: Session?, appNames: [String: String] = [:], range: Range, showsRangePicker: Bool) {
        self.init(days: days, todayScore: todayScore, ongoing: ongoing, appNames: appNames)
        _range = State(initialValue: range); self.showsRangePicker = showsRangePicker
    }

    struct Tiles: Equatable {
        var screenTime: TimeInterval, taken: Int, skipped: Int, natural: Int, longest: TimeInterval?, median: TimeInterval?
    }

    /// The ongoing session belongs to today, which every range shows.
    static func tiles(days: [DayStats], ongoing: Session?) -> Tiles {
        let s = sessionSummary(days, ongoing: ongoing)
        return Tiles(screenTime: days.reduce(0) { $0 + $1.screenTime }, taken: days.reduce(0) { $0 + $1.taken },
                     skipped: days.reduce(0) { $0 + $1.skipped }, natural: days.reduce(0) { $0 + $1.natural },
                     longest: s.longest, median: s.median)
    }

    static func isEmpty(_ days: [(key: String, stats: DayStats)], ongoing: Session?) -> Bool {
        ongoing == nil && days.allSatisfy { $0.stats.activeWork == 0 && $0.stats.screenTime == 0 && $0.stats.sessions.isEmpty }
    }

    private var shown: [(key: String, stats: DayStats)] {
        range == .day ? Array(days.suffix(1)) : weekRollup(days, calendar: calendar)
    }

    public var body: some View {
        let shown = shown, stats = shown.map(\.stats)
        VStack(spacing: Tokens.space[4]) {
            ScoreRing(score: todayScore)
            if showsRangePicker {
                Picker("Range", selection: $range) { ForEach(Range.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 200, height: 28)
            }
            if Self.isEmpty(days, ongoing: ongoing) {
                Text("No stats yet. They appear after your first work session.").foregroundStyle(.secondary).padding(.vertical, Tokens.space[4])
            } else {
                chart(shown)
                tiles(Self.tiles(days: stats, ongoing: ongoing))
                usage(topUsage(stats))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Tokens.space[3])
    }

    private struct Point: Identifiable { var day: String, series: String, min: Double; var id: String { day + series } }

    private func minutes(_ s: TimeInterval) -> Double { s / 60 }

    private func chart(_ shown: [(key: String, stats: DayStats)]) -> some View {
        let points = shown.flatMap { d in
            [Point(day: Self.label(d.key, calendar: calendar), series: "Work", min: minutes(d.stats.activeWork)),
             Point(day: Self.label(d.key, calendar: calendar), series: "Breaks", min: minutes(d.stats.breakTime))]
        }
        let summary = shown.map { "\(Self.label($0.key, calendar: calendar)): \(Self.spoken($0.stats.activeWork)) work" }.joined(separator: ", ")
        return Chart(points) { p in
            BarMark(x: .value("Day", p.day), y: .value("Minutes", p.min)).foregroundStyle(by: .value("Series", p.series))
        }
        .chartForegroundStyleScale(["Work": Color.accentColor, "Breaks": Color.green.opacity(0.7)])
        .frame(height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Work and break time, minutes per day. \(summary)")
    }

    private func tiles(_ t: Tiles) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Tokens.space[2]), count: 3), spacing: Tokens.space[2]) {
            tile("Screen time", Self.duration(t.screenTime), spoken: Self.spoken(t.screenTime))
            tile("Breaks taken", "\(t.taken)")
            tile("Skipped", "\(t.skipped)")
            tile("Natural breaks", "\(t.natural)")
            tile("Longest session", t.longest.map(Self.duration) ?? "—", spoken: t.longest.map(Self.spoken) ?? "none")
            tile("Median session", t.median.map(Self.duration) ?? "—", spoken: t.median.map(Self.spoken) ?? "none")
        }
    }

    private func tile(_ title: String, _ value: String, spoken: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Tokens.number(size: 22))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Tokens.controlRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(spoken ?? value)")
    }

    private func usage(_ rows: [UsageRow]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space[1]) {
            Text("Apps & sites").font(.headline)
            if rows.isEmpty { Text("No app or site usage recorded.").font(.caption).foregroundStyle(.secondary) }
            ForEach(rows, id: \.key) { r in
                HStack {
                    Image(systemName: r.isSite ? "globe" : "app").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(r.isSite ? r.id : appNames[r.id] ?? r.id).lineLimit(1)
                    Spacer()
                    Text(Self.duration(r.seconds)).font(Tokens.number(size: 13, weight: .regular)).foregroundStyle(.secondary)
                }
                .frame(minHeight: 28)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Mon" for a stats day key.
    static func label(_ key: String, calendar: Calendar) -> String {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return key }
        return d.formatted(.dateTime.weekday(.abbreviated).locale(.autoupdatingCurrent))
    }

    static func duration(_ s: TimeInterval) -> String { QuickLookChips.duration(s) }

    static func spoken(_ s: TimeInterval) -> String {
        let m = Int(s / 60), h = m / 60
        return h > 0 ? "\(h) \(h == 1 ? "hour" : "hours") \(m % 60) minutes" : "\(m) \(m == 1 ? "minute" : "minutes")"
    }
}
