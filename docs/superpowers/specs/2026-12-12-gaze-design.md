# Gaze — design (working name; a personal macOS break-reminder app)

Date: 2026-12-12 · Revision 5 (after review rounds 1–3) · Status: draft, awaiting owner approval.
"Gaze" is a placeholder. Renaming means changing the product name and bundle id in `project.yml`. Never use LookAway's name, icon, sounds, wallpapers, textures or copy.

Owner environment (checked): macOS 27.2.1, Xcode 26.6, Swift 6.3, Apple Silicon, Homebrew present, **no code-signing identity installed**.

---

## 1. Intent and why

The owner works long hours at a Mac and wants an app that enforces eye and posture breaks **without breaking flow**. It waits for a good moment, warns first, and stays out of the way during meetings, video, games and deep work. The model is LookAway (lookaway.com, v2.5.2), plus a few Stretchly ideas that LookAway lacks. It is for personal use first. Sharing later is possible but is not a goal, so v1 must not make it impossible.

## 2. Goals, non-goals, anti-goals

**Goals**
- All LookAway features the owner cares about:
  - the heads-up and "Starting break in 3" countdown
  - a live countdown in the menu bar
  - a break screen with messages, quotes and ideas
  - a lock-screen countdown
  - Smart Pause
  - planned breaks
  - posture, blink and custom reminders
  - stats and Screen Score
  - automations
- A best-in-class native look: Liquid Glass on macOS 26+, materials as fallback, SF Pro/SF Rounded, spring animation, light/dark, and Settings with a live preview.
- Light on resources: under 1% CPU and under 80 MB RAM while working.
- Fully local: no network, no accounts, no analytics. One exception, off by default: online quotes (`2026-12-22-encouragement-design.md`).

**Non-goals (v1–v3)**
- iPhone/iPad companion and Live Activities
- licensing, payments or an auto-updater
- Windows/Linux, localisation, cloud sync, an App Store build

**Anti-goals** (failure even if it "works")
- A break screen that can trap the user, such as a hung app leaving displays covered.
- Interrupting a call, a recording or a presentation.
- Losing break progress on crash, sleep or relaunch.
- Re-prompting for permissions after every rebuild (see §3).
- Copying LookAway's branding or assets.

## 3. Constraints and project setup

- **Language and UI:** Swift 6 (strict concurrency), SwiftUI for views, AppKit for windows, status item and event plumbing.
- **Deployment target: macOS 15.0.**
  - The owner runs 27, so every feature can be tested.
  - 15 keeps sharing realistic.
  - 15 gives `@Observable`, `MeshGradient`, `PhaseAnimator`/`KeyframeAnimator`, Swift Testing, CoreAudio process objects (14.0+) and SMAppService.
  - Liquid Glass (`glassEffect`, `GlassEffectContainer`) sits behind `if #available(macOS 26, *)`, with `.ultraThinMaterial` as the fallback.
- **Build tooling:** use **XcodeGen** (`brew install xcodegen`). It generates `Gaze.xcodeproj` from a diffable `project.yml`. Builds run with `xcodebuild`, so everything can be driven from the CLI. The `.xcodeproj` is generated and git-ignored.
- **App type:** an agent app (`LSUIElement = YES`): no Dock icon, menu bar only. Single instance via `flock` on a lock file.
- **Debug vs Release:** Debug uses bundle id `<id>.debug`, display name "Gaze Dev", URL scheme `gaze-dev://`, and its own support folder (`<support>` = `~/Library/Application Support/<bundle id>/`).
  - The emergency hot key is registered **without** `kEventHotKeyExclusive`, so both builds receive ⌃⌥⌘⎋. A Debug run from Xcode never collides with the installed Release copy's lock, state or settings.
- **Sandbox and runtime:** not sandboxed. Hardened runtime on.
  - Entitlements (the hardened runtime needs them even unsandboxed): `com.apple.security.automation.apple-events` for website stats and AppleScript hooks; `com.apple.security.personal-information.calendars` for v2 calendar pause (without it EventKit is silently denied).
  - Info.plist keys: `NSAppleEventsUsageDescription`, `NSCalendarsFullAccessUsageDescription`, and `NSScreenCaptureUsageDescription` (for v3 features).
- **Signing (important):** an ad-hoc signature changes on every build. macOS then forgets granted permissions (Automation, Calendars, Screen Recording) after each rebuild. Two ways to avoid that:
  - **Recommended:** sign in to Xcode with a free Apple ID to get an "Apple Development" certificate.
  - Or create a self-signed "Gaze Local" code-signing certificate in Keychain Access. It must be set to "Always Trust" for code signing, or `codesign` fails.
  - Either one keeps the designated requirement stable, so permissions persist. This is step 0 of the plan.
- **Dependencies:** no third-party runtime dependencies. XcodeGen is a dev tool only.
- **Isolation:** protocols only at tested seams (`Clock`, `ActivitySignal`). Private-API code (lock Mac, lock-screen widget) sits behind a compile flag. No other abstraction "for a future App Store build".

## 4. Approaches considered

| | Approach | Verdict |
|---|---|---|
| **A** | Native Swift, SwiftUI + AppKit, unsandboxed | **Chosen by owner.** Full access to detection APIs, best look, lowest resource use. |
| B | Native, sandboxed from day one | Rejected: the sandbox blocks process/window inspection and Apple Events to browsers. It slows v1 for an App Store release that may never happen. |
| C | Electron/Tauri | Rejected: weaker overlays, status item, idle and Focus integration. Heavier on memory. Not native-feeling. |

## 5. Architecture

**Layout**
- `App/`: the app target (thin: wiring, AppDelegate, windows).
- `Packages/GazeKit`: a local Swift package. Each module below builds and tests on its own.

