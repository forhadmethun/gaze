import Foundation

public enum ScoreBand: Sendable { case green, amber, red }

public func scoreBand(_ score: Int) -> ScoreBand { score >= 80 ? .green : score >= 50 ? .amber : .red }

/// Spec §8.2.14. `ongoing` is the session in progress; nil while `day.activeWork` is under 30 min (it already includes the ongoing time).
public func screenScore(_ day: DayStats, ongoing: Session?) -> Int? {
    guard day.activeWork >= 1800 else { return nil }
    let sessions = day.sessions + (ongoing.map { [$0] } ?? [])
    let clamp = { (x: Double) in min(max(x, 0), 1) }
    var discipline = 60.0
    let total = sessions.reduce(0) { $0 + $1.duration }
    if total > 0 {
        let target = sessions.reduce(0) { $0 + $1.duration * $1.target } / total // duration-weighted
        let sorted = sessions.map(\.duration).sorted(), n = sorted.count
        let median = n % 2 == 1 ? sorted[n / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2
        let longest = sorted[n - 1]
        discipline = 60 * clamp(1 - max(0, longest - 1.5 * target) / (2 * target))
            * clamp(1 - max(0, median - target) / target)
    }
    let taken = day.taken + day.natural + day.plannedTaken, due = taken + day.skipped
    let adherence = due == 0 ? 40 : 40 * Double(taken) / Double(due)
    return Int((discipline + adherence).rounded())
}
