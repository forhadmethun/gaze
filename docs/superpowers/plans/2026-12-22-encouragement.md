# Encouragement Line Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show one proverb, quote or productivity tip on every break, from about 300 bundled lines plus an optional daily ZenQuotes fetch.

**Architecture:** `GazeCore` holds the content, rotation, settings, parsing and the fetch schedule, with the network call injected as a closure. The App target supplies that closure with `URLSession`. `GazeUI` draws the line and the two switches. Breaks only read memory.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, URLSession, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-22-encouragement-design.md`

## Global Constraints

- macOS 15 minimum. No new dependencies.
- Line text is at most 90 characters.
- "Show encouragement" is on by default. "Fetch new quotes online" is off by default.
- With either switch off, there is no network traffic.
- Endpoint: `https://zenquotes.io/api/quotes`. 15 s timeout, no cookies, body capped at 256 KB.
- Fetch every 24 h. After a failure, wait at least 1 h. Keep the newest 500.
- Fetched quotes are never committed, bundled or used in test fixtures. Tests use invented text.
- `quotes.json` and `ideas.json` are not touched: settings disable their entries by index.
- New settings decode with `decodeIfPresent`.
- Work on branch `feat/encouragement`. Live checks use the Debug build ("Gaze Dev"), which has its own support folder. Do not touch `/Applications` in this plan.

## Review Focus

1. A hotel or café Wi-Fi login page answers with HTML and status 200: counts as a failure, saved quotes stay (Task 3).
2. The switch is turned off while a fetch is running: the late result is dropped and no file reappears (Task 3).
3. The Mac's clock moves backwards: a "last fetched" date in the future counts as due, so fetching never stalls (Task 3).
4. A small or zoomed display: the new line is dropped before it can push the timer or buttons off screen (Task 4).
5. An older `picker.json` or `settings.json`: loads with its history and choices intact (Tasks 1 and 2).

## Files

| File | Role |
|---|---|
| `GazeCore/Resources/encouragements.json` (new) | Bundled lines |
| `docs/encouragement-sources.md` (new) | Source of each quote and proverb |
| `GazeCore/Content/Encouragement.swift` (new) | The line type and its credit |
| `GazeCore/Content/OnlineQuotes.swift` (new) | Parse, merge, due rule, store |
| `GazeCore/Content/QuoteFetcher.swift` (new) | When to fetch, keep or delete |
| `App/Sources/QuoteDownload.swift` (new) | The only network code |
| `BundledContent`, `MessagePicker`, `GazeSettings` | Loading, rotation, switches |
| `BreakViewModel`, `BreakView`, `LivePreview`, `AppearancePage` | Display and settings |
| `EffectRunner`, `AppDelegate` | Wiring |

`GazeCore` and `GazeUI` paths are under `Packages/GazeKit/Sources/`, tests under `Packages/GazeKit/Tests/`.

---

### Task 1: Bundled lines

**Files:**
- Create: `GazeCore/Content/Encouragement.swift`, `GazeCore/Resources/encouragements.json`, `docs/encouragement-sources.md`
- Modify: `GazeCore/Content/BundledContent.swift`
- Test: `GazeCoreTests/EncouragementTests.swift`

**Interfaces:**
- Produces: `public struct Encouragement: Codable, Equatable, Hashable, Sendable` with `text: String`, `by: String?`, `online: Bool`; `init(text:by:online:)` where `by` defaults to nil and `online` to false; `var credit: String?`; `var display: String`.
- Produces: `BundledContent.encouragements: [Encouragement]`.

- [ ] **Step 1: Create the branch and commit the approved docs**

```bash
git switch -c feat/encouragement
git add docs/superpowers/specs/2026-12-22-encouragement-design.md docs/superpowers/plans/2026-12-22-encouragement.md
git commit -m "docs: encouragement line design and plan"
```

- [ ] **Step 2: Write the failing tests**

