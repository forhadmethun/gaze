import Foundation
import Testing
@testable import GazeCore

private func body(_ items: [(String, String)]) -> Data {
    try! JSONSerialization.data(withJSONObject: items.map { ["q": $0.0, "a": $0.1, "c": "1", "h": "<p>"] })
}
private let portal = Data("<html>Sign in to Wi-Fi</html>".utf8)

@Suite struct OnlineQuotesTests {
    @Test func parseKeepsOnlyUsableEntries() {
        let long = String(repeating: "x", count: 91)
        let got = OnlineQuotes.parse(body([("  Line\n one ", "Ann "), (long, "Bo"), ("", "Cy"), ("Two", ""), ("Too many requests", "zenquotes.io")]))
        #expect(got == [Encouragement(text: "Line one", by: "Ann", online: true)])
    }

    @Test func parseRejectsWhatIsNotABatch() {
        #expect(OnlineQuotes.parse(portal) == nil)
        #expect(OnlineQuotes.parse(body([("Too many requests", "zenquotes.io")])) == nil)
        #expect(OnlineQuotes.parse(Data("[]".utf8)) == nil)
    }

    @Test func addSkipsKnownLinesAndCapsAt500() {
        var o = OnlineQuotes(); let t = Date(timeIntervalSince1970: 1_000_000)
        o.add((0..<500).map { Encouragement(text: "old \($0)", by: "A", online: true) }, now: t)
        o.add([Encouragement(text: "OLD 1.", by: "A", online: true), Encouragement(text: "new", by: "B", online: true),
               Encouragement(text: BundledContent.encouragements[0].text, by: "C", online: true)], now: t)
        #expect(o.quotes.count == 500 && o.quotes[0].text == "new" && o.quotes.last?.text == "old 498")
        #expect(o.lastSuccess == t && o.lastAttempt == t)
    }

    @Test func dueDailyAndAnHourAfterAFailure() {
        let t = Date(timeIntervalSince1970: 1_000_000); var o = OnlineQuotes()
        #expect(o.isDue(now: t))
        o.add([], now: t)
        #expect(!o.isDue(now: t + 86_399) && o.isDue(now: t + 86_400))
        o.failed(now: t + 86_400)
        #expect(!o.isDue(now: t + 86_400 + 3_599) && o.isDue(now: t + 86_400 + 3_600))
        #expect(o.isDue(now: t - 60)) // the clock moved back
    }

    @Test func corruptFileLoadsEmpty() throws {
        let dir = tempDir()
        try Data("not json".utf8).write(to: dir.appending(path: "online-quotes.json"))
        #expect(OnlineQuotesStore(directory: dir).load() == OnlineQuotes())
    }
}

@MainActor @Suite struct QuoteFetcherTests {
    /// A server whose answers wait for `release()` when `held`.
    actor Server {
        var calls = 0
        private var answers: [Data?]
        private var held: Bool
        private var waiting: [CheckedContinuation<Void, Never>] = []
        init(_ answers: [Data?], held: Bool = false) { self.answers = answers; self.held = held }
        func get() async throws -> Data {
            calls += 1
            if held { await withCheckedContinuation { waiting.append($0) } }
            guard let d = answers.removeFirst() else { throw URLError(.notConnectedToInternet) }
            return d
        }
        func release() { held = false; waiting.forEach { $0.resume() }; waiting = [] }
    }
    final class Clock { var t = Date(timeIntervalSince1970: 1_000_000) }

    private let dir = tempDir(), clock = Clock()
    private var store: OnlineQuotesStore { OnlineQuotesStore(directory: dir) }
    private var fileExists: Bool { FileManager.default.fileExists(atPath: dir.appending(path: "online-quotes.json").path) }
    private let off = ContentSettings()
    private var on: ContentSettings { var c = ContentSettings(); c.fetchQuotesOnline = true; return c }
    private func fetcher(_ s: Server) -> QuoteFetcher {
        QuoteFetcher(store: store, now: { [clock] in clock.t }, load: { try await s.get() })
    }

    @Test func offNeverLoads() async {
        let s = Server([body([("One", "A")])]), f = fetcher(s)
        f.tick(off)
        var hidden = on; hidden.showEncouragement = false
        f.tick(hidden)
        #expect(f.task == nil)
        #expect(await s.calls == 0)
    }

    @Test func successIsSavedAndNotRepeated() async {
        let s = Server([body([("One", "A")])]), f = fetcher(s)
        f.tick(on); await f.task?.value
        f.tick(on); await f.task?.value
        #expect(await s.calls == 1)
        #expect(f.quotes == [Encouragement(text: "One", by: "A", online: true)])
        #expect(store.load().quotes == f.quotes && store.load().lastSuccess == clock.t)
    }

    @Test func tickWhileLoadingStartsNothing() async {
        let s = Server([body([("One", "A")])], held: true), f = fetcher(s)
        f.tick(on); let first = f.task
        while await s.calls == 0 { await Task.yield() }
        f.tick(on)
        await s.release(); await first?.value
        #expect(await s.calls == 1)
        #expect(f.quotes.count == 1)
    }

    @Test func failureKeepsSavedQuotes() async throws {
        var old = OnlineQuotes(); let before = clock.t - 25 * 3600
        old.add([Encouragement(text: "Kept", by: "A", online: true)], now: before)
        try store.save(old)
        let s = Server([nil, portal]), f = fetcher(s)
        for call in 1...2 { // offline, then a Wi-Fi login page
            f.tick(on); await f.task?.value
            #expect(await s.calls == call)
            #expect(f.quotes == old.quotes)
            #expect(store.load().lastSuccess == before && store.load().lastAttempt == clock.t)
            clock.t += 3600
        }
    }

    @Test func switchingOffDeletes() async {
        let s = Server([body([("One", "A")])]), f = fetcher(s)
        f.tick(on); await f.task?.value
        #expect(fileExists)
        f.tick(off)
        #expect(f.quotes.isEmpty && !fileExists)
    }

    @Test func hidingTheLineKeepsSavedQuotes() async {
        let s = Server([body([("One", "A")])]), f = fetcher(s)
        f.tick(on); await f.task?.value
        var hidden = on; hidden.showEncouragement = false
        clock.t += 86_400
        f.tick(hidden)
        #expect(f.quotes.count == 1 && fileExists && f.task == nil)
    }

    @Test func switchedOffDeletesAnUnreadableFile() throws {
        try Data("not json".utf8).write(to: dir.appending(path: "online-quotes.json"))
        let f = fetcher(Server([]))
        f.tick(off)
        #expect(!fileExists)
    }

    @Test func lateResultAfterSwitchingOffIsDropped() async {
        let s = Server([body([("One", "A")])], held: true), f = fetcher(s)
        f.tick(on); let running = f.task
        while await s.calls == 0 { await Task.yield() }
        f.tick(off)
        await s.release(); await running?.value
        #expect(f.quotes.isEmpty && !fileExists)
    }
}
