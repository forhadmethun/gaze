# v2 acceptance checklist

## How to run

- Release: `make release` builds and copies to `/Applications/Gaze.app` (the owner runs it; agents never install). Run every check below on that copy, signed "Gaze Local Signing". Quit Gaze first when updating.
- Debug ("Gaze Dev", bundle `dev.gaze.Gaze.debug`, support dir `~/Library/Application Support/dev.gaze.Gaze.debug/`): `make run`. URL helpers: `open -g "gaze-dev://break?seconds=N"`, `gaze-dev://emergency`, `gaze-dev://status`. Release uses `gaze://`.
- Emergency chord: hold ⌃⌥⌘⎋ for 3 s. Also the corner long-press (5 s) and `gaze://emergency`.
- Result column: PASS / FAIL / notes. Blank = not yet run.
- Checks marked SAFETY-CRITICAL must pass before v2 is used for real.

## Automated results (agent, 2026-12-13)

- `make test`: PASS, 427 tests in 35 suites.
- Debug and Release builds: both `BUILD SUCCEEDED`, no warnings. The Release build was build-only (nothing copied to `/Applications`).
- Resource check (Debug via `make run`, 120 s of 1 s `ps` samples; reminders blink and posture at 1 min, stats on with app usage; website stats OFF, so website polling is not part of this measurement; v1 Debug figure: 90 MB RSS):

| Check | Result | Target | Verdict |
|---|---|---|---|
| Working, average CPU | 0.26% (max 17.3%, one sample, a reminder appearing) | < 1% | PASS |
| Working, RSS | avg 72.3 MB, max 77.0 MB | v1: 90 MB | lower than v1 |

  Run 1 (`idleThreshold` 3600) was invalid: the Mac had been idle about 6 h, so Gaze counted the user as away (0.17% CPU, 72.0 MB max). Run 2 used `idleThreshold` 86400 to stay present. Stats check: after 120 s `rollups.json` held `screenTime` 121 and an `apps` entry (`com.apple.loginwindow`); after SIGTERM it held 137 (quit flush works).
- Owner: repeat on Release in Activity Monitor with a browser enabled for website stats: `Release work CPU/RSS: ____`

## What agents already verified live (Debug build, folder restored, no process left)

- Reminders (Task 4): one appearance with both ids after the interval; window at status-bar level; sharing state none.
- Planned breaks (Task 6): toast, countdown and `startBreak(planned)` at the right times; emergency URL ended it; relaunch inside the window did not re-prompt.
- Stats (Task 8 and this task): rollups, jsonl events, quit flush.
- Hooks (Task 11): break hook wrote its env data; a hung command and one with a background child were killed at 30 s (SIGTERM, status 143), no leftovers.
- Intents bridge (Task 12): pause, resume, stop, start through the in-process path gave the right status strings.
- Hot keys (Task 13): handler installed, 0 chords registered. No chord was pressed.
- CLI (Task 14): rendered script ran `status`, `pause`, `resume`, `break`, `emergency`, `presenting`, and rejected bad input with exit 2.
- Not run live by any agent: the planned prompt, the Stats and settings pages by eye, hot key presses, the CLI installer panel, Shortcuts, Siri, Focus, Calendar, website polling, screen-share detection.

## Reminders

| Check | Build | Result |
|---|---|---|
| Small, medium and large reminders look right (44 / 56 / 72 pt, title in SF Rounded at large) | Release | |
| A sticky card folds into a small orb when the next reminder arrives; clicking the orb expands it, its tick dismisses it | Release | |
| A reminder never appears over a break panel (sticky cards return after the break) | Release | |
| Reminders are not visible in a QuickTime screen recording | Release | |
| The card is centred under the menu bar (may be off by about 10 pt) | Release | |

## Planned breaks

| Check | Build | Result |
|---|---|---|
| Sleep the Mac across a planned break's start, wake inside the window: one prompt (Start now / Snooze 5 / Skip today), no break panel without warning | Release | |
| Settings, Planned Breaks: Weekdays / Weekends / Every day presets set the weekday chips; chips toggle singly | Release | |
| A break starting 23:30 for 60 min shows the "Ends after midnight" badge and still runs | Release | |

## Stats and Screen Score

| Check | Build | Result |
|---|---|---|
| Stats screen and Screen Score ring look right in light and dark; the page stops refreshing when the window closes | Release | |
| Stats list shows today's apps; nothing is stored while Stats is off | Release | |

## Website stats

| Check | Build | Result |
|---|---|---|
| Settings, Stats: turning Safari on, then using Safari, prompts for Automation once | Release | |
| After browsing two sites for a minute, the Stats page lists both domains and no paths | Release | |
| Denying the Automation prompt shows "Needs permission" with an Open Settings button that opens Privacy & Security, Automation | Release | |
| Firefox is not offered in the browser list | Release | |
| Website polling does not stall the menu bar (AppleScript runs off the main thread; Apple documents it as main-thread-only) | Release | |