```swift
@Suite struct EncouragementTests {
    @Test func bundledLinesAreUsable() {
        let all = BundledContent.encouragements
        #expect(all.count >= 250)
        #expect(all.allSatisfy { !$0.text.isEmpty && $0.text.count <= 90 && !$0.online })
        #expect(all.allSatisfy { $0.by.map { !$0.isEmpty && $0.count <= 40 } ?? true })
        #expect(Set(all.map { $0.text.lowercased() }).count == all.count)
    }
    @Test func creditAndQuotationMarks() {
        #expect(Encouragement(text: "Go", by: "Seneca").credit == "Seneca")
        #expect(Encouragement(text: "Go", by: "A", online: true).credit == "A · ZenQuotes")
        #expect(Encouragement(text: "Go", by: "Seneca").display == "“Go”")
        #expect(Encouragement(text: "Do one thing.").display == "Do one thing.") // a tip is not a quotation
        #expect(Encouragement(text: "Do one thing.").credit == nil)
    }
}
```

- [ ] **Step 3: Run them.** `cd Packages/GazeKit && swift test --filter EncouragementTests`. Expected: does not compile, `Encouragement` not found.

- [ ] **Step 4: Implement the type and loader.** A missing `online` key decodes as false. Load with the existing `BundledContent.load`.

- [ ] **Step 5: Write the content.** Aim for about 120 proverbs, 100 quotes and 80 tips.
  - Quotes: the author died before 1926. Find the line in a named work (Project Gutenberg, Wikisource, or the sourced section of Wikiquote). Never use a "Misattributed" or "Disputed" entry. For translated authors use a translation published before 1930, or translate it afresh.
  - Proverbs: `by` is "<Origin> proverb" only when a reference supports the origin. Otherwise `by` is "Proverb".
  - Tips: written for Gaze, no `by`. Practical and kind. No health claims.
  - Tone: encouraging. Nothing religious, political, or about guilt for resting.
  - If fewer than 300 survive the source check, stop there. Below 250, tell the owner instead of lowering the bar.
  - `docs/encouragement-sources.md`: a table of text, credit, source and link, for every line with a `by`.

- [ ] **Step 6: Check that every credited line has a source row.** From the repo root:

```bash
python3 -c "
import json
s=open('docs/encouragement-sources.md').read()
d=json.load(open('Packages/GazeKit/Sources/GazeCore/Resources/encouragements.json'))
print(len(d),'lines; missing:',[x['text'] for x in d if x.get('by') and x['text'] not in s])"
```

Expected: `missing: []`

- [ ] **Step 7: Run the tests again.** Expected: PASS.
- [ ] **Step 8: Commit** `feat: bundled encouragement lines`

---

### Task 2: Switches and rotation

**Files:**
- Modify: `GazeCore/Settings/GazeSettings.swift` (`ContentSettings`), `GazeCore/Content/MessagePicker.swift`
- Test: `GazeCoreTests/EncouragementTests.swift`, `GazeCoreTests/SettingsTests.swift`

**Interfaces:**
- Consumes: `Encouragement`, `BundledContent.encouragements`.
- Produces: `ContentSettings.showEncouragement: Bool` (true), `ContentSettings.fetchQuotesOnline: Bool` (false), and `var wantsOnlineQuotes: Bool` (both on).
- Produces: `MessagePicker.nextEncouragement(content: ContentSettings, online: [Encouragement], rng: inout some RandomNumberGenerator) -> Encouragement?`

- [ ] **Step 1: Write the failing tests**