| Module | Responsibility | Depends on |
|---|---|---|
| `GazeCore` | Pure logic. Settings models, `Scheduler` state machine, `Clock` protocol, break/cycle rules, Screen Score maths, stats rollups, persistence (JSON). **No AppKit.** Most unit tests live here. | Foundation |
| `GazeSignals` | One type per detector conforming to `ActivitySignal`, plus `AppAttribution`. `SignalHub` combines them into `Activity { idleSeconds, awayEvents (lock, unlock, sleep, wake, switch, screensaver, with timestamps), hardReasons, softReasons, holdOff }`. The scheduler derives away state from these; it is never pre-computed by the hub. | GazeCore, CoreAudio, CoreMediaIO, IOKit, AppKit |
| `GazeUI` | SwiftUI views (break screen, toast, cursor pill, orbs, Quick Look, settings, stats) plus design tokens. Views take plain view-models, so previews work with fakes. | GazeCore |
| **App target** | AppKit shell (overlay panels, status item, popover, cursor follower, hotkeys, watchdog), automation (URL scheme, hooks, CLI), App Intents + Focus Filter (these must live in the app target to be discovered), stats recorder. The private lock-screen widget is a file group compiled only with `-D LOCKSCREEN_WIDGET`. | all three |

**Data flow:** `SignalHub` → `Scheduler.tick(now:, activity:)` → new `SchedulerState` + `[Effect]` (showToast, startBreak, endBreak, playSound, runAutomation, recordEvent …) → the app shell performs the effects.
- The scheduler is a value type with a pure `reduce`-style API. That makes every rule testable with a fake clock and fake activity.
- `@MainActor` everywhere in the shell and `GazeUI`. Signals run on their own actors and publish on main.

## 6. Scheduler rules (`GazeCore`)

**States**
- `stopped`
- `working(activeSeconds)`
- `warning(secondsLeft)`
- `countdown(n)`
- `onBreak(kind, remaining)`
- `deferred(reasons)`: **Smart Pause only**. A break is due but something is busy.
- `paused(until?)`: **manual pause only**, from the menu, a hotkey, the URL scheme or an intent. A Focus Filter "pause" is **not** a manual pause; it is a soft reason (§6.4).
- `outsideOfficeHours`

`away` is not a state. It is a flag from `Activity` that overlays `working`, `deferred` or `paused`.

**Terms**
- **Active work time:** time counted toward the next break. It grows only while in `working`/`warning`/`countdown` and not away.
- **Session:** the active work time between two credited breaks (taken, natural or planned). It excludes away and paused time. Deferred (Smart Pause) time counts, because you are still at the screen. A session belongs to the day it **ends**. Its target is the work interval in effect when it **started**.

1. **Time accounting.** Every tick (1 Hz) measures the delta with `ContinuousClock`.
   - **Sleep:** if `willSleep` or `screensDidSleep` was seen, away runs from `min(current awayStart, event time)` to wake, in full. HID idle is ignored here, because the wake keypress resets it. An earlier backdated idle start (rule 2) is kept, not replaced.
   - **A gap over 5 s with no sleep event** (a hang or timer drift): away = `min(gap, HID idle seconds)`. It is 0 while video or a meeting is active (the rule 2 exception). A hang while the user types stays active time.
2. **Away and natural breaks.**
   - **Away signals:**
     - screen locked
     - display asleep or system asleep
     - fast user switch (`NSWorkspace.sessionDidResignActive`)
     - screensaver running (`com.apple.screensaver.didstart`/`didstop`)
     - no HID input for at least `idleThreshold` (default 3 min)
   - **Exception:** input-idle alone is **not** away while video plays or a meeting is active. You are watching, not resting.
   - **When away starts:**
     - For input-idle, away starts **at the last input** (`now − idleSeconds`), applied retroactively once the threshold is crossed. Active time accrued during those idle seconds is removed.
     - For lock, sleep, user switch and screensaver, away starts at the event.
   - **Crediting a break when the user returns** (away duration `a`):
     - `a ≥ longBreakLength` → credit a **long** break. Reset the work timer and the long-break counter.
     - `shortBreakLength ≤ a < longBreakLength` → credit a **short** break. Reset the work timer and advance the counter. If a long break was next, it stays next.
     - `a < shortBreakLength` → nothing is credited. The work timer resumes from where it was.
   - **A break falling due while away:** no warning or overlay. The due time freezes until return, then the crediting rules above apply.
   - The menu shows "Last away 7m: counted as break". It can be corrected ("That wasn't a break"), which restores the previous work timer and counter.
3. **Warnings.**
   - At `due − warnLead` (default 60 s), show the heads-up toast.
   - At `due − countdownLead` (default 5 s, 5/10 options), show the cursor countdown.
   - If the warning lead was missed (resume, wake, end of a Smart Pause), give at least 15 s of warning. Never 2 s (LookAway had exactly this bug).
4. **Smart Pause.**
   - Pause reasons come in two groups:
     - **Hard:** meeting (mic or camera), screen sharing, "I'm presenting", calendar event. These defer **with no limit**.
     - **Soft:** video, fullscreen game or app, deep-focus app, Focus Filter "pause". These defer for at most `maxSoftDeferral` (default 30 min, configurable, "never" allowed).
   - **Soft cap mechanics** (per due break):
     - A soft clock runs only while in `deferred` with soft reasons and **no** hard reason.
     - When it reaches `maxSoftDeferral`, set `softExhausted = true`. While it is set, soft reasons are ignored in every deferral check.
     - Expiry goes straight to `warning` with at least 15 s left. No cooldown.
     - Hard reasons still defer after exhaustion. When they clear, the normal cooldown applies.
     - `softExhausted` and the soft clock reset when the break is taken, skipped or credited, or when the user snoozes.
   - Any pause reason active while in `warning`/`countdown`, or when the break falls due → `deferred(reasons)`. The toast and cursor pill dissolve.
   - The work timer keeps counting (that is overtime, see §8.1.3), but nothing fires.
   - Reasons clear → wait `cooldown` (default 2 min) → re-enter `warning` with at least 15 s left.
   - **Counted once:** deferral is one continuous interval from the first reason starting to the last reason ending, no matter how many reasons overlap. It is recorded once in stats as `deferredSeconds`. This fixes LookAway's double count of overlapping Focus and meeting.
   - **A call during a break:** if the mic or camera becomes active (not ignore-listed), or "I'm presenting" is switched on, during `onBreak`, the break **ends immediately**. It counts as taken if at least 50% elapsed, otherwise as skipped. Applies in every difficulty.
