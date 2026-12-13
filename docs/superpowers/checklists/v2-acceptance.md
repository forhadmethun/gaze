# v2 acceptance checklist

## How to run

- Release: `make release` builds and copies to `/Applications/Gaze.app` (owner runs it; the agent never installs). Each check below applies to that Release copy, signed with "Gaze Local Signing".
- Result column: PASS / FAIL / notes. Blank = not yet run.

## Task 1: App Intents and Focus Filter registration (owner)

| Check | Build | Result |
|---|---|---|
| Shortcuts app, search "Gaze": shows "Get Gaze Status" | Release `/Applications/Gaze.app`, signed "Gaze Local Signing" | |
| System Settings, Focus, any Focus, Add Filter: lists Gaze | Release `/Applications/Gaze.app`, signed "Gaze Local Signing" | |

If either is missing, v2 still ships the feature; note it as unverified (see `docs/superpowers/spikes/2026-12-13-v2-focus-filter.md`).

## Task 12: App Intents, Shortcuts and Focus Filter (owner)

| Check | Build | Result |
|---|---|---|
| Shortcuts app lists all 8 actions: Take a Break, Snooze Break, Skip Next Break, Pause Gaze, Resume Gaze, Start Gaze, Stop Gaze, Get Gaze Status | Release `/Applications/Gaze.app` | |
| "Hey Siri, Gaze status" (or the Spotlight action) answers "<state> · next break in <m> min · score <n or —>" | Release | |
| Focus Filter mode "Pause Gaze" while a Focus is on: menu bar shows "Focus"; ending the Focus clears it | Release | |
| Focus Filter mode "Stop Gaze": Gaze stops; ending the Focus starts it again | Release | |
| Quit and relaunch Gaze during a "Pause Gaze" Focus: menu bar still shows "Focus" | Release | |

## Task 4: Reminders (owner)

| Check | Build | Result |
|---|---|---|
| Small, medium and large reminders look right (44 / 56 / 72 pt, title in SF Rounded at large) | Release | |
| A sticky card folds into a small orb when the next reminder arrives; clicking the orb expands it, its tick dismisses it | Release | |
| A reminder never appears over a break panel (sticky cards return after the break) | Release | |
| Reminders are not visible in a QuickTime screen recording | Release | |
| The card is centred under the menu bar (live run: window was a few pt narrower than the pre-layout size, so centring may be off by about 10 pt) | Release | |

## Task 6: Planned breaks UI (owner)

| Check | Build | Result |
|---|---|---|
| Sleep the Mac across a planned break's start, wake inside the window: one prompt (Start now / Snooze 5 / Skip today), no break panel without warning | Release | |
| Settings, Planned Breaks: Weekdays / Weekends / Every day presets set the weekday chips; chips toggle singly | Release | |
| A break starting 23:30 for 60 min shows the "Ends after midnight" badge and still runs | Release | |

## Task 9: Website stats (owner)

| Check | Build | Result |
|---|---|---|
| Settings, Stats: turning Safari on, then using Safari, prompts for Automation once | Release | |
| After browsing two sites for a minute, the Stats page lists both domains and no paths (after Task 10 adds the list) | Release | |
| Denying the Automation prompt shows "Needs permission" with an Open Settings button that opens Privacy & Security, Automation | Release | |
| Firefox is not offered in the browser list | Release | |

## Task 13: Global hot keys (owner)

| Check | Build | Result |
|---|---|---|
| Settings, Automation, Hot keys: record ⌃⌥B for Start break, press it from another app: a break starts | Release | |
| Recording ⌥K is refused with "Add ⌘ or ⌃: macOS ignores ⌥-only shortcuts" | Release | |
| Recording a chord already used by another action is refused with "Already used by <action>" | Release | |
| SAFETY-CRITICAL: with user hot keys set, the emergency chord ⌃⌥⌘⎋ held 3 s still ends a break | Release | |

## Calendar Smart Pause (Task 15)

| Check | Build | Result |
|---|---|---|
| Settings, Smart Pause, turn on "Calendar events": macOS asks for calendar access once | Release | |
| During a timed event with a Zoom link (or guests), the menu bar shows "Calendar · <title>" and a due break waits | Release | |
| With "Hide event titles" on it shows "Calendar" (within 60 s) | Release | |
| A calendar event does not end a break already in progress | Release | |
| Deny access: the page shows "Needs calendar access" with Open Settings, which opens Privacy, Calendars | Release | |

## Screen-share heuristic (Task 16)

| Check | Build | Result |
|---|---|---|
| Smart Pause, turn on "Screen recording apps (best effort)"; OBS recording and a break due: menu bar shows "Sharing · OBS" | Release | |
| ⌘⇧5 screen recording: menu bar shows "Sharing" | Release | |
| QuickTime screen recording: menu bar shows "Sharing" | Release | |
| A sharing app does not end a break already in progress | Release | |
| Remove an app from the list: it no longer defers breaks | Release | |
| Note: during a ⌘⇧5 recording, check whether `com.apple.screencaptureui` appears in running apps (if not, that branch never fires), and whether QuickTime holds a display assertion while recording (`pmset -g assertions`) | Release | |
| `screencaptureui` alone defers for at most 30 min per run of the process | Release | |