```swift
@Test func encouragementNeverRepeatsWithinAPass() {
    var p = MessagePicker(); var rng = SeededRNG(1); let c = ContentSettings()
    let n = BundledContent.encouragements.count
    let got = (0..<n).compactMap { _ in p.nextEncouragement(content: c, online: [], rng: &rng)?.text }
    #expect(Set(got).count == n)
}
@Test func onlineLinesJoinOnlyWhenWanted() {
    let extra = [Encouragement(text: "Invented line", by: "Nobody", online: true)]
    func seen(_ c: ContentSettings) -> Bool {
        var p = MessagePicker(); var rng = SeededRNG(2)
        return (0...BundledContent.encouragements.count).contains { _ in
            p.nextEncouragement(content: c, online: extra, rng: &rng)?.online == true
        }
    }
    var c = ContentSettings()
    #expect(!seen(c))
    c.fetchQuotesOnline = true
    #expect(seen(c))
}
@Test func switchedOffGivesNoLine() {
    var p = MessagePicker(); var rng = SeededRNG(3); var c = ContentSettings()
    c.showEncouragement = false; c.fetchQuotesOnline = true
    #expect(p.nextEncouragement(content: c, online: [], rng: &rng) == nil)
    #expect(!c.wantsOnlineQuotes)
}
@Test func olderPickerFileKeepsItsHistory() throws {
    let old = #"{"usedHeadlines":["a"],"usedIdeas":["b"],"lastHeadline":"a","lastIdea":"b"}"#
    let p = try JSONDecoder().decode(MessagePicker.self, from: Data(old.utf8))
    #expect(p.usedHeadlines == ["a"] && p.usedIdeas == ["b"])
}
@Test func olderContentSettingsGetTheDefaults() throws {
    let c = try JSONDecoder().decode(ContentSettings.self, from: Data(#"{"useQuotes":false}"#.utf8))
    #expect(c.showEncouragement && !c.fetchQuotesOnline && !c.useQuotes)
}
```

In `everyFieldSurvivesEncodeDecode`, set `showEncouragement = false` and `fetchQuotesOnline = true`.

- [ ] **Step 2: Run them.** `swift test --filter "EncouragementTests|everyFieldSurvives"`. Expected: does not compile.
- [ ] **Step 3: Implement.** Reuse the private `pick(...)` with mode `.random`. The new history fields are optional (`Set<String>?`, `String?`), which keeps old files decodable. Drop history for lines no longer in the pool, as `next` does.
- [ ] **Step 4: Run** `swift test --filter GazeCoreTests`. Expected: PASS.
- [ ] **Step 5: Commit** `feat: encouragement rotation and switches`

---

### Task 3: Online quotes

**Files:**
- Create: `GazeCore/Content/OnlineQuotes.swift`, `GazeCore/Content/QuoteFetcher.swift`
- Test: `GazeCoreTests/OnlineQuotesTests.swift`

**Interfaces:**
- Consumes: `Encouragement`, `ContentSettings.wantsOnlineQuotes`.
- Produces: `public struct OnlineQuotes: Codable, Equatable, Sendable`
  - `quotes: [Encouragement]` (newest first), `lastSuccess: Date?`, `lastAttempt: Date?`, `static let maxCount = 500`
  - `func isDue(now: Date) -> Bool`
  - `static func parse(_ data: Data) -> [Encouragement]?`: nil when malformed or when no entry is usable
  - `mutating func add(_ new: [Encouragement], now: Date)`, `mutating func failed(now: Date)`
- Produces: `public final class OnlineQuotesStore: Sendable`: `init(directory: URL)`, `load() -> OnlineQuotes`, `save(_:) throws`, `delete() throws`. File: `online-quotes.json`.
- Produces: `@MainActor public final class QuoteFetcher`
  - `init(store: OnlineQuotesStore, now: @escaping () -> Date = Date.init, onError: @escaping (String) -> Void = { _ in }, load: @escaping @Sendable () async throws -> Data)`
  - `var quotes: [Encouragement]`, `func tick(_ content: ContentSettings)`, and internal `var task: Task<Void, Never>?` for tests to await

- [ ] **Step 1: Write the failing `OnlineQuotes` tests**

```swift
private func body(_ items: [(String, String)]) -> Data {
    try! JSONSerialization.data(withJSONObject: items.map { ["q": $0.0, "a": $0.1, "c": "1", "h": "<p>"] })
}
@Test func parseKeepsOnlyUsableEntries() {
    let long = String(repeating: "x", count: 91)
    let got = OnlineQuotes.parse(body([("  Line\n one ", "Ann "), (long, "Bo"), ("", "Cy"), ("Two", ""), ("Too many requests", "zenquotes.io")]))
    #expect(got == [Encouragement(text: "Line one", by: "Ann", online: true)])
}
@Test func parseRejectsWhatIsNotABatch() {
    #expect(OnlineQuotes.parse(Data("<html>Sign in to Wi-Fi</html>".utf8)) == nil)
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
```