## Hooks, Shortcuts and Focus Filter

| Check | Build | Result |
|---|---|---|
| Shortcuts app, search "Gaze": shows "Get Gaze Status" | Release, signed "Gaze Local Signing" | |
| System Settings, Focus, any Focus, Add Filter: lists Gaze | Release, signed | |
| Shortcuts lists all 8 actions: Take a Break, Snooze Break, Skip Next Break, Pause Gaze, Resume Gaze, Start Gaze, Stop Gaze, Get Gaze Status | Release | |
| "Hey Siri, Gaze status" (or the Spotlight action) answers "<state> · next break in <m> min · score <n or —>" | Release | |
| Focus Filter mode "Pause Gaze" while a Focus is on: menu bar shows "Focus"; ending the Focus clears it | Release | |
| Focus Filter mode "Stop Gaze": Gaze stops; ending the Focus starts it again | Release | |
| Quit and relaunch Gaze during a "Pause Gaze" Focus: menu bar still shows "Focus" | Release | |
| Quit Gaze, then turn on a Focus whose Gaze filter is Stop (and one with Pause): Gaze launches and applies it (stopped, or "Focus" in the menu bar) | Release | |
| Switch directly from Focus A to Focus B (both Stop): Gaze stays stopped; ending B starts it again | Release | |
| Start Gaze by hand during a Focus Stop, then end the Focus: Gaze keeps running and does not stop or restart unexpectedly | Release | |
| A Shortcut hook and an AppleScript hook each run on a break start | Release | |

If the Shortcuts or Focus Filter entries are missing, v2 still ships the feature; note it as unverified (see `docs/superpowers/spikes/2026-12-13-v2-focus-filter.md`).

## Global hot keys

| Check | Build | Result |
|---|---|---|
| Settings, Automation, Hot keys: record ⌃⌥B for Start break, press it from another app: a break starts | Release | |
| Recording ⌥K is refused with "Add ⌘ or ⌃: macOS ignores ⌥-only shortcuts" | Release | |
| Recording a chord already used by another action is refused with "Already used by <action>" | Release | |
| SAFETY-CRITICAL: with user hot keys set, the emergency chord ⌃⌥⌘⎋ held 3 s still ends a break | Release | |

## Command-line tool

| Check | Build | Result |
|---|---|---|
| Settings, Automation, "Install command-line tool" writes `gaze` to `~/.local/bin`; `gaze status` prints the state | Release | |
| `gaze break 10`, `gaze pause 1`, `gaze resume`, `gaze emergency` work from Terminal | Release | |
| The installer refuses to overwrite an existing non-Gaze `gaze` file and shows a message | Release | |
| Installing into `/opt/homebrew/bin` (chosen in the panel) works | Release | |

## Calendar Smart Pause

| Check | Build | Result |
|---|---|---|
| Settings, Smart Pause, turn on "Calendar events": macOS asks for calendar access once | Release | |
| During a timed event with a Zoom link (or guests), the menu bar shows "Calendar · <title>" and a due break waits | Release | |
| With "Hide event titles" on it shows "Calendar" (within 60 s) | Release | |
| A calendar event does not end a break already in progress | Release | |
| Deny access: the page shows "Needs calendar access" with Open Settings, which opens Privacy, Calendars | Release | |

## Screen-share heuristic

| Check | Build | Result |
|---|---|---|
| Turn on "Screen recording apps (best effort)"; OBS recording and a break due: menu bar shows "Sharing · OBS" | Release | |
| ⌘⇧5 screen recording: menu bar shows "Sharing" (the label may be the process's app name) | Release | |
| QuickTime screen recording: menu bar shows "Sharing" | Release | |
| A sharing app does not end a break already in progress | Release | |
| Remove an app from the list: it no longer defers breaks | Release | |
| During a ⌘⇧5 recording, check whether `com.apple.screencaptureui` appears in running apps, and whether QuickTime holds a display assertion while recording (`pmset -g assertions`) | Release | |
| `screencaptureui` alone defers for at most 30 min per run of the process | Release | |

## Spec §12 rows owned by v2

Pure logic is covered by `make test`; these rows are the live confirmation.

| Line | How | Result |
|---|---|---|
| Planned-break suppression | Planned break 8 min away, regular break due: no regular toast, regular break waits, then is credited after the planned break | |
| Skip → reschedule | Skip the planned break: the regular break warns within about 15 s | |
| Late pick-up | Planned start passes during a call (or sleep): one prompt after the 2 min grace; under 25% of the window left means no prompt | |
| Screen Score maths | With over 30 min of work today, the score equals the Stats formula; hidden below 30 min | |
| Midnight-crossing session | Work across local midnight: the session lands on the day it ends; screen time splits at midnight | |