5. **Hold-off.** When the break would start, if a key, drag or scroll happened in the last 2 s, delay in 1 s steps up to a 60 s cap, then start anyway.
   - Hold-off is evaluated **before** the break panels appear. Keystrokes in flight go to the user's app, never into an overlay.
   - During hold-off, the cursor pill shows "Finishing up…".
6. **Break kinds.** Short, long (every N short breaks), custom on-demand (1 min–60 min; 30 min max from the URL scheme or an intent), and planned (§8.2).
   - Skipped breaks still advance the long-break counter.
   - A planned break within ±10 min suppresses a regular break. If that planned break is then **skipped**, the suppressed regular break is rescheduled immediately (with a 15 s warning) rather than lost.
7. **Snooze.** +1, +5 or +15 min (configurable) moves the due time and restarts the warning.
   - Limit of `maxSnoozes` per break (default 3).
   - Optional "snooze only during warning" (a Stretchly idea).
8. **Skip difficulty.**
   - **Casual:** Skip anytime.
   - **Balanced:** Skip enables after 5 s.
   - **Hardcore:** no Skip, snooze or End early buttons, and ⎋ does nothing. That is the whole mechanism.
     - No `presentationOptions` and no app activation. The `.screenSaver`-level panels already cover the Dock and menu bar, and ⌘Tab reveals nothing behind them.
     - Applies **only to scheduled short and long breaks**. Custom, planned and URL/intent breaks always offer Skip.
   - **End break early:** appears after 80% has elapsed, in Casual and Balanced only.
   - **Emergency exit, always on in every mode:**
     1. **Hold ⌃⌥⌘⎋ for 3 s** (global Carbon hot key; ⌥⌘⎋ is the system Force Quit chord, so it can't be used).
        - On `kEventHotKeyPressed`, start a 3 s timer and ignore repeats.
        - When it fires, confirm the keys are still held: `CGEventSource.keyState(.hidSystemState, key: 0x35)` plus `flagsState` contains ⌃⌥⌘.
        - It runs on main, so it can't help during a hang. The watchdog (§10) covers that.
        - Setup verifies the chord is free and receivable on the owner's Mac.
     2. **Long-press a 44×44 pt target** inset 16 pt from the top-left of any break panel, for 5 s.
        - The target is inset, not in the exact corner, so it doesn't fire the user's hot corner.
        - The hosting view returns `acceptsFirstMouse(for:) → true`.
     3. **`gaze://emergency`.**
     - An emergency exit counts the break as skipped and never re-shows it.
9. **Office hours** (days + time ranges).
   - Outside them the state is `outsideOfficeHours`: no breaks and no work counting.
   - At each office-hours start, the work timer and long-break counter reset.
   - Planned breaks still run.
10. **Pause menu.** 15 min, 1 h, until tomorrow, or indefinitely.
    - "Until tomorrow" means the next office-hours start. If office hours are off, it means tomorrow 09:00 local (configurable). This is a Stretchly idea.
11. **Persistence.** State is snapshotted atomically to disk on every transition and every 30 s, together with a `cleanExit` flag.
    - The flag is set false on launch.
    - It is set true on normal Quit, on `applicationWillTerminate`, and on **SIGTERM**: call `signal(SIGTERM, SIG_IGN)` first (otherwise the default action kills the process before the handler runs), then a `DispatchSource` signal source writes the snapshot and calls `exit(0)`.
    - `NSSupportsSuddenTermination` stays off.
    - SIGTERM covers logout, `killall Gaze` and reinstalls, which must not trigger safe mode.
    - **Normal relaunch:** downtime since the snapshot ≥ short-break length → credit as away (rule 2). Otherwise restore the remaining time.
    - **Unclean exit** (crash, Force Quit, kill, watchdog abort) while in `warning`/`countdown`/`onBreak`:
      - The break is **never restored**. If it was `onBreak`, count it as taken when at least 50% had elapsed, otherwise as skipped.
      - The timer restarts at a full interval.
    - **Crash-loop guard:** 2 unclean exits within 5 min → start in **safe mode**.
      - Safe mode means: `stopped`, no overlays, detectors off, and a menu notice "Gaze recovered from a crash. Resume?".
      - The user must click Resume.
12. **Wall clock vs elapsed time.** Use the wall clock only for office hours, planned breaks and "until tomorrow". Re-evaluate on `NSSystemClockDidChange`, `NSSystemTimeZoneDidChange` and wake.
13. **The Mac locks during a break** (by the user, or by "lock Mac when break starts"). That is not a state change.
    - The break keeps counting down, ends normally while locked, and the overlay is gone after unlock (§8.3.19 shows it on the lock screen).
    - Away time for crediting starts at `max(lockTime, breakEnd)`.

## 7. Detection methods (`GazeSignals`)

Each detector has a Settings toggle. The menu bar shows the active reason ("Meeting · Zoom"). Be event-driven where possible. When polling is needed, follow the rules in §10.

**Process → app attribution** (shared helper `AppAttribution`, unit-tested). Mic users and power-assertion holders are often helper processes. Resolve them in this order:
1. The assertion's on-behalf-of PID, when present. This key is undocumented, so treat it as optional; steps 2–3 must work on their own.
2. A bundle-id prefix table, for example:
   - `com.apple.WebKit.*` → frontmost WebKit browser (Safari, Orion…) that has a WebContent process alive
   - `com.google.Chrome.helper*` → Chrome
   - `us.zoom.*` → zoom.us
   - `com.microsoft.teams2.*` → Teams
3. Parent-pid walk (`proc_pidinfo`) as a fallback. It works for Chrome helpers, but not for Safari's XPC services, whose parent is launchd.

Labels and ignore-lists always use the resolved app, never the helper.

| Signal | Method | Permission | Notes |
|---|---|---|---|
| Input idle | `CGEventSource.secondsSinceLastEventType(.hidSystemState, CGEventType(rawValue: ~0)!)` (Swift spelling of `kCGAnyInputEventType`) | none | `.hidSystemState` filters most synthetic events, but not jigglers posting at `kCGHIDEventTap`. Accepted. |
| Hold-off (typing, dragging) | Same API with `.keyDown`, `.leftMouseDragged`, `.scrollWheel` | none | |
| Lock, unlock, display sleep, system sleep, user switch, screensaver | Distributed notifications `com.apple.screenIsLocked`/`…Unlocked`, `com.apple.screensaver.didstart`/`didstop`; `NSWorkspace` `screensDidSleep`/`screensDidWake`/`willSleep`/`didWake`/`sessionDidResignActive`/`sessionDidBecomeActive` | none | Strongest away signal. |
| Meeting: microphone | CoreAudio process objects (`kAudioHardwarePropertyProcessObjectList` + `kAudioProcessPropertyIsRunningInput` + `kAudioProcessPropertyBundleID`, macOS 14.0+) with property listeners, resolved by `AppAttribution` | none | Tells **which app** uses the mic, so an ignore-list works. Default ignore-list: Talon, Superwhisper, MacWhisper, Wispr Flow, system dictation. Fallback: `kAudioDevicePropertyDeviceIsRunningSomewhere` per device. |
| Meeting: camera | CoreMediaIO `kCMIODevicePropertyDeviceIsRunningSomewhere` with property listeners | none | Per-device ignore-list (Continuity Camera, OBS virtual cam). |
| Video playback | `IOPMCopyAssertionsByProcess` → `PreventUserIdleDisplaySleep`/`NoDisplaySleepAssertion`, resolved by `AppAttribution` | none | **Default "frontmost only"**; "also in background" is opt-in. A holder ignore-list (default: `caffeinate`, Amphetamine, KeepingYouAwake, Lungo, `powerd`, Gaze itself) stops always-on keep-awake tools from pausing breaks forever. The pause reason names the holder ("Video · Safari"). |
| Fullscreen game or app | `CGWindowListCopyWindowInfo(.optionOnScreenOnly)`: a layer-0 window of the frontmost app covering its display. Game = `LSApplicationCategoryType` contains `games`. | none (bounds and owner need no Screen Recording) | **Covers-screen check:** convert CG top-left coordinates to the `NSScreen` space. Compare against `frame` minus `safeAreaInsets.top`, because on notched displays fullscreen apps sit below the notch by default. Allow 4 pt of tolerance. |
| Deep-focus apps | `NSWorkspace` `didActivateApplication`/`didLaunchApplication`/`didTerminateApplication` notifications + the fullscreen check above | none | Modes: open / foreground / foreground + fullscreen. Event-driven; only the fullscreen mode polls the window list. |
| Screen sharing or recording | **v1:** manual "I'm presenting" toggle (menu, hotkey, URL); calls are already caught by mic and camera. **v2:** heuristic on running bundle ids (OBS, Loom, CleanShot recording, QuickTime recording, `screencaptureui`). | none | No public API reports "screen is being captured". The heuristic is best effort. |
| Focus mode | **Focus Filter** App Intent (`SetFocusFilterIntent`, in the app target): the user adds a Gaze filter to a Focus, choosing "pause" or "start/stop". | none | Avoids `INFocusStatusCenter`, which needs the Communication Notifications capability. When the Focus ends, the system calls `perform()` again with **default** parameter values. Design the default to mean "no effect / resume", and treat that call as "Focus off". Registration outside the App Store is unverified: spike it early in v2. |
| Calendar event | EventKit: an event now with attendees or a video link | Calendars | v2. Option to hide event titles in the menu bar. |
| App usage | `NSWorkspace.didActivateApplicationNotification` | none | |
| Website usage | AppleScript front-tab URL of Safari-family and Chromium-family browsers, every 5 s while a browser is frontmost. **Store domains only.** | Automation (per browser) | Firefox skipped (it needs Accessibility scripting). |

## 8. Features by release

### 8.1 v1 — core loop and look

1. **Menu bar item** (`NSStatusItem`, monospaced-digit font so width doesn't jitter).
   - Styles: icon / text / icon+text / **progress-ring icon** (Stretchly idea).
   - Text shows:
     - the next break (`12:34`; `1h 05m` past an hour; seconds hidden above 10 min to save CPU)
     - "Long" when a long break is next
     - the pause reason (Idle, Meeting, Video, Gaming, Sharing, Focus, Paused 14m)
     - icon-only for Stopped and Outside hours
   - Dims on inactive displays automatically (status item behaviour).
   - Optional: "minutes without a break" mode.
   - Right-click opens a snooze/skip menu.
2. **Quick Look panel** (left-click; an `NSPopover` with `.transient` behaviour, so outside clicks dismiss it, with SwiftUI content, 340 pt).
   - Top: a large next-break ring, with state and reason.
   - Chips: today's screen time, breaks taken, Screen Score (once stats exist; hidden in v1).
   - Actions: Start break now, Custom break…, Snooze, Pause ▸ (15m / 1h / until tomorrow / indefinitely), Last away time ▸ (counted / not counted), Settings, Quit.
3. **Heads-up toast** (non-activating glass panel, top-right of the active screen or a pinned screen; never steals focus).
   - Content: a ring with seconds left, the upcoming break name, and a rotating line ("Almost time. Your eyes will thank you.").
   - Buttons: **Start now** and **Snooze ▾** (+1 / +5 / +15).
   - Auto-hides after 10 s, then re-shows as a compact pill at T−15 s.
   - VoiceOver announcement.
   - **Overtime nudge:** if work runs past the break by more than 10 min (because of snoozes or Smart Pause), show a gentle amber pill once per 10 min.
     - **Never** while a **hard** reason is active (no pill during a call or a share).
     - It is allowed during **soft** reasons (video, fullscreen, deep focus, Focus), until `maxSoftDeferral` turns into a real warning (§6.4).
   - **Panel setup:** `NSPanel` with `.nonactivatingPanel`, level `.statusBar`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`. This makes it show over fullscreen Spaces without stealing focus.
4. **Cursor countdown**: a small glass pill 24 pt from the pointer.
   - Shows "Short break in 3" with a `.contentTransition(.numericText(countsDown: true))` digit morph.
   - Follows the pointer through a global `NSEvent` `.mouseMoved` monitor (no permission needed), only during the countdown.
   - Same panel setup as the toast, plus `ignoresMouseEvents = true`.
5. **Break screen**: one borderless panel per `NSScreen`.
   - Panel setup: an `NSPanel` subclass with `.nonactivatingPanel` and `canBecomeKey → true`, level `.screenSaver`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, rebuilt on `didChangeScreenParametersNotification`. It covers fullscreen apps and every Space.
   - **Focus:** after hold-off, `makeKeyAndOrderFront` the active screen's panel.
     - It receives ⎋/⏎ **without activating Gaze**, so the user's app stays active and gets focus back naturally when the panel closes.
     - The `NSHostingView` subclass returns `acceptsFirstMouse(for:) → true`, so the first click hits a button instead of being swallowed.
     - Setup spike (§13 step 0) verifies that a non-activating panel at `.screenSaver` level becomes key on the owner's macOS. Fallback: mouse-only controls, plus the emergency chord.
   - Layout: background, a large progress ring with remaining time, a headline message, a smaller idea line, and bottom pills (Skip / End early / Snooze, per difficulty).
   - Keyboard: ⎋ = Skip when allowed, ⏎ = End early when allowed.
   - Fades in over 0.6 s with a slight scale-down. The end chime is optional.
   - "Break over" state: 2 s "Welcome back" with today's break count, then fade out.
   - **Backgrounds:**
     - 8 gradient presets
     - 3 animated (Aurora, Nebula, Drift; `MeshGradient` points animated in `TimelineView(.animation)`, paused when Reduce Motion is on)
     - blurred current wallpaper (`NSWorkspace.desktopImageURL(for:)`, falling back to a gradient for dynamic/aerial wallpapers that return no image)
     - user image or folder (random)
   - Option: show on all displays or only the active one.
   - *(Moved to v3, item 20: "lock the Mac when the break starts", which needs the private `SACLockScreenImmediate`.)*
6. **Messages, quotes and ideas**: three pools, each editable. Per break kind: random, or sequential with no repeats until exhausted.
   - My messages (any language).
   - Quotes: ~80 short original lines written for this app, not copied.
   - Break ideas (Stretchly idea): ~30 eye, neck and wrist exercises and 20-20-20 prompts, with an SF Symbol each.
7. **Settings window** (an own `NSWindow`, not a SwiftUI `Settings` scene, which is unreliable to open from agent apps on macOS 14+). Layout: sidebar, content, and a **live preview** (§9).
   - **Presets:**

     | Preset | Work | Short break | Long break |
     |---|---|---|---|
     | Balanced | 20 min | 20 s | none |
     | Deep Focus | 45 min | 30 s | 5 min every 3 |
     | Eye Care | 15 min | 15 s | 3 min every 4 |
     | Wellness | 25 min | 45 s | 5 min every 2 |
     | Classic Stretch | 10 min | 20 s | 5 min every 3 |
     | Custom | — | — | — |

   - Export/import settings as JSON, and restore defaults (Stretchly idea).
8. **Smart Pause v1:** idle/away, meeting (mic + camera), video, fullscreen game, deep-focus apps, "I'm presenting" toggle, hard/soft reasons with `maxSoftDeferral`, cooldown, office hours.
9. **Sounds:**
   - Built-in macOS system sounds via `NSSound(named:)`.
   - A user file picker (aiff/wav/m4a/mp3).
   - Separate choices for heads-up, break start and break end. Volume slider.
   - Muted while the screen is being shared.
10. **Launch at login and crash safety:** see §10.
11. **Onboarding:** 4 cards.
    1. Pick a preset.
    2. Where the menu bar item is (notch tip).
    3. Smart Pause explained (no permissions needed in v1).
    4. Done, with a "Try a 5 s demo break" button.

### 8.2 v2 — wellness, planning, insight, automation

12. **Wellness reminders.**
    - Posture and blink, plus up to 5 custom reminders. Each has: title (optional; empty = orb with icon only), any SF Symbol, size S/M/L, interval, sound (or none), and "stay until ticked".
    - Reminders that fall due together combine into one appearance with one sound.
    - Timers keep counting through breaks (option: reset after break).
    - Persistent reminders fold into a small orb at the top edge when others arrive.
    - Hidden from capture via `window.sharingType = .none`. This is best effort, because ScreenCaptureKit on newer macOS may ignore it.
13. **Planned breaks.**
    - Fields: name, SF Symbol, start time, 1 min–2 h, weekdays (presets: Weekdays / Weekends / Every day), enabled flag. Overlaps are not allowed. An end past midnight is flagged.
    - Always skippable, whatever the difficulty (§6.8).
    - Deferred while any pause reason is active, with a 2 min grace period after.
    - Away time inside the window counts toward the break: the full window means auto-complete, a partial window means "finish the remaining Xm?".
    - A late pick-up asks: **Start now / Snooze 5 / Skip today** (no penalty).
    - If under 25% of the window is left, it is skipped for the day.
    - Kept separate from break streaks.
14. **Stats** (Swift Charts).
    - Today and week: screen time, breaks taken, skipped, natural; longest and median session.
    - App usage; website usage (opt-in per browser, domains only); a combined "apps + sites" list.
    - **Screen Score 0–100** (my formula; LookAway's exact maths is not public):
      - `clamp(x)` clamps to [0, 1]. "Session" and its target are as defined in §6.
      - `discipline = 60 × clamp(1 − max(0, longest − 1.5·target) / (2·target)) × clamp(1 − max(0, median − target) / target)`. `target` is the duration-weighted mean of the sessions' targets.
      - `adherence = 40 × taken / (taken + skipped)`, or **40 if no break was due** that day.
        - Natural and planned breaks count as taken. Emergency exits count as skipped.
        - Snoozes don't count against the score.
        - A break ended by a call (§6.4) counts as taken.
      - Hide the score until today has at least 30 min of active work.
      - Shown with colour bands: ≥80 green, 50–79 amber, <50 red.
      - "Today" resets at local midnight even while stopped (another LookAway bug).
15. **Automations.**
    - Triggers: break start / end / skip / snooze.
    - Actions: run a Shortcut (`shortcuts run`), an AppleScript, or a shell command. All are user-configured. Inputs are passed as env vars, never interpolated into script text.
    - **App Intents:** Take break (length), Snooze, Skip next, Pause (duration), Resume, Start, Stop, Get status (state, minutes to break, score). Exposed in Shortcuts, Siri and Spotlight via `AppShortcutsProvider`.
    - **Focus Filter:** "While this Focus is on: pause Gaze / stop Gaze / no change". "Pause" is a soft Smart Pause reason (§6.4), capped by `maxSoftDeferral`. "Stop" means `stopped` until the Focus ends.
    - **Global hotkeys** (Carbon `RegisterEventHotKey`, no permission; recorder UI in Settings): start break, snooze, pause/resume, toggle.
      - The recorder rejects chords whose only modifiers are ⌥ or ⌥⇧, which macOS 15+ refuses.
      - It also rejects the emergency chord and system chords.
    - **URL scheme** `gaze://break?seconds=60`, `gaze://pause?minutes=30`, `gaze://resume`, `gaze://status`, `gaze://emergency`.
      - Only state commands, nothing that executes code.
      - Breaks from the URL scheme are capped at 30 min and always skippable.
      - The URL scheme cannot change difficulty or settings.
    - **CLI:** `gaze` is a tiny shell script that calls the URL scheme. `gaze status` reads the state file.
      - Installed optionally into `~/.local/bin` (no admin needed). Settings offers `/opt/homebrew/bin` if writable.
16. **Calendar Smart Pause** (EventKit), with the option to hide event names.

### 8.3 v3 — showpieces (Tahoe+)

17. **Glass orb reminders** with Liquid Glass and a ripple.
    - The ripple is a SwiftUI `layerEffect` Metal shader over the orb's own area.
    - A true "screen ripple" would need ScreenCaptureKit plus Screen Recording permission. That is opt-in only.
18. **Split-the-screen break.**
    - Grabs a live desktop frame per display with ScreenCaptureKit (`SCStream`, Screen Recording permission). Slides the top and bottom halves apart with a spring, revealing a texture in the middle with the countdown and message.
    - Textures: procedurally generated (linen, cutting mat, leather with colour choice, brushed metal) using `Canvas` + noise shaders. No copied images.
    - Falls back to the normal break screen if permission is denied.
19. **Lock-screen countdown widget** (off by default, `LOCKSCREEN_WIDGET` build flag).
    - Research spike first: show a small glass pill on the login window space via private SkyLight APIs.
    - Placement options: under the clock or above the picture.
    - Shows "finished while you were away".
    - **Kill criteria:** if it needs SIP changes, crashes WindowServer, or breaks on a minor OS update, drop it.
20. **Lock Mac when a break starts** (off by default, behind a compile flag): private `SACLockScreenImmediate` (login.framework), falling back to `pmset displaysleepnow`.
21. **Polish:**
    - per-display placement for toasts ("active screen" or a pinned screen)
    - a background gallery and sound pack (CC0 or synthesised)
    - an app icon
    - a `.dmg` build script

### 8.4 Stretchly comparison: what we took

LookAway already covers Stretchly's core: mini/long breaks, notification before break, postpone-then-skip, idle monitoring, DND (Focus) monitoring, strict mode, multi-screen, tray status, dark mode.

**Taken from Stretchly:** break ideas library, snooze limits / snooze-only-during-warning, pause until morning, progress-ring menu-bar icon, JSON export/import/restore defaults, CLI.

**Skipped:** sunrise-based pause (needs location), GitHub/Patreon sync, HTML in ideas, translations, transparent mode, Windows/Linux items.

## 9. UI and UX design

**Design tokens** (in `GazeUI/Theme`)
- Corner radius: 22 pt for cards, 12 pt for controls, continuous curve.
- Spacing scale: 4, 8, 12, 16, 24, 32.
- Type: SF Pro for text, **SF Rounded** for all numbers, monospaced digits wherever they tick.
- Colour: one accent (default system accent, user-overridable). Semantic colours for states: working = accent, warning = amber, paused = secondary, break = mint.
- Motion: `.spring(duration: 0.35, bounce: 0.15)`, enter 0.6 s, exit 0.4 s. Everything drops to cross-fades with Reduce Motion.
- Surfaces: `glassEffect(.regular)` inside `GlassEffectContainer` on 26+; `.ultraThinMaterial` + 0.5 pt hairline stroke on 15.

**Accessibility:** every control has a VoiceOver label. Heads-up and break start post announcements. Increase Contrast swaps glass for solid fills. All flows are keyboard-operable. Minimum hit target is 28 pt.

**Screens**
- **Quick Look panel:**
  ```
  ┌──────────────────────────────┐
  │        ◯ 12:34               │  ring + "Next: short break"
  │   Working · 38 min today     │
  │  [⏱ 4h12] [☕ 9] [★ 84]       │  chips
  │  ┌Start break┐ ┌Custom…┐     │
  │  ┌Snooze  ▾┐  ┌Pause   ▾┐    │
  │  Last away 7m · counted  ›   │
  │  Settings…            Quit   │
  └──────────────────────────────┘
  ```
- **Heads-up toast:** `[◔ 0:40]  Short break soon — Your eyes will thank you.  [Start now] [Snooze ▾]`
- **Break screen:** animated background, a centered 220 pt ring, the headline in 44 pt SF Rounded semibold, the idea in 20 pt secondary, and pills along the bottom.
- **Settings sidebar:**
  - General (launch at login, menu-bar style, office hours, sounds)
  - Breaks (preset, durations, difficulty, warnings, snooze)
  - Smart Pause (each detector + options, cooldown)
  - Appearance (backgrounds, break style, messages/quotes/ideas)
  - Reminders (v2)
  - Planned Breaks (v2)
  - Automation (v2)
  - Stats (v2)
  - About (export/import, reset, version)
  - The live preview pane on the right renders the real `BreakView`/`ToastView` with the current values, in a mini-display frame.
- **Stats:** a big Screen Score ring, a day/week segmented control, a stacked bar of work vs break, and a top apps/sites list.

## 10. Safety, robustness, performance

- **Launch at login:** `SMAppService.mainApp.register()` / `unregister()`. Release builds only.
  - No LaunchAgent, no KeepAlive, no kickstart handoff.
  - If `status == .requiresApproval`, Settings shows "Approve in Login Items" with `SMAppService.openSystemSettingsLoginItems()`.
  - **No automatic relaunch after a crash.** This is deliberate: it is the simplest lifecycle with no handoff races. A crash or watchdog `abort()` removes every overlay instantly (WindowServer drops a dead process's windows), so nobody is trapped.
  - The next launch (login, or the user reopening it) applies the `cleanExit` and safe-mode rules (§6.11).
  - `shortcut: no crash auto-relaunch; add a KeepAlive LaunchAgent only if crashes prove common in dogfooding.`
- **Single instance:** `flock` on `<support>/gaze.lock`, taken **before** reading or writing `state.json`. A stray second process must never touch state or log a fake unclean exit. LaunchServices normally routes a second open, and `gaze://` URLs, to the running copy. If a second process starts anyway (for example from the CLI), it exits 0.
- **Hang watchdog:**
  - A background thread pings the main thread every 1 s while an overlay is up.
  - It measures with `SuspendingClock`, so sleep doesn't count, and resets on `willSleep`/`didWake`.
  - No reply for 6 s of awake time → `abort()`. WindowServer removes our windows instantly. The next launch never restores that break (§6.11).
  - Overlays also carry a hard max lifetime of break length + 60 s.
    - Enforced on the watchdog thread, measured with `SuspendingClock`, so a sleep mid-break does not trip it.
    - On wake, the scheduler first ends any overdue break normally.
- **App Nap:** agent apps get napped and timers drift by minutes.
  - Hold `ProcessInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep)` in **every state except** `stopped`, `paused`, `outsideOfficeHours` and safe mode. Also hold it while a planned break is under 5 min away (planned breaks run even outside office hours).
  - Release it otherwise.
- **CPU:**
  - One 1 Hz `DispatchSourceTimer` with 100 ms leeway.
  - Seconds are shown in the menu bar only under 10 min.
  - Detectors use listeners (CoreAudio/CMIO/NSWorkspace/notifications). Only the window list and IOPM assertions are polled, at 1 Hz, and only while **any** of these holds:
    - (a) the break is within 2 min
    - (b) state is `deferred`
    - (c) HID idle ≥ `idleThreshold − 10 s`, so video can veto idle-as-away (§6.2)
    - (d) a deep-focus app in "foreground + fullscreen" mode is frontmost
  - Exception: v2 website stats poll AppleScript every 5 s, only while a browser is frontmost and website stats are on.
  - The cursor follower and animations run only while visible.
- **Permissions:** a denied permission shows a "Needs permission → Open Settings" row on the feature. Never silent failure. v1 needs **no** privacy permissions. The only prompt is the Login Items approval or notice from enabling launch at login.

## 11. Data and privacy

- **Settings:** `<support>/settings.json` (`<support>` as defined in §3; Release = `~/Library/Application Support/<release bundle id>/`).
  - Has `schemaVersion`. Decoding uses `decodeIfPresent` with defaults, so old files never break new builds.
  - Written atomically.
- **State snapshot:** `<support>/state.json`, written atomically and including the `cleanExit` flag and recent unclean-exit timestamps (§6.11).
- **Stats:** `<support>/stats/YYYY-MM-DD.jsonl` (append-only events) + `rollups.json`.
  - `shortcut: no database; move to SQLite if a year of data makes stats slow.`
  - Retention: 365 days (setting).
- No network code, except the online quotes download, which is off by default (`2026-12-22-encouragement-design.md`). Website stats store **domains only**, never full URLs or titles.

## 12. Testing

- **Swift Testing** (`@Test`) in `GazeCoreTests`, with `FakeClock` + scripted `Activity`. Must cover:
  - warning and countdown timing
  - minimum 15 s warning after a resume or the end of a deferral
  - idle → natural break (short, long, below threshold), with retroactive away start
  - break due while away
  - "That wasn't a break" undo
  - video and meeting prevent idle-as-away
  - Smart Pause deferral + cooldown, with overlapping reasons counted once
  - call starting mid-break ends the break
  - hold-off cap
  - snooze limit
  - long-break cycle with skips
  - Hardcore applies only to scheduled breaks
  - planned-break suppression, skip → reschedule, late pick-up
  - office hours boundaries, DST, and reset at start
  - sleep with a wake keypress counts as away in full; a hang gap uses `min(gap, HID idle)`
  - soft reason capped at `maxSoftDeferral`, hard reason unlimited, nudge suppressed only by hard reasons
  - soft clock paused while a hard reason is active; `softExhausted` ignores soft reasons until take/skip/snooze; expiry goes to warning without cooldown; hard reason ending after exhaustion → cooldown
  - timer drift during video is not counted as away
  - a sleep event after a backdated idle start keeps the earlier start
  - SIGTERM writes a clean exit (no safe mode)
  - snapshot restore
  - **unclean exit during break → no restore; crash-loop → safe mode**
  - Screen Score maths (incl. zero-due day, midnight-crossing session)
  - settings decode of old or partial JSON
  - custom/URL break caps
- **Signals:** unit tests for pure parts, plus a manual checklist.
  - Pure parts: `AppAttribution` table and fallbacks, window-covers-screen maths incl. notch and coordinate flip, assertion parsing and holder ignore-list on fixtures.
  - Manual checklist:
    - **Detection:** Zoom/Meet call, YouTube in Safari and Chrome (front and background), fullscreen game on a notched display, OBS recording, Keynote play, Talon/dictation ignore, `caffeinate -d` running.
    - **Safety:** emergency chord + corner long-press while another app is active, Force Quit during a break (must not re-show), Mac locked mid-break, sleep mid-break.
    - **Lifecycle:** open from Finder while already running, login launch, toggling Launch at login, logout, `killall Gaze` while working (must not trigger safe mode), Debug and Release running side by side.
- **UI:** SwiftUI previews for every state in light/dark; ImageRenderer snapshot checks for break and toast. A **debug menu** (hidden behind ⌥-click) can force any state and shorten every timer to seconds.

## 13. Build order (input to the implementation plan)

0. **Setup and spikes:**
   - signing identity, `brew install xcodegen`, `project.yml` (Debug `.debug` bundle id), package skeleton, `make test`/`make run`
   - **spike 1:** the ⌃⌥⌘⎋ 3 s hold is receivable as a global hot key, and `CGEventSource.keyState`/`flagsState` read correctly without Input Monitoring.
   - **spike 2:** a non-activating `.screenSaver` panel (`.nonactivatingPanel` set in the init style mask) becomes key and receives ⎋ while another app is active. When the panel closes, the previous app's window becomes key again.
1. **v1**, in this order. Each step leaves a runnable app the owner can dogfood:
   1. GazeCore scheduler + tests.
   2. Status item + Quick Look popover (with timer text).
   3. **Break screen + safety together:** emergency chord, corner long-press, `gaze://emergency`, max lifetime, watchdog, `cleanExit`/safe mode, SIGTERM handler, App Nap.
   4. Idle, lock, sleep and away signals (natural breaks).
   5. Toast + cursor countdown + hold-off.
   6. Mic and camera signals (hard reasons), and a call ending a break.
   7. Video, fullscreen and deep-focus (soft reasons) + "I'm presenting".
   8. Settings + presets + live preview.
   9. Backgrounds.
   10. Office hours + pause menu.
   11. Messages, quotes and ideas.
   12. Sounds.
   13. Launch at login.
   14. Onboarding.
2. **v2:** Focus Filter registration spike → reminders → planned breaks → stats + Screen Score → automations (intents, Focus Filter, hotkeys, URL/CLI) → calendar → screen-share heuristic.
3. **v3:** glass orbs → split screen → lock-screen widget spike → lock Mac on break → polish + icon + dmg.

## 14. Calls I made (owner may change)

- Working name **Gaze**.
- Deployment target **macOS 15**, with Liquid Glass on 26+.
- **XcodeGen** for the project.
- Quotes and ideas written fresh (~80 + ~30).
- **Screen Score** formula as defined in §8.2.
- Skipped breaks advance the long-break counter.
- Idle threshold 3 min.
- Cooldown 2 min.
- Snooze limit 3.
- Website stats skip Firefox.
- Lock-screen widget may be dropped against the kill criteria.
- Emergency exit: ⌃⌥⌘⎋ held 3 s, or a 5 s long-press on the top-left corner, or `gaze://emergency`.
- Hardcore applies only to scheduled short and long breaks. Planned, custom and URL breaks are always skippable.
- A call during a break ends it (taken if at least 50% elapsed).
- After a crash, the break never comes back. 2 crashes in 5 min → safe mode.
- No crash auto-relaunch: plain `SMAppService.mainApp` login item. That avoids launchd handoff races.
- Hardcore = no skip buttons only. No `presentationOptions`, no app activation; break panels are non-activating.
- Smart Pause: hard reasons (calls, sharing, calendar) are unlimited. Soft reasons (video, fullscreen, deep focus, Focus) are capped at 30 min.
- Reviewer scope cuts **not** taken, because the owner asked to keep every feature and the best UI: all backgrounds, ~80 quotes, 4 menu-bar styles, live preview, JSON export/import.
- Video detection defaults to the frontmost app only, with a keep-awake ignore-list.
- Natural-break crediting: ≥ long length → long break; ≥ short length → short break.