- [ ] **Step 2: Write the failing `QuoteFetcher` and store tests.** `tempDir()` is in the test `Support` folder. `on` is a `ContentSettings` with `fetchQuotesOnline = true`. The loaders count their calls.
  - `offNeverLoads`: tick with the defaults, then with `showEncouragement = false, fetchQuotesOnline = true`. Load count 0.
  - `successIsSavedAndNotRepeated`: tick `on`, await `task`, tick again. Load count 1, `quotes.count == 1`, and a new `OnlineQuotesStore` on the same folder loads the same value.
  - `tickWhileLoadingStartsNothing`: two ticks while the loader is suspended. Load count 1.
  - `failureKeepsSavedQuotes`: a store seeded with one quote and `lastSuccess` 25 h ago, with a loader that throws, then one that returns the HTML above. The quote stays, `lastSuccess` is unchanged and `lastAttempt` is saved.
  - `switchingOffDeletes`: after a success, tick with the defaults. `quotes` is empty and the file is gone.
  - `lateResultAfterSwitchingOffIsDropped`: tick `on` with a suspended loader, tick with the defaults, resume, await. `quotes` is empty and there is no file.
  - `corruptFileLoadsEmpty`: write `not json`, then `load() == OnlineQuotes()`.

- [ ] **Step 3: Run them.** `swift test --filter OnlineQuotes`. Expected: does not compile.
- [ ] **Step 4: Implement `OnlineQuotes` and the store.** Collapse whitespace before measuring length. Compare lines by lowercased letters and digits only, against both saved and bundled lines. Isolate the store like `PickerStore`.
- [ ] **Step 5: Implement `QuoteFetcher`.** `tick` runs every second, so its idle path must not touch the disk: delete only when something is held or a fetch is running. Switching off cancels the task and advances a generation counter; a result from an older generation is ignored.
- [ ] **Step 6: Run** `swift test --filter GazeCoreTests`. Expected: PASS.
- [ ] **Step 7: Commit** `feat: online quote store and fetch schedule`

---

### Task 4: Break screen and Settings

**Files:**
- Modify: `GazeUI/Break/BreakViewModel.swift`, `GazeUI/Break/BreakView.swift`, `GazeUI/Settings/LivePreview.swift`, `GazeUI/Settings/Pages/AppearancePage.swift`
- Test: `GazeUITests/RenderSmokeTests.swift`

**Interfaces:**
- Consumes: `Encouragement.display`, `.credit`, both settings.
- Produces: `BreakViewModel.encouragement: Encouragement?`, a `var` defaulting to nil, so existing initialiser calls stay valid.
- Produces: internal `struct BreakText: View` with `init(model: BreakViewModel)`: today's ring, headline and idea column, moved out of `BreakView.body`, plus the new line.

- [ ] **Step 1: Write the failing test.** It renders `BreakText`, not `BreakView`, whose text starts transparent until `onAppear`.

```swift
@MainActor @Test func encouragementShowsWhenItFitsAndYieldsWhenItDoesNot() {
    func png(_ line: Encouragement?, _ w: CGFloat, _ h: CGFloat) -> Data? {
        let m = BreakViewModel(info: info(.anytime), headline: "Rest", idea: nil, snoozeOptions: [])
        m.encouragement = line
        return ImageRenderer(content: BreakText(model: m).frame(width: w, height: h)).nsImage?.tiffRepresentation
    }
    let line = Encouragement(text: String(repeating: "word ", count: 17) + "end", by: "Someone", online: true)
    #expect(png(line, 1440, 900) != png(nil, 1440, 900))
    #expect(png(line, 640, 300) == png(nil, 640, 300)) // no room: same as today
}
```

