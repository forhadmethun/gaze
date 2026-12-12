import Foundation

/// Test clock: monotonic seconds plus a wall clock that move together unless the wall is set directly.
struct FakeClock {
    var mono: TimeInterval = 0
    var wall: Date

    mutating func advance(_ seconds: TimeInterval) {
        mono += seconds
        wall += seconds
    }
}

let berlin: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
}()

/// Parses "yyyy-MM-dd HH:mm:ss" in Europe/Berlin.
func date(_ s: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = berlin.timeZone
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f.date(from: s)!
}