- [ ] **Step 2: Run it.** `swift test --filter encouragementShows`. Expected: does not compile.
- [ ] **Step 3: Implement the line.** Below the idea: `display` at 18 pt, then `credit` at 14 pt, both `.secondary`, text limited to 2 lines with `minimumScaleFactor(0.5)`, maximum width 760. Combine them into one accessibility element. Use `ViewThatFits(in: .vertical)` with the full column first and the column without the line second, leaving room for the bottom buttons. Nothing shows during "Welcome back".
- [ ] **Step 4: Update `LivePreview`.** When `showEncouragement` is on, set `Encouragement(text: "Fall seven times, stand up eight.", by: "Japanese proverb")`.
- [ ] **Step 5: Add the settings** to the "Messages" section, after "Show break ideas". Exact copy:
  - Toggle "Show encouragement"
  - Toggle "Fetch new quotes online", disabled while the first is off
  - Caption: "Once a day, from ZenQuotes. They can see your IP address."
  - Link to `https://zenquotes.io/`: "Inspirational quotes provided by ZenQuotes API"
- [ ] **Step 6: Run** `swift test --filter GazeUITests`. Expected: PASS.
- [ ] **Step 7: Commit** `feat: encouragement line on the break screen`

---

### Task 5: Wiring, docs and live check

**Files:**
- Create: `App/Sources/QuoteDownload.swift`
- Modify: `App/Sources/EffectRunner.swift`, `App/Sources/AppDelegate.swift`, `README.md`, `CHANGELOG.md`, `docs/superpowers/specs/2026-12-12-gaze-design.md`

**Interfaces:**
- Consumes: `QuoteFetcher`, `OnlineQuotesStore`, `MessagePicker.nextEncouragement`, `BreakViewModel.encouragement`.
- Produces: `enum QuoteDownload { static func load() async throws -> Data }` and `EffectRunner.onlineQuotes: () -> [Encouragement]`, defaulting to an empty list.

- [ ] **Step 1: Implement `QuoteDownload.load()`.** Ephemeral `URLSession`, cookies off, 15 s request and resource timeouts. Throw unless the status is 200. Read with `bytes(from:)` and throw past 262,144 bytes.
- [ ] **Step 2: Wire it.** `AppDelegate` owns the `QuoteFetcher` (store in `Paths.support`, errors to a `Logger(category: "quotes")`). It calls `tick(engine.settings.content)` in `runner.onRun`, which already fires every second, and sets `runner.onlineQuotes`. `EffectRunner.model(_:)` picks the line before saving the picker.
- [ ] **Step 3: Update the docs.**
  - README intro: "It makes no network connections unless you turn on online quotes, and all your data stays on your Mac."
  - README Privacy: replace "Gaze has no network code. Nothing is sent anywhere." with what the switch does: off by default, one request a day to zenquotes.io, no user data sent, IP address visible to them, saved quotes deleted when switched off.
  - Original design, lines 29 and 460: add the same exception.
  - CHANGELOG, Unreleased › Added: one entry covering both switches.
- [ ] **Step 4: Full check.** Run `swift test` and a Release `xcodebuild` build. Expected: all tests pass and `** BUILD SUCCEEDED **`. Confirm the network code is in one place: `grep -rln URLSession App/Sources Packages/GazeKit/Sources` lists only `App/Sources/QuoteDownload.swift`.
- [ ] **Step 5: Live check with "Gaze Dev".** Quit the installed Gaze first and relaunch it afterwards. Back up and restore the `dev.gaze.Gaze.debug` support folder.
  - A break shows the line and credit, readable on light and dark backgrounds.
  - Turn the online switch on: `online-quotes.json` appears within about 20 s.
  - Turn it off: the file is gone.
  - Failed fetch: point `QuoteDownload` at an unreachable host in an uncommitted edit. A break still shows a line and the log has one error. Revert the edit. This stands in for turning Wi-Fi off, which would also cut the agent off.
- [ ] **Step 6: Commit** `feat: fetch quotes online when asked`
